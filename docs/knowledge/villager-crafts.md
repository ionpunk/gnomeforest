# Villager crafts (2026-11-30)

All ten villagers have a personal craft (Posy and Tobias added later on 2026-11-30, then Grum, Fen, Hazel, Marigold and Juni from their bios, approved by Kevin): an action only they are offered, with a saved count that the model reads as context. They fill rows of the goal draft table that were waiting on a new action ([goal-ledger.md](goal-ledger.md)).

| Villager | Action | Place | Count | End | Ledger goal |
|---|---|---|---|---|---|
| Wren | `stitch_quilt` (40 min) | the quilt frame in the dye yard (`dye_yard`) | `quilt_squares` | 11 squares (one per villager plus the blank square from her secret) | `wren.stitch_a_square` |
| Alder | `write_story` (30 min) | his home | `story_pages` | none | `alder.write_a_story` |
| Pebble | `find_stone` (25 min) | the fern trail | `warm_stones` | none | `pebble.find_warm_stone` |
| Posy | `tend_winter_flower` (25 min, winter only) | the Burrowes garden | `winter_flower` | 6 tendings, then it blooms | `posy.plant_a_winter_flower` |
| Tobias | `mend_punt` (35 min) | the old ferry dock (new landmark `ferry_dock`) | `punt_planks` | 8 planks, then it floats | `tobias.mend_the_punt` |
| Grum | `sort_samples` (30 min) | his stone yard (`stone_yard`) | `sample_stones` | none | `grum.label_sample_stones` |
| Fen | `tally_frogs` (25 min) | the brook | `frog_tally` | none | `fen.keep_the_frog_tally` |
| Hazel | `write_down_story` (35 min) | the story ring (`story_ring`) | `stories_written` | none | `hazel.write_down_a_story` |
| Marigold | `dry_remedy` (30 min) | the drying shed (`physic_garden`) | `remedies` | none | `marigold.make_a_remedy` |
| Juni | `sew_doll_clothes` (30 min) | her home | `doll_outfits` | none | `juni.sew_for_the_doll` |

- **Workplaces (2026-12-01).** Four crafts moved out of the house to the yard their trade belongs to, using the manifest landmarks of each homestead (`stone_yard`, `physic_garden`, `story_ring`, `dye_yard`, now also in `World.LANDMARKS` and the thought names). A craft whose place is not `den` routes straight to its landmark; the ledger actions carry the same place. Alder, Juni and Tobias's lantern still work at home.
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

## Alder's post round (2026-12-01, overnight run)

Alder's bio: post-keeper who fears misdelivered post. Two actions only he is offered: `collect_post` (at the letter post; takes up to `POST_BAG_LIMIT` 4 unread notes addressed to other villagers, marking them `carried`) and `deliver_post` (routed through `_habitat_target` to the nearest addressee's door among the letters he carries; on arrival the letters for that door become `delivered`). A carried note cannot be read; a delivered one is read at the addressee's home (`_readable_note`, `_read_place`; `read` routes home), and the event says "read your note at home". Notes nobody collects stay readable at the post exactly as before, so the visitor flow is unchanged. Alder's context gets `post_round {waiting_at_post, in_bag, next_door}`. The flags live in the saved note dictionaries. The post-flag landmark shows only while a note still waits at the post (`_note_waiting_at_post`). Test: `post_round_smoke`.

## Underhill playground (2026-12-01, overnight run)

`play_playground` (30 min, landmark `playground` at the manifest's playground cell by the swing and sandbox) is in the four children's extra actions (`PLAYGROUND_CHILDREN`: Pebble, Fen, Posy, Juni), offered while awake, between 7 and 19 and with hunger under 60. Arrival eases boredom by 30 and adds a little contentment. A child who arrives while others are still playing there (within 64 px, `_check_playground_company`) plays with them: each pair's bond grows and everyone's loneliness eases ("Juni and Posy played together at the Underhill playground."); alone it is "played on the swing". No cooldown is saved. Test: `playground_smoke`.

## Story evenings (2026-12-01, overnight run)

Hazel (`STORYTELLER`) may `tell_story` (45 min) at the `story_ring` after dusk (darkness at least 0.35), once per night (`story_night`, saved, same noon-to-noon night as the commons lanterns). While she is on her way or telling it, every other awake gnome under 70 hunger is offered `hear_story` (40 min). A listener who arrives while she is still at the ring within her time (`_story_teller_at_ring`) grows their bond with her, eases loneliness (Hazel's a little too), loses some boredom and gains contentment; the event reads "Fen sat at the story ring and heard Hazel's story." Arriving after she left gives "Nobody was telling a story". The story itself is not written: the thought writer may say what it was about. Test: `story_evening_smoke`.

## Tobias poles the mended punt (2026-12-01, overnight run)

Tobias's want is "to cross the brook once more in a boat". Once `mend_punt` reaches its 8 planks he is offered `pole_the_punt` (40 min at the `ferry_dock`), by daylight 8 to 18, once a day (`last_punt_day`, saved). It gives him a large contentment gain and eases boredom. A gnome standing still within 64 px of the dock when he arrives rides along: their bond grows ("Tobias poled the old punt across the brook and back, with Hazel aboard."). The punt prop does not move yet. Test: `punt_crossing_smoke`.

## Bread for the commons (2026-12-01, overnight run)

Marigold and Posy (`BAKERS`; the bakehouse stands in the Burrowes yard) may `bake_bread` (45 min at the `bakehouse` landmark, 6 to 16, once a day for the oven, `last_bake_day` saved), which puts `LOAVES_PER_BAKE` 3 `loaf` items (`resources/items/loaf.tres`, stacks to 9) in the baker's pack. Any gnome carrying loaves may `share_bread` at the root-fall commons: the loaves move to `commons_bread {count, day}` (saved, at most 6). A gnome with hunger 40 or more may `eat_commons_bread` there (normal meal relief, `meals_eaten.loaf`). Loaves left at the commons go stale after 2 days (`commons_bread_count`). Loaves are not drawn on the terrace yet; the loaf item has no 16 x 16 sprite until spritegen runs. Test: `bread_smoke`.

## Neighbourly care (2026-12-01, overnight run)

- **Remedies.** Marigold (`HEALER`) is offered `bring_remedy` while her shelf (the `dry_remedy` count, `villager_crafts.remedies`) is not empty and some villager is cold or damp at 60 or more (`_remedy_patient_for`: the neediest one she can walk to). The route goes to where they stand when chosen (`remedy_patient`, not saved); arriving within 48 px uses one remedy, lowers their cold and damp by 40, adds contentment to both and grows the bond. The shelf count therefore goes down as well as up.
- **Sharing food in a talk.** `_arrive_talk` calls `_share_food`: if one of the two carries a loaf or a small winter kale and the other is hungry (50+) and hungrier than the giver, one is handed over and eaten on the spot ("Posy shared a loaf with Fen.").
- Test: `neighbour_care_smoke`.

## Tobias and the far-bank bloom (2026-12-01, overnight run)

Tobias's second want ("to see the far bank in full flood bloom"). `far_bank_in_bloom()` is true in Spring when the natural schedule (`WeatherCycle.weather_for_day`, ignoring a manual override) had a drizzle today or in the two days before. Then, by day 7 to 19 and once a day (`last_bloom_day`, saved), Tobias is offered `watch_bloom` (35 min at the far-bank `lookout`). The first time sets `bloom_seen` (saved) and records "Tobias saw the far bank in full flood bloom from the lookout, as he had hoped to once more."; later visits are ordinary events. No bloom is drawn on the far bank. Test: `far_bank_bloom_smoke`.

## Rowan at the window (2026-12-01, overnight run)

Juni's want ("for Rowan to come to the window"). Rowan the fox is offered `visit_window` (20 min at the `cobblestitch_door`) from 19 to 23, once a night (`window_night`, saved) while not hungry; it is allowed past the habitat action filter. Arriving within 48 px of the door, if Juni is at home (within 96 px), awake and standing still, she sees him: `window_seen` (saved) counts, she gains contentment, their bond grows, and the first time reads "Rowan came to the Cobblestitch window, and Juni was there to see him, as she had wished." Otherwise it is just Rowan nosing around. The fox walks far from the Berry Thicket to get there; nothing pulls him. Test: `fox_window_smoke`.

## Wants met through crafts (2026-12-01, overnight run)

- **Fen's frog bigger than his hat.** Each `tally_frogs` gives the measured frog a size `frog_size(minute, number)` (a hash of the ten-minute slot and the tally number, 0-99, no randomness). In spring or summer a size above `FROG_HAT_SIZE` (92) beats the hat, so roughly one frog in fourteen then. The first records "Fen caught a frog bigger than his hat at last!"; later ones are ordinary events.
- **Pebble's warm stone.** A `find_stone` on a clear summer afternoon (12 to 17) finds a sun-warmed stone (`stone_is_warm`); the first records his want met.
- Both are saved in `wants_met` (want id -> minute; unknown ids are dropped on load). Test: `craft_wants_smoke`.
- **Context (2026-12-01).** `wants_met_for(id)` turns the met wants (Fen's frog, Pebble's stone, Tobias's crossing and bloom, Juni's fox, Posy's winter flower, Wren's quilt, Hazel's stories) into phrases; the perception entry carries them as `wants_met`, the thought request keeps them (`brain.gd`), and the chooser's state paragraph says "Wishes already come true: ...". Alder's `post_round` reaches both the same way.

## Fen left alone, Posy taken seriously (2026-12-01, overnight run)

- **Fen's fear** of being left at the post office overnight: after dark (darkness 0.35+), while Fen is within 80 px of the Quill house and Alder is more than 350 px from it (`left_alone_at_night`), Fen's unease rises by a net 0.25 a minute (0.55 against the 0.3 calm easing at home). It only feeds the unease moodlet; nothing makes Alder come home.
- **Posy's want** to be taken seriously by Grum: once her winter flower has bloomed (6 tendings), the first talk between Posy and Grum (either starts it) records "Grum listened to Posy ... she is to be taken seriously." (`wants_met["posy.taken_seriously"]`, saved, in her `wants_met` context).
- Test: `fen_posy_wants_smoke`.

## Wren's temper, Grum's dinner table (2026-12-01, overnight run)

- **Wren's fear of her temper when tired.** In `_arrive_talk`, if Wren is one of the two and her fatigue is 75 or more, the talk eases loneliness by half, gives no contentment, grows no bond and records "Wren was tired and short with Hazel."; it also skips the lantern hand-over, food sharing and Hazel's true-story count for that talk.
- **Grum's fear of silence at the dinner table.** From 18 to 20, Grum at home with Pebble more than 350 px away (`silent_dinner`) grows uneasy at the same net rate as Fen left alone.
- Test: `tired_temper_smoke`.
- **Shown on the terrace (2026-12-01).** `RootfallCommons.set_bread(count)` (from `_refresh_decor`, cached on the count) draws up to three loaf sprites, the 16 x 16 `loaf` item art at 1:1, on the terrace in front of the south bench. Nothing shows until the loaf has art in `art/items/loaf/`.
- **Alder frets (2026-12-01).** While Fen is left alone at night, Alder gains `GUARDIAN_FRET_RATE` (0.15) unease a minute on top of the usual night-away rate (his fear of being a bad guardian). Checked over twenty simulated minutes in `fen_posy_wants_smoke`.
