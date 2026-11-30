"""Full-size 'source of truth' concept art for the cast: SDXL Base + Pixel Art XL via the local ComfyUI.
Usage: python tools/biped_sheets/generate_concept.py <name|all> <seed>[,<seed>...]
Output: .development/cast/concept/<name>_s<seed>.png (768x1024). Concept art is reference only, never enlarged or shipped as a sprite."""
import argparse, json
from pathlib import Path
from comfy import run, ROOT, OUT_ROOT

NEG = ("multiple characters, collage, landscape, ground plane, cropped, cut off feet, blurry, photorealistic, "
       "smooth gradients, text, watermark, checkerboard, 3d render, duplicate, extra limbs, item icons, floating objects, inventory, sprite sheet, multiple views, props floating")


def graph(prompt, seed, w=768, h=1024, lora=0.85, steps=20, cfg=6.5, neg_extra=""):
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": "sd_xl_base_1.0.safetensors"}},
        "2": {"class_type": "LoraLoader", "inputs": {"model": ["1", 0], "clip": ["1", 1], "lora_name": "pixel-art-xl.safetensors", "strength_model": lora, "strength_clip": lora}},
        "3": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 1], "text": prompt}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 1], "text": NEG + (", " + neg_extra if neg_extra else "")}},
        "5": {"class_type": "EmptyLatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}},
        "6": {"class_type": "KSampler", "inputs": {"model": ["2", 0], "positive": ["3", 0], "negative": ["4", 0], "latent_image": ["5", 0],
                                                  "seed": seed, "steps": steps, "cfg": cfg, "sampler_name": "euler", "scheduler": "normal", "denoise": 1.0}},
        "7": {"class_type": "VAEDecode", "inputs": {"samples": ["6", 0], "vae": ["1", 2]}},
        "8": {"class_type": "SaveImage", "inputs": {"images": ["7", 0], "filename_prefix": "concept"}},
    }


def prompt_for(c):
    if c.get("prompt"):  # a non-character subject (the fish) gives its whole prompt
        return c["prompt"]
    view = c.get("view", "standing full body, front view")
    return (f"pixel art, a single character portrait illustration, one lone woodland character only, nothing else in the image, {c['sprite']}, {c['prop']}, "
            f"{view}, whole figure with feet visible and a clear margin on every side, "
            "flat uniform solid pale grey background, crisp pixel clusters, soft muted earthy storybook woodland palette, dark brown outline, no cast shadow")


def main():
    ap = argparse.ArgumentParser(); ap.add_argument("name"); ap.add_argument("seeds")
    ap.add_argument("--cast", default=str(ROOT / "cast.json"), help="cast file (animals: animals_concept.json)")
    a = ap.parse_args()
    cast = json.loads(Path(a.cast).read_text())["cast"]
    jobs = cast if a.name == "all" else {a.name: cast[a.name]}
    out = OUT_ROOT.parent / "cast" / "concept"
    for name, c in jobs.items():
        for seed in [int(s) for s in a.seeds.split(",")]:
            paths, secs = run(graph(prompt_for(c), seed, neg_extra=c.get("neg_extra", "")), out / "raw", f"{name}_s{seed}")
            paths[0].replace(out / f"{name}_s{seed}.png")
            print(name, seed, round(secs), "s", flush=True)


if __name__ == "__main__":
    main()
