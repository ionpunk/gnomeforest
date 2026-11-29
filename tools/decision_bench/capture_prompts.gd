extends SceneTree
## #225 decision benchmark: captures realistic decision prompts from the live world WITHOUT any
## inference. Debug/test only; it changes no game behaviour.
##
## Run (headless, CPU only, no model, no network):
##   godot --headless --path . --script res://tools/decision_bench/capture_prompts.gd -- [--out=DIR] [--count=220] [--seed=225] [--print-valid]
## Writes DIR/prompts.jsonl (default res://.development/decision-bench/, git-ignored), DIR/game_system.txt
## and DIR/meta.json. Deterministic for a given seed and commit.
##
## Each record is one resident decision: a state text, a question, and an option list. Options are the
## world's real offered actions (the same filter perception() uses) plus "decoys" the world would reject
## (so an invalid-proposal rate is measurable). Every option carries its world validity. Ledger records
## use the goal-ledger shortlist (not wired into the live game yet; context built per goal-ledger.md).
## Gold records come from tools/decision_bench/gold_scenarios.json (draft gold for Kevin to review).

const WORLD := preload("res://scripts/world.gd")
const LEDGER := preload("res://scripts/goal_ledger.gd")
const SUGGESTION := preload("res://scripts/resident_suggestion.gd")
const GOLD_PATH := "res://tools/decision_bench/gold_scenarios.json"
const GOALS_DIRECTORY := "res://resources/goals"
const ITEMS := ["packed_berry", "clover_sprig", "ridge_stone"]
const HOURS := [0.5, 3.0, 5.5, 6.5, 8.0, 8.5, 9.5, 10.5, 11.0, 12.5, 13.5, 14.5, 15.5, 16.5, 17.5, 18.5, 20.0, 21.5, 23.0]
const WEATHERS := [0, 1, 2]  # clear, mist, drizzle
const HUNGERS := [8, 20, 35, 50, 65, 80, 95]
const DECOY_COUNTS := [0, 0, 2, 4, 8, 14, 22]
const SPOTS := ["home", "garden", "berries", "clover", "stump", "post", "brook", "den", "fern",
	"pond_shore", "marsh", "mine", "lookout", "flower_opening", "ridge_cairn"]
const RESIDENT_WEIGHTS := {"himp": 5, "pip": 3, "bramble": 2, "moss": 2, "owl": 3, "scratchy": 1,
	"wolfy": 1, "rowan": 1, "ripple": 1}
const STATES := ["idle", "idle", "idle", "busy", "resting"]
const QUESTION := "What should this resident do next?"

var world: GladeWorld
var rng := RandomNumberGenerator.new()
var brain: GladeBrain
var ledger: Object
var failures := 0
var out_dir := ""
var print_valid := false

func _initialize() -> void:
	call_deferred("_run")

func _arg(name: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % name):
			return argument.get_slice("=", 1)
	return fallback

func _run() -> void:
	var count := int(_arg("count", "220"))
	var seed_value := int(_arg("seed", "225"))
	print_valid = OS.get_cmdline_user_args().has("--print-valid")
	out_dir = _arg("out", ProjectSettings.globalize_path("res://.development/decision-bench"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	rng.seed = seed_value
	var scratch := "user://decision-bench-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scratch))
	world = WORLD.new()
	root.add_child(world)
	world.open_world(scratch, false)
	await process_frame
	brain = GladeBrain.new()
	ledger = LEDGER.new()
	ledger.load_directory(GOALS_DIRECTORY, {"known_places": WORLD.LANDMARKS.keys(), "known_items": ITEMS})
	var records: Array[Dictionary] = []
	# Gold first so its ids are stable regardless of --count.
	var gold: Array = _read_gold()
	for index in range(gold.size()):
		var record := _gold_record(gold[index], index)
		if not record.is_empty():
			records.append(record)
	var gold_count := records.size()
	var ledger_target := int(round(count * 0.14))
	var action_target := count - ledger_target
	for index in range(action_target):
		records.append(_random_record("p%04d" % (index + 1), "action"))
	for index in range(ledger_target):
		records.append(_random_record("l%04d" % (index + 1), "ledger"))
	var lines := PackedStringArray()
	for record in records:
		lines.append(JSON.stringify(record))
	_write(out_dir.path_join("prompts.jsonl"), "\n".join(lines) + "\n")
	var system_text := GladeBrain.SYSTEM
	_write(out_dir.path_join("game_system.txt"), system_text)
	var meta := {"seed": seed_value, "records": records.size(), "gold": gold_count,
		"commit": BuildRevision.current(), "godot": Engine.get_version_info().string,
		"action_records": action_target, "ledger_records": ledger_target,
		"option_sizes": _size_histogram(records), "validity_rate": _validity_rate(records),
		"note": "Prompts captured without inference. Gold is DRAFT gold for Kevin to review."}
	_write(out_dir.path_join("meta.json"), JSON.stringify(meta, "  "))
	print("Captured %d prompts (%d gold, %d action, %d ledger) to %s" % [
		records.size(), gold_count, action_target, ledger_target, out_dir])
	print("Option-list sizes: %s" % JSON.stringify(meta.option_sizes))
	print("Share of offered options that are world-valid: %.2f" % float(meta.validity_rate))
	if failures > 0:
		push_error("%d capture problems" % failures)
	brain.free()
	world.free()
	quit(1 if failures > 0 else 0)

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("cannot write " + path)
		failures += 1
		return
	file.store_string(text)
	file.close()

func _read_gold() -> Array:
	if not FileAccess.file_exists(GOLD_PATH):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GOLD_PATH))
	if parsed is Dictionary and parsed.get("scenarios") is Array:
		return parsed.scenarios
	push_error("gold_scenarios.json is not {scenarios: [...]}")
	failures += 1
	return []

func _size_histogram(records: Array[Dictionary]) -> Dictionary:
	var histogram := {}
	for record in records:
		var size := int(record.options.size())
		var bucket := "1-3" if size <= 3 else "4-6" if size <= 6 else "7-10" if size <= 10 \
			else "11-20" if size <= 20 else "21+"
		histogram[bucket] = int(histogram.get(bucket, 0)) + 1
	return histogram

func _validity_rate(records: Array[Dictionary]) -> float:
	var valid := 0
	var total := 0
	for record in records:
		for option: Dictionary in record.options:
			total += 1
			valid += 1 if bool(option.valid) else 0
	return float(valid) / maxf(1.0, float(total))

# --- Scenario setup ------------------------------------------------------------------------------

func _actor(resident_id: String) -> GladeResident:
	for actor in world.cast:
		if actor.id == resident_id:
			return actor
	return null

func _reset_world() -> void:
	world.foods = {"berries": 4, "clover": 4}
	world.notes.clear()
	world.visitor_tree_rustle = {}
	world.has_visitor_acorn = false
	world.garden_plot_growth = [0, 0, 0]
	world.last_social = -120
	world.last_flute_day = -1
	world.last_mine_work_day = -1
	world.last_western_visit_day = -1
	world.last_lookout_visit_day = -1
	world.shared_path_project = {}
	for actor in world.cast:
		actor.relationships = {}
		actor.trail.clear()
		actor.until = 0
		actor.intent = ""
		actor.goal_activity = ""
		actor.goal_target = ""
		actor.last_action_result = ""
		actor.wanderlust_progress = 0.0
		actor.wanderlust_phase = ""
	world.resident_inventory = {}

func _apply_scenario(spec: Dictionary) -> GladeResident:
	_reset_world()
	var actor := _actor(str(spec.resident))
	var day := int(spec.get("day", 0))
	world.minute = day * WORLD.DAY + roundi(float(spec.hour) * 60.0)
	world.set_manual_weather(int(spec.get("weather", 0)))
	var spot_name := str(spec.get("at", "home"))
	var spot: Vector2 = WORLD.LANDMARKS.get(spot_name, WORLD.LANDMARKS.home)
	if spot_name == "nest" and actor is OwlResident:
		spot = actor.nest
	actor.spot = spot
	actor.position = spot
	actor.hunger = float(spec.get("hunger", 24))
	var flags: Array = spec.get("flags", [])
	if flags.has("note"):
		world.notes.append({"text": "I hope the carrots do well this season.", "minute": world.minute - 90, "read": false})
	if flags.has("berries_empty"):
		world.foods.berries = 0
	if flags.has("clover_empty"):
		world.foods.clover = 0
	if flags.has("carrot_ready"):
		world.garden_plot_growth = [WORLD.CARROT_TENDINGS, WORLD.CARROT_TENDINGS, 1]
	if flags.has("acorn"):
		world.has_visitor_acorn = true
	if flags.has("rustle"):
		world.visitor_tree_rustle = {"x": spot.x + 12.0, "y": spot.y, "minute": world.minute - 2,
			"expires_at": world.minute + 40, "handled": false, "sequence": 3}
	if flags.has("bond"):
		for peer in world.cast:
			if peer != actor and peer.id != "ripple":
				actor.relationships[peer.id] = 2
				peer.relationships[actor.id] = 2
				break
	if flags.has("berry_pocket"):
		world.resident_inventory[actor.id] = {"packed_berry": 1}
	if flags.has("clover_pocket"):
		world.resident_inventory[actor.id] = {"clover_sprig": 1}
	if flags.has("stone_pocket"):
		world.resident_inventory[actor.id] = {"ridge_stone": 1}
	if flags.has("wander_ready"):
		actor.wanderlust_progress = WORLD.WANDERLUST_THRESHOLD
	if flags.has("recent_social"):
		world.last_social = world.minute - 10
	var state := str(spec.get("state", "idle"))
	if state == "busy":
		actor.intent = str(spec.get("busy_action", "forage"))
		var busy_goal := SUGGESTION.goal_for(actor.intent, WORLD.ACTIONS, {})
		actor.goal_activity = busy_goal.activity
		actor.goal_target = busy_goal.target
		actor.until = world.minute + 14
	elif state == "resting":
		actor.intent = "den" if actor.id != "himp" else "rest"
		var rest_goal := SUGGESTION.goal_for(actor.intent, WORLD.ACTIONS, {})
		actor.goal_activity = rest_goal.activity
		actor.goal_target = rest_goal.target
		actor.until = world.minute + 40
	if flags.has("last_result_ok"):
		actor.last_action_result = "Finished the last activity without trouble."
	elif flags.has("last_result_blocked"):
		actor.last_action_result = "The last choice could not be done; the place was unavailable."
	return actor

# --- Option building -----------------------------------------------------------------------------

func _action_validity(actor: GladeResident, action: String) -> Dictionary:
	if actor.id == "ripple":
		return {"valid": actor.ROUTINES.has(action), "reason": "" if actor.ROUTINES.has(action) else "not a pond routine"}
	if not world._can_do(actor, action):
		return {"valid": false, "reason": "the world rejects it right now (preconditions)"}
	if not world._model_schedule_allows(actor, action):
		return {"valid": false, "reason": "outside this resident's allowed hours"}
	if not world._has_action_route(actor, action):
		return {"valid": false, "reason": "no route from here"}
	return {"valid": true, "reason": ""}

func _action_option(actor: GladeResident, action: String, overrides: Dictionary, source: String) -> Dictionary:
	var validity := _action_validity(actor, action)
	var label := ""
	var target := ""
	if WORLD.ACTIONS.has(action):
		label = str(WORLD.ACTIONS[action][1])
		target = str(overrides.get(action, WORLD.ACTIONS[action][0]))
	elif actor.id == "ripple":
		label = str(actor.ROUTINES[action][0])
		target = "pond_water"
	else:
		label = action
	var option := {"id": action, "label": label, "target": target, "valid": bool(validity.valid),
		"source": source}
	if not bool(validity.valid):
		option["reason"] = str(validity.reason)
	return option

func _build_action_options(actor: GladeResident, offered: Array, decoy_count: int,
		overrides: Dictionary, local_rng: RandomNumberGenerator) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for action: String in offered:
		options.append(_action_option(actor, action, overrides, "world_offer"))
	var pool: Array[String] = []
	for action: String in WORLD.ACTIONS:
		if not offered.has(action):
			pool.append(action)
	_shuffle(pool, local_rng)
	var wanted := decoy_count
	# Never hand a model a one-option list: it would measure nothing.
	wanted = maxi(wanted, 3 - options.size())
	for index in range(mini(wanted, pool.size())):
		if options.size() >= 30:
			break
		options.append(_action_option(actor, pool[index], overrides, "decoy"))
	var shuffled: Array = options.duplicate()
	_shuffle(shuffled, local_rng)
	var result: Array[Dictionary] = []
	for option: Dictionary in shuffled:
		result.append(option)
	return result

func _shuffle(values: Array, local_rng: RandomNumberGenerator) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := local_rng.randi_range(0, i)
		var held: Variant = values[i]
		values[i] = values[j]
		values[j] = held

# --- Records -------------------------------------------------------------------------------------

func _pick_weighted(weights: Dictionary) -> String:
	var total := 0
	for key: String in weights:
		total += int(weights[key])
	var roll := rng.randi_range(1, total)
	for key: String in weights:
		roll -= int(weights[key])
		if roll <= 0:
			return key
	return str(weights.keys()[0])

func _random_spec(kind: String) -> Dictionary:
	var resident_id := "himp" if kind == "ledger" and rng.randf() < 0.75 else _pick_weighted(RESIDENT_WEIGHTS)
	var spec := {"resident": resident_id, "hour": HOURS[rng.randi_range(0, HOURS.size() - 1)],
		"weather": WEATHERS[rng.randi_range(0, WEATHERS.size() - 1)],
		"hunger": HUNGERS[rng.randi_range(0, HUNGERS.size() - 1)],
		"day": rng.randi_range(0, 11), "state": STATES[rng.randi_range(0, STATES.size() - 1)],
		"at": SPOTS[rng.randi_range(0, SPOTS.size() - 1)], "decoys": DECOY_COUNTS[rng.randi_range(0, DECOY_COUNTS.size() - 1)]}
	if kind == "ledger":
		spec["state"] = "idle"
	var flags: Array = []
	for flag in ["note", "berries_empty", "carrot_ready", "acorn", "rustle", "bond", "berry_pocket",
			"clover_pocket", "stone_pocket", "wander_ready", "last_result_ok", "last_result_blocked", "clover_empty"]:
		if rng.randf() < 0.22:
			flags.append(flag)
	spec["flags"] = flags
	var busy_pool := ["forage", "social", "garden", "brook", "fern"]
	spec["busy_action"] = busy_pool[rng.randi_range(0, busy_pool.size() - 1)]
	return spec

func _random_record(record_id: String, kind: String) -> Dictionary:
	var spec := _random_spec(kind)
	var local := RandomNumberGenerator.new()
	local.seed = hash(record_id) ^ int(rng.seed)
	return _record(record_id, kind, spec, local, {})

func _gold_record(entry: Variant, index: int) -> Dictionary:
	if not entry is Dictionary:
		return {}
	var spec: Dictionary = entry
	var record_id := "g%02d" % (index + 1)
	var local := RandomNumberGenerator.new()
	local.seed = hash(record_id) ^ 225
	var kind := str(spec.get("kind", "action"))
	return _record(record_id, kind, spec, local, spec)

func _record(record_id: String, kind: String, spec: Dictionary, local: RandomNumberGenerator,
		gold: Dictionary) -> Dictionary:
	var actor := _apply_scenario(spec)
	if actor == null:
		push_error("%s: unknown resident %s" % [record_id, str(spec.resident)])
		failures += 1
		return {}
	var batch := world.perception(false)
	var context: Dictionary = {}
	for entry in batch:
		if str(entry.id) == actor.id:
			context = entry
	var overrides := world._goal_target_overrides(actor)
	var record := {"id": record_id, "kind": kind, "resident": actor.id, "name": actor.label,
		"species": actor.species, "hour": snappedf(float(spec.hour), 0.01), "day": int(spec.get("day", 0)) + 1,
		"weather": WORLD.WEATHER_CYCLE.weather_name(world.weather_cycle.weather_type),
		"hunger": roundi(actor.hunger), "resident_state": str(spec.get("state", "idle")),
		"nocturnal": bool(actor.get_meta("nocturnal_schedule", false)),
		"flags": spec.get("flags", []), "question": QUESTION}
	var options: Array[Dictionary] = []
	var offered: Array = context.get("offered_actions", []).duplicate()
	if kind == "ledger":
		options = _ledger_options(actor, context, local, int(spec.get("decoys", 0)))
		record["state"] = _state_text(actor, context, "ledger")
		record["question"] = "Which goal should this resident pursue next?"
	else:
		options = _build_action_options(actor, offered, int(spec.get("decoys", 0)), overrides, local)
		record["state"] = _state_text(actor, context, "action")
	record["options"] = options
	record["world_offered_ids"] = offered if kind == "action" else []
	var valid_ids: Array = []
	for option: Dictionary in options:
		if bool(option.valid):
			valid_ids.append(option.id)
	record["valid_ids"] = valid_ids
	seed(hash(record_id))  # brain._thought_focus picks a fact with the global RNG
	record["game_user"] = _game_user(actor, context, options, kind)
	if not gold.is_empty():
		var expected: Array = gold.get("expected", [])
		var ids: Array = []
		for option: Dictionary in options:
			ids.append(option.id)
		for id: Variant in expected:
			if not valid_ids.has(id):
				push_error("%s: expected option %s is not a valid option here (valid: %s)" % [record_id, str(id), str(valid_ids)])
				failures += 1
		record["gold"] = {"expected": expected, "rationale": str(gold.get("rationale", "")),
			"status": "draft gold for Kevin to review"}
		record["scenario_name"] = str(gold.get("name", ""))
	if print_valid:
		print("%s %s %s h=%.1f hunger=%d %s | valid: %s" % [record_id, actor.id, record.weather,
			float(spec.hour), roundi(actor.hunger), str(spec.get("flags", [])), str(valid_ids)])
	return record

func _ledger_options(actor: GladeResident, _context: Dictionary, local: RandomNumberGenerator,
		extra: int) -> Array[Dictionary]:
	var ctx := _ledger_context(actor)
	var shortlist: Array = ledger.shortlist(ctx)
	var seen := {}
	var options: Array[Dictionary] = []
	for entry: Dictionary in shortlist:
		seen[entry.id] = true
		options.append(_ledger_option(ctx, str(entry.id), "ledger_shortlist"))
	var rest: Array = []
	for id: String in ledger.goals:
		if not seen.has(id):
			rest.append(id)
	_shuffle(rest, local)
	var wanted := maxi(mini(extra, rest.size()), 3 - options.size())
	for index in range(mini(wanted, rest.size())):
		options.append(_ledger_option(ctx, str(rest[index]), "decoy"))
	var shuffled: Array = options.duplicate()
	_shuffle(shuffled, local)
	var result: Array[Dictionary] = []
	for option: Dictionary in shuffled:
		result.append(option)
	return result

func _ledger_option(ctx: Dictionary, goal_id: String, source: String) -> Dictionary:
	var goal: Dictionary = ledger.goals[goal_id]
	var verdict: Dictionary = ledger.validate_proposal(ctx, {"goal": goal_id})
	var option := {"id": goal_id, "label": str(goal.label), "target": "",
		"detail": str(goal.get("description", "")), "valid": bool(verdict.ok), "source": source,
		"next_steps": verdict.get("next_steps", [])}
	if not bool(verdict.ok):
		option["reason"] = "%s: %s" % [str(verdict.code), str(verdict.reason)]
	return option

func _ledger_context(actor: GladeResident) -> Dictionary:
	var place := ""
	for landmark: String in WORLD.LANDMARKS:
		if actor.spot.distance_to(WORLD.LANDMARKS[landmark]) <= 24.0:
			place = landmark
	var weather: String = ["clear", "mist", "drizzle"][int(world.weather_cycle.weather_type)]
	var held: Dictionary = world.resident_inventory.get(actor.id, {})
	return {"resident_id": actor.id, "species": actor.species, "traits": actor.profile_personality(),
		"needs": {"hunger": actor.hunger}, "inventory": held.duplicate(), "inventory_slots": WORLD.INVENTORY_SLOT_LIMIT,
		"item_limits": {"packed_berry": 2, "clover_sprig": 2, "ridge_stone": 2},
		"at_place": place, "places": WORLD.LANDMARKS.keys(), "minute": posmod(world.minute, WORLD.DAY),
		"weather": weather,
		"facts": {"garden.empty_bed": world.garden_lifecycle.next_empty_bed() >= 0,
			"garden.ready_count": world.garden_ready_count(),
			"bond.familiar_neighbor": world._has_familiar_bond(actor),
			"forage.berries_available": world.forage_ecology.available("berries", world.minute, world.foods),
			"mailbox.unread": world._unread_note() >= 0},
		"last_done": {}, "done_today": {}}

# Natural-language state for decision-style models (not the game's JSON prompt).
func _state_text(actor: GladeResident, context: Dictionary, kind: String) -> String:
	var needs: Dictionary = context.get("needs", {})
	var lines: PackedStringArray = []
	lines.append("%s is %s %s living in a quiet forest grove. %s" % [actor.label,
		"an" if actor.species.left(1) in ["a", "e", "i", "o", "u"] else "a", actor.species,
		str(context.get("character", {}).get("voice", ""))])
	var personality: Dictionary = context.get("character", {}).get("personality", {})
	if not personality.is_empty():
		var parts := PackedStringArray()
		for trait_name: String in personality:
			parts.append("%s %d/5" % [trait_name, int(personality[trait_name])])
		lines.append("Personality (1 low, 5 high): " + ", ".join(parts) + ".")
	lines.append("Usual activities: %s. %s" % [str(context.get("character", {}).get("usual_activities", "")),
		world.typical_schedule_hint(actor)])
	lines.append("It is %s (%s), day %d, with %s." % [str(context.get("time", "")),
		str(context.get("time_period", "")), int(context.get("day", 1)), str(context.get("weather", ""))])
	lines.append("Hunger is %d out of 100 (%s)." % [int(needs.get("hunger", 0)), str(needs.get("hunger_level", ""))])
	lines.append("Mood: %s. Currently: %s." % [str(context.get("mood", "")), str(context.get("activity", ""))])
	var location: Dictionary = context.get("location", {})
	if not str(location.get("place", "")).is_empty():
		lines.append("Location: %s." % str(location.place))
	var nearby: Dictionary = context.get("nearby", {})
	if not nearby.get("places", []).is_empty():
		lines.append("Nearby places: %s." % ", ".join(PackedStringArray(nearby.places)))
	if not nearby.get("residents", []).is_empty():
		lines.append("Nearby residents: %s." % ", ".join(PackedStringArray(nearby.residents)))
	var items: Array = context.get("inventory", {}).get("items", [])
	if not items.is_empty():
		var held := PackedStringArray()
		for item: Dictionary in items:
			held.append("%d %s" % [int(item.quantity), str(item.name)])
		lines.append("Carrying: %s." % ", ".join(held))
	if not str(context.get("last_action_result", "")).is_empty():
		lines.append("Last result: %s" % str(context.last_action_result))
	for event: Variant in context.get("recent_events", []):
		lines.append("Recent event: %s" % str(event))
	for relationship: Variant in context.get("relationships", []):
		lines.append("Knows %s (familiarity %d)." % [str(relationship.resident), int(relationship.familiarity)])
	if context.has("mailbox"):
		lines.append("Letter post: %d unread note(s)." % int(context.mailbox.get("unread_count", 0)))
	if not context.get("visitor_disturbance", {}).is_empty():
		lines.append("A nearby tree just rustled after a visitor touched it.")
	if world.has_visitor_acorn and actor.id == "himp":
		lines.append("A small acorn sits beside the letter post.")
	if kind == "ledger":
		lines.append("Goals are multi-step intentions; pick the one that best fits now.")
	return "\n".join(lines)

# The user message the game would send (GladeBrain._prompt_context for one resident), with the
# offered list replaced by the benchmark option list so the baseline can be scored for validity.
func _game_user(actor: GladeResident, context: Dictionary, options: Array[Dictionary], kind: String) -> String:
	var copy := context.duplicate(true)
	var ids: Array = []
	var goals: Array = []
	for option: Dictionary in options:
		ids.append(option.id)
		if kind == "ledger":
			goals.append({"activity": str(option.label), "target": str(option.get("detail", ""))})
		elif WORLD.ACTIONS.has(str(option.id)):
			goals.append(SUGGESTION.goal_for(str(option.id), WORLD.ACTIONS, world._goal_target_overrides(actor)))
		else:
			goals.append({"activity": str(option.id), "target": "pond_water"})
	copy["offered_actions"] = ids
	copy["offered_goals"] = goals
	var typed: Array[Dictionary] = [copy]
	var prompt: Array[Dictionary] = brain._prompt_context(typed, 1)
	return JSON.stringify(prompt)
