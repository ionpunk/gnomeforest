# Organizing actions and goals before the decision model goes in

2026-11-29, requested by Kevin: before a decision model is integrated, decide how actions and goals are organized and build a good test list. Tests can proceed meanwhile. This note lays out what exists, the options, a recommendation (the decision is Kevin's) and a draft test list.

## What exists today

- **30 legacy actions** in `world.gd` `ACTIONS`: `[place, label, minutes]` each. Two groups: animal routines (`graze`, `forage_insects`, `snap_prey`, `marsh`, `marsh_rest`, `pond_play`, `survey_habitat`, `western_walk`, `lookout`, `notice_rustle`, `inspect_cairn`, `push_pebble_*`, `eat_clover_sprig`, `spread_seeds`) and gnome routines (`den`, `social`, `forage`, `brook`, `fern`, `explore`, `read`, `garden`, `harvest`, plus `mine_work` and `lay_ridge_stone` for Grum, `sort_seeds` for Marigold). `rest` is unused now.
- **Who may do what** is code, not data: `VILLAGER_ACTIONS`, `VILLAGER_EXTRA_ACTIONS`, `_can_do` and species checks. A villager is offered at most about nine actions; most of those are generic.
- **6 core goals** in `resources/goals/core/*.json` (forage berries, tend garden, visit mailbox, mine stone, rest by the pond, socialise). They are data, filtered by species, scored by traits and needs, and offered as the `goal_ledger` shortlist beside `offered_actions` and `offered_goals`.
- **Character data that no goal serves.** `resources/cast_bios.json` gives every villager wants and fears (Grum's singing vein, Tobias's last boat crossing, Hazel's true stories, Juni's window, and so on), and `VILLAGER_BOND_PAIRS` seeds relationships, but the model can only choose from the generic list.

## Decisions for Kevin

1. **How goals are layered.** Recommended: keep three layers. *Places* (landmarks), *actions* (atomic things the world validates and resolves: walk there, do it, effect on needs), *goals* (named intentions of one to four steps that the model picks; the world runs the steps). The model only ever picks a goal id or a legal action id; the world validates against the live state (already how it works).
2. **Shared versus personal goals.** Recommended: a `core` pack of shared goals by category (food, rest, social, garden, mail, mining, wander, weather), plus one small pack per villager built from their wants and fears and bonds (`resources/goals/people/<id>.json`), plus an `animals` pack. A personal goal is offered only to its owner, so each villager sees a short, characteristic list.
3. **Shortlist size.** Recommended cap: about eight goals plus the legal basic actions per request, ranked by need, time of day, traits and relationships (the shortlist filter already ranks; the cap makes small models reliable).
4. **Ids and tags.** Recommended: `pack.snake_case` goal ids (`grum.follow_the_vein`), one `category` from a fixed list, free `tags`, and `legacy_action` on any step that still maps to an old action, so old and new coexist during the move.
5. **Authoring path.** Data files edited by people (already the design). New *actions* still need code only when they introduce a new world effect; a goal built from existing actions needs none.

## Draft test list (goals buildable from today's actions and places)

Everything here uses existing actions, so the world can validate it now. "New" marks the few that would need a new action or place effect.

| owner | goal id (draft) | steps (existing actions) | drives it |
|---|---|---|---|
| core | `core.eat_something` | `forage` or `harvest` | hunger |
| core | `core.rest_at_home` | `den` at own door | fatigue, night |
| core | `core.visit_stump` | `social` | social need |
| core | `core.watch_the_brook` | `brook` | calm, rain |
| core | `core.wander_the_fern` | `fern` | boredom, Openness |
| core | `core.explore_far` | `explore` | wanderlust |
| core | `core.check_the_post` | `read` | unread note |
| core | `core.tend_own_garden` | `garden`, `harvest` | garden state |
| grum | `grum.work_the_seam` | `mine_work` | stone, morning |
| grum | `grum.lay_the_path` | `lay_ridge_stone` | carrying stone |
| grum | `grum.walk_with_pebble` | `social` with Pebble | bond, wants |
| marigold | `marigold.sort_the_seeds` | `sort_seeds`, `garden` | empty bed |
| marigold | `marigold.grow_through_winter` | `garden`, `harvest` (New: winter crop) | wants |
| alder | `alder.sort_the_post` | `read`, `social` | unread notes |
| alder | `alder.write_a_story` | `fern` or `brook` then `den` (New: writing) | wants |
| hazel | `hazel.gather_the_stump` | `social` at the stump | wants |
| hazel | `hazel.tell_a_story` | `social` with a companion | bonds |
| tobias | `tobias.watch_the_far_bank` | `brook` | wants |
| tobias | `tobias.keep_warm` | `den` | fear of cold |
| wren | `wren.stitch_a_square` | `den`, `social` (New: sewing) | wants |
| wren | `wren.keep_clear_of_the_brook` | avoid `brook` in flood weather | fear |
| pebble | `pebble.find_warm_stone` | `fern`, `explore` (New: stone finding) | wants |
| pebble | `pebble.stay_out_of_the_tunnel` | avoid `mine_work` area | fear |
| fen | `fen.hunt_the_big_frog` | `brook`, `marsh` shore | wants |
| posy | `posy.plant_a_winter_flower` | `garden` | wants |
| juni | `juni.sit_by_the_window` | `den`, watch Rowan | wants |
| animals | `pip.graze_the_clover`, `bramble.walk_the_pines`, `moss.hunt_over_the_marsh`, `sable.survey_the_nest`, `wolfy.patrol_the_ridge`, `rowan.patrol_the_thicket`, `scratchy.patrol_the_birch` | existing routines | habitat |

Fears become *avoidance* rules (the world already knows Wolfy's menace and weather); expressing them as negative drives is a small addition to the ledger format, not new actions.

## Test plan once the layout is chosen

1. Author the `core` and `people` packs from the table (about 30 goals), keep legacy actions working through `legacy_action`.
2. Re-capture the benchmark prompts (`tools/decision_bench/capture_prompts.gd` already uses the villagers) and extend `gold_scenarios.json` with one scenario per personal goal.
3. Score each candidate model on valid-goal rate, agreement with gold and latency at the capped shortlist size (`run_bench.py`).

## Longer goals with many steps (Kevin, 2026-11-29)

Goals should be able to run to many steps, for example *Eat a meal* (walk to the nearest food, eat it) or *Cook pancakes* (walk to the eggs, pick them up, walk to the flour, pick it up, walk to the stove, cook, put the food down somewhere). What that takes:

- **The ledger format already allows it.** A goal is a list of steps; each action can carry `requires_items`, `preconditions` and `effects`, so intermediate state is simply what the resident is carrying.
- **A few generic atomic actions replace many special ones.** `go_to <place>`, `take <item> from <source>`, `use <station>` (cook, mill, brew), `put <item> at <place>`; recipes and sources are data (which place yields eggs, which station turns eggs and flour into pancakes). New foods then need data, not code.
- **World objects with stock.** Sources and stations are places with items (eggs at a coop, flour at a store), like the berry patch's regrowing stock today.
- **Inventory:** raised to five slots on 2026-11-29 so a recipe can carry its ingredients (three ingredients plus tools).
- **Who chooses the steps.** The System 1 item says the model picks every step and the world validates it. With long chains that is many calls, which is where a fast chooser (about 0.2 s per decision) matters. The alternative is that the model picks the goal and the world runs the steps, calling the model again only when a step fails or something changes.
- **Cost:** the shortlist grows with every available step, so the shortlist filter (only the next step of an active goal, plus a few new goals) becomes essential.


## How a long chain is run and watched (Kevin's question, 2026-11-29)

**Principle: the decider picks a goal; the world runs the steps.** A model call per step would be a call per walk, pick-up and stir. Instead each resident has an *active goal* record held by the world: `goal_id`, `step_index`, `step_state` (walking, working, waiting), `started_at`, `failures`, `commitment`. The world advances it every tick with no model involved: check the step's preconditions against live state, route to the place, do the action, apply its effects, move to the next step. A goal with ten steps costs one decision, not ten.

**When the decider is asked again (events, not a timer):**
1. *No active goal*: choose one (the normal shortlist).
2. *Goal finished*: choose the next one. The thought text is written here, and at goal start, not at every step.
3. *A step cannot run*: a precondition failed (the eggs are gone, the stove is taken, the path is blocked). The world first tries cheap repairs (another source of the same item, wait a few minutes, take the next-nearest station). Only if repairs fail does it ask.
4. *Pressure interrupts*: the world watches a handful of cheap signals every tick and asks only when one crosses a threshold: a need passes its urgent line (hunger, fatigue, thirst), night falls or heavy rain starts while outdoors, a menace appears (Wolfy near a frightened villager), a bond event (a friend arrives or leaves), or the goal has run far longer than its expected time.
5. *A rare check-in*: at a step boundary, at most every few game hours, so a resident never stays locked in forever.

**How the continue-or-abandon choice is made.** At an interrupt the decider scores a short list in which the first option is always **"Continue: <goal>, step n of m"** (labelled with where the resident is in the chain), followed by one to four alternatives the world considers legal and relevant (the urgent need's fix, shelter, the new event). A fast chooser such as Decider reads this in about 0.2 s and returns probabilities. Two design rules keep it from dithering:
- **Commitment bonus.** The world adds weight to "continue" that grows with the work already done (a goal at step 6 of 7 is almost never dropped; at step 1 it is easily dropped), is higher for goals the resident cares about (from their wants), and is lowered by pressure. The resident switches only when an alternative beats continue by a margin, which gives hysteresis rather than flapping.
- **Hard overrides stay in the world.** Safety and survival rules do not depend on the model: starvation, deep fatigue, and a menace within a few tiles force the interrupt. Everything softer is left to the decider.

**What abandoning does.** The world drops the goal cleanly: stand-in items stay in the inventory (an egg is still an egg), a half-cooked dish is lost or kept by recipe rule, the goal gets a cooldown, and the abandon is written to the resident's memory ("left the pancakes unfinished when the rain came"), which the thought writer can mention. A goal abandoned twice in a row loses priority for a while.

**Load.** Per resident per game hour the decider would run a few times (goal start, goal end, occasional interrupt) instead of dozens, and each call is the 0.2 s chooser, not the 2 s thought writer. The thought writer (Qwen3) runs on goal start, goal end, abandon and notable events, so the grove still reads as alive without a thought per step.

**Built, first version (2026-11-29, `tests/goal_chain_runner_smoke.gd`):** the active goal is the resident's entry in `goal_progress.residents` (`goal`, `done`, `started`, `failures`, `commitment`; saved and restored, older saves default the new fields). `GladeWorld._continue_active_goals()` runs at the start of `_inference_batch_ids()` (so a resident mid-goal is left out of the model request) and once per world tick (so an offline model still lets a started goal finish). For each idle resident with an open goal it first checks the hard interrupts, then validates the next step with `validate_proposal()` and, if `_can_do` and `_has_action_route` accept its legacy action, runs it through the same `_ledger_record_step` and `_choose` path as a model proposal, and records "<Name> kept going with <goal>". Nothing is invented: the runner only continues what the model chose and the ledger validates. Interrupts, all in the world: hunger at 70 or more on a goal without the `food` tag, Wolfy near, the goal open more than 360 world minutes, or the next step failing validation on two ticks in a row. An abandon erases the entry, puts the goal on the cooldown a finished one gets (`last_done`), stores a note in `goal_progress.abandoned` that `recent_memories()` turns into "I left <goal> unfinished when <reason>." for 12 game hours, records an event, and the resident goes to the model as usual. A goal with one required step behaves as before.

**Still to build:** commitment is stored (finished share of required steps) but not yet used; the "Continue: <goal>, step n of m" option and its commitment weighting for the decider at soft interrupts (night, rain, a friend arriving, the rare check-in); per-goal interrupt rules in data (today the thresholds are constants in `world.gd`, and "food goal" means the `food` tag); cheap repairs before asking when a step cannot run (another source, wait a few minutes); step states (walking, working, waiting) beyond what the legacy actions already do; the thought writer firing at goal start, end and abandon; "abandoned twice loses priority".

## Decision (Kevin 2026-11-29)

Go with places, then actions, then goals, a shared core pack plus a personal pack per villager, and a shortlist cap of about 8. Two requirements: the packs must grow without reshaping (new packs are added as files, never by editing the engine), and places must move. Goals and actions therefore name a place by role (for example "own garden", "the mine", "the commons") and the world resolves the role to a spot when the plan is made, so a changed map re-points the roles and no goal text changes.
