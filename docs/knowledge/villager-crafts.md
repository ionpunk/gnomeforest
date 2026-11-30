# Villager crafts (2026-11-30)

Three villagers have a personal craft: an action only they are offered, with a saved count that the model reads as context. They fill rows of the goal draft table that were waiting on a new action ([goal-ledger.md](goal-ledger.md)).

| Villager | Action | Place | Count | End | Ledger goal |
|---|---|---|---|---|---|
| Wren | `stitch_quilt` (40 min) | her home | `quilt_squares` | 11 squares (one per villager plus the blank square from her secret) | `wren.stitch_a_square` |
| Alder | `write_story` (30 min) | his home | `story_pages` | none | `alder.write_a_story` |
| Pebble | `find_stone` (25 min) | the fern trail | `warm_stones` | none | `pebble.find_warm_stone` |

- Code: `VILLAGER_CRAFTS` and `craft_count()` in `world.gd`; `_can_do` allows a craft for its owner while hunger is under 65 and the craft is not finished. No time-of-day gate (schedules were removed on purpose). Arrival within 48 px of the place adds one, records an event ("Wren stitched square 3 of the Quilt of the Year.") and adds tending contentment. Elsewhere nothing is made.
- Context: the owner's perception entry carries `craft {name, progress, finished}`; the thought prompt keeps it in both prompt forms, and the chooser's state paragraph adds "Own craft: <name>, <progress>.". The goal context has the fact `craft.unfinished`.
- Saves: `villager_crafts` in the world save, keyed by the count name; unknown keys are dropped and the quilt clamps to 11.
- Not done: the quilt is not drawn anywhere yet (the Quilt of the Year frame in VILLAGE-PLAN.md is placeholder art), and Pebble's stones are a count, not inventory items. Alder's story pages have no text; if the model should write them, that is a design call for Kevin.
- Test: `tests/villager_crafts_smoke.gd`.
