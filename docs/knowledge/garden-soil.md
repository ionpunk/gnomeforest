# Garden soil and crop cadence

`GladeTerrain` owns a walkable 4×6 soil footprint at tile coordinates `(6, 2)` through `(9, 7)`. Three beds use the inner two columns in 2×2 groups: rows 2–3, 4–5, and 6–7. The two outside columns remain unused soil. Each bed reads the minimum moisture level of its four mapped tiles so one dry tile pauses that bed only.

`GardenLifecycle` stores each soil tile's 0–3 moisture, partial dry/rain cadence, crop identity, per-bed moist growth minutes, and last world minute. Clear weather and mist dry one level every 360 minutes. Drizzle restores one level every 120 minutes. Each crop stage needs 720 moist simulation minutes; dry time pauses its progress. Offline simulation remains capped at one day and uses the deterministic natural weather schedule, regardless of a manual weather override from the prior visit. Saves predating this state start at full moisture with zero partial cadence.

Seasonal tending selects one crop identity at a time: radish in Spring, carrot in Summer and Winter, and turnip in Autumn. The radish has three native 32×32 generated stage sprites; its source candidates and review notes are in `art/radish_source.json`.

Moisture is shown by small marks on a separate visual layer over the soil. The layer draws from saved world data and adds no navigation, collision, or per-tile nodes.
