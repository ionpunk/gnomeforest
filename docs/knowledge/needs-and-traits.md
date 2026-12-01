# Needs and Big Five traits

Simulation slice 1 of [PLAN.md](../PLAN.md). Code: `scripts/needs_traits.gd` (all tunable numbers), `GladeResident.needs`, `GladeWorld.need_values()` / `trait_ratings()`. Test: `tests/needs_traits_smoke.gd`.

**Every number below is a proposal for Kevin to tune in play.** Edit the constants at the top of `scripts/needs_traits.gd`; nothing else changes.

## Model

- Needs run 0-100, higher is more urgent, the direction hunger already had. They only inform the model (context lines) and validation (the goal ledger `need` conditions and drives). No need triggers an action or an authored routine.
- Stored on the resident: `hunger` (legacy field), and `needs = {thirst, fatigue, social}`. **Wanderlust is derived, not stored:** `100 * wanderlust_progress / WANDERLUST_THRESHOLD`. Its species multiplier (wolf 1.3, hedgehog 0.8), rain rate and trip reset stay in `world.gd`, so there is one wanderlust clock and the need cannot drift from it.
- A tick is one game minute (`world.advance()`); a day is 1440 ticks. Pond fish are skipped, as they already were for hunger.

## Proposed decay table (per game minute, "proposal for Kevin to tune")

| Need | Default rate | Time to 100 from 0 | Species overrides |
| --- | --- | --- | --- |
| hunger | +0.56 (unchanged) | about 3 h | none |
| thirst | +0.05 | about 33 h | frog 0.02 (marsh dweller), fish 0 |
| fatigue, active window | +0.11 | about 15 h | hedgehog 0.09, owl 0.10, wolf 0.10 |
| fatigue, outside the window | +0.03 | n/a | none |
| fatigue, while resting | -0.35 | 100 to 0 in about 5 h | none |
| social | +0.04 | about 42 h | rabbit 0.06, hedgehog 0.03, frog 0.03, owl 0.03, cat 0.03, wolf 0.05, fox 0.05, fish 0.02 |
| wanderlust | derived (see above) | about 6.5 days | existing species multipliers |

Active window (fatigue accrues fast inside it): diurnal 06:00-21:00, nocturnal 18:00-06:00. The nocturnal flag is the existing `nocturnal_schedule` meta, so the owl, wolf and fox tire by night and rest by day; Sable's fatigue at noon grows about a quarter as fast as Himp's.

## What reduces needs (only existing events)

| Need | Reduced by |
| --- | --- |
| hunger | eating, as before: -58 (`EAT_RELIEF`, now one constant) |
| fatigue | any minute spent settled (path finished, activity not over) in `rest`, `den`, `marsh_rest`, `pond_rest`, `sleep`, `sleeping`: -0.35 per minute. A 75-85 minute rest recovers about 26-30. |
| social | a shared visit at the meeting stump (`_check_social`): -45 for each present resident |
| wanderlust | starting a trip resets the clock (existing behaviour) |
| thirst | `drink` (2026-12-01): offered to every resident but the fish once thirst reaches 35; routed to the nearest reachable water (`DRINK_PLACES`: brook, pond shore, old ferry dock, Lanternfold well, Burrowes rain barrel), 6 minutes, thirst -70. Ledger: `core.drink_water` / `core.quench_thirst` (gnomes). The place is a target override, like the den. Test: `drink_smoke`. |

## Big Five traits (proposal for Kevin to tune)

Integers 1-5, 3 neutral, shown as "neuroticism 3/5". Chattiness is the sixth stored trait (not Big Five) and stays in the data and the panel's Attributes tab. The nine current residents already had authored ratings in `GladeResident.PROFILE_RATINGS`; they are kept as the single source rather than duplicated, and are still proposals.

| Resident | Cha | Ope | Con | Ext | Agr | Neu |
| --- | --- | --- | --- | --- | --- | --- |
| Himp | 4 | 4 | 5 | 3 | 5 | 2 |
| Pip (Fluffy) | 5 | 4 | 3 | 5 | 4 | 3 |
| Bramble | 2 | 3 | 4 | 2 | 4 | 2 |
| Moss | 3 | 5 | 2 | 3 | 4 | 1 |
| Ripple | 1 | 4 | 3 | 2 | 3 | 2 |
| Sable (owl) | 2 | 4 | 4 | 2 | 4 | 2 |
| Scratchy | 2 | 4 | 3 | 2 | 3 | 2 |
| Wolfy | 3 | 3 | 5 | 3 | 4 | 1 |
| Rowan | 4 | 5 | 2 | 4 | 3 | 3 |

Proposed for the ten villagers in [characters.md](../characters.md), data only in `NeedsTraits.VILLAGER_TRAITS` (not residents yet), chosen from their wants, fears and voice:

| Villager | Cha | Ope | Con | Ext | Agr | Neu | Basis |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Grum Ashbark | 2 | 2 | 5 | 2 | 4 | 3 | slow, steady, distrusts clever talk, dreads silence |
| Alder Quill | 4 | 4 | 5 | 3 | 4 | 4 | precise, formal, anxious about lost post |
| Tobias Mossback | 5 | 4 | 2 | 4 | 5 | 2 | rambling, kind, naps |
| Marigold Burrowes | 5 | 4 | 4 | 4 | 5 | 2 | warm, hands people things |
| Wren Cobblestitch | 4 | 3 | 5 | 4 | 2 | 4 | sharp, quick temper, fears the flood |
| Hazel Underhill | 5 | 5 | 3 | 4 | 4 | 2 | storyteller, holds court |
| Pebble Ashbark | 4 | 5 | 3 | 3 | 4 | 4 | earnest, afraid of the dark |
| Fen Quill | 5 | 5 | 1 | 5 | 3 | 3 | loud, interrupts, bravado |
| Posy Burrowes | 4 | 3 | 5 | 4 | 4 | 3 | organised, sweetly bossy |
| Juni Cobblestitch | 1 | 4 | 3 | 1 | 4 | 5 | whispers, hides, fears loud rooms |

## Where they show up

- **Resident panel, Stats tab:** the existing hunger bar, then a compact 2x2 grid of thin bars (Thirst, Fatigue, Wanderlust, Social) and a one-line traits string ("openness 4/5, conscientiousness 5/5, ..."). The Attributes tab still shows the six ratings as "N / 5".
- **Model context:** `needs` keeps `hunger` and `hunger_level` and adds integer `thirst`, `fatigue`, `wanderlust`, `social` plus `summary` (for example `"hungry, a bit tired"`, or `"comfortable"`). Phrases: below 25 nothing, 25-44 "a bit X", 45-64 "X", 65+ "very X", with X = hungry, thirsty, tired, restless, lonely. `character.traits` is the traits line, beside the existing `personality` ratings.
- **Goal ledger shape:** `world.need_values(actor)` returns `{hunger, thirst, fatigue, wanderlust, social}` as floats 0-100, and `world.trait_ratings(actor)` returns `{Chattiness, Openness, ...}` as integers 1-5, exactly the `needs` and `traits` keys `GoalLedger` reads (`vocabulary.json` names match). Wiring them in is `ctx.needs = world.need_values(actor)` and `ctx.traits = world.trait_ratings(actor)` when `_goal_context` is written.
- **Saves:** each actor saves `needs: {thirst, fatigue, social}`. A save without it, or with malformed values, loads with the starting values (thirst 15, fatigue 15, social 20). Offline catch-up on reopen is the existing code path and now advances the new needs as well.

## Moodlets (damp, warmth, unease, homesickness, boredom, contentment, curiosity)

Unease uses Wolfy's proximity (non-friends only; fox, owl and wolf excluded) and night away from
home. Contentment and curiosity are the positive moodlets (higher = more) and fade slowly; meals,
shared visits, tending a garden, sorting seed, sowing the Flower Opening and laying ridge stone
raise contentment.

Warmth has a seasonal term outdoors (`SEASON_COLD`: winter +0.2 a minute, autumn +0.05, summer
-0.1), so a winter night is far colder than a summer one. Fires are not modelled: the forest has
no fire, hearth or stove yet; add a warmth source beside "sheltered" when one exists.

Curiosity's "something new nearby" signal: every 30 game minutes (`CURIOSITY_LOOK_MINUTES`, not
during offline catch-up) each resident runs the same `SituationalAwareness.summarize` the prompt
uses and takes the `close_by` and `recent_signs` names. Each name is keyed to a 16x16-tile area
("ripe carrot@3,5"); keys not yet in `resident.seen_things` add 12 curiosity (at most three per look)
and are remembered (80 kept, oldest dropped, saved with the world). Neighbours do not count. The
first look after a fresh start only remembers, so a new world does not start everyone curious.
Walking fades curiosity faster, which is when a resident has gone to look.


Kept in `NeedsTraits.MOODLETS`, separate from `NEEDS` on purpose: the goal ledger vocabulary
validates need names, and adding moodlets there would invalidate its data. They live in the same
`resident.needs` dict (so they save), show as extra equal bars on the Stats tab, and reach the
model as `needs.damp`, `needs.warmth` and a `feeling` phrase ("a bit damp, cold"). Rates are
constants at the top of `needs_traits.gd`. "Sheltered" currently means settled in a rest intent;
a real shelter or fire signal should replace it when those exist.

## Open questions for Kevin

- ~~Thirst has no drink action.~~ Answered by the overnight run 2026-12-01 (small, reversible call): a drink action at the nearest water, -70. Kevin may tune the threshold or relief.
- Should extraversion scale the social decay (an extravert lonelier sooner)? Left out so the table stays the only source.
- Are the species rates right in spirit, and are a 5 hour fatigue recovery and a 15 hour active day too fast or slow?
- Resting recovery applies to the existing rest intents only. Should "Resting among the western pines" count?

## Quirks (2026-11-30)

Kevin: supplement the Big Five, and label the new ones "Quirks". `resources/quirks.json` holds two or three habits per villager taken from the bios in `docs/characters.md` (mostly the "Habits and voice" lines). `VillagerCast.quirks(id)` reads them; they are character context for the thought writer (structured `character.quirks`, and a "Quirks:" line in the prose form) and are listed under **Quirks** below Personality in the character details. They bias no goal or choice. Animals have none. Test: `tests/quirks_smoke.gd`.

