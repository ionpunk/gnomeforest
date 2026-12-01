# Goal ledger

Design note and first implementation of the goal ledger from [PLAN.md](../PLAN.md) (Goal chains, Messages become goals). Status: the loader, validator, shortlist filter and six starting goals exist and are tested (`tests/goal_ledger_smoke.gd`). **Wired into the world 2026-11-29** (`tests/goal_ledger_world_smoke.gd`): `GladeWorld` loads `resources/goals/`, builds `_goal_context(actor)`, adds a `goal_ledger` shortlist (max 8) to each resident's perception and prompt, accepts a ledger goal id in the reply's `action` (or `goal`) field through `validate_proposal()` (a rejection is final, recorded in `last_action_result`, nothing substituted), maps the step's `legacy_action` into the existing `_choose()`, tracks progress, cooldowns and daily counts, and saves/restores progress under `goal_ledger`. The flat `ACTIONS` list is still offered beside it for the transition; dropping it is part of the System 1 model slice. Only steps with a `legacy_action` can run. Not yet live-tested with a real model. **Step runner added 2026-11-29** (`tests/goal_chain_runner_smoke.gd`): once the model names a multi-step goal, `_continue_active_goals()` runs the remaining steps through the same validate-and-`_choose` path with no model call, and drops the goal (cooldown, memory line, event) on hunger at 70+ for non-food goals, Wolfy near, 360 minutes open, or two failed validations in a row. Progress entries now also save `failures` and `commitment`, and a top-level `abandoned` note per resident; older saves load with defaults. Details and what remains (commitment weights, the "continue" option, per-goal interrupt rules in data) are in [actions-and-goals-organization.md](actions-and-goals-organization.md).

The ledger must hold hundreds of goals and actions, written by people editing data files rather than code. Everything below follows from that.

## What exists today (the thing being replaced)

- `world.gd` `ACTIONS` maps an action id to `[landmark, label, minutes]`. `perception()` loops the whole table, keeps actions where `_can_do()`, `_model_schedule_allows()` and `_has_action_route()` pass, and sends every survivor to the model as `offered_actions` plus `offered_goals` (`{activity, target}`).
- The model replies with an action id or a `goal` `{activity, target}`. `resident_suggestion.gd` `action_for()` resolves it only against the offered list; `apply_thoughts()` then rechecks live eligibility in `_choose()`. Eligibility is hardcoded `if action == ...` branches in `_can_do()`.
- Needs: `hunger` only (`GladeResident.hunger`, 0-100). Thirst, fatigue, wanderlust and social need are approved for a separate slice; the ledger refers to them by name and tolerates their absence.
- Inventory: two slots, per-item stack limits (`resident-inventory.md`). Places: `LANDMARKS`. Personality: `GladeResident.PROFILE_RATINGS`, integers 1-5 for six traits (Chattiness plus the Big Five).

That shape does not scale: the model sees every currently legal action, and each new action needs code.

## Data format

Files live under `resources/goals/` (any depth, `*.json`, read in sorted path order). One file per category or per mod pack is the convention; a file may hold both actions and goals, and goals may reference actions from any file. `resources/goals/vocabulary.json` lists the allowed need, weather, trait and category names, so adding a need is a data edit.

```json
{
  "schema_version": 1, "pack": "core",
  "actions": [{
    "id": "core.pick_berries", "label": "Forage for berries",
    "place": "berries", "minutes": 17, "legacy_action": "forage",
    "preconditions": [{"type": "fact", "key": "forage.berries_available", "min": 1}],
    "requires_items": {"packed_berry": 1},
    "effects": [{"type": "need", "need": "hunger", "delta": -25}]
  }],
  "goals": [{
    "id": "core.forage_berries", "label": "Forage at the berry patch",
    "category": "foraging", "tags": ["food", "outdoors"],
    "description": "Text the model may read.",
    "who": {"species": ["gnome"], "ids": []},
    "preconditions": [{"type": "need", "need": "hunger", "max": 45}],
    "drives": [{"type": "need", "need": "hunger", "weight": 3.0}],
    "trait_bias": {"Openness": 0.5},
    "steps": [{"action": "core.pick_berries"}, {"action": "core.pack_berry", "optional": true, "repeat": 1}],
    "cooldown_minutes": 30, "daily_limit": 1, "weight": 0.5,
    "effects": []
  }]
}
```

- **IDs** are `namespace.name`, lowercase letters, digits and underscores. `core` is the shipped pack; a mod uses its own namespace. Duplicate IDs are an error (first file in sorted order wins). IDs are permanent: saves reference them.
- **Conditions** (`preconditions` on goals and actions, all must hold; `any` and `not` nest): `need` (min/max, `if_missing` of `ignore` by default or `fail`), `trait` (min/max, integer 1-5), `item` (min/max carried), `at_place`, `place_exists`, `time` (`from_hour`/`to_hour`, wraps midnight), `weather` (`in`/`not_in`), `fact` (`key` plus `equals`/`min`/`max`), `resident` (species/ids).
- **Facts** are the extension point. The world publishes named facts (`garden.ready_count`, `mailbox.unread`, `bond.familiar_neighbor`, `forage.berries_available`) into the context. A new goal that needs a new fact needs one line of world code once; goals that reuse existing facts need none.
- **Drives** (`need`, `time`, `weather`) and `trait_bias` never gate a goal. They only raise or lower its score, which orders the shortlist.
- **Steps** are the ordered action chain. The next offered step is the first unfinished required step plus any optional steps ahead of it; `repeat` asks for several passes. A goal is complete when every required step is done.
- **Effects** are declarative (`need`, `item_add`, `item_remove`, `fact`, `bond`). The ledger only checks that an `item_add` has room; applying effects is the world's job and is not wired yet. `legacy_action` names the existing `ACTIONS` key that executes the step, empty when the world has no executor (`core.rest_by_pond` is such a placeholder).
- Keys starting `_` or `x_`, and `meta`, are ignored (comments and mod extensions). Any other unknown key is an error, so typos are caught.

## Schema validation

`load_directory()` / `load_sources()` collect every problem instead of stopping at the first, each as `file: goals[i] (id).path: message`. They check JSON syntax, `schema_version` (a newer file than the build supports is refused), unknown keys, ID format and duplicates, names against the vocabulary, trait ratings 1-5, step actions that exist, at least one required step, and, when the caller passes `known_places` / `known_items`, unknown places and items. A bad goal is skipped and the rest load. The game should log `ledger.errors` at startup and show them in the dev tools; a mod author sees the exact file and path. Export presets must include `*.json` under `resources/goals/`.

## Scaling

- **Indexes** built at load: by category, tag, place, need, species and resident id. Goals open to everyone sit in an `unrestricted` bucket, so a resident's candidate pool is `unrestricted + species + id`, never the whole ledger. Callers can narrow further with `tags`, `place` or `need` (for example when a mailbox note names a topic).
- **Shortlist** (`shortlist(ctx, options)`): evaluate hard gates (who, preconditions, cooldown, daily limit, and at least one valid next step) on the candidate pool, score, sort by score then ID, cap per category (default 3) and total (default 8). The model context therefore carries at most about eight goals regardless of ledger size. With 500 generated goals the shortlist takes a few milliseconds per resident (the smoke test prints it and asserts under 25 ms).
- **Ordering is not choosing.** Scores only decide which goals fit in the prompt. The model still picks, and may pick none. Cooldowns and daily limits keep one goal from monopolising the list; the per-category cap keeps it varied.
- **Per tick cost** is per resident, not per ledger entry, once the pool is indexed. If the pool itself grows past a few thousand, add a time-of-day bucket index; the data format does not change.
- **Saves.** The ledger stores no world state. Resident progress is saved under a `goal_ledger` key (`schema`, per-resident `{goal, done[], started, failures, commitment}`, `last_done`, `abandoned`). `restore_progress()` treats absent or malformed data as empty, so every legacy save loads. Unknown goal IDs (a removed mod) are parked as `dormant`, written back on save so re-enabling the mod restores them, and never reach live state. Unknown step IDs are dropped. A save with a newer `schema` than the build is ignored, not crashed on.

## How the model picks and the world validates

1. Each decision tick, per resident, the world builds the context (below) and calls `shortlist()`.
2. The prompt gets the shortlist: id, label, description, valid `next_steps`, and each goal's `trait_bias` as a hint. Needs and personality are already in context.
3. The model replies with `{"goal": "<id>", "step": "<action id>"}`. A step may be omitted; the world offers the next steps on the following tick. The model may also decline.
4. The world calls `validate_proposal(ctx, proposal)` on the live context. It returns `{ok, code, reason, goal, step, next_steps}`. A rejection is final for that tick: nothing is substituted, the resident waits, and the code and reason go into `last_action_result` and the trace for debugging. Codes: `malformed`, `unknown_goal`, `unknown_step`, `step_not_in_goal`, `step_out_of_order`, `goal_complete`, `goal_who|need|time|weather|fact|cooldown|daily_limit|...`, `step_place_missing`, `step_item_missing`, `step_inventory_full`, `step_<condition>`.
5. On `ok`, the world resolves the step's place, path and `minutes` (deterministic travel is allowed), runs it, rechecks on arrival, and applies the effects. Mailbox messages become goals the same way: the model sees the shortlist and names one ID, or ignores the note.

## Integration point

Nothing in `world.gd`, `brain.gd` or `resident_suggestion.gd` was changed. To wire it in later:

- **Context**: add `GladeWorld._goal_context(actor) -> Dictionary` producing `resident_id`, `species`, `traits` (from `PROFILE_RATINGS`), `needs` (`{hunger: actor.hunger}` plus new needs as they appear), `inventory` and `inventory_slots`/`item_limits` (from `resident_inventory`), `at_place`, `places` (landmark ids that exist), `minute`, `weather` (`weather_name`, lowercase), `facts`, `last_done`, `done_today`.
- **Offer**: in `perception()`, beside the `ACTIONS` loop, add `goal_ledger.shortlist(ctx)` to the resident's context as `goal_ledger`. Keep the flat list during the transition.
- **Accept**: in `apply_thoughts()`, resolve a `goal` entry whose `id` is a ledger id through `validate_proposal()` before `RESIDENT_SUGGESTION.action_for()`; map the validated step's `legacy_action` into `_choose()`.
- **Save**: `GladeWorld.serialize` writes `goal_ledger` via `progress_for_save()`; the load path calls `restore_progress(data.get("goal_ledger"))`.

## Trait to goal bias: proposal for Kevin to review

Biases live in each goal's `trait_bias` (signed weight; the score moves by `weight * (rating - 3) / 2`, so 5/5 adds the full weight, 3/5 nothing, 1/5 subtracts it). They are weighting and context hints. They order the shortlist and are shown to the model, which stays free to choose against them. Tune by editing the JSON.

| Trait (rating out of 5) | More likely | Less likely |
| --- | --- | --- |
| Conscientiousness | tend garden (+1.5), mine stone (+1.0), visit mailbox (+1.0) | none; a low rating (1-2) turns the work bonuses into small penalties |
| Openness | visit mailbox (+1.0), forage (+0.5), mine stone (+0.5), tend garden (+0.25), rest by pond (+0.25) | none |
| Extraversion | socialize (+1.5) | rest by the pond (-0.5) |
| Chattiness | socialize (+1.0), visit mailbox (+0.25) | none |
| Agreeableness | socialize (+0.5) | none |
| Neuroticism | rest by the pond (+1.0) | mine stone (-0.5), socialize (-0.25) |

Rationale: conscientious residents favour structured work and tidying the post; extraverts and talkers favour the meeting stump; anxious residents seek calm water and avoid heavy or crowded activities; open residents explore. Chattiness is the sixth trait the game already stores and is treated like the Big Five.

## Open questions for Kevin

- Trait scale is integers out of 5, with 3 neutral here. Is 3 the neutral point, and should the six traits stay (Chattiness is not Big Five)?
- Is the table above right in direction and size? Should any trait ever hard-gate a goal (the `trait` condition supports it) rather than only bias?
- Needs scale: the note assumes every need is 0-100 with higher meaning more urgent, as hunger is. Confirm for thirst, fatigue, wanderlust and social.
- Should a missing need ignore a need-gated precondition (current default, so goals work before the needs exist) or close the goal?
- Shortlist size (8) and per-category cap (3): comfortable for a 0.8B-4B model's context?
- Do mod packs ever need to replace a core goal by ID? Today duplicates are errors.
- Rest by the pond and the graze/eat-clover/flute/seed actions are not goals yet; `core.rest_by_pond` has no world executor. Which comes next?
- Goal completion effects and bond changes (for shared-path work) are described in data but not applied; confirm the world should apply them from data.

## Goal packs: core, people, animals (2026-11-29)

Kevin approved the layout (places, then actions, then goals). `load_directory()` already reads every `*.json` under `resources/goals/` recursively, so a new pack is a new file, never an engine edit.

- `core/` shared goals (the original six plus `core/daily.json`), `people/<id>.json` one file per villager, `animals/<id>.json` one per animal. Personal ids are `<owner>.<name>`.
- **`owner`** (new goal key): `"owner": "grum"` restricts the goal to that resident. The loader adds the owner to `who.ids`; do not also set `who.species` on a personal goal (species and ids are an OR). Personal goals use the `personal` category (villagers) or `habitat` (animals), weight 2.5 (animals 0.5), so a villager's own goals rank at the top of the shortlist while the cap of 8 and the per-category cap of 3 stay as they were.
- Places are landmark ids, which act as roles: the world maps a role to a spot, so moving a landmark re-points every goal. There is no `commons` landmark yet; `core.night_gathering` uses `stump`, and the rootfall commons should take over that landmark id (or add `commons` to `LANDMARKS`, then change one action's `place`).
- Actions in a personal pack carry their own label (for example `fen.stalk_the_bank` is the `brook` action with Fen's wording). The world still allows or refuses by `_can_do`.
- Vocabulary gained categories `calm`, `wander`, `personal`, `habitat`.
- Tests: `tests/goal_pack_smoke.gd` (schema, unique ids, owners, steps executable by the owner, shortlist contents and cap, night gathering gates, brook avoidance). `tests/goal_ledger_smoke.gd` now loads only the original six core files, so its fixed expectations stay valid.

### Goals authored (36)

core (12): `core.forage_berries`, `core.tend_garden`, `core.visit_mailbox`, `core.mine_stone`, `core.rest_by_pond`, `core.socialize` (existing); new `core.eat_something`, `core.rest_at_home`, `core.watch_the_brook`, `core.wander_the_fern`, `core.explore_far`, `core.night_gathering`.
people (14): `grum.work_the_seam`, `grum.lay_the_path`, `grum.walk_with_pebble`, `marigold.sort_the_seeds`, `alder.sort_the_post`, `hazel.gather_the_stump`, `hazel.tell_a_story`, `tobias.watch_the_far_bank`, `tobias.keep_warm`, `wren.rest_before_the_temper_frays`, `pebble.wander_for_stones`, `fen.hunt_the_big_frog`, `posy.plant_a_winter_flower`, `juni.sit_by_the_window`.
animals (10): `pip.graze_the_clover`, `pip.watch_from_the_lookout`, `pip.spread_the_seeds`, `bramble.walk_the_pines`, `bramble.rest_in_the_den`, `moss.hunt_in_the_reeds`, `moss.play_by_the_pond`, `wolfy.patrol_the_ridge`, `rowan.patrol_the_thicket`, `scratchy.patrol_the_birch`.

Draft-table rows folded into existing goals: `core.check_the_post` is `core.visit_mailbox`; `core.tend_own_garden` is `core.tend_garden`; `core.visit_stump` is `core.socialize`. `core.eat_something` harvests a carrot only (steps are ordered, there is no "either" step); berries are `core.forage_berries`.

### Night gathering

`core.night_gathering` (gnomes): between 18:00 and 24:00, hunger at most 45, fatigue at most 60, no rain, and a familiar neighbor exists. Ranked by social need, Extraversion, Chattiness, Agreeableness, and lowered by Neuroticism; one step, `social` at the stump; 240-minute cooldown, once a day. It carries no attendance schedule or resident list: it is only an option the model may ignore. Sleeping residents are not asked at all. The world's runner interrupts (hunger 70+, Wolfy near, 360 minutes, failed steps) apply to open multi-step goals, and a one-step goal is never open, so for this goal the gates are the preconditions above, rechecked by `validate_proposal` when the model picks it.

### Fears and avoidance

The ledger has no per-resident avoid rule, but a precondition can combine `any`, `not` and `resident`. That is used once: `core.watch_the_brook` is closed to Wren and Juni in rain or drizzle (fear of floods). Other fears (Grum's silence and the quiet ridge, Pebble and the tunnel, Tobias and cold water, Fen and being left at the post, Posy and weeds) are positive goals where an action exists (`grum.walk_with_pebble`, `tobias.keep_warm`) or are listed below. Pebble cannot mine, so the tunnel is already closed to him.

### Waiting on a new action (rows marked New in the draft table)

`marigold.grow_through_winter` (winter crop). Built 2026-11-30 as personal crafts ([villager-crafts.md](villager-crafts.md)): `alder.write_a_story`, `wren.stitch_a_square`, `pebble.find_warm_stone`. Also waiting: Hazel's "hear every villager's true story", Juni's "say something to make her mother laugh" (a talk-to-a-named-resident action), `sable.survey_the_nest` (no resident named sable exists), per-resident avoid rules for the remaining fears, an "either action" step type, and a `commons` landmark. Two shipped steps still have no executor: `core.pack_berry` and `core.rest_by_pond`.

## Goal history and the Goals tab (2026-11-29)

`scripts/goal_history.gd` keeps, per resident, the last 20 entries (`GladeWorld.goal_history`, saved under `goal_history`, schema 1). A goal entry is written when the world starts a goal (`_ledger_record_step`), updated as steps finish, and closed as `completed`, `abandoned` (with `_abandon_goal`'s reason: hunger grew sharp, Wolfy came near, it had taken too long, the next step would not work) or `replaced` (another pick took over, `GOAL_REPLACED_REASON`, or a new goal began). Plain actions the model or chooser picked are one-line `action` entries. The history records only what the existing progress state does; it starts nothing. The bound drops the oldest finished entry and never the open goal. Loading: a save without `goal_history` is empty, malformed entries are dropped, a newer schema is ignored, and `reconcile()` opens an entry for a goal that is open in `goal_ledger` progress but has none, and closes an entry whose goal is no longer open. The Goals tab (`glade.gd`, after Journal) builds from `view()`: steps come from the ledger, so a goal removed from the ledger shows the steps that were done. Test: `tests/goal_history_smoke.gd`.

## Overnight goals (2026-12-01)

Ledger goals for the actions added overnight, each gated by a world fact in `_goal_context` so the shortlist offers them only when the world would accept the first step: `marigold.bread_for_the_commons` and `posy.bread_for_the_commons` (bake, then leave the loaves at the commons; fact `bread.can_bake`), `alder.post_round` (collect, then deliver; `post.round_waiting`; the deliver step's place is overridden to the next door like the den), `hazel.story_evening` (18 to 24), `tobias.cross_once_more` (`punt.mended`), `tobias.see_the_bloom` (`far_bank.bloom`), `core.play_together` (the four children; in its own file `core/play.json` because `goal_ledger_smoke` loads the six original core files against a fixed place list) and `core.quench_thirst`. Gating by fact matters: `goal_pack_smoke` fails when an owner's open personal goal is squeezed off the eight-goal shortlist.
Also `marigold.tend_the_chilled` (fact `remedy.patient_waiting`) and `core.light_the_lanes` (gnomes; fact `lanes.dark_post`, in `core/lanterns.json`). Their ledger places are placeholders: the world routes `bring_remedy` to the patient and `light_lane_lantern` to the nearest dark post, and `_goal_target_overrides` names those targets.
