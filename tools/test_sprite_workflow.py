"""Exercise the sprite commands without reserving the GPU."""
import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

import prepare_comfyui_sprite as prepare
import run_comfyui_batch as batch


class LocalSpriteWorkflowTest(unittest.TestCase):
    def test_resume_recovers_submission_and_reuses_finished_image(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            manifest = json.loads(Path(batch.__file__).with_name("comfyui_sprite_probe.json").read_text())
            manifest["items"] = manifest["items"][:1]
            manifest_path = root / "batch.json"
            manifest_path.write_text(json.dumps(manifest))
            args = ["render", "--manifest", str(manifest_path), "--output-dir", str(root), "--resume"]
            item = manifest["items"][0]
            png = io.BytesIO()
            Image.new("RGB", (item["width"], item["height"])).save(png, "PNG")
            prompt_ids = []

            def api(path, payload=None):
                if path == "/queue":
                    return {"queue_running": [], "queue_pending": []}
                self.assertEqual(path, "/prompt")
                prompt_ids.append(payload["prompt_id"])
                return {"prompt_id": payload["prompt_id"]}

            result = {"outputs": {"8": {"images": [{"filename": "sprite.png"}]}}}
            with patch.object(sys, "argv", args), patch.object(batch, "request_json", api):
                with patch.object(batch, "wait_for_result", side_effect=TimeoutError):
                    with self.assertRaises(TimeoutError):
                        batch.main()
                with patch.object(batch, "wait_for_result", return_value=result) as wait:
                    png.seek(0)
                    with patch.object(batch.urllib.request, "urlopen", return_value=png):
                        batch.main()
                    wait.assert_called_once_with(prompt_ids[0])
                self.assertEqual(len(prompt_ids), 1)
                with patch.object(batch, "request_json", side_effect=AssertionError):
                    batch.main()
                    manifest["items"][0]["seed"] += 1
                    manifest_path.write_text(json.dumps(manifest))
                    with self.assertRaisesRegex(ValueError, "workflow differs"):
                        batch.main()

    def test_prepare_keeps_subject_and_rejects_enlargement(self):
        with tempfile.TemporaryDirectory() as scratch:
            source = Path(scratch) / "source.png"
            final = source.with_name("final.png")
            image = Image.new("RGBA", (18, 18), (250, 3, 251, 255))
            image.paste((11, 22, 33, 123), (4, 4, 10, 10))
            image.save(source)
            args = ["prepare", str(source), str(final), "--key", "255", "0", "255", "--size"]
            with patch.object(sys, "argv", args + ["36", "36"]), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit):
                    prepare.main()
            self.assertFalse(final.exists())
            with patch.object(sys, "argv", args + ["9", "9"]):
                prepare.main()
            with Image.open(final) as result:
                self.assertEqual(result.size, (9, 9))
                self.assertEqual(result.getpixel((0, 0))[3], 0)
                self.assertEqual(result.getpixel((3, 3)), (11, 22, 33, 123))


if __name__ == "__main__":
    unittest.main()
