# Forest floor

Kevin asked on 2026-11-28 for forest floor everywhere instead of grass. He approved the code-drawn prototype on 2026-11-30.

`tools/forest_floor/bake_floor.gd` bakes `art/ground/forest_floor.png` at 1 px per world px, covering `WORLD_BOUNDS` (2304 × 1344). The base is code-drawn:
- dark soil with a slow warm/cool drift;
- moss and leaf-litter drifts from value noise, with Bayer-dithered edges and speckles;
- the palette and noise come from the prototype `render_floor_section.gd`.

Decals from `art/ground/floor_decals/<kind>/` are blended on top, with the prototype's density per 480 × 320 px:
- leaves, moss cushions, pine needles and pebbles are drawn in code by `tools/forest_floor/draw_decals.py`, 8 seeded variants each at 16 × 16;
- the twigs are generated, from spritegen batch `batch-htf83brr`.

The folder has a `.gdignore`: the decals are bake inputs only.

`GladeTerrain._add_forest_floor_ground` adds the texture as one Sprite2D (`ForestFloorGround`). It sits over the Grass layer and the region grounds, and under Trails.

The floor is transparent where Kevin kept other ground: the pasture, Dewmeadow and the Flower Opening keep their grass (tall-grass clearings), and Rocky Ridge keeps its stony ground. The boundary wanders up to 22 px either side of each area's rectangle on slow noise, with a 10 px dithered fade, so the edges are organic.

Rebake after changing an area, then run `godot --headless --path . --import`. The bake takes about 50 s. Test: `forest_floor_smoke`.

## Negative result: generated 16 × 16 decals (2026-11-30)

- What was tried: decals generated directly at 16 × 16 with spritegen (leaves, moss, needles, pebbles), on bright magenta and earlier on cream.
- What happened: they came out as square patches filling the frame, or the background colour bled into the subject (pink moss and pebbles, grey key rings around moss and needles). Only the 32 × 16 twigs came out clean.
- What was decided: Kevin chose code-drawn small decals.
- What would justify a retry: a generator that keeps tiny isolated objects clean, or rendering at 32 × 32 with a background colour far from both green and brown.

## Paths (Kevin 2026-11-30)

`tools/forest_floor/bake_paths.gd` bakes `art/ground/forest_paths.png` (about 6 s) from `GladeTerrain.path_routes()`, which lists every route as `[cells, minor]`:
- **Main routes:** the glade core trails, the east trail and bridge, the pond trail, and the lanes inside Lanternfold.
- **Minor routes:** every other region spur, plus the village-layout lanes outside Lanternfold.

How a route is drawn:
1. Its cell centres are rounded by three passes of Chaikin corner cutting.
2. It is given a slow sideways wander of up to 3 px, which eases to zero near the ends so routes still meet each other and their landmarks.
3. It is swept with a noise-varied half-width (8.5 px main, 4.5 px minor) into a distance field.

Main paths are packed earth with a frayed, dithered rim and an occasional pebble. Minor paths only partly cover the ground, densest along the middle, so they read as faint, worn lines.

The `Trails` tile layer stays as the logical route map (navigation, scenery placement, traces) but is hidden whenever the baked texture loads. Rebake after changing any route, then reimport. Checked in `forest_floor_smoke`.

