# Water renderer (pond and rivers)

Recorded 2026-11-30. Kevin's call the same day, after the pond prototype: keep the code-drawn water ("shape is good"), replace the code-drawn bank items with generated root-bank art later, and first connect the pond to organic rivers.

## How it works

- **Geometry is the source:** `scripts/glade_water.gd` holds the river centre lines (tile units, read downstream, ends past the map edge or inside the pond), widths, fords and bridge origins. `scripts/glade_pond.gd` holds the pond: the old 24-point outline rounded by three Chaikin passes and nudged by a slow in-or-out wave (5 px).
- **Bake, not runtime:** `tools/water/bake_water.gd` (headless, about 10 s) stamps the rivers along Catmull-Rom centre lines with independently wobbling banks, rasterises the pond, runs chamfer distance transforms in and out, then paints 8 frames. Output in `art/water/`: `water_mask.png` (world sized L8, value = kind * 64), `water_frame_0..7.png` (atlases of 64 px chunks, only chunks with water or bank), `water_chunks.json` (chunk placement, logical Brook cells, geometry hash). It also prints trail cells the water would block and solid village props in the water; both must be empty.
- **Runtime:** `scripts/glade_water_layer.gd` is one Node2D at z 0, right after the Brook layer, drawing the current frame's chunks at 8 fps. `GladeWater.kind_at()` and `contains_water()` read the mask (`LAND`, `POND`, `CALM`, `RAPIDS`). Navigation blocks every water point except fords and bridge cells; rain lands on any water.
- **The Brook TileMapLayer is now logical only** (hidden): cells at least 25 % covered by river water, less crossings, the west bridge cell and walkable village props. Scenery placement and awareness still read it.
- **Animation (Kevin 2026-11-28: baked frame cycles):** rapids 4 phases at 8 fps, brook and channel 4 phases at 4 fps, pond a 2-state shimmer at 2 fps, all in one 8-frame cycle. Flow uses downstream-moving dashes in 1 px lanes across the flow; each lane's dash pattern repeats every `steps * step` pixels so the loop has no jump.
- **Watercourse:** upper rapids from the top edge (two bridges at cells 24-26 on rows -6 and -3) into the pond; the pond drains west into the old brook (ford at 20,-2), which now runs on past the west bridge to the south edge, and east through fords at 31,4 and 32,7 into the village brook to the east edge (ferry dock and village bridge kept).

## Bank art (2026-11-30)

- The bake picks shore spots (`bank` in `water_chunks.json`): at most one per 28 px grid square, on dry land 1 to 1.5 px from the water, never on a trail, crossing or village prop cell. Kind by the nearest water: pond banks get roots, root tangles, reeds, ferns and stones; rapids mostly stones and ferns; calm rivers are sparser (about half the spots stay bare).
- `glade_water_layer.gd` draws the PNGs in `art/water/bank/<kind>/` at those spots, bottom-centred 2 px into the water, sorted by their bottom edge; roots and tangles mirror to face the water. **Each sprite is used once** (Kevin 2026-11-30: never the same sprite twice): spots take the next unused art of their kind, pond spots first, then rapids, then streams; spots beyond the art stay bare. Grow the art, not the reuse.
- Bank art is decoration only: walking ignores it.

## Generating shore art (what worked, 2026-11-30)

- "Tree root" prompts draw whole trees; even with trunk and canopy in `--negative` many come out as a trunk clipped at the top edge (reject those). What worked: "a low wide mound of exposed gnarled tree roots spreading flat from a short cut stump" and "one long exposed tree root lying flat and curving, both ends visible" (about 1 in 3 usable).
- Ferns at 32 px fill the frame with leaf patterns; magenta keying bleeds into fronds. What worked: 48 x 48, `--background "bright cyan"`, negative "pink, purple, magenta, pattern, leaves filling the frame" (about 1 in 2 usable).
- Tall 24 x 48 reeds often fill the frame with stems. Best: "a small clump of bent marsh reeds leaning to one side with three cattails" and "a small clump of marsh reeds growing from a little mound of dark mud".
- Stones are easy: "one large rounded mossy boulder with lichen spots", "two grey river stones side by side", "one flat grey stone slab" (about 1 in 2 usable).
- "Seen from above, a flat patch" decals (leaves, moss, needles) came out as square tiles.

## Gotchas

- Edit geometry, then re-run the bake; `tests/water_smoke.gd` fails on a stale hash.
- A diagonal crossing of a trail column touches three cells. Cross trails square-on (the east channel bends to cross x = 32 within row 7).
- Rapidly alternating per-point noise on the pond outline makes a serrated edge; the in-or-out wave has to be slow along the perimeter.
- Per-bank wobble at short wavelengths reads as a snake. Bank noise is fbm at about 55 px wavelength.

## Still open

- Bank art done 2026-11-30 (95 spots, all unique). The old pond bank tile props (`POND_BANK_PROPS`) can go once Kevin has seen the new shore in game.
- The old pond bank tile props (`POND_BANK_PROPS`) stay until that art exists.
- The forest floor item will replace the grass the thin wet bank now fades into.
