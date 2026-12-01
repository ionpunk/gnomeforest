# Commons rain shelter: options for Kevin

Written by the overnight run on 2026-12-01 to start the brainstorm Kevin asked for ("a rain shelter big enough for a gathering of many residents"). Nothing here is decided or built. The current shelter is Kevin's stand-in pick, a small bark-roofed lean-to at the east end of the terrace (`scripts/rootfall_commons.gd`).

What the shelter has to do in the simulation: hold the ten villagers (and a curious animal or two) out of the rain at the commons, so rainy evenings can still be gatherings. Today rain makes residents damp and cold unless they are settled in a rest spot; the commons bench gathering ignores weather.

## Options

1. **Under the root-fall itself.** The fallen redwood's root plate (192 x 128) already overhangs the north edge of the commons. Treat the strip in front of its lower half as sheltered ground: a deep, dry hollow under the roots, lit by the jar-lanterns. No new sprite, very in keeping with "how small the gnomes are". Needs: a sheltered rect in data, and the art may need a visible dark hollow (a rework of the chosen root-fall look).
2. **A long bark-and-moss pavilion along the terrace.** A low roof on bent-branch posts covering the whole 5 x 2 terrace, benches underneath. Reads clearly as a gathering hall. Needs a wide sprite (about 160 x 80) generated at final size, plus foreground fading (now built for village props) so residents under it stay visible.
3. **A giant toadstool or bracket-fungus canopy.** One huge mushroom cap (or shelf fungi stepping off the root-fall) spreading over the terrace. Whimsical and forest-scaled, very visible from afar. Needs one large sprite and the same fading.
4. **A lean-to against the root-fall with a leaf-thatch roof.** Halfway between 1 and 2: a thatched roof leaning from the root-fall down to posts at the terrace's south edge, open at both ends. The root-fall stays the hero, the shelter is clearly built by gnomes.

## The simulation side (any option)

- A dry area under the roof: **built 2026-12-01 for the stand-in shelter** (`RootfallCommons.shelter_dry_area`, `GladeWorld.under_roof`): residents standing there in rain do not get damper. Resize it for the chosen shelter.
- In rain, the bench gathering and Hazel's story evening could move under it (offered as the same actions, so nothing is scripted).
- A rainy-evening event ("Eight villagers sat out the rain under the root-fall") when several are sheltering together.

Questions for Kevin: which look (or another), and should rain at the commons pull gatherings under the shelter or just make them possible?
