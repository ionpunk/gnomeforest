"""Tiny ComfyUI API helper for the animation experiments (dev tool, not shipped in the game)."""
import json, time, uuid, urllib.request, urllib.parse, shutil
from pathlib import Path

HOST = "http://127.0.0.1:8189"
ROOT = Path(__file__).parent
OUT_ROOT = Path(__file__).resolve().parents[2] / ".development" / "biped-sheets"


def _req(path, data=None):
    r = urllib.request.Request(HOST + path, data=json.dumps(data).encode() if data is not None else None,
                               headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(r, timeout=60) as f:
        return json.loads(f.read())


def run(graph, out_dir, prefix, timeout=3600, poll=3):
    """Submit an API-format graph, wait, copy output files (images/gifs) to out_dir. Returns (paths, seconds)."""
    t0 = time.time()
    pid = _req("/prompt", {"prompt": graph, "client_id": str(uuid.uuid4())})["prompt_id"]
    while True:
        h = _req("/history/" + pid)
        if pid in h:
            break
        if time.time() - t0 > timeout:
            raise TimeoutError(pid)
        time.sleep(poll)
    entry = h[pid]
    if entry["status"]["status_str"] != "success":
        msgs = [m for m in entry["status"]["messages"] if m[0] == "execution_error"]
        raise RuntimeError(json.dumps(msgs, indent=1)[:3000])
    out_dir = Path(out_dir); out_dir.mkdir(parents=True, exist_ok=True)
    paths = []
    for node in entry["outputs"].values():
        for key in ("images", "gifs"):
            for f in node.get(key, []):
                q = urllib.parse.urlencode({"filename": f["filename"], "subfolder": f.get("subfolder", ""), "type": f.get("type", "output")})
                dst = out_dir / f"{prefix}_{f['filename']}"
                with urllib.request.urlopen(f"{HOST}/view?{q}", timeout=120) as r, open(dst, "wb") as w:
                    shutil.copyfileobj(r, w)
                paths.append(dst)
    return paths, time.time() - t0


def upload(path):
    """Upload an image to ComfyUI input dir; returns its name."""
    import mimetypes
    boundary = uuid.uuid4().hex
    p = Path(path)
    body = (f"--{boundary}\r\nContent-Disposition: form-data; name=\"image\"; filename=\"{p.name}\"\r\n"
            f"Content-Type: image/png\r\n\r\n").encode() + p.read_bytes() + f"\r\n--{boundary}--\r\n".encode()
    r = urllib.request.Request(HOST + "/upload/image", data=body, headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
    with urllib.request.urlopen(r, timeout=60) as f:
        return json.loads(f.read())["name"]


NEG = ("multiple objects, collage, landscape, ground plane, cropped subject, blurry, photorealistic, "
       "smooth gradients, text, watermark, checkerboard")


def sdxl_pixel_txt2img(prompt, seed, w, h, prefix="anchor", lora=0.85, steps=16, cfg=6.5):
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": "sd_xl_base_1.0.safetensors"}},
        "2": {"class_type": "LoraLoader", "inputs": {"model": ["1", 0], "clip": ["1", 1], "lora_name": "pixel-art-xl.safetensors",
                                                    "strength_model": lora, "strength_clip": lora}},
        "3": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 1], "text": prompt}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 1], "text": NEG}},
        "5": {"class_type": "EmptyLatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}},
        "6": {"class_type": "KSampler", "inputs": {"model": ["2", 0], "positive": ["3", 0], "negative": ["4", 0], "latent_image": ["5", 0],
                                                  "seed": seed, "steps": steps, "cfg": cfg, "sampler_name": "euler", "scheduler": "normal", "denoise": 1.0}},
        "7": {"class_type": "VAEDecode", "inputs": {"samples": ["6", 0], "vae": ["1", 2]}},
        "8": {"class_type": "SaveImage", "inputs": {"images": ["7", 0], "filename_prefix": prefix}},
    }
