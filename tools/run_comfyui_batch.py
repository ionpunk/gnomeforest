"""Render a finite sprite manifest with the installed ComfyUI API."""

import argparse
import json
import re
import struct
import time
import urllib.error
import urllib.parse
import urllib.request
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


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args()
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
        if any(output_dir.glob(f"{name}.*")):
            raise FileExistsError(f"{name} already has evidence in {output_dir}; use a fresh directory")
        for dimension in (item["width"], item["height"]):
            if not isinstance(dimension, int) or dimension < 16 or dimension % 8:
                raise ValueError(f"{name}: ComfyUI dimensions must be multiples of 8 and at least 16")
    queue = request_json("/queue")
    if queue["queue_running"] or queue["queue_pending"]:
        raise RuntimeError("ComfyUI is busy; let the existing queue finish before starting this batch")
    for item in items:
        graph = graph_for(manifest, item)
        (output_dir / f"{item['id']}.workflow.json").write_text(
            json.dumps(graph, indent=2), encoding="utf-8")
        queued = request_json("/prompt", {"prompt": graph})
        prompt_id = queued["prompt_id"]
        print(f"queued {item['id']} prompt_id={prompt_id}", flush=True)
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
        size = item["width"], item["height"]
        if not png.startswith(b"\x89PNG\r\n\x1a\n") or struct.unpack(">II", png[16:24]) != size:
            raise RuntimeError(f"{item['id']}: expected a PNG at {size}")
        (output_dir / f"{item['id']}.png").write_bytes(png)
        record = {
            "id": item["id"], "prompt_id": prompt_id, "requested_size": [item["width"], item["height"]],
            "server_image": image, "workflow": graph, "status": result.get("status"),
        }
        (output_dir / f"{item['id']}.result.json").write_text(
            json.dumps(record, indent=2), encoding="utf-8")
        print(f"saved {item['id']}: {size[0]}x{size[1]}", flush=True)


if __name__ == "__main__":
    main()
