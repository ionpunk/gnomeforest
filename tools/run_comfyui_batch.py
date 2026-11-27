"""Render a finite sprite manifest with the installed ComfyUI API."""

import argparse
import hashlib
import json
import re
import struct
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path


API = "http://127.0.0.1:8188"


def request_json(path: str, payload: dict | None = None) -> dict:
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        API + path,
        data=data,
        headers={"Content-Type": "application/json"} if data else {},
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"{path}: {error.code} {error.read().decode(errors='replace')}") from error


def graph_for(manifest: dict, item: dict) -> dict:
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {
            "ckpt_name": manifest["checkpoint"]}},
        "2": {"class_type": "LoraLoader", "inputs": {
            "model": ["1", 0], "clip": ["1", 1], "lora_name": manifest["lora"],
            "strength_model": manifest["lora_strength_model"],
            "strength_clip": manifest["lora_strength_clip"]}},
        "3": {"class_type": "CLIPTextEncode", "inputs": {
            "clip": ["2", 1], "text": item["prompt"]}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {
            "clip": ["2", 1], "text": item["negative"]}},
        "5": {"class_type": "EmptyLatentImage", "inputs": {
            "width": item["width"], "height": item["height"], "batch_size": 1}},
        "6": {"class_type": "KSampler", "inputs": {
            "model": ["2", 0], "seed": item["seed"], "steps": manifest["steps"],
            "cfg": manifest["cfg"], "sampler_name": manifest["sampler_name"],
            "scheduler": manifest["scheduler"], "positive": ["3", 0],
            "negative": ["4", 0], "latent_image": ["5", 0], "denoise": 1.0}},
        "7": {"class_type": "VAEDecode", "inputs": {
            "samples": ["6", 0], "vae": ["1", 2]}},
        "8": {"class_type": "SaveImage", "inputs": {
            "images": ["7", 0], "filename_prefix": "gnomeworld/" + item["id"]}},
    }


def wait_for_result(prompt_id: str, timeout_seconds: int = 300) -> dict:
    deadline = time.monotonic() + timeout_seconds
    while time.monotonic() < deadline:
        history = request_json("/history/" + urllib.parse.quote(prompt_id))
        if prompt_id in history:
            result = history[prompt_id]
            if result.get("status", {}).get("completed"):
                return result
            if result.get("status", {}).get("status_str") == "error":
                raise RuntimeError(json.dumps(result.get("status"), indent=2))
        time.sleep(2)
    raise TimeoutError(f"ComfyUI did not finish prompt {prompt_id} within {timeout_seconds}s")


def matches_png(png: bytes, size: tuple[int, int]) -> bool:
    return (png.startswith(b"\x89PNG\r\n\x1a\n") and len(png) >= 45
            and struct.unpack(">II", png[16:24]) == size
            and png.endswith(b"\x00\x00\x00\x00IEND\xaeB`\x82"))


def main(argv=None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--resume", action="store_true",
                        help="Reuse matching results and collect previously queued prompts")
    args = parser.parse_args(argv)
    output_dir = args.output_dir.resolve()
    output_dir.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(args.manifest.read_text(encoding="utf-8-sig"))
    items = manifest["items"]
    ids = set()
    for item in items:
        name = item["id"]
        if not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", name) or name in ids:
            raise ValueError(f"Use distinct lowercase names for item IDs: {name!r}")
        ids.add(name)
        if not args.resume and any(output_dir.glob(f"{name}.*")):
            raise FileExistsError(f"{name} already has evidence in {output_dir}; use a fresh directory")
        for dimension in (item["width"], item["height"]):
            if not isinstance(dimension, int) or dimension < 16 or dimension % 8:
                raise ValueError(f"{name}: ComfyUI dimensions must be multiples of 8 and at least 16")
    for item in items:
        name = item["id"]
        graph = graph_for(manifest, item)
        size = item["width"], item["height"]
        workflow = output_dir / f"{name}.workflow.json"
        receipt = output_dir / f"{name}.prompt.json"
        record_path = output_dir / f"{name}.result.json"
        image_path = output_dir / f"{name}.png"
        if args.resume and any(output_dir.glob(f"{name}.*")):
            if not workflow.exists() or json.loads(workflow.read_text(encoding="utf-8")) != graph:
                raise ValueError(f"{name}: workflow differs or is missing; use a new item ID or output directory")
            if record_path.exists():
                record = json.loads(record_path.read_text(encoding="utf-8"))
                png = image_path.read_bytes()
                if (record["workflow"] != graph or not matches_png(png, size)
                        or ("sha256" in record and hashlib.sha256(png).hexdigest() != record["sha256"])):
                    raise ValueError(f"{name}: saved evidence differs from this render")
                print(f"reused {name}", flush=True)
                continue
            if not receipt.exists():
                raise RuntimeError(f"{name}: no prompt receipt; inspect ComfyUI history before retrying")
            prompt_id = json.loads(receipt.read_text(encoding="utf-8"))["prompt_id"]
            print(f"collecting {name} prompt_id={prompt_id}", flush=True)
        else:
            queue = request_json("/queue")
            if queue["queue_running"] or queue["queue_pending"]:
                raise RuntimeError("ComfyUI is busy; let the existing queue finish and run with --resume")
            prompt_id = str(uuid.uuid4())
            with workflow.open("x", encoding="utf-8") as file:
                json.dump(graph, file, indent=2)
            receipt.write_text(json.dumps({"prompt_id": prompt_id}), encoding="utf-8")
            queued = request_json("/prompt", {"prompt": graph, "prompt_id": prompt_id})
            if queued["prompt_id"] != prompt_id:
                raise RuntimeError(f"{name}: server returned unexpected prompt ID {queued['prompt_id']}")
            print(f"queued {name} prompt_id={prompt_id}", flush=True)
        result = wait_for_result(prompt_id)
        images = result.get("outputs", {}).get("8", {}).get("images", [])
        if len(images) != 1:
            raise RuntimeError(f"Expected one output for {item['id']}; got {len(images)}")
        image = images[0]
        query = urllib.parse.urlencode({
            "filename": image["filename"], "subfolder": image.get("subfolder", ""),
            "type": image.get("type", "output")})
        with urllib.request.urlopen(API + "/view?" + query, timeout=30) as response:
            png = response.read()
        if not matches_png(png, size):
            raise RuntimeError(f"{item['id']}: expected a PNG at {size}")
        image_path.write_bytes(png)
        record = {
            "id": item["id"], "prompt_id": prompt_id, "requested_size": [item["width"], item["height"]],
            "server_image": image, "workflow": graph, "status": result.get("status"),
            "sha256": hashlib.sha256(png).hexdigest(),
        }
        temporary = record_path.with_suffix(".tmp")
        temporary.write_text(json.dumps(record, indent=2), encoding="utf-8")
        temporary.replace(record_path)
        print(f"saved {item['id']}: {size[0]}x{size[1]}", flush=True)


if __name__ == "__main__":
    main()
