# Situational awareness

What a resident "sees" when the model writes their thought. Code: `scripts/situational_awareness.gd` (summary logic) and the `_awareness_*` sources in `scripts/world.gd`. Verified by `tests/situational_awareness_smoke.gd`.

## What the model receives

`world_context.surroundings` is a short summary of the eight tiles around the resident, about 200–330 characters:

```json
{"radius_tiles": 8,
 "density": {"trees": "dense", "rocks": "few", "tall grass": "some", "water": "a little"},
 "close_by": [{"what": "tall grass patch", "where": "west, adjacent"}]}
```

- **density:** one word per kind of thing (none, few, some, many; trees run sparse to dense). Kinds with nothing nearby are omitted. At most 12 kinds, keeping the most present ones.
- **close_by:** up to five *notable* things within three tiles, nearest first, one entry per name, each with a compass direction and "adjacent" or "close".
- Individual trees, stumps and rocks are never listed. This replaced a 32-object list from GnomeWorld that grew with the scenery.

The same facts feed the per-resident `notice_this_time` hint that gives each thought something fresh to center on (`GladeBrain._thought_focus`).

## Adding a new kind of thing

1. Return it from a source: `world.register_awareness_source(&"fish", func() -> Array[Dictionary]: ...)` where each sighting is `{"kind": &"fish", "pos": Vector2 (world-local), "name"?: String, "state"?: String}`. Nothing else changes: the kind appears in `density` named after its id with the default none/few/some/many words.
2. Optionally tune it in `SituationalAwareness.KINDS`: `label`, `words`, `cuts` (counts where each next word starts), `notable` (list individual sightings close by), `density: false` (only list when close by), `hidden`.

## Gotchas

- **Tile art meaning is a table.** Scenery is stamped into tile layers, so `world.gd` maps atlas coordinates to kinds (`AWARENESS_TREE_COLUMNS`, `AWARENESS_SMALL_PROPS`, read from `art/forest_props.png` row 6). If those sprites move, update the table. Unlisted tiles still count, as generic "ground cover" or "plants".
- **Scanned once per request.** `perception()` gathers every sighting once (about 20 ms for the whole cast) and each resident filters it by distance. If scenery grows by orders of magnitude, index by cell instead.
- **Trees count once.** Forest trees are 2×2 tile stamps; only the top-left tile is a sighting.
