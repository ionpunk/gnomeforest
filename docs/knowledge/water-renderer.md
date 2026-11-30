# Water renderer (pond and rivers)

Recorded 2026-11-30. Kevin's call the same day, after the pond prototype: keep the code-drawn water ("shape is good"), replace the code-drawn bank items with generated root-bank art later, and first connect the pond to organic rivers.

## How it works

- **Geometry is the source:** `scripts/glade_water.gd` holds the river centre lines (tile units, read downstream, ends past the map edge or inside the pond), widths, fords and bridge origins. `scripts/glade_pond.gd` holds the pond: the old 24-point outline rounded by three Chaikin passes and nudged by a slow in-or-out wave (5 px).
- **Bake, not runtime:** `tools/water/bake_water.gd` (headless, about 10 s) stamps the rivers along Catmull-Rom centre lines with independently wobbling banks, rasterises the pond, runs chamfer distance transforms in and out, then paints 8 frames. Output in `art/water/`: `water_mask.png` (world sized L8, value = kind * 64), `water_frame_0..7.png` (atlases of 64 px chunks, only chunks with water or bank), `water_chunks.json` (chunk placement, logical Brook cells, geometry hash). It also prints trail cells the water would block and solid village props in the water; both must be empty.
- **Runtime:** `scripts/glade_water_layer.gd` is one Node2D at z 0, right after the Brook layer, drawing the current frame's chunks at 8 fps. `GladeWater.kind_at()` and `contains_water()` read the mask (`LAND`, `POND`, `CALM`, `RAPIDS`). Navigation blocks every water point except fords and bridge cells; rain lands on any water.
- **The Brook TileMapLayer is now logical only** (hidden): cells at least 25 % covered by river water, less crossings, the west bridge cell and walkable village props. Scenery placement and awareness still read it.
- **Animation (Kevin 2026-11-28: baked frame cycles):** rapids 4 phases at 8 fps, brook and channel 4 phases at 4 fps, pond a 2-state shimmer at 2 fps, all in one 8-frame cycle. Flow uses downstream-moving dashes in 1 px lanes across the flow; each lane's dash pattern repeats every `steps * step` pixels so the loop has no jump.
- **Watercourse:** upper rapids from the top edge (two bridges at cells 24-26 on rows -6 and -3) into the pond; the pond drains west into the old brook (ford at 20,-2), which now runs on past the west bridge to the south edge, and east through fords at 31,4 and 32,7 into the village brook to the east edge (ferry dock and village bridge kept).

## Gotchas

- Edit geometry, then re-run the bake; `tests/water_smoke.gd` fails on a stale hash.
- A diagonal crossing of a trail column touches three cells. Cross trails square-on (the east channel bends to cross x = 32 within row 7).
- Rapidly alternating per-point noise on the pond outline makes a serrated edge; the in-or-out wave has to be slow along the perimeter.
- Per-bank wobble at short wavelengths reads as a snake. Bank noise is fbm at about 55 px wavelength.

## Still open

- Generated root-bank art laid over the code-drawn water (Kevin's decision), then reeds and bank plants with it.
- The old pond bank tile props (`POND_BANK_PROPS`) stay until that art exists.
- The forest floor item will replace the grass the thin wet bank now fades into.
