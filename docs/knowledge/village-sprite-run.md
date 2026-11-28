# Village sprite run: timings and style proof

Style-proof batch, 2026-11-28, GTX 1080, spritegen defaults (SDXL + Pixel Art XL, 16 steps, 768-ish render canvas).

| item | size | 8 candidates | per candidate |
| --- | --- | --- | --- |
| house_ashbark | 96x96 | 529 s (includes ComfyUI cold start) | ~66 s, warm ~45 s |
| house_burrowes | 96x96 | 350 s | ~44 s |
| rabbit_burrow | 32x32 | 337 s | ~42 s |

Time is nearly size-independent (~42-45 s per candidate warm), so budget ~6 min per item.
**Estimate for ~150 prop items: ~15 h of GPU time** (plus ~11 animal sheets via tools/animal_sheets, separate cost). Two refined batches for hard items add to that.

## Style fit
Pixel Art XL output at 96x96 matches `forest_props.png` palette and outline density; houses read at 1x. Roughly half of candidates are unusable: several buildings or a sheet in one frame, a lamp post attached, or cream background not keyed (visible cream box). Expect 1-3 usable of 8. Prompts that name one building plus "one complete isolated building with margin" work best; for 32x32 items, "ring" and "sheet" outputs are common, so specify "single mound".
Chosen finals are in `art/village/` with seeds in `art/village/PICKS.md`.
