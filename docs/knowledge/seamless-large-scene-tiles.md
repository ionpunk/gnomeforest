# Seamless tiles for large water scenes

Recorded 2026-11-28 for TODO #137 (river, pond, village brook) and the #218 brainstorm. Desk research only: no generation was run, nothing downloaded.

## Problem

Four spritegen batches (SDXL + Pixel Art XL, GTX 1080 8 GB) gave whole scenes or islands. A diffusion model cannot be told "fill this exact mask", and `spritegen` only returns one isolated subject on a flat background. The art has to follow an existing mask, blend softly into grass, stay pixel-native, and include flowing water.

## How water is drawn now

- The pond is one `Sprite2D` (`scripts/glade_pond.gd`, art 290 x 204 px at world 689,-42). Its mask is a 24-point polygon in pixels, and `contains_water()` is the source of truth for fish, minimap and saves.
- `texture()` rasterises the polygon, then paints depth bands (deep, mid, shallow) with a Chebyshev-style `_edge_near` test, sparse ripple lines, a hard 4 to 6 px bank ring (two colours, `(x + y*2) % 7`) and procedural lily pads. Everything is code, with a fixed palette.
- The bank ring is the weak point: it ends in a hard edge against the grass, which is what "soft grass-to-shore blending" must fix.
- The brook is a 1-tile-wide `TileMapLayer` route (`BROOK`, `_village_brook_route()`) painted with a 16-state connection atlas (`atlas row 2`, bit per N/E/S/W). Grass is per-cell random from atlas row 0, and region ground textures (`_deep_forest_ground_image()`) already blend two atlas layers per 2 px cluster with a noise weight, so mask-driven pixel blending is an established pattern here.
- ADR-003 ends its sprite rules with "Author terrain transitions through the game's existing tools", so code-authored terrain art is already the intended route. The no-quantize, no-redraw rules govern generated sprites, not terrain drawn by the game.

## Options compared

Scale: fit to mask, seam quality, pixel consistency, effort, GPU on the 1080, licence, flowing water.

### 1. Mask-driven procedural renderer (extend `glade_pond.gd`)

- **Idea:** keep the water mask authoritative (pixel bitmap for pond and river, cells for the brook). Compute a distance field from it, then draw depth bands, a foam or bank band, and a grass blend where the blend samples the real grass atlas pixels using a 4x4 Bayer or noise-thresholded dither on the distance value. Snap everything to the 1 px grid, use only existing palette colours plus two or three new bank tones.
- **Fit:** exact by construction, any shape, including a rapids section that widens into the pond and a 1-tile exit channel. **Seams:** none, one continuous raster, or per-tile slices of it. **Consistency:** highest, same palette and same grass pixels. **Effort:** low to medium, with the structure already in `glade_pond.gd`. **GPU:** none. **Licence:** ours.
- **Flowing water:** yes. Either bake 3 to 4 frames of flow-aligned streaks and cycle them, or use a small CanvasItem shader that scrolls a streak texture along a flow-direction map and quantises to whole pixels. Godot Shaders hosts pixel-water and foam-edge examples to crib from ([Pixel Art Water](https://godotshaders.com/shader/pixel-art-water/), [Foam Edge Water](https://godotshaders.com/shader/foam-edge-water-shader/)). Their licences vary by author, so read each before copying code.
- **Risk:** it can look too clean or geometric. Mitigate with noise-warped bands and hand-tuned colours, and judge it at 1x.

### 2. Autotile set (Godot terrain, 47 blob or 16 tile)

- **Idea:** a TileSet with terrain peering bits (grass, water). Godot's "Match Corners and Sides" uses only 47 neighbour combinations ([Godot forum on the mode](https://forum.godotengine.org/t/godot-tilemap-terrains/125110), [Godot 4.2 TileSet docs](https://docs.godotengine.org/en/4.2/classes/class_tileset.html)). Wiring peering bits by hand is tedious, and tools exist to do it: [Blobsmith](https://blobsmith.itch.io/blobsmith) (paid), [Blobsmith Autotile Wirer](https://www.godotengine.org/asset-library/asset/5343) and [template generator](https://ziva.sh/tools/autotile-template-generator).
- **Fit:** only to the 32 px grid, so the polygon pond would need re-expressing as cells, and the soft blend is limited to what fits in one tile. A reported limit is that a 2-wide strip of one terrain is impossible in corner modes ([godot#87929](https://github.com/godotengine/godot/issues/87929)); a 1-tile channel is a different case but needs the full 47 to carry 1-wide connectors. **Seams:** clean if the 47 tiles were authored as a set; generated tiles will not match each other. **Effort:** 47 tiles of art per terrain pair, plus rewriting how the mask is stored.
- **Variants:** the dual-grid trick draws on a half-offset grid and needs 15 tiles instead of 47 ([TileMapDual](https://github.com/pablogila/TileMapDual), MIT, Godot version not stated on its page); [terrain-autotiler](https://github.com/dandeliondino/terrain-autotiler) (MIT, archived April 2024) and [Better Terrain](https://github.com/Portponky/better-terrain) (Unlicense, Godot 4.3 listing) replace Godot's matching. None was checked against Godot 4.7.
- **GPU:** none for the code, but the tile art itself is the problem: no tool here produces 47 matching edge tiles from SDXL (see 5). **Flow:** animated tiles are possible (Godot supports animated atlas tiles) but triple the art.

### 3. Shader blend from the mask (runtime)

- Like option 1 but computed on the GPU each frame from a mask texture. Good for animated flow and foam, and pixel snapping is doable by sampling at floor(uv * size). Weaker at the static bank and grass dither, which is easier to bake and inspect as a PNG. Treat it as the animation layer on top of option 1, not a replacement. No licence or GPU concern beyond the player's own.

### 4. Seamless swatch from SDXL (tiling), used as fill

- **Idea:** generate a repeating water, foam, bank or riverbed texture, reduce it with nearest-neighbour, and let the mask clip it. Circular-padding tiling works on convolutional U-Nets such as SDXL (not DiT models), via nodes like [ComfyUI-seamless-tiling](https://deepwiki.com/spinagon/ComfyUI-seamless-tiling) (independent X/Y, with an offset-image seam check) and the [tiled_ksampler](https://www.runcomfy.com/comfyui-nodes/tiled_ksampler) Asymmetric KSampler plus Circular VAE Decode (about two years stale per comfy.icu). Both are custom nodes, so **installing one is a download that needs Kevin's OK**.
- **No-download alternative:** core ComfyUI nodes can do the old offset trick: generate, roll the image by half its size, inpaint the cross-shaped seam with `VAEEncodeForInpaint`, roll back. Slower to set up, uncertain quality; unverified here.
- **Fit:** none by itself (it fills an area, and the mask does the fitting). **Seams:** good if circular padding is used, and the roll test will show any left. **Consistency:** medium. Pixel Art XL at 512 px reduced 8x to 64 px was the established path for sprites, but flat water texture may come out noisy or off-palette. AGENTS.md forbids enlarging and ADR-003 forbids quantising generated *sprites*, so using a swatch only as input colour and texture inside code-drawn terrain needs Kevin's ruling. **GPU:** about 65 s per 768 px render per ADR-003, fine at 512. **Flow:** no. A static swatch can be scrolled by the shader, which reads as a conveyor belt unless streaks are directional.
- **Real use:** provides texture richness that code-only bands lack, not shape.

### 5. Mask-conditioned generation (ControlNet or inpainting)

- Inpainting edge tiles against a mask is what the research literature does: [Content-aware tile generation by exterior boundary inpainting](https://arxiv.org/abs/2409.14184) (Sartor and Peers, SIGGRAPH Asia 2024, photographic textures, Dual Wang tiles) and ControlMat's masked-border regeneration ([paper](https://arxiv.org/pdf/2309.01700)). Both target photographic resolution, not 32 px pixel art.
- On SDXL it needs ControlNet and inpaint models (downloads), runs at about 65 s or more per candidate on the 1080, gives different pixel styles per tile, and cannot guarantee edge-exact matches of a 47-tile set. **Verdict: reject for now** (high effort, unreliable seams, off-style). A retry would be justified only if the procedural look from option 1 is rejected and a pixel-art specific tile model is available.

### 6. Generate large, then reduce

- Allowed in principle (reduce, never enlarge). It fixes none of the core problems: the model still draws a scene, not a mask fit. It helps only as the reduction step of option 4.

### 7. Commercial tools (Kevin's call, nothing downloaded)

- **[Tilesetter](https://www.tilesetter.org):** builds a full autotile set from a base tile, exports to Godot tilemaps; the page lists a $12.99 full version and a Lite tier; licence terms not stated. Hand-authored input art needed, no AI. Helps option 2 only.
- **Sprite Fusion:** free browser tilemap editor, paid credit AI generator in development ([Phaser news, Aug 2026](https://phaser.io/news/2026/08/sprite-fusion-tilemap-editor-phaser): $9, $19, $49 monthly). Cloud, so credits and upload of project art.
- **[Retro Diffusion](https://astropulse.itch.io/retrodiffusion):** Aseprite extension $65 (Lite $20), local, has a Tiling modifier for seamless textures, the author states you own the output. A separate cloud site and API charge per generation. Needs a purchase and a model download, and the author's hardware advice (RTX 3060 12 GB, 2080 suitable) suggests a 1080 is marginal. It would make seamless swatches (option 4), not mask-fit shapes. Not judged against our Pixel Art XL baseline.
- **PixelLab:** not researched in this pass.

## Ranking

1. **Option 1 (procedural mask renderer), with option 3 as the animation layer.** It is the only route that fits an arbitrary mask exactly, blends into the actual grass pixels, keeps the palette, costs nothing in GPU and covers rapids, a pond and a 1-tile channel with one code path. It also keeps the water mask, fish habitat, minimap and saves untouched, because the mask stays the source and the art is derived.
2. **Option 4 as a later texture upgrade,** only if option 1 looks too flat and Kevin accepts generated swatches as fill input. Start with the no-download roll-and-inpaint method before asking to install a tiling node.

Autotile (option 2) is the fallback if Kevin wants hand-painted shore art: author 16 dual-grid tiles by hand rather than 47.

## First experiment (code only, no GPU, no project edits to the game)

1. In `.development/`, write a headless Godot script that builds one test mask at game scale: a river 6 tiles wide entering from the top (x about 20 to 26), widening into the existing pond polygon, leaving as a 1-tile (32 px) channel to the east edge. About 640 x 512 px.
2. Render these at 1x to PNG: (a) the water body using the existing depth-band code; (b) a shore band 8 to 10 px wide where each pixel takes grass from `glade_terrain.png` row 0 columns 0 to 3 or the bank tone, chosen by `distance + bayer4x4 + low-frequency noise`; (c) a rapids zone with flow-aligned 1 to 2 px streaks, foam at pixels where the distance to the mask edge is under 3, in 3 phase-shifted frames.
3. Lay the output on the real grass at 1x and 2x (viewing only) beside the current pond. Check: no hard bank edge, channel stays readable at 1 tile wide, frames loop, no straight bands.
4. If good, move the code into `glade_pond.gd` or a new water module, drive the river mask from `contains_water()`, and replace the brook cell route near the pond.

Optional second step (needs the GPU and Kevin's go-ahead): a 512 x 512 water swatch with the roll-and-inpaint seam fix, reduced to 64 x 64, shown tiled 3 x 3 with its seam cross, 8 candidates.

## Kevin must decide

1. Is code-drawn terrain with a fixed palette acceptable for the pond, river and brook, instead of generated art? (ADR-003 suggests yes.)
2. Are generated swatches acceptable as fill input inside that code, or must all terrain pixels be code-authored or hand-authored?
3. Should the pond outline be changed, or must the existing polygon, fish habitat and minimap stay exactly as they are? It affects how freely the river can be re-cut.
4. Animation style for rapids: baked 3 to 4 frame cycle or a shader, and how lively it should be.
5. May I download a ComfyUI tiling node or a Godot terrain plugin, and does he want any paid tool (Tilesetter, Retro Diffusion)? Default answer assumed: no.

## Kevin's answers (2026-11-28)

1. The overall approach gets its own focused session with Kevin before anything is built.
2. Generated swatches as fill: yes.
3. The pond outline may change, to be more organic and thematic (fish habitat, minimap and saves must follow the new mask).
4. Rapids: baked frame cycles, not a shader (recommended in chat and accepted as the default): pixel-snapped frames match the rest of the art, are deterministic for headless tests, and cost nothing at runtime. Suggested liveliness: rapids 4 frames at about 8 fps with bright foam streaks; pond a slow 2 to 3 frame shimmer at about 3 fps; the exit channel and brook in between.
5. Downloads are fine; licences do not block anything now, but every downloaded asset, model or tool is recorded in [THIRD-PARTY.md](../THIRD-PARTY.md), since commercial use later could mean redrawing or paying.


## Decision (Kevin, 2026-11-28)

Option 1 (mask-driven procedural renderer), with generated swatches as fill and baked frame cycles for flow. The current pond art is off-theme and is to be restyled, not tuned. Target look: dark forest pond, visible bank with mossy roots along most of the edge and some grass-to-water stretches, large scale, reeds, lilies, rapids foam, night fireflies, plus dragonflies. Prototype one section first and judge at 1x.

Revision the same night: no grass at the water's edge (deep forest: moss, ferns, roots, stones, leaf litter). Inspiration image `docs/concept/inspiration/deep_forest_pond.webp` sets the mood for the whole game; use it as the palette guide but a step lighter. River runs a long way across the map; growing the map and moving homesteads outward is approved.

## Prototype (2026-11-30)

`tools/pond_prototype/render_pond_section.gd` (run headless with `-s`) renders one 480 x 320 section at 1x to `.development/pond-prototype/` (copy for review in `docs/concept/prototypes/`). Method: a lobed mask from angle-varying radius plus value noise; chamfer distance transforms inside and outside; water bands by distance with 4x4 Bayer dither and noise-warped thresholds; sparse horizontal ripple glints only past the shallows; three shore stretches chosen by angle (mossy roots, fern and stone, leaf litter meeting the water directly); roots as quadratic curves with highlight, moss backs, a 1 px land outline and a dark wet underside where they dip in; stones as shaded ellipses with moss caps; fern clumps as curved spines; reeds and cattails; notched lily pads clustered by noise; forest floor of dark soil with dithered moss and litter patches (no grass). Lessons: large-scale fbm floor patches read as camouflage blobs, so the floor uses finer noise with dithered edges; radial roots read as a comb, so roots slant along the bank before dipping in; ripple glints must be rare or the water looks rained on. Not judged by Kevin yet.
