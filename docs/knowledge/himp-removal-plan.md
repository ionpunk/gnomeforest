# Removing Himp: staged plan

Kevin decided 2026-11-28 that Himp, his hut and his garden leave the game and the ten Wild Deep villagers replace him. No design decision is open; the work is large and has to land in order so the suite stays green at every commit. Scope measured 2026-11-29: `himp` appears about 984 times in 44 test files and 62 times in `scripts/world.gd`; many tests use `world.cast[0]` as Himp.

## Why it cannot be one change

- The cast is indexed by position (`cast[0]` is Himp). The portrait row, resident tabs, saves and tests all assume it.
- Himp owns whole mechanics: the garden and carrots (`garden`, `harvest`, `sort_seeds`), the letter post and notes (`read`, mailbox), the visitor acorn and keepsake interactions, the `rest` at the hut, `pocket berry` sharing, the home visit view. Each needs either removal or a new owner.
- The replacement residents do not exist yet: the ten villagers have sheets (`art/villagers/`), traits (`NeedsTraits.VILLAGER_TRAITS`) and bios (`resources/cast_bios.json`), but no resident definition, home, voice, spawn or inference profile.

## Stages (each ends green, with its own commit)

1. **Villagers as residents.** One `GladeResident` per villager (species `gnome`), home at its homestead landmark from the village manifest, traits from `VILLAGER_TRAITS`, voice and usual activities from the bios, sheets from `art/villagers/` (mirrored right rows are fine). The portrait row must scale to 19 residents (scroll or two rows). Saves add them as new actors; legacy saves spawn them fresh. Tests that hard-code cast sizes or the first three indexes move to lookups by id.
2. **Decouple Himp-only mechanics.** Make garden, mail and notes actor-neutral (any gnome with a garden at its homestead), or remove them where Kevin's list says so (visitor acorn and keepsake go with "Remove direct interactions"). Replace `actor.id == "himp"` checks with data.
3. **Per-homestead gardens** (done 2026-11-29, placeholder soil art; `homestead_gardens.gd`), sized to the family (Hazel alone smallest; Grum and Pebble; Alder and Fen; Marigold and Posy; Wren and Juni; Tobias alone). Needs garden-plot art per homestead: placeholders first, reskin noted in TODO.
4. **Migrate the tests** off `himp` and `cast[0]` to the first villager (or ids), in batches by area.
5. **Remove Himp**: resident, hut, garden, interior art, home visit, letter-post dependency, and backstory ties in `characters.md` (rewrite ties that lean on Himp onto other villagers). Keep legacy saves loading: ignore the `himp` actor and old garden keys.

## Decision (Kevin, 2026-11-29): who inherits Himp's mechanics

- Mine work and laying ridge stone on the shared path: **Grum** (the ridge miner).
- Seed sorting (and the garden): **Marigold** (herbalist and gardener); every homestead has its own garden already.
- Reading the letter post: any gnome addressed; **Alder** (post-keeper) also keeps the post.
- Flute: **dropped**. Berry sharing from his pocket and the "Visit Himp's home" view: **removed**. Visitor acorn noticing goes with the acorn code.
- Tests migrate onto these villagers (Grum for mining and path tests, Marigold for seed sorting, Hazel or Alder for generic ones).

## Notes for whoever starts stage 1

- Smoke runs take about nine minutes; run the full suite once per stage, filtered runs while iterating.
- The goal ledger already filters by species and resident id, so gnome goals can be added as data (`who: {"species": ["gnome"]}`).
- Moodlets, needs, the carousel and the Wolfy note already work for any resident; the carousel hides a villager's bio entry once a resident with the same id exists.

## Progress

- 2026-11-29: pocket-berry packing and sharing removed (`has_pocket_berry`, `_share_pocket_berry`, the `shared_berries` memory). The `packed_berry` item stays as a generic inventory item for goals. Old saves with the pocket-berry flag drop it.
- 2026-11-29: the "Visit Himp's home" view removed (button, overlay, hut click, saved `home_visit_open`, interior art and its smoke test).
- 2026-11-29: Himp noticing the visitor acorn removed (read condition, arrival arm, memory text, saved notice fields). Reading is now only for gnomes with an unread note addressed to them. The acorn object itself and its movable-item code remain; they go with the "Remove direct interactions" cleanup.
- 2026-11-29: the visitor acorn is gone: `leave_visitor_acorn`/`move_visitor_acorn`, the `push_acorn_*` actions, its terrain sprite and its saved state (`has_visitor_acorn`, `visitor_acorn_x/y`, `world_items.visitor_acorn`; old saves ignore these keys). The movable-item system stays for the forest pebble, and the history ledger still accepts the old `visitor_acorn_*` record kinds so older saves load (the atlas hides them).
- 2026-11-29: **Himp is no longer a resident.** The cast is now Pip, Bramble, Moss, the habitat animals, then the ten villagers; tests were migrated onto Hazel, Alder, Grum, Marigold and the animals by id (`_conversation_resident`). Notes with no recipient go to Alder (`GladeWorld.POST_KEEPER`). Still in the code but unreachable: the global garden (`garden_lifecycle`, `garden_plot_growth`, carrots, `garden`/`harvest`/`rest` for non-villagers), the hut landmark and art (`LANDMARKS.home`, `HimpHut`, `art/himp*.png`), the "Read by Himp" note wording, and the acorn object code.
- 2026-11-29: **Himp's hut and lantern are gone** (Kevin approved): `take_hut_sprite`, the hut tiles, `HUT_FOOTPRINT`/`HUT_NAVIGATION_BLOCKER`, the lantern cell and `lantern_light`, the hut-wall occluder, the hut roof rain surface (`RainSurface.HUT_ROOF`), the hut daylight cast and its foreground fade, and the scenery and tall-grass keep-outs around it. The ground is ordinary forest floor. `LANDMARKS.home` and `garden` remain as plain map positions that many tests use as reference points; `home` is now called the "old clearing". The hut and lantern tiles still sit unused in `glade_terrain.png` (shared atlas) and `art/lantern.png` is still read by `tools/draw_glade.py`, so neither was deleted.
