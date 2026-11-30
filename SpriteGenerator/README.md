# SpriteGenerator

Run this from the `SpriteGenerator` folder in PowerShell.

```powershell
.\spritegen.cmd 32 48 "one tall spruce tree with dark layered branches" 8
```

The arguments are pixel width, pixel height, quoted sprite description, and candidate count. The count defaults to eight. In Command Prompt, use `spritegen 32 48 "one tall spruce tree with dark layered branches" 8` from this folder.

The command waits for a finite batch on the project's portable ComfyUI installation. It prints the batch path under `.development/sprite-generator/`, with large originals in `raw/`, exact-size transparent PNGs in `final/`, and seeds in `batch.json`. Open the candidates at actual size and choose the one you want to use. If the run is interrupted, use the printed PowerShell resume command.

Add `--negative "tree trunk, leaves"` to keep things out of the image (appended to the negative prompt). The default background is light cream. Add `--background "bright cyan"` if your sprite uses similar colors. The render canvas must match the target aspect ratio and fit the local GPU budget.

`spritegen` refines the keyed edge at final size to remove leftover background color. It uses NumPy and SciPy from the portable ComfyUI install. Resuming a completed batch regenerates its final PNGs from the saved originals with the current cleanup steps.

The launcher uses the portable installation at `F:\GnomeWorld\ComfyUI\ComfyUI_windows_portable`. Set `SPRITEGEN_COMFYUI` to the portable directory if it has moved. Run with the GTX 1080 free of other inference workloads. [Project sprite workflow](../docs/FOREST-SPRITES.md)
