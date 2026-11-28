"""Main method for generating biped (gnome / person) walk sheets locally.

FLUX.2 Klein base 4B (GGUF) + svntax-dev pixel_spritesheet_4walk LoRA, via a running ComfyUI (see comfy.py HOST).
One 512x512 generation is a 4x4 sheet in the game's row order (down, left, right, up). Each cell is keyed, reduced 4x with
nearest, edge-matted and speck-cleaned (finish.py mirrors SpriteGenerator/spritegen.py), and the first three columns
become the game's 96x128 resident sheet (the game plays columns 0, 1, 2, 1).

Usage:  python tools/biped_sheets/generate_biped_sheet.py <name|all> <seed>[,<seed>...] [--description "text"]
  <name> is a key in characters.json, or any name when --description is given.
Output: .development/biped-sheets/<name>_s<seed>_game.png (+ _4x preview, + raw 512 px sheet). Generate several seeds and pick.
Nothing here ships by itself; adopting a sheet into art/ is an art decision.
"""
import argparse, json
from pathlib import Path
from PIL import Image
from comfy import run, ROOT, OUT_ROOT
from finish import sheet_from_grid, preview

LAYOUT = ("The spritesheet is a 4 by 4 grid of four rows of frames - first row is 3 walking frames facing down and 1 frame both arms raised, "
          "second row is 3 walking frames facing left and 1 frame jumping left, third row is 3 walking frames facing right and 1 frame jumping right, "
          "fourth row is 3 walking frames back view facing up and 1 frame lying on floor.")
MUTED = " Soft muted desaturated earthy colors, gentle contrast, dark brown outlines, cozy storybook woodland palette."
LORA_STRENGTH = 1.0   # bipeds: 1.0. (Animals at 1.0 walk upright like people; see docs/knowledge/animation-experiments.md.)


def graph(prompt, seed, steps=24, lora=LORA_STRENGTH, cfg=4.0):
    return {
        "1": {"class_type": "UnetLoaderGGUF", "inputs": {"unet_name": "flux-2-klein-base-4b-Q4_K_M.gguf"}},
        "2": {"class_type": "LoraLoaderModelOnly", "inputs": {"model": ["1", 0], "lora_name": "pixel_4walk_small_flux2_klein_base_4b_v1.safetensors", "strength_model": lora}},
        "3": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen_3_4b.safetensors", "type": "flux2", "device": "default"}},
        "4": {"class_type": "VAELoader", "inputs": {"vae_name": "flux2-vae.safetensors"}},
        "5": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["3", 0], "text": prompt}},
        "6": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["3", 0], "text": ""}},
        "7": {"class_type": "EmptyFlux2LatentImage", "inputs": {"width": 512, "height": 512, "batch_size": 1}},
        "8": {"class_type": "Flux2Scheduler", "inputs": {"steps": steps, "width": 512, "height": 512}},
        "9": {"class_type": "KSamplerSelect", "inputs": {"sampler_name": "euler"}},
        "10": {"class_type": "RandomNoise", "inputs": {"noise_seed": seed}},
        "16": {"class_type": "CFGGuider", "inputs": {"model": ["2", 0], "positive": ["5", 0], "negative": ["6", 0], "cfg": cfg}},
        "17": {"class_type": "SamplerCustomAdvanced", "inputs": {"noise": ["10", 0], "guider": ["16", 0], "sampler": ["9", 0], "sigmas": ["8", 0], "latent_image": ["7", 0]}},
        "18": {"class_type": "VAEDecode", "inputs": {"samples": ["17", 0], "vae": ["4", 0]}},
        "19": {"class_type": "SaveImage", "inputs": {"images": ["18", 0], "filename_prefix": "D"}},
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("seeds")
    ap.add_argument("--description")
    ap.add_argument("--no-muted", action="store_true", help="skip the muted-palette wording")
    a = ap.parse_args()
    chars = json.loads((ROOT / "characters.json").read_text())["gnomes"]
    jobs = {a.name: a.description} if a.description else (chars if a.name == "all" else {a.name: chars[a.name]})
    out = OUT_ROOT
    for name, desc in jobs.items():
        for seed in [int(s) for s in a.seeds.split(",")]:
            # Bright cyan keys cleanly; grey collides with beards.
            prompt = f"A pixel art spritesheet of {desc}, on a plain flat bright cyan background. {LAYOUT}" + ("" if a.no_muted else MUTED)
            paths, secs = run(graph(prompt, seed), out / "raw", f"{name}_s{seed}")
            sheet = sheet_from_grid(Image.open(paths[0]).convert("RGB"), 4, 4)
            sheet.save(out / f"{name}_s{seed}_game.png")
            preview(sheet, out / f"{name}_s{seed}_game_4x.png")
            print(name, seed, round(secs), "s", flush=True)


if __name__ == "__main__":
    main()
