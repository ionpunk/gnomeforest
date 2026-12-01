# Local sprite workflow

Use `spritegen` for new sprite candidates. Run the command once from the base checkout and wait for it to finish.

```powershell
.\SpriteGenerator\spritegen.cmd 32 48 "one tall spruce tree with dark layered branches, top-down three-quarter view" 8
```

Pass the final pixel width and height, a quoted description, and the candidate count. Start with eight candidates. The command runs the installed ComfyUI 0.46.0 with SDXL Base and the Pixel Art XL LoRA, renders different seeds serially, samples each flat background from the corners, and applies the approved preparation steps. It prints the batch directory with originals in `raw/`, exact-size transparent sprites in `final/`, and seeds and prompts in `batch.json`. Use `--background "bright cyan"` when the default light cream would blend with the subject. The source needs to fit the local GPU budget at the exact target aspect ratio.

Open the eight candidates alongside their raw images at 1× on a contrasting checker or game background. Pick the one with the clearest complete silhouette, clean transparency, and the best fit in the scene. Check the reported removed pixels for stray noise. If the batch misses, refine the description or background and run a fresh batch. Keep the raw and prepared evidence together in `.development/`.

Run with the GPU free of other inference workloads. The command reuses the approved local ComfyUI server or starts it with scratch directories and a batch log. If interrupted, use the printed batch path with `.\SpriteGenerator\spritegen.cmd --resume "<batch path>"`. The batch runner verifies saved renders and checks ComfyUI history for submitted candidates. If the server lost its history, keep the batch and check its `comfy-output` folder before starting a replacement batch.

## Sprite sizes

Items a resident can carry in their inventory (berries, clover sprigs, ridge stones and any later item) are 16 × 16 (Kevin 2026-11-30). Fixtures that stay where they stand, such as the commons jar-lanterns, keep their own sizes.

## Rework art ledger

Right-click an asset in the grove and choose **Rework art** to record that it needs new art. This works on residents, village props (with or without art), trees, mushrooms and landmark tiles; the tree and village art choosers carry the entry at the bottom of their menus. Asking again for an asset already in the ledger shows "Rework art (already requested)" and a "Withdraw request" entry. Nothing is generated from the game.

The ledger is `user://rework_art_ledger.json` (on Windows `%APPDATA%\Godot\app_userdata\<project>\`). In a debug build, Dev tools shows the request count and an "Open ledger file" button. Each entry has `asset_id`, `kind` (`resident`, `tree`, `landmark`, `prop` or `village`), `label`, `first_requested`, `count` (how often it was asked for) and `note`. A damaged file is kept as `rework_art_ledger.json.corrupt` and the ledger starts empty.

To turn entries into spritegen runs, read the entries oldest first and start with the highest `count`. The `asset_id` tells you where the art lives:

- `village`: the sprite id in `art/village/manifest.json`; candidates go in `art/village/candidates/<id>/` (see `candidates/index.json`).
- `tree`: the atlas slot, for example `tree_forest_3_0`; candidates go in `art/trees/candidates/<id>/`.
- `resident`: the resident id; the sheet is the character's own art.
- `prop` (mushrooms, named `<kind>_<atlas column>_<atlas row>`) and `landmark` (`landmark_<column>_<row>`): atlas tiles, so new art needs the atlas slot reskinned.

Run spritegen at the asset's existing pixel size (never enlarge), put the candidates in the folder above, then remove the entry with "Withdraw request" or by editing the file.

## Allowed preparation

After generation, do only these steps:

1. Remove a flat, uniform background using a color key.
2. Downsample the **whole image** to the exact target dimensions. Use a larger source with the same aspect ratio. **Never enlarge pixel graphics.**
3. Catch isolated single-pixel specks after downsampling. The helper reports and removes only opaque pixels that are disconnected from every other opaque pixel, using 8-way connectivity.
4. Refine the background fringe with edge matting. Estimate opacity and remove background color within a two-pixel band on the subject's edge, then clear any isolated single pixels created by this pass. The subject's interior colors and canvas stay intact.

Do not crop, trim to bounds, recenter, pad, quantize, globally remap colors, or redraw the generated subject. Prompts must request one complete isolated subject with margin, centered on a flat background whose color contrasts with the subject. If the subject is clipped, duplicated, or badly framed, reject and regenerate it.

## Run the local API from PowerShell

Use this manual setup for diagnostics or experimental workflows that need a custom graph. Use the existing local API only when it responds and its queue is idle. Otherwise, with the GTX 1080 free of other inference jobs, start the portable install with writable paths in the scratch directory under `.development/`. Use one scratch directory per ticket or batch. Keep it when a run is interrupted.

```powershell
$scratch = (New-Item -ItemType Directory -Force .development/gnome-pink-tree-test).FullName
$userDir = (New-Item -ItemType Directory -Force "$scratch/comfy-user").FullName
$portable = 'F:/GnomeWorld/ComfyUI/ComfyUI_windows_portable'
$comfy = Start-Process -FilePath "$portable/python_embeded/python.exe" -WorkingDirectory $portable `
    -ArgumentList "-s ComfyUI/main.py --windows-standalone-build --listen 127.0.0.1 --port 8188 --lowvram --disable-auto-launch --user-directory `"$userDir`" --output-directory `"$scratch/comfy-output`" --temp-directory `"$scratch/comfy-temp`"" `
    -WindowStyle Hidden -PassThru -RedirectStandardOutput "$scratch/comfy.stdout.log" -RedirectStandardError "$scratch/comfy.stderr.log"
```

Wait for `http://127.0.0.1:8188/system_stats` to report ComfyUI 0.46.0 and the GTX 1080. Confirm `/queue` is empty. If startup fails, inspect the scratch logs. A reused server can remain running after the task; stop only a server you started after its queue empties.

Start with the settings in `tools/comfyui_sprite_probe.json`. Copy its manifest structure into scratch and list only the candidates you need. A single invocation renders the finite list serially, waits locally, and saves each result.

```powershell
python -u tools/run_comfyui_batch.py --manifest "$scratch/batch.json" --output-dir "$scratch/raw" --resume
```

Rerun the same command after a timeout or interruption. Finished items with matching evidence are reused, even if the server is offline. For an unfinished submission, the runner checks the saved prompt ID in ComfyUI history. If the server has lost that history, check its output folder before giving the missing candidate a new ID. Keep the item ID and settings together. A new seed, prompt, or model gets a new ID so the previous evidence stays available.

The manifest must specify the source canvas, seed, prompt, and negative prompt. Source dimensions must be divisible by 8. Make the source aspect ratio match the final sprite so the whole canvas can be downsampled without cropping.

## Prepare and inspect

For manual color-key diagnostics, sample the uniform background from a corner that contains no subject. The preparation helper applies that color key, downsamples the whole source with nearest-neighbor sampling, and removes isolated one-pixel specks. Use `spritegen` for the full workflow with edge matting.

```powershell
$python = 'F:/GnomeWorld/ComfyUI/ComfyUI_windows_portable/python_embeded/python.exe'
& $python tools/prepare_comfyui_sprite.py "$scratch/raw/pink_tree.png" "$scratch/pink-tree-64.png" `
    --size 64 64 --key 0 220 255 --tolerance 20
```

Inspect the raw source and final sprite at 1× over a contrasting checker or game background. Check that background pixels are transparent, the whole subject remains visible, downsampling retained the important silhouette, and the helper's removed-speck count contains only stray noise. If the result falls short, adjust the prompt or background and generate a fresh batch.
