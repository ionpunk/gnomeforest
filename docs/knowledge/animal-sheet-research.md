# Animal walk-sheet research (web, 2026-11-27)

Question: how to get good walk animations for fox, cat, wolf, hedgehog, rabbit, frog and owl in the game's 96×128 resident sheet (32×32 frames, three walk columns, rows down / left / right / up, right row may be a mirror), locally on a GTX 1080 (8 GB) through ComfyUI. Research only: nothing here was run, downloaded or changed. Failed routes are in [animation experiments](animation-experiments.md) and are not re-proposed.

**Confidence note.** Everything below comes from search snippets and model cards. I found no source with quadruped results for any 2D AI sprite route. VRAM and speed numbers for the 1080 are my estimates unless a source is named, because nobody I found has published GTX 1080 timings. The Civitai pages returned HTTP 403 to the fetcher, so Spritely details come from search snippets only.

## What the search found (and did not)

- **No LoRA or checkpoint trained on quadruped pixel walk cycles exists** in anything I could find (Civitai, Hugging Face, SDXL, FLUX, Qwen, Z-Image). Every sprite-sheet LoRA is humanoid. The svntax card itself warns non-human characters sometimes get bad anatomy, which matches our results.
- **No published pipeline for AI game-animal sprite sheets.** The 2026 "AI sprite generator" results are vendor pages (SpriteCook, Rosebud, Sorceress and others). SpriteCook claims four-legged gaits and birds work "arguably better than humanoids" but states no method, and it is a hosted paid service, so it is useful only as a quality benchmark.
- **Animal ControlNets are thin.** The only hit was `battleMaster/animal_pose_controlnet`, an unmaintained model card with no metadata and no downloads. Skip.
- **The gaps are filled by 3D.** The one route with guaranteed correct gait and correct front/back foreshortening is rendering a posed 3D animal, then using it either directly (pixelate) or as the control image for a 2D model.

## Candidates

### 1. Render a primitive 3D animal in Godot, pixelate to 32 px (procedural gait)

- **What:** Build each animal from a few primitives in Godot (ellipsoid body, head, four leg capsules, tail, ears; wings for the owl; folded hind legs for rabbit and frog), drive legs with a sine gait script (diagonal pairs for fox, cat and wolf; bound for rabbit; hop for frog), render orthographic from the four directions into a SubViewport at 128 px, then reduce 4× with nearest and edge-matte, exactly the allowed preparation in `finish.py`. This is the older "3D-rendered pixel sprites" technique ([cxong write-up](https://cxong.github.io/2017/03/3d-rendered-pixel-sprites): Blender, a script, ImageMagick levels, montage). Godot runs on the project already and needs no Blender or AI.
- **Why it might win:** Motion is correct by construction in all four directions, including front and back rows, which is where every AI route failed. Side rows are true left/right with no mirroring question.
- **Risk:** Blobby, flat, "3D-looking" style, and primitive animals may look worse than the hand-drawn residents. This is the route most likely to need an art decision from Kevin. It also is not "pixel art by hand", so the outline and shading pass matters (a toon shader plus a 1 px dark outline pass in the compositor, or per-cell outline post-process in Python).
- **Hardware:** None. CPU/GPU trivial.
- **Licence / downloads:** None for primitives. If real models are preferred: Quaternius CC0 packs on OpenGameArt include animated wolf, dog, cat and eagle (FBX; a commenter reported Godot import trouble, so convert via Blender to glTF) ([listing](https://opengameart.org/content/animated-animales-low-poly)). The Khronos glTF Fox has Walk and Run, but its rig and animation are CC-BY 4.0 (attribution needed) ([listing](https://github.khronos.org/glTF-Assets/model/Fox)). Nothing found for hedgehog, rabbit, frog or owl, so those would be primitives anyway.
- **First test:** Fox only. A 40-line GDScript scene in `.development/`: primitive fox, side and front orthographic cameras, 3 gait phases, render to 128 px, reduce to 32 px, assemble one 96×128 sheet. Judge the walk against the Klein fox at seed 63.
- **Blender tooling, if wanted:** free add-ons only export sheets, not the pixel look. [Sprite Sheet Maker](https://extensions.blender.org/add-ons/sprite-sheet-maker/) (optional pixelation, Blender 5.1+), [Sprite Sheet Generator](https://extensions.blender.org/add-ons/sprite-sheet-generator/) (GPL v3+). Good pixel+outline compositor add-ons found (True Pixel Art Generator, Pixel Kit) are paid. Not needed given the Godot route.

### 2. 3D render as ControlNet guide (hybrid: correct gait from 3D, pixel style from AI)

- **What:** Reuse candidate 1's renders as control images instead of drawn scribbles. Render 4 directions × 3 phases as depth or lineart/canny, feed the existing SDXL + Pixel Art XL + ControlNet pipeline (or the scribble ControlNet already installed), one frame per guide with a fixed seed, optionally a tiny identity fix by img2img with the first frame as reference.
- **Why it might beat what we have:** The scribble route already gave real side gaits. Its failure was tiny, flat front/back guides drawn by hand. A 3D render supplies properly foreshortened front and back guides at consistent scale, and size is controllable.
- **Risk:** Identity drift between frames (the earlier A route had it for gnomes: about 48 s per frame, 12 frames about 10 minutes). Depth ControlNets for SDXL need a download (e.g. `xinsir/controlnet-depth-sdxl-1.0` or a canny/lineart ControlNet). Frame-to-frame consistency needs low denoise from a shared base.
- **VRAM/speed:** SDXL + ControlNet already runs on the 1080 (about 48 s per frame measured).
- **First test:** Fox, side row only first. Render 3 side phases at 512, extract lineart or depth, run SDXL + Pixel Art XL with a fixed seed and one prompt. Compare leg motion against candidate 1's direct downsample, then try front and back.

### 3. Qwen-Image-Edit-2511 + the 4walk LoRA (stronger edit model, same recipe)

- **What:** `Leon1000/pixel_spritesheet_4walk_combat_32x48_v1` is a Qwen-Image-Edit-2511 LoRA (Apache-2.0, a duplicate of `svntax-dev/…combat_32x48_v1`). It takes a reference image and a prompt ("Create a pixel art spritesheet of the character in the image. Keep the appearance the same.") and produces a 6×4 grid, rows down/left/right/up, each row 3 walk + 2 attack + 1 hurt. Input and training size 768×768; downscale 4× afterwards (k-centroid recommended). A sibling 32×32 LoRA exists (walk, arms-raised, jump, lying) ([card](https://huggingface.co/Leon1000/pixel_spritesheet_4walk_combat_32x48_v1)).
- **Why:** Qwen-Edit follows instructions and keeps a reference character better than Klein 4B, and our reference-image runs on Klein gave muddy sheets. A rendered or hand-drawn animal sprite as the reference may keep identity.
- **Why it may not:** It is the same family and the same humanoid training data as the failed route, so animals may walk upright again. The cards show no quadruped examples (the closest is a werewolf). It is a 20B model.
- **VRAM/speed (estimate):** The Q4 GGUF files (e.g. [unsloth/Qwen-Image-Edit-2511-GGUF](https://huggingface.co/unsloth/Qwen-Image-Edit-2511-GGUF)) are around 12 GB, so on 8 GB the ComfyUI-GGUF node must offload layers to system RAM, plus a 7B Qwen2.5-VL text encoder. A 4-step Lightning LoRA makes it viable; expect minutes, not seconds, per 768 px image. No 1080 timing exists; Pascal lacks fast fp8/bf16, so treat this as "probably fits, slowly, unverified". Needs plenty of system RAM (32 GB comfortable).
- **First test:** Fox reference (the Klein seed-63 side sprite, enlarged for input only, or a render from candidate 1) → prompt above with "the fox walks on all four legs with its body horizontal" → one sheet at 768, Lightning 4-step. Check only whether the quadruped stays on four legs and whether rows differ.

### 4. Spritely (posable skeleton-chart LoRA on Qwen-Image-Edit)

- **What:** [Spritely "Posable Game Sprites"](https://civitai.com/models/2982439) (Civitai): you give a character image plus a chart of skeleton poses, and it draws a sheet matching the poses (Sheet v5: 6 frames, 1536×1024, 3×2 grid; ships ComfyUI workflows and 846 ready skeleton charts including walk). Licence: Spritely Model License v1, outputs saleable, LoRA files may not be re-uploaded or hosted (Civitai's "Apache 2.0" label is the Qwen base model's).
- **Why:** Pose is supplied explicitly, which is the thing Klein could not be forced to do. In principle a hand-drawn quadruped skeleton chart (we already have drawn quad gait guides from `quad_sheet.py`) could replace the humanoid charts.
- **Doubts:** Charts are humanoid skeletons; a four-legged chart is untested; same Qwen VRAM issues as candidate 3; output is 1536×1024 so each frame is large before reduction; I could not read the page (403), so details are from snippets.
- **First test:** Download, read the page and workflow, and feed one of its walk charts with the fox reference to see if the character stays quadruped. If the chart is skeleton-agnostic, then try a drawn four-leg chart.

### 5. Wan 2.2 I2V-A14B with a pixel walk LoRA, then pixelate frames

- **What:** Wan 2.2 14B image-to-video with a side-view pixel walk LoRA (`pixel_walk_lora_v1` high+low noise, MIT per its repo `theamusing/wan2.2_pixel_walk_lora`; settings from the [comfy.icu page](https://comfy.icu/models/2172038/wan2-2-lora-walk-animation-side-view-sprite-animation-pixel-style/2445934/v1-0): weight 0.7–0.9, 24 frames, 16 fps, trigger "pix3lwalk, side view character walk animation", "downsample and scale" for the pixel look). A second option is the [styly-agents Wan2.2 pixel animate adapter](https://hfjiasu.pages.dev/styly-agents/Wan2-2-pixel-animate) (2.3 GB, trained on 226 humanoid sprite videos, 600×370, DDIM 4 steps with a distill LoRA).
- **Why it might beat Wan 5B:** Our failed run used the 5B model with no sprite LoRA. A trained pixel walk LoRA on the 14B model was made exactly for looping side walks, and the loop can be cut to 3–4 key frames and mapped to columns 0, 1, 2, 1.
- **Doubts:** Side view only (front and back rows would need separate prompts, likely poor); trained on humanoids; a user report says characters get pulled back to the start frame; 14B does not fit 8 GB without GGUF Q4 plus offload of both high- and low-noise experts, so a clip may take 20+ minutes (estimate, unverified). Also needs a pixelation pass that does not blur: frames must be nearest-reduced from a background-keyed clip.
- **First test (only after the others):** Fox side sprite as the start image, 17 frames at 480p, high+low LoRA at 0.8, then pick 3 frames at 0, 1/3, 2/3 of the stride cycle.

## Not worth a test

- **SpriteCook, Rosebud and other hosted generators:** hosted, paid, undisclosed method. Only useful as a quality bar. Keep local per the project rules.
- **AnyPose (Qwen-Edit-2511 pose-transfer LoRA, [lilylilith/AnyPose](https://huggingface.co/lilylilith/AnyPose), two 295 MB files, Apache-2.0, strength 0.7 with Lightning):** transfers a pose from a second image to a character; nothing found about quadrupeds. It could pair with candidate 1 (render gait poses as the pose image) but it needs the Qwen setup first. Revisit if candidate 3 works.
- **FLUX Kontext:** found nothing animal- or sprite-specific; Klein is the same lineage and already tried.
- **Animal pose ControlNet (`battleMaster/animal_pose_controlnet`):** unverified, no activity.

## Ranking (payoff versus effort)

1. **Procedural 3D render in Godot, pixelated** (candidate 1). Lowest effort, no downloads, the only route that makes the motion correct in all four directions. Cost is style, and that is Kevin's call.
2. **3D render as ControlNet guide** (candidate 2). Adds AI pixel style to the correct gait; builds on candidate 1's renders and the SDXL stack already working.
3. **Qwen-Image-Edit-2511 + 4walk LoRA** (candidate 3). The only AI route that is a real step up from Klein in instruction following, but humanoid-trained and heavy on 8 GB.
4. **Spritely** (candidate 4). Explicit poses are attractive, but humanoid charts and an unread page.
5. **Wan 2.2 14B + pixel walk LoRA** (candidate 5). Side view only, slow, and the earlier video attempt already failed.

## Run first

**Candidate 1 with the fox**: Godot primitive fox, side and front cameras, three gait phases, 128 px render, nearest 4× reduction, one 96×128 sheet. It costs about an hour of scripting, needs no model download or generation time, and answers the question every other route depends on: is a rendered, correct-gait sprite acceptable as the animal style, or does it need an AI stylization pass (candidate 2)? If Kevin rejects the 3D look, run candidate 3 on the fox next.
