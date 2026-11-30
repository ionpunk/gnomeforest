"""Generate and prepare a finite batch of GnomeForest sprite candidates."""

import argparse
import json
import math
import msvcrt
import secrets
import statistics
import subprocess
import sys
import tempfile
import time
import urllib.error
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "tools"
BATCHES = ROOT / ".development" / "sprite-generator"
sys.path[:0] = [str(Path(__file__).resolve().parent), str(TOOLS)]  # Portable Python isolates its import path.

from edge_matting import refine_edges
import prepare_comfyui_sprite
import run_comfyui_batch as comfy


def source_size(width, height):
    ratio = math.gcd(width, height)
    step = (8 * width // ratio, 8 * height // ratio)
    minimum = max((ratio + 7) // 8, (16 + min(step) - 1) // min(step))
    maximum = min(1536 // max(step), math.isqrt(768 * 1152 // math.prod(step)))
    if minimum > maximum:
        raise ValueError("These dimensions do not fit an exact-aspect ComfyUI canvas within the local GPU budget")
    preferred = round(768 / math.sqrt(math.prod(step)))
    multiplier = min(max(minimum, preferred), maximum)
    return step[0] * multiplier, step[1] * multiplier


def new_batch(size, description, count, background, negative_extra=""):
    width, height = source_size(*size)
    directory = Path(tempfile.mkdtemp(prefix="batch-", dir=BATCHES))
    manifest = json.loads((TOOLS / "comfyui_sprite_probe.json").read_text(encoding="utf-8"))
    negative = (manifest["items"][0]["negative"]
                + ", sprite sheet, tileset, grid, rows, repeated subjects, pattern, border, frame"
                + (f", {negative_extra}" if negative_extra else ""))
    prompt = (
        f"{description}, pixel art, one standalone woodland game asset, "
        "single complete subject in the center of the canvas, generous empty margins, "
        "no scene, no scenery, no environmental backdrop, no ground plane, "
        f"flat uniform solid {background} background only for color keying, "
        "crisp chunky pixel clusters, simple woodland palette, no cast shadow"
    )
    first_seed = secrets.randbelow(2**64 - count)
    manifest["target_size"] = size
    manifest["items"] = [
        {"id": f"{directory.name}-{index + 1:02d}", "seed": first_seed + index,
         "width": width, "height": height, "prompt": prompt, "negative": negative}
        for index in range(count)
    ]
    (directory / "batch.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    return directory


def server_stats():
    try:
        return comfy.request_json("/system_stats")
    except urllib.error.URLError as error:
        if isinstance(error.reason, ConnectionRefusedError):
            return None
        raise


def queue_is_idle():
    queue = comfy.request_json("/queue")
    return not (queue["queue_running"] or queue["queue_pending"])


def render(directory, items):
    raw = directory / "raw"
    pending = [item for item in items if not (raw / f"{item['id']}.result.json").is_file()]
    server = None
    ready = False
    rendered = False
    try:
        if pending:
            stats = server_stats()
            if stats is None:
                if any((raw / f"{item['id']}.prompt.json").exists() for item in pending):
                    raise RuntimeError("ComfyUI is offline and a submitted candidate needs its original server history")
                portable = Path(sys.executable).resolve().parents[1]
                command = [sys.executable, "-s", "ComfyUI/main.py", "--windows-standalone-build",
                           "--listen", "127.0.0.1", "--port", "8188", "--lowvram", "--disable-auto-launch"]
                for name in ("user", "input", "output", "temp"):
                    folder = directory / f"comfy-{name}"
                    folder.mkdir(exist_ok=True)
                    command.extend([f"--{name}-directory", str(folder)])
                print("Starting local ComfyUI", flush=True)
                with (directory / "comfy.log").open("ab") as log:
                    server = subprocess.Popen(command, cwd=portable, stdout=log,
                                              stderr=subprocess.STDOUT, creationflags=subprocess.CREATE_NO_WINDOW)
                deadline = time.monotonic() + 120
                while stats is None and server.poll() is None and time.monotonic() < deadline:
                    time.sleep(1)
                    stats = server_stats()
                if stats is None or server.poll() is not None:
                    raise RuntimeError(f"ComfyUI failed to start. See {directory / 'comfy.log'}")
            if (stats["system"]["comfyui_version"] != "0.46.0"
                    or not any("GTX 1080" in device["name"] for device in stats["devices"])):
                raise RuntimeError("Expected ComfyUI 0.46.0 with the GTX 1080 on port 8188")
            ready = True
        comfy.main(["--manifest", str(directory / "batch.json"), "--output-dir", str(raw), "--resume"])
        rendered = True
    finally:
        if server is not None and server.poll() is None:
            # Preserve ComfyUI history if an interrupted submission still needs collecting.
            unfinished = not rendered and any(
                (raw / f"{item['id']}.prompt.json").exists()
                and not (raw / f"{item['id']}.result.json").exists() for item in pending
            )
            try:
                if not ready or (not unfinished and queue_is_idle()):
                    server.terminate()
                    server.wait(timeout=10)
                else:
                    print("Left ComfyUI running so the queue and prompt history remain available", file=sys.stderr)
            except (OSError, RuntimeError, subprocess.TimeoutExpired) as error:
                print(f"ComfyUI shutdown could not be confirmed: {error}", file=sys.stderr)


def corner_key(source):
    rgb = source.convert("RGB")
    corners = []
    for left, top in ((0, 0), (rgb.width - 5, 0), (0, rgb.height - 5), (rgb.width - 5, rgb.height - 5)):
        patch = rgb.crop((left, top, left + 5, top + 5))
        corners.append(tuple(statistics.median(channel.tobytes()) for channel in patch.split()))
    # Pick the sampled corner color that agrees with the most other corners.
    def agreement(key):
        return sum(all(abs(a - b) <= 20 for a, b in zip(key, corner)) for corner in corners)

    key = max(corners, key=agreement)
    return key, agreement(key)


def finish(directory):
    manifest = json.loads((directory / "batch.json").read_text(encoding="utf-8"))
    items = manifest["items"]
    render(directory, items)
    final = directory / "final"
    final.mkdir(exist_ok=True)
    for item in items:
        name = item["id"]
        with Image.open(directory / "raw" / f"{name}.png") as source:
            key, agreement = corner_key(source)
            sprite, removed = prepare_comfyui_sprite.prepare(source, tuple(manifest["target_size"]), key)
            sprite = refine_edges(source, sprite, key)
            removed += prepare_comfyui_sprite.remove_isolated_specks(sprite)
        destination = final / f"{name}.png"
        temporary = destination.with_suffix(".tmp")
        sprite.save(temporary, format="PNG")
        temporary.replace(destination)
        print(f"Saved {destination.name}; background RGB {key}; removed {removed} isolated pixel(s)")
        low, high = sprite.getchannel("A").getextrema()
        if agreement < 3 or low == high:
            print(f"Review {destination.name}: weak background match or empty/opaque sprite", file=sys.stderr)
    print(f"Candidates: {final}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, prog="spritegen")
    parser.add_argument("width", type=int, nargs="?")
    parser.add_argument("height", type=int, nargs="?")
    parser.add_argument("description", nargs="?")
    parser.add_argument("count", type=int, nargs="?", help="number of different seeds (default: 8)")
    parser.add_argument("--background", metavar="COLOR", help="flat color contrasting with the subject (default: light cream)")
    parser.add_argument("--negative", metavar="TEXT", help="extra things the image must not show, appended to the negative prompt")
    parser.add_argument("--resume", type=Path, metavar="BATCH", help="resume the batch at this path")
    args = parser.parse_args()
    if args.resume is not None:
        if any(value is not None for value in (args.width, args.height, args.description, args.count, args.background, args.negative)):
            parser.error("Use --resume with only the previous batch directory")
        directory = args.resume.resolve()
        if directory.parent != BATCHES or not (directory / "batch.json").is_file():
            parser.error(f"Choose a saved batch directory inside {BATCHES}")
    elif (not args.width or not args.height or min(args.width, args.height) < 1
          or not (args.description or "").strip() or (args.count is not None and not 1 <= args.count < 2**64)
          or (args.background is not None and not args.background.strip())):
        parser.error('Supply positive WIDTH HEIGHT, a "sprite description", and optionally a positive COUNT')

    BATCHES.mkdir(parents=True, exist_ok=True)
    with (BATCHES / "gpu.lock").open("a+b") as lock:
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError as error:
            raise RuntimeError("Another spritegen batch is running. Wait for it to finish") from error
        if args.resume is None:
            directory = new_batch((args.width, args.height), args.description.strip(), args.count or 8,
                                  args.background or "light cream", (args.negative or "").strip())
        launcher = Path(__file__).with_suffix(".cmd").resolve()
        print(f'Batch: {directory}\nResume in PowerShell: & "{launcher}" --resume "{directory}"', flush=True)
        finish(directory)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, KeyError) as error:
        sys.exit(f"spritegen: {error}")
