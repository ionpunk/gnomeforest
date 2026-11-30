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

## Second round: video routes

Date 2026-11-27. Research only: nothing was run, downloaded or changed. Question: can a video model produce a good four-legged walk cycle on a GTX 1080 (8 GB, 51 GB RAM, ComfyUI 0.46 + ComfyUI-GGUF), with the gait fixed by a control video rendered from Godot? Covered in round one and not repeated: Wan 2.2 14B + pixel walk LoRA (being tested), Wan 2.2 5B (failed), Hotshot-XL (failed).

**Confidence note (read first).** Evidence is thin. I found no source that shows any video model producing a quadruped walk cycle for sprites, and no GTX 1080 / Pascal timing for any Wan, LTX or VACE model. Sources are model cards, ComfyUI docs and community guides, mostly 2025 to 2026 and many of low quality. Every VRAM and time figure for the 1080 below is my estimate unless marked "source". The one portable time anchor is a Civitai guide claiming Wan 2.1 1.3B takes about 120 to 140 s on RTX 4060/3070-class 8 GB cards ([article](https://civitai.com/articles/35955), secondary, unverified). A 1080 has no tensor cores and no fast fp16 or bf16, so I assume 3 to 5 times slower than that.

**Pascal caveat for all Wan routes.** The GTX 1080 has no bf16. ComfyUI's Wan docs recommend the fp16 weights over bf16 ([docs](https://docs.comfy.org/tutorials/video/wan/wan-video)), so pick fp16 or GGUF files, never bf16-only ones. If a sample comes out black, the usual cause is NaN in half precision: try `--fp32-vae` (ComfyUI documents that an fp16 VAE "might cause black images") and see whether a 1-step run is already black (VAE problem) or only a 20-step run (sampler problem). I found no report either way for Wan on Pascal; verifying this is the first thing the test does.

### Candidate A. Wan 2.1 VACE 1.3B with a Godot-rendered depth or lineart control video (+ reference image)

- **Link:** [Wan-AI/Wan2.1-VACE-1.3B](https://huggingface.co/wan-ai/wan2.1-vace-1.3b), [ComfyUI VACE tutorial](https://docs.comfy.org/tutorials/video/wan/vace). GGUF: [Hagwell/wan-1.3b-gguf](https://huggingface.co/Hagwell/wan-1.3b-gguf) lists `wan2.1-vace-1.3b-q4_0.gguf` and `-q8_0.gguf`; [calcuis/wan-1.3b-gguf](https://huggingface.co/calcuis/wan-1.3b-gguf) is a second set.
- **Download:** the VACE 1.3B GGUF at Q8_0 (estimate 1.5 to 2 GB; Q4_0 about 1 GB, softer), `wan_2.1_vae.safetensors` (about 0.25 GB), and a umt5-xxl text encoder (fp8 safetensors about 6.7 GB, or a GGUF umt5 of 3 to 4 GB with the GGUF CLIP loader). Comfy's tutorial says the 1.3B model supports 480p but not 720p.
- **VRAM / time (estimates):** the model fits in 8 GB with room to spare; the umt5 encoder is the large item and is unloaded after encoding. A 33-frame 480×480 clip at 20 steps: 4 to 10 minutes on a 1080 (the anchor above times 3 to 5, fewer frames; no 1080 data). I found no VACE-1.3B distill LoRA, so assume 20 steps.
- **Licence:** Apache-2.0 per the VACE repo ([README](https://raw.githubusercontent.com/ali-vilab/VACE/main/README.md)); Comfy's docs describe it as free for personal or commercial use.
- **Animals:** nothing found. VACE sits on a general video base trained on real video, so animals are in its distribution, and depth/structure transfer is a documented mode ([paper](https://arxiv.org/pdf/2503.07598)). Whether a depth video of a primitive fox becomes "fox walking" is untested by anyone I found.
- **Why first:** the gait is imposed by the control video, which comes straight from Godot (no preprocessor, so no extra VRAM); a reference image can fix identity and pixel style; it is the smallest model in the list; and all four directions work because the control video is whatever Godot renders.
- **Risks:** 1.3B fidelity is low and pixel art is outside its training, so expect the existing pixelate/palette pass (or a later img2img) to carry the style; depth from a primitive animal may read as a blob without a good prompt; identity across clips is held only by the reference image.
- **First test (ComfyUI core nodes plus GGUF):**
  1. Godot: render the fox walk as a 33-frame loop (one gait cycle of 32 frames plus 1), side view, 480×480, plain background. Depth as grayscale (near = bright) is what the depth preprocessor would emit; lineart or a soft-shaded silhouette is the second variant. Save as an image sequence.
  2. Nodes: `UnetLoaderGGUF` (VACE 1.3B Q8_0) → `ModelSamplingSD3` (shift 8) → `KSampler`; `CLIPLoader` type wan (or `CLIPLoaderGGUF`) → two `CLIPTextEncode`; `VAELoader` (wan_2.1_vae); `LoadImage` (fox side sprite, enlarged for input only) as `reference_image`; the control frames from `LoadImage` batch or `VHS_LoadImages` → `WanVaceToVideo` (width 480, height 480, length 33, batch 1, strength 1.0, control_video = the frames, reference_image = the sprite) → after sampling `TrimVideoLatent` (by the returned trim count) → `VAEDecode` → save frames.
  3. Sampler: `uni_pc`, scheduler `simple`, steps 20, cfg 5 to 6, fixed seed. Prompt: "pixel art fox walking in place, side view, flat colours, plain background"; negative: "blurry, photo, 3d render, smooth shading".
  4. Judge: do the four legs follow the control video's phases, and does the outline stay stable for 33 frames? If yes, run the front and back renders. If the legs smear, try lineart, then raise strength, before changing model.
  5. Pick the frames at the cycle phases the sheet needs, key the background, nearest-reduce to 32 px with the existing preparation.

### Candidate B. Wan 2.2 Fun Control (GGUF), canny/depth control, with the lightx2v 4-step LoRAs

- **Links:** [QuantStack/Wan2.2-Fun-A14B-Control-GGUF](https://huggingface.co/quantstack/wan2.2-fun-a14b-control-gguf) (Apache-2.0 per a third-party index; I did not open the card), [ComfyUI Wan 2.2 Fun Control doc](https://docs.comfy.org/tutorials/video/wan/wan2-2-fun-control) (canny, depth, OpenPose, MLSD, trajectory). A Wan2.2-Fun-5B-Control Q8_0 GGUF also exists per a community workflow (search snippet only). Distill LoRAs: [lightx2v/Wan2.2-Distill-Loras](https://huggingface.co/lightx2v/Wan2.2-Distill-Loras) (separate high-noise and low-noise 4-step files).
- **Download:** A14B: high-noise and low-noise Control GGUF at Q4_K_M (about 8 to 9 GB each, estimate), both lightx2v LoRAs (hundreds of MB), umt5 and the Wan 2.1 VAE (the 2.2 VAE is for 5B only). 5B alternative: one Q8_0 GGUF (about 5 to 6 GB, estimate) plus the Wan 2.2 VAE.
- **VRAM / time (estimates):** community 8 GB guides recommend Q4 plus offload for A14B at 480p and call 4 steps practical on RTX cards ([guide](https://www.runflow.io/blog/comfyui-wan-2-2-image-to-video), unverified). Two experts swapping through system RAM on Pascal: guess 15 to 30 minutes for a 33-frame 480p clip even at 4 steps. The 5B Control model is faster but Comfy itself says it trades fidelity for speed, and plain Wan 2.2 5B already failed.
- **Animals:** not documented. Fun Control's pose mode is a human OpenPose skeleton, so use depth or canny from the Godot render, not pose.
- **Why third:** bigger model with a better prior and the same control-by-render idea as A, with a distill LoRA to cut steps. The cost is time and the Pascal risk. Do it only if A shows the idea works but looks too weak.
- **First test:** the same Godot control frames as A; the official Fun Control template with `UnetLoaderGGUF` for the high and low expert, lightx2v LoRAs through `LoraLoaderModelOnly`, `WanFunControlToVideo` with `control_video` and `start_image`, shift 8, 4 steps split 2+2, cfg 1.0, `euler` / `simple`, 33 frames at 480×480. First check that one clip finishes without a CUDA out-of-memory error, then judge quality.

### Candidate C. AnimateDiff-Lightning (SD 1.5) + depth or lineart ControlNet, Godot render as control

- **Links:** [ByteDance/AnimateDiff-Lightning](https://huggingface.co/ByteDance/AnimateDiff-Lightning). The card says it works well for video-to-video and links a ComfyUI workflow with ControlNet; its published example uses OpenPose on SD 1.5.
- **Download:** `animatediff_lightning_4step_comfyui.safetensors` (about 0.9 GB, estimate), an SD 1.5 pixel-art checkpoint or LoRA, an SD 1.5 depth or lineart ControlNet (0.7 to 1.4 GB), and ComfyUI-AnimateDiff-Evolved if not installed. I found no SDXL depth-control Lightning workflow, so stay on SD 1.5.
- **VRAM / time (estimates):** fits (SD 1.5 + motion module + ControlNet, 16 frames at 512×512 is typically 5 to 7 GB). SD 1.5 fp16 runs normally on a 1080, so this is the only candidate with no Pascal doubt. 4 steps × 16 frames: probably under a few minutes. Hotshot-XL failed, so motion-module quality on animals is the doubt, not speed.
- **Licence:** the model card lists creativeml-openrail-m (I did not open the licence file; check before use).
- **Animals:** the motion module learned from real web video, so animals exist in it; no quadruped result found. With a depth ControlNet each frame is pinned to the render, so leg timing comes from the control video, not the motion module.
- **Why second:** fast and the surest to run here, but it is close to the per-frame ControlNet route of round one (candidate 2) and adds mostly temporal smoothing.
- **First test:** `ADE_AnimateDiffLoaderGen1` with the 4-step Lightning model → `ControlNetApplyAdvanced` (depth ControlNet, strength 0.8 to 1.0) fed the 16 Godot depth frames → `KSampler` 4 steps, cfg 1.0, `euler` / `sgm_uniform`, 512×512, 16 frames; prompt as in A.

### Evaluated and not recommended for this task

- **LTX-Video 0.9.8 2B distilled GGUF** ([calcuis/ltxv-gguf](https://huggingface.co/calcuis/ltxv-gguf) and others, iq4_nl / q6_k / q8_0): small and fast on paper, but image-to-video with no gait control, so the walk is left to the prompt, which is where Wan 5B failed. No GTX 10-series report found. LTX-2 / 2.5 GGUFs exist but are larger audio-video models; not looked at further.
- **Wan 2.1 / 2.2 I2V or first-last-frame (FLF2V, e.g. [Wan2.2 Fun InP](https://blog.comfy.org/p/comfyui-wan22-fun-inp-support), GGUF 4-step workflows exist):** keyframes pin only the ends. For a looping gait, first = last leaves the model almost nothing to do; two different contact poses give a half-step interpolation, but nothing constrains the legs in between, and the 14B cost equals candidate B. Fallback only, to fill between two Godot key poses.
- **FramePack:** official requirement is RTX 30/40/50; one GTX 1060 user reported it does not work ([Tom's Hardware](https://www.tomshardware.com/tech-industry/artificial-intelligence/framepack-can-generate-ai-videos-locally-with-just-6gb-of-vram) for the 6 GB claim; the card requirement is from the project page via search). Skip.
- **CogVideoX-2B/5B:** one guide gives a 12 GB minimum for the 2B; no gait control. Skip.
- **Stable Video Diffusion:** the only 1080 evidence of this round is a 2023 report that ComfyUI ran it on a GTX 1080 ([the-decoder](https://the-decoder.com/stable-video-diffusion-can-generate-ai-videos-on-a-7-year-old-gpu/)), but it gives camera-style motion from one image, has no control path and a non-commercial licence. Skip.
- **ATI / trajectory control:** Fun Control lists trajectory control, but I found no GGUF or 8 GB workflow and nothing for animals; a four-leg gait needs more than one point path. Skip.
- **Mochi, HunyuanVideo-1.5, SkyReels:** not searched in depth; all are in the 10B+ class and need more offload than Wan 14B, with no sign they beat Wan here. Skip.
- **Pixel LoRA on Wan 1.3B:** [Civitai 1431085](https://civitai.com/models/1431085) (Pokémon-style battle sprite motion; base listed inconsistently as 1.3B or 14B) could be stacked on A for style. Walk cycles are not its purpose; try only after A works without it.

### Ranking

1. **Wan 2.1 VACE 1.3B + Godot depth/lineart control video** (A). Smallest model that takes an explicit motion control; Apache-2.0; fits 8 GB; the gait comes from the 3D render in all four directions.
2. **AnimateDiff-Lightning SD 1.5 + depth ControlNet** (C). Fastest and the surest to run on a 1080; per-frame control plus temporal smoothing. It outranks B because B's Pascal and runtime risk is high; swap them if A proves the Wan family runs here and Kevin wants more fidelity.
3. **Wan 2.2 Fun Control GGUF + lightx2v** (B). Highest quality ceiling, worst runtime, unverified on Pascal.

### Test first

**Candidate A with the fox**, using the fox walk the main session already renders from Godot (33 frames, side view, 480×480, depth). One run answers three open questions: does a Wan model run on this 1080 without NaN or out-of-memory (Pascal), does a depth video of a primitive animal drive a four-legged gait (control), and does the output survive nearest-neighbour reduction to 32 px (style). Run it only when the GPU is free; a 33-frame clip should take minutes, not an hour.

## Test results (2026-11-28)

All run locally on the GTX 1080; scripts, sheets and the comparison page are in `.development/anim-experiments/` (ignored): `animals3d/render_animals.gd` (Godot renderer), `60`-`64_*.py`, `clip_to_sheet.py`, and `report/animal_methods.html` (every sheet per animal, animated at 4x).

| Route | Result |
|---|---|
| **C1** Godot primitive 3D animals, scripted gait, orthographic render, nearest 4x reduction | Correct gaits in all four directions, including front and back, but a blobby 3D look. No AI. |
| **C2** C1 outlines as the scribble guide for SDXL + Pixel Art XL (ControlNet 1.0, whole 3x4 sheet, about 75 s per sheet) | **Best.** Real front, back and side views with native right-facing rows. Fox, wolf, owl, frog and rabbit sheets are good in several seeds. Failure modes are per-seed: a tiled background, colour drift (cat and wolf go brown or cream), and broken side views for the frog. Fixed by thinner guide lines, front/back rows zoomed 0.8x, per-animal guide scale, hue and border-colour background stripping, and a sweep of seeds. |
| **C3** Qwen-Image-Edit-2511 Q4 + 4walk 32x48 LoRA + Lightning | Fails for animals: the fox walks upright like a person. About 18 min per sheet. |
| **C5** Wan 2.2 I2V 14B Q4 + pixel walk LoRA + lightx2v 4-step | Keeps the 3D-render look, legs shuffle a little. About 20 min per clip. |
| **VACE** Wan 2.1 VACE 1.3B Q8 with the Godot depth clip as control video | Side view only. Round 2 gives clean pixel foxes with a ground line, but the legs move subtly. 8 to 20 min per clip. |

Candidate sets (several seeds per animal) are on the comparison page. Open: pick sheets, decide whether to move the renderer and C2 scripts into `tools/`, and whether frog and hedgehog need further tuning.

## C1 optimised round (2026-11-28)

Kevin chose C1 (Godot primitives, pixelated, no AI) and asked to iterate. Scripts are in `.development/anim-experiments/`: `animals3d/render_v2.gd` (renderer), `c1v2.py` (driver and reducer), `c1v2_variants.py` (variants), page `report/c1_optimised.html`.

**How C1 works.** A GDScript builds each animal from ellipsoids, cones and capsules, poses it for three gait frames (trot, hop or owl flap), and renders an orthographic toon-shaded view with an inverted-hull outline from four yaws (down, left, right, up) onto a cyan key. Each cell is reduced to 32 px and the key removed. The renderer measures each animal's projected extent and sizes the camera so every animal fills the same target number of pixels; ground and margins stay fixed across rows.

**Levers (render, `render_v2.gd` `L`):** `cell` (render res, factor to 32), `pitch`, `outline_px`, `outline` (tint or fixed) and `outline_dark`, `bands` and `thresh` (toon levels and cuts), `light`, `px_scale` plus per-animal `PX` target size, `eye`, `detail` (stripes, spots, saddle, masks), `slim`, `amp`, `bob`, `margin_bottom`, `sat`. Per-animal geometry: body, leg, head, snout, ear, tail dimensions and colours.
**Levers (reduce, `c1v2.py`):** `filter` (nearest, box, mode), `cov` (alpha coverage), `colors` (palette size), `sat`, `contrast`, speck removal.

**Findings.** Auto-fit sizing fixed the tiny hedgehog, rabbit, frog and owl. Three-lump bodies (chest, mid, hips) with width about 0.2 read slim without going spindly; width 0.17 was too thin from the front. A tail built as a chain of spheres along a curve removed the cat tail glitch (the old rotated tip ellipsoid detached). Eyes need to be about 1 final px, so size is multiplied per animal. Higher render resolution with the mode filter keeps small features cleaner than 4x nearest.
**Open:** the wolf front view is still the weakest face (dark mask and outline dominate at 32 px); Kevin to pick a variant.

## C1 style match against the humanoids (2026-11-28)

Page: `.development/anim-experiments/report/c1_style_match.html` (humanoid rows on top, stats table, variants f to l). Stats script `c1v2_stats.py`.

**Humanoid style (muted biped sheets, measured):** interior saturation mean about 0.5 (p90 about 0.78), darkest tones about V 0.2, lights up to about V 0.85, around 200 distinct colours per sheet, and a thin purple-maroon outline near RGB (45, 25, 37) at V 0.22. Shading is soft with many tones plus texture.
**C1 round-one style:** about 11 to 17 colours per sheet, saturation 0.4 with a low p90, lights capped near V 0.67, a flat three-band shade and a brown or tinted outline. It read as clean vector toon next to painterly gnomes.
**What moved it closest (variant k):** view-space light (every row lit the same on screen), a 6-level ramp with a cool-tinted shadow and warm-tinted light, a rim highlight, model-space value noise for texture (about 110 colours per sheet), the fixed purple-maroon outline, then a per-sheet saturation match and a 55% edge blend to the humanoid outline colour.
**Rejected:** per-sheet value stretch to match the humanoid light/dark range (variant i): it washed the pale wolf to cream and flattened the fox. Retry only with a per-animal cap. A 192 px render with the box filter (l) gave a slightly paler, smoother result than k.
**Still different:** the humanoids carry about twice the colour count, bigger heads and visible faces; the animals are still smaller-feature and flatter in the highlights (V p90 about 0.73 against 0.85).
**Sizes (Kevin):** hedgehog size was right; rabbit, frog and owl targets cut to 24, 21 and 24 px and the frog's haunches and hind legs shrunk.

**Adopted (2026-11-28):** Kevin chose variant k. The renderer and driver now live in `tools/animal_sheets/` (`render_animals.gd`, `animal_sheets.py`) with k as the default preset; `python tools/animal_sheets/animal_sheets.py` writes `.development/animal-sheets/sheets/k_<animal>.png` (96×128 game sheets, verified identical to the experiment's k output). Nothing is in `art/` yet; adopting a sheet there is still Kevin's art decision.

## Imported into the game (2026-11-28)

Kevin chose all seven k sheets. `python tools/animal_sheets/fit_to_game.py` writes them over `art/rabbit.png`, `hedgehog.png`, `frog.png`, `owl.png`, `scratchy.png` (cat), `wolfy.png` and `rowan.png` (fox). Two gotchas found on import:
- The renderer puts feet on the frame's last pixel row; residents stand on a ground row 1 to 3 px higher (frog 29, rabbit/owl/cat/fox 30, hedgehog/wolf 31). Feet on row 32 sink below the shadow and break the habitat "clear margin" check, so the fit step moves each frame up (no scaling).
- The game uses column 1 as the idle pose. The renderer's hoppers (frog, rabbit) have their airborne frame in column 1, which would float idle residents, so the fit step reorders them to airborne, crouch, land.
Scratchy, Wolfy and Rowan were single 32 × 32 poses; `GladeResident.configure` detects the 96 × 128 sheet and animates them now.

## Pond fish through the same route (2026-11-29)

The fish (Ripple) is the eighth animal in `render_animals.gd` (`kind: "fish"`): nine tapered, laterally flattened body segments head to tail, a forked tail, a dorsal fin, two pectorals and an eye on each side, in a deep teal back, pale green belly and orange fins. The swim cycle bends the body into a C (columns 0 and 2 are the two extremes, column 1 is straight and doubles as idle) while the tail sweeps. Rows are real views: left and right are the sides, down is head-on and up is tail-on, so the tail seen over the body from the camera pitch makes a stalk above the head-on fish. Run `python tools/animal_sheets/animal_sheets.py k fish` for `k_fish.png`, then `python tools/animal_sheets/fit_to_game.py --animal fish --out .development/fish-new` to fit it. The fish is opt-in in the fit step so a plain run never overwrites `art/fish.png`. Swimmers get one vertical shift per row (baseline row 23, side views centred near the pivot) rather than the per-frame ground shift. Adopting the sheet is Kevin's art call; compare with `.development/fish_preview2.html`.

