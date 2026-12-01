# Garden soil and crop cadence

`GladeTerrain` owns a walkable 4×6 soil footprint at tile coordinates `(6, 2)` through `(9, 7)`. Three beds use the inner two columns in 2×2 groups: rows 2–3, 4–5, and 6–7. The two outside columns remain unused soil. Each bed reads the minimum moisture level of its four mapped tiles so one dry tile pauses that bed only.

`GardenLifecycle` stores each soil tile's 0–3 moisture, partial dry/rain cadence, crop identity, per-bed moist growth minutes, and last world minute. Clear weather and mist dry one level every 360 minutes. Drizzle restores one level every 120 minutes. Each crop stage needs 720 moist simulation minutes; dry time pauses its progress. Offline simulation remains capped at one day and uses the deterministic natural weather schedule, regardless of a manual weather override from the prior visit. Saves predating this state start at full moisture with zero partial cadence.

Seasonal tending selects one crop identity at a time: carrot in Spring and Summer, turnip in Autumn, and in Winter only Marigold's winter kale (see below). (An earlier radish crop is no longer in `GardenLifecycle.CROP_IDS`.) The radish has three native 32×32 generated stage sprites; its source candidates and review notes are in `art/radish_source.json`.

Moisture is shown by small marks on a separate visual layer over the soil. The layer draws from saved world data and adds no navigation, collision, or per-tile nodes.

## Winter stalls ordinary crops (Kevin 2026-11-30)

Nobody sows in winter and carrots and turnips do not grow, so Marigold's want ("a garden that blooms through all four seasons") means something. The exception is her hardy **winter kale**: `GardenLifecycle.crop_for_season(season, gardener_id)` returns `winter_kale` only for Marigold in winter and `""` for everyone else; `next_bed_to_tend_in_season()` offers only kale beds, or an empty bed when the gardener may sow. Anyone (Posy) may tend kale once it is sown. `_can_tend_homestead_garden` uses the same rule, so a stalled garden is simply not offered. The goal context has a `season.name` fact; `marigold.grow_through_winter` uses it. Kale has its own art (2026-11-30): `GladeTerrain._show_kale` draws `art/crops/winter_kale/stage_<n>.png` (16, 24 and 32 px) as a sprite on the bed cell, bottom 3 px above the cell edge, and erases the cue tile there; the turnip cues are only a fallback when that art is missing. Ripe carrots and turnips can still be harvested in winter. Test: `tests/winter_garden_smoke.gd`.

## Kale harvest (Kevin 2026-11-30)

Ripe kale beds alternate `stage_3.png` and `stage_3b.png` by bed index. Harvesting a ripe kale puts four small kales (`winter_kale` item, 16 x 16, `art/items/winter_kale/`, stacks to 9; Kevin may change that limit) into the harvester's pack instead of a meal, so it needs room rather than hunger; if nothing fits they eat it as before. A hungry resident (45+) can `eat_winter_kale` at home, one at a time. Inventory items show one artwork at a time from their pool `art/items/<item_id>/`; spares stay there for Kevin to switch to (`UniqueArt.item_texture`, remembered as `item:<item_id>`; the first name sorts as the default). Test: `winter_garden_smoke`.

