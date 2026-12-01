# Villager crafts (2026-11-30)

All ten villagers have a personal craft (Posy and Tobias added later on 2026-11-30, then Grum, Fen, Hazel, Marigold and Juni from their bios, approved by Kevin): an action only they are offered, with a saved count that the model reads as context. They fill rows of the goal draft table that were waiting on a new action ([goal-ledger.md](goal-ledger.md)).

| Villager | Action | Place | Count | End | Ledger goal |
|---|---|---|---|---|---|
| Wren | `stitch_quilt` (40 min) | her home | `quilt_squares` | 11 squares (one per villager plus the blank square from her secret) | `wren.stitch_a_square` |
| Alder | `write_story` (30 min) | his home | `story_pages` | none | `alder.write_a_story` |
| Pebble | `find_stone` (25 min) | the fern trail | `warm_stones` | none | `pebble.find_warm_stone` |
| Posy | `tend_winter_flower` (25 min, winter only) | the Burrowes garden | `winter_flower` | 6 tendings, then it blooms | `posy.plant_a_winter_flower` |
| Tobias | `mend_punt` (35 min) | the old ferry dock (new landmark `ferry_dock`) | `punt_planks` | 8 planks, then it floats | `tobias.mend_the_punt` |
| Grum | `sort_samples` (30 min) | his home | `sample_stones` | none | `grum.label_sample_stones` |
| Fen | `tally_frogs` (25 min) | the brook | `frog_tally` | none | `fen.keep_the_frog_tally` |
| Hazel | `write_down_story` (35 min) | her home | `stories_written` | none | `hazel.write_down_a_story` |
| Marigold | `dry_remedy` (30 min) | her home | `remedies` | none | `marigold.make_a_remedy` |
| Juni | `sew_doll_clothes` (30 min) | her home | `doll_outfits` | none | `juni.sew_for_the_doll` |

- Code: `VILLAGER_CRAFTS` and `craft_count()` in `world.gd`; `_can_do` allows a craft for its owner while hunger is under 65 and the craft is not finished. No time-of-day gate (schedules were removed on purpose). Arrival within 48 px of the place adds one, records an event ("Wren stitched square 3 of the Quilt of the Year.") and adds tending contentment. Elsewhere nothing is made.
- Context: the owner's perception entry carries `craft {name, progress, finished}`; the thought prompt keeps it in both prompt forms, and the chooser's state paragraph adds "Own craft: <name>, <progress>.". The goal context has the fact `craft.unfinished`.
- A craft may name `seasons` (Posy's flower: winter only) and a `finish` event recorded when the count reaches its end.
- Saves: `villager_crafts` in the world save, keyed by the count name; unknown keys are dropped and the quilt clamps to 11.
- Not done: the quilt is not drawn anywhere yet (the Quilt of the Year frame in VILLAGE-PLAN.md is placeholder art), and Pebble's stones are a count, not inventory items. Alder's story pages have no text; if the model should write them, that is a design call for Kevin.
- Test: `tests/villager_crafts_smoke.gd`, `tests/more_crafts_smoke.gd`.

## Talking with a named villager (2026-11-30)

Kevin's call: one option per person, so the fast chooser can pick who. `ACTIONS` has `talk_<id>` for all ten villagers ("Talking with Wren", place `villager`, 20 min).

- Offered (`_talk_offers`): only to villagers, only for villagers they already know (bond > 0), awake, not away on a wanderlust trip, while hunger is under 70; at most `TALK_OFFER_LIMIT` (3), closest bond first, then nearest. `_can_do` accepts any such peer, so a chooser or model pick outside the three is still valid.
- The route goes to where the other villager stands when chosen. On arrival they must still be within 48 px and awake, else "had moved on". A meeting eases both villagers' social need, adds contentment, grows the bond by one and records "<A> talked with <B>." Nothing is said for them: the thought writer may mention it.
- Hazel's want (hear every villager's true story once): `talked_with` (saved) records whom each villager has talked with; the first talk with someone records "Hazel heard <Name>'s story, the true one (n of 9)." Her perception carries `true_stories {heard, of, not_yet_heard}`, passed to the thought prompt and the chooser ("True stories heard: n of 9; not yet: ...").
- Juni's want (say something that makes her mother laugh) is left to the model: `talk_wren` is offered to Juni, and nothing decides how it goes.
- Not done: ledger goals that step through a talk (the ledger has no per-person step), animals in talk options, a talk sound.
- Test: `tests/talk_action_smoke.gd`.

- A villager with four personal goals (Grum) does not always show all of them: the shortlist keeps at most three per category, ranked by need, time and traits.

## Hand lanterns (Kevin 2026-11-30)

`hand_lantern` is an inventory item (`resources/items/hand_lantern.tres`, max 2; its art is 16 x 16 like every carryable item). Tobias alone has `make_hand_lantern` (at his home, routed like a home craft through `_habitat_target`), offered while he can carry another and someone still needs one (`_hand_lantern_wanted`: he has none, or a villager has none). He keeps one; when he talks with a villager who has none (either side starts the talk), `_arrive_talk` hands over a spare (`_hand_over_lantern`). `lantern_lit_for(actor)` is true for a carrier who is awake while darkness is at least 0.35: the resident shows a warm `PointLight2D` (`set_lantern_light`), `NeedsTraits.advance_felt(..., lantern)` stops night-away unease from rising, and `night_walk` (to the fern trail, eases boredom) is offered only then. Test: `hand_lantern_smoke`. Awake carriers show the lantern sprite at their side (`GladeResident.set_carrying_lantern`, `UniqueArt.item_texture("hand_lantern")` from `art/items/hand_lantern/`; right-click a carried lantern to switch every carrier's look): 9 px to the side they face, 6 px up from the origin, behind the body when facing up, with the lantern light on it.
