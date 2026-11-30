# Fish art candidates

Ripple (the pond fish, `scripts/pond_fish.gd`) still uses the old hand-authored `art/fish.png` (96x128, 3 columns x 4 rows of 32x32, rows in `GladeResident.ROWS` order down, left, right, up). `tests/fish_sprite_smoke.gd` pins that layout (atlas slots, portrait, swim animation, pond bounds), so it also guards a replacement sheet. The original is backed up in `.development/fish-art-backup-2026-11-29/fish.png`. Nothing has been written to `art/`.

## Candidates (spritegen, 32 x 32, 8 each, 2026-11-29)

SDXL Base + Pixel Art XL (strength 0.85), 16 steps, cfg 6.5, euler, 768 px source, seed base plus candidate index minus 1.

- **Side view, facing right:** `.development/sprite-generator/batch-czcdzrpo/final/` (raw originals in `raw/`, seeds in `batch.json`). Seed base 11613856942465612775 (candidates 01 to 08 add 0 to 7). Prompt: "one small forest pond fish, pixel art, side view facing right, olive green and silver body with a pale belly, small fins, dark outline".
- **Top-down, head up:** `.development/sprite-generator/batch-0zfs6up9/final/`. Seed base 11932671731623766518. Prompt: "one small forest pond fish seen from directly above, top-down view, head at the top, olive green and silver body, small fins, pixel art, dark outline".
- A 4x preview contact strip of the side batch: `.development/fish-side-contact.png` (preview only, never for the game).

First look at the side batch: quality is mixed. 02 came out as a multi-fish sheet and 05 and 07 as a fish drawn inside a tile or with a dark background, so reject those. 01, 03, 04, 06 and 08 are single fish; 06 (red-brown trout with teal fins) and 03 read best. Open them at 1x before choosing.

## Still needed

1. Kevin picks a side candidate (and a top-down one, since the sheet's down and up rows are overhead in the current art; the old smoke test requires tall north/south poses narrower than 17 px).
2. Build the 3 poses x 4 directions sheet: left row is the mirrored right row; three swim poses need fin or tail variation (the generator gives one pose, so edit or generate variants with the same seed family).
3. Fit it with the `tools/animal_sheets/fit_to_game.py` approach (ground line, centering, colour match to the other animals), without enlarging pixels.
4. Install as `art/fish.png`, then run `tests/fish_sprite_smoke.gd` and `tests/pond_fish_smoke.gd`; the pond test's size checks may need updating only if Kevin's silhouette rules change.
