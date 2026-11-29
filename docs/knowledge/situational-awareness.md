# Situational awareness

What a resident "sees" when the model writes their thought. Code: `scripts/situational_awareness.gd` (summary logic) and the `_awareness_*` sources in `scripts/world.gd`. Verified by `tests/situational_awareness_smoke.gd` and `tests/context_facts_smoke.gd`.

## What the model receives

`world_context.surroundings` is a short summary of the eight tiles around the resident, about 200â€“330 characters:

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
- **Trees count once.** Forest trees are 2Ã—2 tile stamps; only the top-left tile is a sighting.

## More context facts (summary extras)

Besides `density` and `close_by`, `surroundings` can carry these keys. Each is left out when nothing is true. All come from state the world already tracks, and none writes text for the model: they only restate it.

| Key | Source (`world.gd`) | Example |
| --- | --- | --- |
| `neighbours` (max 3, within 8 tiles) | `_awareness_neighbours`, kind `neighbours`; the resident's own `id` is dropped | `Bramble (foraging for berries)`, `west, close` |
| `recent_signs` (max 2, within 8 tiles, last 90 minutes) | `_awareness_recent_signs`, from `resident_trace_ledger`; others' traces only | `Pip foraged berries (20 minutes ago)` |
| `sky_change` (last 120 minutes) | `_observe_weather_change` / `_sky_change_text`; saved as `weather_seen` and `weather_changed` | `gentle drizzle began a little while ago` |
| ripe food in `close_by` | `_awareness_food` now states the stock | `berry patch (3 ripe)`, `clover bank (4 ready)` |
| ripe crops in `close_by` | `_awareness_garden`, from `garden_lifecycle.beds` | `garden (2 carrot ripe)` |

- **Sections.** A `KINDS` entry with `section` and `reach` (tiles) is listed in its own list instead of `close_by`, with its cap in `SituationalAwareness.SECTIONS`. Distances past three tiles read "farther off".
- **Budget.** A typical summary grew from about 430 to 780 characters with every list full (the worst case across the cast); the smoke test enforced 900 until 2026-11-29, when daytime dragonflies added one density entry and the worst case reached about 905, so it now enforces 1000. Keep new lists capped.
- **Weather change.** The cycle is per day, so natural changes happen at midnight; dev-tools switches also count. The first observation after a fresh start or an old save only records the weather, so no change is claimed. Changes older than two hours drop out of the context.
- **Not added on purpose.** What a resident carries is already in `inventory` (names and quantities), and loose items are in `movable_items`; a third copy would only duplicate them. Event memories stay in `recent_events`.
- **Brain.** `GladeBrain.SYSTEM` explains the keys, `SituationalAwareness.facts` feeds them to `notice_this_time`, and the compact local mode keeps `surroundings` when any key has content (`SituationalAwareness.is_blank`).

Tests: `tests/context_facts_smoke.gd` (appears when true, absent when not, save round trip, budget).
