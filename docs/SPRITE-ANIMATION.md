# Local 32 × 32 walk animation evaluation

Use the [local ComfyUI sprite workflow](FOREST-SPRITES.md) to generate pose candidates at the exact frame size. Use one pose as a reference for the silhouette and author the gait around it. The authored resident sheets remain the reference for camera angle, palette, and motion. **NEVER ENLARGE PIXEL GRAPHICS.**

## Animation probes

Run one resident and one direction first. Use a finite sample and keep the authored art as the baseline. The directional checkpoint and Wan are approved for these experiments. Use the approved SDXL Base + Pixel Art XL workflow for production sprite generation. A Wan clip is motion reference only.

- **Directional sheets.** The [publisher's SD 1 checkpoint](https://huggingface.co/Onodofthenorth/SD_PixelArt_SpriteSheet_Generator) uses `PixelartLSS`, `PixelartRSS`, `PixelartFSS` and `PixelartBSS` for the four views. Start with the opposite-side pair at 512 × 512 to test direction and identity with a fixed seed. Select three complete stride phases if present. Key or matte each crop, downsample to 32 × 32, then compare the loop with the authored row at the same anchor and cadence.
- **Motion reference.** Use [ComfyUI's Wan 2.2 TI2V-5B setup](https://docs.comfy.org/tutorials/video/wan/wan2_2). Its diffusion weights, `wan2.2_vae.safetensors`, and `umt5_xxl_fp8_e4m3fn_scaled.safetensors` go in their matching F: model folders. Use native offloading, one GPU job, one 320 × 320 starting image, and 17 frames. Crop or pad the reference to the canvas at its current scale. Assess stride, facing, sliding and changes to the body over time. Keep the decoded frames as reference.

Launch the local API with `--lowvram` and a scratch `--input-directory`. Point `--extra-model-paths-config` at a YAML file for the verified weights on F:. The model names in any probe graph must match the names returned by the API. [Local API launch commands](FOREST-SPRITES.md#run-the-local-api-from-powershell)

```yaml
gnome124:
  base_path: F:/GnomeWorld/ComfyUI/gnome124-models
  checkpoints: checkpoints
  diffusion_models: diffusion_models
  text_encoders: text_encoders
  vae: vae
```

Keep the API graphs and results beside the server logs and its output directory. Inspect actual leg positions and palette stability at 1×. A high score for silhouette overlap can also describe a row of repeated poses.

The GTX 1080 produced the two directional sheets in 23.1 and 9.8 seconds. Both sheets show the requested facing and changes in foot placement across four cells. Both depict humanoids, and a right-facing retry that explicitly asked for a quadruped also produced a humanoid. Reject the sheet when the subject changes. The retry's three downsampled frames held the footline and drifted 0.5 px horizontally, so the anchor check alone would have missed the mismatch.

The 320 × 320 Wan probe decoded 17 frames in 5 min 24 s, including model loading. GPU memory use peaked at a sampled 7,606 MiB of 8,192 MiB with the text encoder on CPU. The first frame reconstructed the input. Later frames held the left-facing body nearly still while color bands changed around the face, paws and background. The clip failed the motion-reference check. ComfyUI's template uses a 1,280 × 704 canvas and 20 steps, so this reduced test establishes local execution only. [Official Wan 5B workflow template](https://raw.githubusercontent.com/Comfy-Org/workflow_templates/main/templates/video_wan2_2_5B_ti2v.json)

A second 17-frame run used a 512 × 320 padded reference and 20 steps. It finished in 2 min 30 s with the models warm and peaked at a sampled 7,620 MiB. Most color banding cleared. The paws and body stayed in place across the clip. For resident walks, use the authored rows or draw the gait around an approved SDXL pose. The directional and Wan tests yielded no usable hedgehog motion reference or game frames.

## Right-facing hedgehog trial

The baseline was the right-facing row in `art/hedgehog.png`. The table records measurements from the earlier concept-pose experiment.

For the hybrid trial, the third passing pose was mirrored to face right. Its original paws were cropped off, and two paws were drawn independently using the concept’s colors. Both extended poses raise the body one pixel, with a paw planted on row 30 in all three frames. All clips were examined at native 32 × 32 and at 4× nearest-neighbor scale with the game's 7 FPS timing and 0 → 1 → 2 → 1 loop.

| Method | Ground contact spread | Horizontal center spread | Lowest adjacent silhouette overlap | Adjacent changed pixels |
| --- | ---: | ---: | ---: | ---: |
| Authored reference | 0 px | 0 px | 87.7% | 50.3–50.5% |
| Same-seed generated poses, three variants | 1–2 px | 0 px | 84.5–96.5% | 100% |
| Generated body and authored paws | 0 px | 0 px | 88.4% | 77.6% |

The generated poses faced left and their first and last strides looked nearly identical. Much of the measured change came from colors flickering across the body. The hybrid clip shows a distinct alternate paw pose and steadier body shape. Its 18 colors and finer shading still read differently from the authored sprite at game scale. Simplify clusters and align the colors with the glade before expanding a concept to the other directions.

## Reuse the check

Pass three native RGBA frames in stride, passing, opposite stride order. Optionally compare the matching row in an authored sheet.

```powershell
python tools/compare_walk_frames.py walk-0.png walk-1.png walk-2.png --sheet art/hedgehog.png --direction Right
```

The comparison uses the bottom visible row for ground contact, the center of the visible bounds for horizontal drift, and the intersection divided by the union of adjacent alpha masks for silhouette overlap. The changed-pixel ratio counts exact RGBA differences over the visible union. Watch the loop at native size as well. High overlap can hide identical strides, and color changes can inflate the changed-pixel ratio. Use the project's asset report to check size, alpha, and color count.
