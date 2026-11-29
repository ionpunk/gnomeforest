# Biped walk-sheet method (adopted)

Kevin approved this as the main route for generating gnomes and other bipeds (2026-11-27). Quadrupeds and animals are not covered: every variant tried looked bad, so they are a separate research track ([log](animation-experiments.md)).

- **Tool:** [`tools/biped_sheets/generate_biped_sheet.py`](../../tools/biped_sheets/generate_biped_sheet.py), with `comfy.py` (ComfyUI API helper), `finish.py` (project-allowed preparation) and `characters.json` (the four gnome descriptions). Output goes to `.development/biped-sheets/` (ignored).
- **Model:** FLUX.2 Klein base 4B (`flux-2-klein-base-4b-Q4_K_M.gguf`) + `svntax-dev/pixel_spritesheet_4walk_small_lora_v1` at strength 1.0, 512×512, 24 steps, Euler, CFG 4, through ComfyUI-GGUF on the GTX 1080 (about 4 minutes per sheet). Models live on F: under the portable ComfyUI; `comfy.py` expects it at `127.0.0.1:8189`.
- **Prompt:** `A pixel art spritesheet of <description>, on a plain flat bright cyan background.` + the four-row layout sentence + the muted-palette wording. Bright cyan keys cleanly; grey collides with beards.
- **Sheet:** one generation is a 4×4 grid in the game's row order (down, left, right, up). Each 128 px cell is keyed, reduced 4× with nearest, edge-matted and speck-cleaned, and the first three columns become the 96×128 game sheet (the game plays columns 0, 1, 2, 1).
- **Seeds:** the same prompt with a different seed can change the layout, so generate several (21 and 22 worked for all four gnomes) and pick.
- **Accepted trade-offs (Kevin, 2026-11-27):** a mirrored right-facing row is fine, the palette gap to the hand-drawn residents is fine for now (fine adjustment later), and gnomes drawn smaller in frame than Himp are acceptable.
- **Not yet adopted:** no generated sheet is in `art/`. Pick sheets, run them through the normal import and note them in `art/SOURCES.md`.
