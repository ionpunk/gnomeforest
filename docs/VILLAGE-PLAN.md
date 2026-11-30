# Village and living-world plan: Lanternfold, homesteads, animal habitats

**Status:** approved as written by Kevin 2026-11-28; nothing is built yet. The open questions at the end are answered by approval of the suggested defaults (Lanternfold in the east, residents squirrel, deer doe and otter, no interiors first pass, full scope). Coordinates are first-pass tile cells (32 px tiles, world bounds x -16..55, y -13..28) and get tuned when props are placed. Cast and backstories: [characters.md](characters.md). Sprite tooling: [FOREST-SPRITES.md](FOREST-SPRITES.md), [SpriteGenerator](../SpriteGenerator/README.md), [animal sheets](knowledge/animal-sheet-research.md), [biped sheets](knowledge/biped-sheet-method.md).

## Goal

The glade has one hut, a garden and scenery. Ten villagers (6 adults, 4 children) and a bigger animal cast are coming. Each needs a home, a place to work or forage, and things lying around that show they live there. This plan gives the world a populated east side (**Lanternfold**), richer habitats for animals, and a sprite list the art session can run without further design questions.

Constraint from the brief: places and props only *offer* things for residents to do. Inference chooses, the world validates. No authored daily routines or fallback behaviour. Work stations become goal-ledger entries ([PLAN.md](PLAN.md)), not schedules.

## Map: where everything goes

Existing: Himp's glade (x 1..10, y 0..9), pond (21..30, -2..5), Rocky Ridge + mine (26..38, -12..-3), Fernlight Grove (37..55, -12..-2), Moonlit Clearing (20..35, 16..27), marsh (12..21, 8..16), Flower Opening (4..15, 9..15), Berry Thicket SW, Mushroom Hollow NW, Deep forest W, Birch grove N.

Free land: the whole east middle (x 33..55, y -1..15) and the south-centre (x -4..19, y 16..28). The plan uses both.

```
          x: 33        40        47     55
 y -2   ... Rocky Ridge / mine track ... Fernlight Grove
 y  1   [ASHBARK  ][QUILL   ][UNDERHILL ][MOSSBACK]
 y  4   [ house   ][ house  ][ house    ][ hut+dock]
 y  5   ===== north lane ===========================
 y  7   ~~~~~~~ brook (one tile, from pond to map edge) ~~~~>
 y  9   ===== south lane ===========================
 y 10   [BURROWES ][ COMMONS GREEN   ][COBBLESTITCH]
 y 14   [physic gdn][well, school,play][ dye yard    ]
 y 16   trail south to Moonlit Clearing

 South-centre (x -4..19, y 17..28): Dewmeadow (deer)
```

**Lanternfold** sits on the brook east of the pond, one tile of water crossed by a plank bridge at (43, 7). A brook-side trail runs from the pond (31, 3) to the village west gate (33, 5), so Himp's glade connects to it. A ridge-stone paved lane (Grum's work, tying to the existing ridge-stone path project) runs the length of each bank. A second trail climbs from the south gate (36, 15) to the Moonlit Clearing.

### Homesteads (family, house, yard, workplace)

| Family | Who | Home cell | Workplace | Yard and signature objects |
| --- | --- | --- | --- | --- |
| **Ashbark** | Grum, Pebble | (35, 2) | Ridge mine (existing, 30,-9) plus village stone yard (37..39, 4..5) | ore cart, slab stack, grindstone, tool rack. Pebble's stone shelf and cairn. A ridge-stone lane runs to the mine track at (33, -1) |
| **Quill** | Alder, Fen | (40, 2) | Post office (43, 3), faces the north lane | letterbox, sorting table, pigeon loft, notice board. Fen's stick fort in the hedge behind |
| **Underhill** | Hazel | (47, 2) | Story circle (50, 4): ring of stump seats, the "village meeting stump" | rocking chair on porch, pinecone bowl (Tobias's gift), bird feeder |
| **Mossback** | Tobias | (53, 3) at the east edge | Ferry landing (53, 7) and punt | net rack, crates, mooring posts, knot board, bench. The existing far-bank lookout stays his afternoon spot |
| **Burrowes** | Marigold, Posy | (35, 10) | Physic garden (35..40, 12..15), drying shed | herb beds, flower beds, rain barrel, skep hives, cold frame, potting bench, scarecrow, compost. Posy's little plot |
| **Cobblestitch** | Wren, Juni | (48, 10) | Tailor shop front on the green, dye yard (49..52, 12..14) | clothesline with patchwork, three dye vats, spinning wheel, mannequin, the outdoor Quilt of the Year frame, cat bed (Scratchy sleeps on the fabric pile) |

Himp stays in the glade. Hazel is the mother of Marigold and Wren and lives between them across the brook. The Quilt of the Year frame is a visible progress object with a blank square (a hook for the "villager not yet met").

### The commons (shared, x 41..46, y 9..14)

Well, notice board, two market stalls (trade with the glade), bakehouse with oven, woodshed, water trough, three jar-lantern posts, a schoolroom stump with bell, a playground (branch swing, seesaw log, sandbox, hopscotch stones, hide-and-seek logs), the plank bridge at (43, 7), and signposts at each gate (glade, ridge, brook, moon clearing). A field-mouse hole at the well's foot is the village mouse's home.

### Glade enrichment (Himp's side)

Fire pit with log seats (a second social spot), woodshed beside the logs pile, rain barrel, clothesline, birdbath, stepping-stone path, hammock between two trees, a trader's hand cart parked at the east gate on Lanternfold market days, a small fishing dock at the pond. These go in the glade without changing Himp's hut, garden or navigation.

### Animal habitats

Existing residents get real homes (the "Reskin" rows in the sprite list). New species are placed so each has **home, food and a patrol or hunting route** that touches at least one neighbour.

| Animal | Status | Home | Foraging or hunting ground |
| --- | --- | --- | --- |
| Pip (rabbit) | existing | rabbit burrow at clover bank (3, 7) | clover bank; carrot raids at the garden are Pip's trouble |
| Bramble (hedgehog) | existing | leaf-pile den (2, 5) | beetle log nearby; windfall apples |
| Moss (frog) | existing | lily-pad hollow, marsh (18, 13) | marsh reeds, insect log |
| Scratchy (cat) | existing | birch shelter log (11, -5) | birch trail; visits Wren's fabric pile |
| Rowan (fox) | existing | thicket den (-12, 16) | berry thicket; follows Juni |
| Wolfy (wolf) | existing | ridge cave (32, -5) | ridge scree and **game trail** from ridge to Dewmeadow edge (tracks via the trace layer, no new sprite) |
| Owl | existing | snag roost (hollow tree), Deep forest (-8, 3) | dusk patrol over the glade and meadow |
| Fish | existing | pond | riffle where the brook leaves the pond (new riffle tile) |
| **Squirrel** | new | drey in the great oak, Deep forest (-10, 4) | acorn cache stump, hazel grove |
| **Deer (doe + fawn)** | new | lie-up thicket in **Dewmeadow** (6, 24) | meadow grass, salt-lick rock, spring pool |
| **Badger** | new | sett mound at Moonlit Clearing west edge (20, 21) | worm patch, mushroom ring |
| **Otter** | new | holt and mud slide on the pond north bank (24, -1) | brook riffle, fish; carries stones (Pebble's friend) |
| **Ducks** | new | reed-island nest in the pond (27, 2) | pond shallows |
| **Heron** | new | stilt perch at the marsh (16, 12) | marsh shallows; Moss's nemesis |
| **Field mouse** | new | mouse hole at the village well (44, 11) and one in the Flower Opening (8, 13) | village crumbs, seed meadow |
| **Woodpecker** | new | snag trunk in Fernlight Grove (45, -7) | dead snags; audible drumming |
| **Bees** | new, ambient only | wild hive in Flower Opening (10, 12), plus Marigold's skeps | flowers |

Who is an inference resident and who is ambient (like `ambient_wildlife.gd`) is Kevin's call (see Questions).

### Points of interest (depth for exploration)

Fairy ring, hollow trunk, ancient standing stone, a ruined stone footbridge, a bottle on the brook shore (Tobias's letter story), the redwood root-fall behind Lanternfold, a faint glowing seam in the ridge (Hazel's Singing Vein clue, rare), an old well in the deep forest.

## Placeholders, now

All items get a data row in `art/village/manifest.json`: `{id, size_px, footprint, anchor, group, sprite}`. While `sprite` is null (or the PNG is absent) the world draws a **coloured rectangle at the exact footprint with the id as a label**. Footprints and collision, navigation, y-sorting and daylight-cast registration are real from day one, so layout and pathing are final before art. Swapping art means dropping `art/village/<id>.png` in place and setting `sprite`. Colours by group: homes brown, family props orange, commons yellow, workplaces red, glade teal, animal homes green, animal sprites purple, scenery grey, ground tiles blue. Each placeholder stays listed in TODO.md until reskinned.

## Sprite list and criteria

### Common criteria (apply to every row unless the row says otherwise)

- Generate with `SpriteGenerator/spritegen.cmd` at the stated pixel size, 8 candidates, pick one. Never enlarge. Inspect at 1x on a contrast background. Raw and final stay in `.development/`.
- Top-down three-quarter view, matching `art/himp_mushroom_hut_interior.png` and `forest_props.png`. Flat uniform background colour that contrasts with the subject. One complete subject, margins, nothing clipped.
- **No baked cast shadow.** `daylight_cast_layer.gd` draws shadows.
- Windows on buildings are **flat single-colour panes** so an engine glow can mask them at night.
- Palette: muted woodland, one accent colour per family (see cast). Buildings made of roots, stumps, stone and thatch, in the Lanternfold look. Himp's mushroom hut is the only mushroom building.
- Sprite bottom edge sits at the footprint's bottom edge (feet/foundation), so y-sort anchors correctly.
- Variants are separate seeds of one prompt family, not recoloured copies.

### A. Gnome homes (6, 96x96, footprint 3x3, with one door tile at bottom centre)

| ID | Look |
| --- | --- |
| `house_ashbark` | squat stone-and-slate cottage built into a boulder, brass lamp by the door, chimney |
| `house_quill` | tall narrow root-house, teal shutters, window with a stack of letters |
| `house_underhill` | big hollow stump with round green door, very tall droopy dusty-rose roof, porch |
| `house_burrowes` | thatch-roof herb cottage, flower box, lavender trim, garlands of herbs |
| `house_cobblestitch` | patchwork-shingle cottage with awning and shop window, red polka-dot trim |
| `house_mossback` | 96x64, low plank hut on stilts at the water's edge, yellow rain-hat roof, dock lantern |

### B. Workplaces (sizes in px, footprint in tiles)

| ID | Size | Footprint | Criteria |
| --- | --- | --- | --- |
| `post_office` | 64x64 | 2x2 | counter window, red-and-teal letterbox on side, sign with a feather |
| `schoolroom_stump` | 64x64 | 2x2 | wide stump with bell, tiny benches inside rim |
| `bakehouse` | 64x64 | 2x2 | clay oven with chimney, bread rack |
| `market_stall` (2 variants) | 64x32 | 2x1 | striped awning, empty counter (items are separate) |
| `woodshed` | 64x32 | 2x1 | open lean-to with log stack |
| `physic_drying_shed` | 64x64 | 2x2 | herb bundles hanging, open front |
| `tailor_awning` | 64x32 | 2x1 | shop-front awning, sign with a needle |
| `mine_ore_cart` | 32x32 | 1x1 | wooden cart with grey ore |
| `ferry_dock` | 96x32 | 3x1 | planks over water, two mooring posts, edge tiles crisp |
| `ferry_punt` | 64x32 | 2x1 | flat-bottom boat with pole, empty |

### C. Family yard props (1x1 = 32x32 unless noted)

| Group | IDs (size) |
| --- | --- |
| Ashbark | `slab_stack` (64x32), `grindstone`, `pickaxe_rack`, `pebble_shelf` (32x32, shelf of stones), `pebble_cairn` |
| Quill | `letterbox`, `sorting_table` (64x32), `pigeon_loft` (32x64), `notice_board` (32x32), `stick_fort` (64x32, Fen) |
| Underhill | `story_stump_ring` (96x96, ring of 6 stump seats, centre clear), `rocking_chair`, `pinecone_bowl`, `bird_feeder` |
| Mossback | `net_rack` (64x32), `crate_stack`, `mooring_post`, `knot_board`, `lookout_bench` |
| Burrowes | `herb_bed` (64x32, 3 variants), `flower_bed` (64x32, 2 variants), `veg_bed` (64x32), `tea_shrub`, `rain_barrel`, `skep_hive` (2), `cold_frame` (64x32, glass lid), `potting_bench`, `scarecrow` (32x64), `compost_heap`, `posy_plot` (32x32) |
| Cobblestitch | `clothesline` (96x32, patchwork flapping, pole ends), `dye_vat` (3 colours), `spinning_wheel`, `mannequin`, `quilt_frame` (96x64, the Quilt of the Year, one blank square), `cat_bed_fabric_pile` |

### D. Commons and village furniture

`well` (64x64 2x2), `notice_board_commons`, `water_trough` (64x32), `jar_lantern_post` (32x64, 3 variants, glass jar flame, pale warm centre for glow overlay), `signpost` (4 variants: glade, ridge, brook, moon trail), `village_bridge` (32x96, plank, rail; runs north-south across the east-west brook, changed from 96x32), `playground_swing` (64x64 under a branch), `seesaw_log` (64x32), `sandbox`, `hopscotch_stones`, `hide_log` (64x32, hollow, for hide and seek), `fence_wood` (H, V, corner, gate; 32x32 each), `stone_wall` (H, V, corner), `lamplighter_ladder`, `hand_cart` (64x32).

### E. Glade enrichment

`fire_pit` (32x32, with 3 log seats 96x64 variant), `birdbath`, `hammock_pair` (96x64 between two trunks), `glade_clothesline` (96x32), `glade_rain_barrel`, `glade_woodshed` (64x32), `stepping_stones` (3 variants), `pond_dock` (64x32).

### F. Animal homes and foraging props

| ID | Size | Footprint | Criteria |
| --- | --- | --- | --- |
| `rabbit_burrow` | 32x32 | 1x1 | mound with dark hole, clover tufts |
| `hedgehog_leaf_den` | 32x32 | 1x1 | leaf pile with small opening |
| `frog_lily_hollow` | 64x32 | 2x1 | lily pads on water, mossy rock |
| `cat_log_hollow` | 64x32 | 2x1 | fallen birch log with dark opening, cushion of moss |
| `fox_thicket_den` | 64x64 | 2x2 | bramble arch over a dug hole |
| `wolf_ridge_cave` | 96x64 | 3x2 | rock overhang cave mouth, scree at foot |
| `owl_snag_roost` | 64x96 | 2x1 base | dead trunk with a round hollow high up (tree-height, fade when residents behind) |
| `squirrel_drey` | 64x96 | 2x1 base | big oak with leaf nest in a fork, `acorn_cache_stump` (32x32) beside it |
| `hazel_grove` | 96x64 | 3x2 | 3 hazel bushes with nuts, forage tile |
| `deer_lieup_thicket` | 96x64 | 3x2 | trampled grass ring inside a thicket |
| `salt_lick_rock` | 32x32 | 1x1 | pale mineral boulder |
| `spring_pool` | 64x64 | 2x2 | tiny pool, mossy edges, ripple frames not needed |
| `badger_sett` | 96x64 | 3x2 | earth mound with two holes, dug soil, roots overhead |
| `worm_patch` | 32x32 | 1x1 | loose dark soil |
| `mushroom_ring` | 64x64 | 2x2 | ring of small mushrooms, forage tile |
| `otter_holt` | 64x32 | 2x1 | root cave at the water's edge, mud slide (32x32, `otter_slide`) |
| `duck_nest_island` | 64x64 | 2x2 | reed island with nest, water edge soft |
| `heron_perch` | 32x64 | 1x1 | gnarled stump rising from marsh shallows |
| `mouse_hole` (2) | 32x32 | 1x1 | tiny arched hole at a wall or tuft |
| `woodpecker_snag` | 32x96 | 1x1 | dead trunk with drumming holes |
| `wild_hive` | 32x32 | 1x1 | combs in a hollow log |
| `insect_log` | 64x32 | 2x1 | rotted log with fungus (forage) |
| `riffle_tile` | 32x32 | 1x1 | shallow rippling water tile for brook outflow |

### G. New animal sprites (use the C1 animal-sheet tool, `tools/animal_sheets/`, not spritegen)

Each needs a **walk sheet** per [animal-sheet-research.md](knowledge/animal-sheet-research.md) (3D line guide into SDXL, mirrored right rows allowed) plus a **single idle/rest pose**, native 32x32 (heron 32x48).

`squirrel`, `deer_doe`, `deer_fawn`, `badger`, `otter`, `duck` (+ `duckling`, 16x16), `heron`, `field_mouse` (16x16), `woodpecker` (perched, 16x16). Criteria: same proportions language as `rabbit.png`/`fox`; one silhouette readable at 1x; no clothes; matte fur palette that does not match terrain.

### H. Gnome sprites (separate pipeline, listed for completeness)

10 cast walk sheets via `tools/biped_sheets/` (see [biped-sheet-method.md](knowledge/biped-sheet-method.md)). Not part of the prop run. Pending Kevin's picks.

### I. Scenery and points of interest

`fairy_ring` (64x64), `hollow_trunk` (64x64), `standing_stone` (32x64), `ruined_footbridge` (96x32), `brook_bottle` (16x16), `redwood_rootfall` (192x128, Lanternfold backdrop, tall, tree-height fade), `singing_vein_seam` (64x32, faint glow in rock), `old_well` (64x64, mossy), `fallen_log` (3 variants, 64x32), `boulder_mossy` (3 variants, 32x32 and 64x64), `reed_cluster` (3), `lily_pads` (3), `fern_patch` (3), `wildflower_patch` (4 colour families), `stump_small` (3).

### J. Ground tiles (32x32, seamless, 4 edge variants each where needed)

`paving_ridge_stone` (lane), `dirt_yard`, `plank_deck`, `gravel_bank`, `meadow_flowers`, `deep_meadow_grass`, `tilled_garden` (physic beds), `mud_bank`, `shore_edge_brook` (4 corners + 4 edges). Seamlessness needs a check: spritegen does not tile, so try it first, else author by hand or derive from existing `glade_terrain.png`. Record the result.

## Counts

About 150 prop sprites across A-F, I and J, plus 11 animal sheets (G) and 10 gnome sheets (H). At 8 candidates each this is roughly 1,200 prop candidates. Time per candidate on the GTX 1080 is not measured, so the first batch run should time itself and report an estimate before the rest.

## Order of work

1. **Manifest and placeholders in game** (this session): data file, coloured footprints, navigation, collision, new landmarks and routes, minimap region for Lanternfold. Tests: placement overlap, reachability from glade to every door, save compatibility.
2. **Houses and workplaces** (A, B) so each family has a visible home. First batch: `house_ashbark`, `house_burrowes`, one animal home, to prove the style fit before the rest.
3. **Family yards and commons** (C, D).
4. **Animal homes and new animal sheets** (F, G).
5. **Glade enrichment, scenery, ground** (E, I, J).
6. Wire residents to places: goal-ledger entries and awareness sources, only after the gnome residents exist.

## Questions for Kevin

1. Is Lanternfold in the east of this map (adjacent to the glade) acceptable, replacing the "half a day down the brook" idea in [characters.md](characters.md)?
2. Which new animals should be inference residents, and which ambient only? Suggested residents: squirrel, deer doe, otter. The rest ambient.
3. Interiors for the six homes (like Himp's)? Suggested: skip for the first pass.
4. All ten cast names and the Lanternfold setting approved?
5. Is 150-odd sprites right, or should a first pass be one family (Ashbark) plus Dewmeadow?


## Revision 2026-11-28: dispersed homesteads

Kevin wanted dispersed homesteads, not one solid village block. The map sections above describe the first block layout; the current layout is in `tools/build_village_manifest.py` (`docs/knowledge/village-layout.md` explains it). Each family has its own forest clearing with its workplace attached; the bakehouse sits with Burrowes, the school and playground with Underhill, the post office with Quill, the market stalls and tailor with Cobblestitch. A small crossing green (well, notice board, trough) is the only shared spot. Ashbark and Quill sit north of the old east trail, Mossback on the brook, the rest on the two banks. Sprite list and sizes are unchanged.

## Revision 2026-11-28 (second pass): spread across the map

The dispersed layout still read as one village in the east corner, so Kevin asked for the homesteads to be spread across the whole map. Ashbark is now north between the Birch grove and Rocky Ridge, Quill stays in Fernlight Grove, Underhill is south-east beyond the Moonlit Clearing, Burrowes south-west by Dewmeadow, and only Mossback and Cobblestitch share the brook with the crossing green. Details in [village-layout.md](knowledge/village-layout.md).

## Revision 2026-11-28 (third pass): the Rootfall commons, no village

Kevin decided there is no central village. The homesteads stay dispersed as in the second pass, and "Lanternfold" names the scattered families, not a place. The redwood root-fall (`redwood_rootfall` in section I, previously a backdrop behind the village) becomes the shared gathering place, the **Rootfall commons**: a stone terrace for socialising, seating, a rain shelter and jar-lanterns lit after dusk (keeping the lantern theme). The root-fall art is very large, gnarly and mossy, at a scale that shows how small the gnomes are and how big the forest is; it is generated at its final size and never enlarged. The small crossing green from the first revision remains a minor shared spot. The setting text in [characters.md](characters.md) is updated to match; the art, placement and goal-ledger entries for the commons are still open in TODO.md.
