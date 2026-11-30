"""Root-fall art from reference photos (Kevin 2026-11-30): Qwen Image Edit 2511 (Q4 GGUF + 4-step
Lightning LoRA) redraws the root mass in each photo as one isolated pixel-art object on a flat grey
background. Dev tool on the local ComfyUI (comfy.py, port 8189); references in
.development/rootfall-refs/full/ (licences in docs/THIRD-PARTY.md). Outputs are candidates only:
the sprite prep (colour key, whole-image downsample, never enlarged) happens afterwards.

Usage: python tools/biped_sheets/rootfall_from_refs.py <ref tags comma-separated|all> <seeds> [--size W H]
(the default 1152x768 is 3:2 for the 192x128 root-fall; use 1152 576 for a 64x32 log)
"""
import argparse
import shutil
import time
from pathlib import Path

from comfy import run

CHECKOUT = Path(__file__).resolve().parents[2]
REFS = CHECKOUT / ".development" / "rootfall-refs" / "full"
OUT = CHECKOUT / ".development" / "rootfall-refs" / "edits"
COMFY_INPUT = Path(r"F:\GnomeWorld\ComfyUI\ComfyUI_windows_portable\ComfyUI\input")
PROMPT = ("Redraw only the big fallen tree root mass from Picture 1 as a single isolated pixel art game object: "
          "chunky crisp pixel clusters, muted deep forest colours, gnarled mossy roots with earth and stones caught "
          "in them, small ferns growing on it, seen from a top-down three-quarter view, the whole object visible "
          "with a clear margin, on a flat uniform solid light grey background. Remove the forest, sky, people "
          "and ground around it. No text, no shadow on the background.")


def graph(image_name, seed, size=(1152, 768)):
    return {
        "1": {"class_type": "UnetLoaderGGUF", "inputs": {"unet_name": "qwen-image-edit-2511-Q4_K_M.gguf"}},
        "2": {"class_type": "LoraLoaderModelOnly", "inputs": {"model": ["1", 0], "strength_model": 1.0,
              "lora_name": "Qwen-Image-Edit-2511-Lightning-4steps-V1.0-bf16.safetensors"}},
        "3": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen_2.5_vl_7b_fp8_scaled.safetensors", "type": "qwen_image"}},
        "4": {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_vae.safetensors"}},
        "5": {"class_type": "LoadImage", "inputs": {"image": image_name}},
        "6": {"class_type": "TextEncodeQwenImageEditPlus", "inputs": {"clip": ["3", 0], "prompt": PROMPT, "vae": ["4", 0], "image1": ["5", 0]}},
        "7": {"class_type": "TextEncodeQwenImageEditPlus", "inputs": {"clip": ["3", 0], "prompt": "", "vae": ["4", 0], "image1": ["5", 0]}},
        "8": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["2", 0], "shift": 3.1}},
        "9": {"class_type": "EmptySD3LatentImage", "inputs": {"width": size[0], "height": size[1], "batch_size": 1}},
        "10": {"class_type": "KSampler", "inputs": {"model": ["8", 0], "positive": ["6", 0], "negative": ["7", 0],
               "latent_image": ["9", 0], "seed": seed, "steps": 4, "cfg": 1.0, "sampler_name": "euler",
               "scheduler": "simple", "denoise": 1.0}},
        "11": {"class_type": "VAEDecode", "inputs": {"samples": ["10", 0], "vae": ["4", 0]}},
        "12": {"class_type": "SaveImage", "inputs": {"images": ["11", 0], "filename_prefix": "rootfall_edit"}},
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("tags")
    ap.add_argument("seeds")
    ap.add_argument("--size", type=int, nargs=2, default=[1152, 768], metavar=("W", "H"))
    a = ap.parse_args()
    files = sorted(REFS.glob("*.jpg"))
    if a.tags != "all":
        wanted = set(a.tags.split(","))
        files = [f for f in files if f.stem in wanted]
    OUT.mkdir(parents=True, exist_ok=True)
    COMFY_INPUT.mkdir(parents=True, exist_ok=True)
    for ref in files:
        name = f"rootfall_ref_{ref.name}"
        shutil.copyfile(ref, COMFY_INPUT / name)
        for seed in [int(s) for s in a.seeds.split(",")]:
            t0 = time.time()
            tag = f"{ref.stem}_s{seed}" + ("" if a.size == [1152, 768] else f"_{a.size[0]}x{a.size[1]}")
            paths, _ = run(graph(name, seed, a.size), OUT / "raw", tag)
            paths[0].replace(OUT / f"{tag}.png")
            print(tag, round(time.time() - t0), "s", flush=True)


if __name__ == "__main__":
    main()
