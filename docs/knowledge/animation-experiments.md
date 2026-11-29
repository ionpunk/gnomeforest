# Local animation experiments (log)

Goal: walk animations in the game's resident sheet format, generated locally on the GTX 1080. Format: 96×128 PNG, 32×32 frames, three walk columns, rows down / left / right / up (the game plays columns 0, 1, 2, 1). Scratch work, scripts and every result live in `.development/anim-experiments/` (ignored by git). Review material, rebuilt by `build_report.py` and `best_board.py`: `report/best_board.png` (best sheets beside the game's hand-drawn art at the same scale) and `report/index.html` (every sheet with a looping four-direction walk GIF). Nothing here ships; no game asset has changed.

All finished sprites use the project's allowed preparation (`finish.py` mirrors `spritegen`): key the flat background, downsample the whole cell with nearest, edge-matte, clear isolated specks. Models live on F: under the portable ComfyUI.

**Decision 2026-11-27:** route D is adopted for bipeds ([method](biped-sheet-method.md)). Every quadruped variant, including the scribble-ControlNet route, was judged not good enough; mirroring, the palette gap and small gnomes are accepted. Animals are an open research track.

## Best approach: route D

FLUX.2 Klein base 4B (`flux-2-klein-base-4b-Q4_K_M.gguf`, unsloth) + the `svntax-dev/pixel_spritesheet_4walk_small_lora_v1` LoRA, 512×512, 24 steps, Euler, CFG 4, via ComfyUI-GGUF. One generation (about 3.5–4 min) is a 4×4 sheet in the same row order as the game; each 128 px cell reduces 4× to a 32 px frame, and the first three columns are the game sheet. The same prompt wording with one different seed can change the layout, so generate several seeds and pick.

- **Gnomes:** LoRA strength 1.0, prompt `A pixel art spritesheet of <description>, on a plain flat bright cyan background.` plus the LoRA's four-row layout sentence (see `41_d_batch.py`). Four designs × two seeds were all usable with consistent characters. Bright cyan keys cleanly; grey collides with beards.
- **Quadrupeds:** LoRA strength **0.4** (0.5 also worked), a prompt saying the animal walks on all four paws with its body horizontal, an animal-specific layout sentence, and a **negative prompt** (`sitting, seated, crouching, standing upright on two legs, humanoid, arms, hands`). See `44_d_quad_tune.py` / `45_d_quad_neg.py`. Seed 63 gave a good walking fox, cat, wolf and hedgehog; other seeds were seated or laid the sheet out differently, so sweep seeds. The model draws both side rows facing left, so the right-facing row is a horizontal mirror of the left row (`mirror_quads.py`). Whether a mirror is acceptable for shipped art is Kevin's call. Front rows are partly sitting or side-on, and the walk motion is subtle for short-legged animals.
- **Front rows:** stricter wording ("facing straight toward the viewer, head on, both eyes visible, standing on four legs", back row "from directly behind, tail toward the viewer") plus a negative prompt that includes "side view in the front row" gave true front and back views for the fox, cat, wolf and hedgehog (`46_d_motion.py`, seed 63).
- **Rabbit, frog, owl:** the quadruped walk prompt left them near-static. Species motion layouts fixed it: for rabbit and frog the rows describe "crouched ready to jump, mid-air with the body stretched, landing" (LoRA 0.5, seeds 72 and 74), and for the owl "wings raised, spread wide, lowered" (LoRA 0.5, seed 72). The owl's right-facing row already faces right. Frog front and back rows only change slightly between frames.
- **Right-facing rows:** swapping the row order in the prompt did not change which way the model draws (both side rows still face left), so right rows are horizontal mirrors of the left rows. The repo already flips rows for the fish sheet (see `art/SOURCES.md`).
- **Seed sweep for native right-facing rows:** two more seeds per walker with the muted prompt (`47_d_variants.py`, seeds 91 and 92) did not produce a sheet with a natively correct left row and right row. In every sheet both side rows face the same way, and which way varies by seed (cat seed 91 faces right in both rows, the others left). Facing is not controllable by prompt wording or row order, so one side row is always a mirror of the other. Contact sheet: `routeD/variants/sweep_s9x.png`.
- **Palette gap:** appending "Soft muted desaturated earthy colors, gentle contrast, dark brown outlines, cozy storybook woodland palette." to the prompt (`47_d_variants.py`, `48_muted_all.py`) pulls the generated palettes toward the hand-drawn residents, most visibly for the frog, rabbit, owl and hedgehog. Muted reruns at the same seeds kept the animation. `report/muted_vs_original.png` compares them; the muted set is the primary final set (`routeFinalMuted/`, `report/final_board_muted.png`).
- **Reference from the game's own sprites:** feeding Rowan or Scratchy (enlarged only as model input) into Klein at LoRA 0.4 with the quadruped prompt kept their colors and markings but gave noisy sheets with cyan and magenta fringing and muddier shapes (`50_ref_game.py`). The plain muted prompt without a reference is cleaner, so it stays the primary route. The cat did draw its right-facing row facing right natively in that run.
- **Frog front and back rows:** stronger hop wording for those rows (`49_frog_front.py`, "crouched low and wide, leaping high and stretched, landing", plus the muted palette) gave seed 81, whose back row now extends its legs mid-hop. The front row still changes only slightly, so this is the model's limit. Seed 81 at LoRA 0.7 (`51_frog_lora.py`) then animates the front and back rows more (arms and legs change between frames), while LoRA 1.0 turns the frog upright like a person. LoRA 0.7, seed 81 is the frog in the final muted set. Comparison: `routeD/frog_lora_sweep.png`.
- **Engine check:** `.development/anim-experiments/engine_check.gd` (run headless with Godot 4.7.2) loads every sheet in `routeFinalMuted/` and slices it the way `resident.gd` does (four rows, columns 0, 1, 2, 1). All 11 are 96×128, give the four clips, and in every direction the first and last walk frames differ from the middle frame. This confirms format and frame variation only, not how the motion looks in play.
- **LoRA 0.7 for rabbit and owl** (`52_lora07.py`): the rabbit stands more upright and loses the crouch-stretch-land hop, and the owl flaps about as well as at 0.5, so both keep LoRA 0.5. Only the frog gained from 0.7. Comparison: `routeD/lora0.7/lora07_sweep.png`.
- **Final picks (original palette):** `.development/anim-experiments/routeFinal/` holds one 96×128 sheet and a four-direction walk GIF per character (four gnomes, fox, cat, wolf, hedgehog, rabbit, frog, owl), built by `finalize.py`; `report/final_board.png` shows them beside the game's hand-drawn residents.
- **Style gap:** the generated sprites are higher contrast and more saturated than the hand-drawn residents, and the gnomes are smaller in frame than Himp. A palette pass would break the allowed-preparation rules, so any use needs an art decision.

## Routes that did not work

| Route | Result |
|---|---|
| **B** Wan 2.2 5B GGUF image-to-video | Fits in 8 GB (about 6.5 min for 17 frames) but zooms, blurs and drifts. |
| **C** Hotshot-XL temporal layers (AnimateDiff) on SDXL + Pixel Art XL | On-model but almost no motion. |
| **A** SDXL + Pixel Art XL + OpenPose ControlNet, one frame per pose | Real walking legs, about 48 s per frame, but identity drifts (backpack, hat) and a 12-frame sheet takes about 10 minutes. |
| **A2** same, whole 3×4 sheet in one 768×1024 generation | The pose grid was largely ignored. |
| **A** with the scribble ControlNet (`xinsir/controlnet-scribble-sdxl-1.0`) and drawn four-legged sketches (`quad_sheet.py`) | True side-view gaits with moving legs, but front and back views stay tiny and the style is flat. Kept as a fallback for quadruped gait. |
| **D** on animals at LoRA strength 1.0, with or without the game's own sprite as the reference image | Animals walk upright like people. A white subject also takes on the cyan key colour. |

## Open

- Choose which sheets, if any, to adopt, and decide on the mirrored right row and the palette gap.
- Try reference-image runs that keep the existing residents' colours at LoRA strength 0.4.
- Try giving gnomes a larger in-frame size.
