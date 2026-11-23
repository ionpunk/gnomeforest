"""Run the two GNOME-124 ComfyUI animation probes on an idle local API."""

import argparse
import json
from pathlib import Path

from run_comfyui_batch import request_json, wait_for_result


def node(kind, **inputs):
    return {"class_type": kind, "inputs": inputs}


def sample(model, latent, sampler, scheduler, steps, cfg, seed):
    return node("KSampler", model=model, seed=seed, steps=steps, cfg=cfg,
                sampler_name=sampler, scheduler=scheduler, positive=["3", 0],
                negative=["4", 0], latent_image=latent, denoise=1.0)


def directional(direction):
    name = f"directional-{direction.lower()}"
    facing = "left" if direction == "LSS" else "right"
    prompt = (f"Pixelart{direction}, tawny brown woodland hedgehog, four short feet, "
              f"side view facing {facing}, pixel art game walk cycle, same hedgehog in three "
              "distinct walking poses, feet passing and alternate strides, plain cream backdrop")
    return name, {
        "1": node("CheckpointLoaderSimple", ckpt_name="PixelartSpritesheet_V.1.ckpt"),
        "3": node("CLIPTextEncode", clip=["1", 1], text=prompt),
        "4": node("CLIPTextEncode", clip=["1", 1], text="text, cast shadows, background scenery, clipped sprites"),
        "5": node("EmptyLatentImage", width=512, height=512, batch_size=1),
        "6": sample(["1", 0], ["5", 0], "euler", "normal", 25, 7, 72628),
        "7": node("VAEDecode", samples=["6", 0], vae=["1", 2]),
        "8": node("SaveImage", images=["7", 0], filename_prefix="gnome124/" + name),
    }


def wan(reference):
    return "wan-motion", {
        "1": node("UNETLoader", unet_name="wan2.2_ti2v_5B_fp16.safetensors", weight_dtype="default"),
        "2": node("CLIPLoader", clip_name="umt5_xxl_fp8_e4m3fn_scaled.safetensors", type="wan", device="cpu"),
        "3": node("CLIPTextEncode", clip=["2", 0], text=(
            "One pixel art hedgehog walks left in place in a fixed side view. Short legs take distinct "
            "alternating steps under its brown spiny body. Natural cycle. Plain cream background, fixed camera.")),
        "4": node("CLIPTextEncode", clip=["2", 0], text=(
            "static, camera motion, turns, multiple animals, deformed limbs, morphing body, slipping ground, "
            "3D render, landscape, text, blurred pixels")),
        "5": node("VAELoader", vae_name="wan2.2_vae.safetensors"),
        "6": node("LoadImage", image=reference),
        "7": node("Wan22ImageToVideoLatent", vae=["5", 0], start_image=["6", 0],
                  width=320, height=320, length=17, batch_size=1),
        "8": node("ModelSamplingSD3", model=["1", 0], shift=8.0),
        "9": sample(["8", 0], ["7", 0], "uni_pc", "simple", 16, 5, 72629),
        "10": node("VAEDecode", samples=["9", 0], vae=["5", 0]),
        "11": node("SaveImage", images=["10", 0], filename_prefix="gnome124/wan-motion"),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("method", choices=("directional", "wan"))
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--reference", default="hedgehog-reference.png",
                        help="320x320 starting PNG in the server input directory")
    args = parser.parse_args()
    probes = [directional(token) for token in ("LSS", "RSS")] if args.method == "directional" else [wan(args.reference)]
    args.output_dir.mkdir(parents=True, exist_ok=True)
    queue = request_json("/queue")
    if queue["queue_running"] or queue["queue_pending"]:
        raise RuntimeError("Wait for the existing ComfyUI jobs to finish")
    for name, graph in probes:
        graph_path = args.output_dir / f"{name}.workflow.json"
        with graph_path.open("x", encoding="utf-8") as file:
            json.dump(graph, file, indent=2)
        prompt_id = request_json("/prompt", {"prompt": graph})["prompt_id"]
        print(f"Queued {name}: {prompt_id}", flush=True)
        result = wait_for_result(prompt_id, timeout_seconds=1200)
        (args.output_dir / f"{name}.result.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
        images = result["outputs"]["8" if args.method == "directional" else "11"]["images"]
        expected = 1 if args.method == "directional" else 17
        if len(images) != expected:
            raise RuntimeError(f"{name}: expected {expected} outputs, got {len(images)}")
        print(f"Saved {len(images)} PNGs for {name}", flush=True)


if __name__ == "__main__":
    main()
