extends SceneTree

# The active-goal step runner: the model names a goal once, the world runs the remaining steps.

const WORLD := preload("res://scripts/world.gd")
const TEST_PACK := """{
  "schema_version": 1, "pack": "test",
  "actions": [
    {"id": "test.use_berry", "label": "Use a packed berry", "place": "garden", "minutes": 5,
     "legacy_action": "garden", "requires_items": {"packed_berry": 1}}
  ],
  "goals": [
    {"id": "test.chain", "label": "Garden round", "category": "garden", "tags": ["work"],
     "description": "Three passes over the beds.", "who": {"ids": ["marigold"]},
     "steps": [{"action": "core.tend_plot", "repeat": 3}], "cooldown_minutes": 60},
    {"id": "test.needs_berry", "label": "Berry garden round", "category": "garden", "tags": ["work"],
     "description": "Tend, then use a berry the resident does not have.", "who": {"ids": ["marigold"]},
     "steps": [{"action": "core.tend_plot"}, {"action": "test.use_berry"}], "cooldown_minutes": 60}
  ]
}"""

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://goal-chain-runner-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	_load_test_goals(world)
	check(world.goal_ledger.errors.is_empty(), "the test goals load beside the core pack (%s)" % str(world.goal_ledger.errors))
	var marigold: GladeResident = world._conversation_resident("marigold")
	_idle(marigold, 10.0)

	# --- Three steps, one model reply -----------------------------------------------------------
	var replies := 0
	world.apply_thoughts({"marigold": {"thought": "Round the beds.", "goal": "test.chain"}}, {"marigold": ["garden"]})
	replies += 1
	check(_done_count(world) == 1 and marigold.intent == "garden", "the model's one reply starts step 1 of 3")
	var state: Dictionary = world.goal_progress.residents.marigold
	check(int(state.failures) == 0 and absf(float(state.commitment) - 1.0 / 3.0) < 0.01,
		"the open goal carries failures and commitment (%s)" % str(state))
	# Mid-step the resident is busy: the runner leaves them alone.
	marigold.trail = [Vector2(1, 1)]
	world._continue_active_goals()
	check(_done_count(world) == 1, "a walking resident is not advanced")
	_idle(marigold, 10.0)
	# The request path continues the chain and keeps the resident out of the model's batch.
	var contexts := world.perception(false, true)
	check(_done_count(world) == 2 and not _has_context(contexts, "marigold"),
		"building a model request runs step 2 itself and leaves Marigold out of it")
	_idle(marigold, 10.0)
	world.advance()  # The per-tick call finishes the goal with no model at all.
	check(not world.goal_progress.residents.has("marigold")
		and (world.goal_progress.last_done.marigold as Dictionary).has("test.chain"),
		"step 3 completes the goal on a world tick and starts its cooldown")
	check(replies == 1 and _events_with(world, "kept going with garden round") == 2,
		"two continued steps, one model reply, two event lines")

	# --- An interrupt abandons the goal ------------------------------------------------------
	world.goal_progress.last_done.marigold.erase("test.chain")
	_idle(marigold, 10.0)
	world.apply_thoughts({"marigold": {"thought": "Round again.", "goal": "test.chain"}}, {"marigold": ["garden"]})
	_idle(marigold, 85.0)
	world._continue_active_goals()
	check(not world.goal_progress.residents.has("marigold"), "hunger at 85 drops a non-food goal")
	check((world.goal_progress.last_done.marigold as Dictionary).has("test.chain"), "the abandoned goal is on cooldown")
	var memories := world.recent_memories(marigold)
	check(memories.any(func(line: String) -> bool: return line.begins_with("I left garden round unfinished when hunger")),
		"the abandon is a memory line for the thought writer (%s)" % str(memories))
	check(_events_with(world, "left garden round unfinished") == 1, "the abandon is an event")
	check(world._inference_batch_ids().has("marigold"), "after an abandon the resident is back in the model queue")
	var shortlist: Array = world.goal_ledger.shortlist(world._goal_context(marigold))
	check(not shortlist.any(func(goal: Dictionary) -> bool: return goal.id == "test.chain"),
		"the cooldown keeps the dropped goal off the shortlist")

	# --- A step that fails twice in a row abandons ----------------------------------------------
	_idle(marigold, 10.0)
	world.apply_thoughts({"marigold": {"thought": "Berries.", "goal": "test.needs_berry"}}, {"marigold": ["garden"]})
	_idle(marigold, 10.0)
	world._continue_active_goals()
	check(world.goal_progress.residents.has("marigold") and int(world.goal_progress.residents.marigold.failures) == 1,
		"one failed validation is counted but the goal stays open")
	world._continue_active_goals()
	check(not world.goal_progress.residents.has("marigold")
		and str(world.goal_progress.abandoned.marigold.reason).contains("next step"),
		"the second failure abandons the goal")

	# --- Too long open ----------------------------------------------------------------------
	world.goal_progress.last_done.marigold.clear()
	_idle(marigold, 10.0)
	world.apply_thoughts({"marigold": {"thought": "Round.", "goal": "test.chain"}}, {"marigold": ["garden"]})
	world.minute += WORLD.GOAL_MAX_OPEN_MINUTES + 1
	_idle(marigold, 10.0)
	world._continue_active_goals()
	check(not world.goal_progress.residents.has("marigold"), "a goal open past 360 minutes is dropped")

	# --- Save and reopen mid-chain ---------------------------------------------------------------
	world.goal_progress.last_done.marigold.clear()
	world.goal_progress.abandoned.clear()
	_idle(marigold, 10.0)
	world.apply_thoughts({"marigold": {"thought": "Round.", "goal": "test.chain"}}, {"marigold": ["garden"]})
	_idle(marigold, 10.0)
	world._continue_active_goals()
	check(_done_count(world) == 2, "two of three steps are done before the save")
	check(world.persist(), "the world saves mid-chain")
	world.free()
	await process_frame
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	_load_test_goals(reopened)
	var saved: Dictionary = reopened.journal.read("world")
	reopened.goal_progress = reopened.goal_ledger.restore_progress(saved.get("goal_ledger"))
	var back: Dictionary = reopened.goal_progress.residents.get("marigold", {})
	check(back.get("goal") == "test.chain" and (back.done as Array).size() == 2 and back.has("failures")
		and absf(float(back.commitment) - 2.0 / 3.0) < 0.01, "the open goal, its steps, failures and commitment survive (%s)" % str(back))
	var resumed: GladeResident = reopened._conversation_resident("marigold")
	_idle(resumed, 10.0)
	reopened._continue_active_goals()
	check(not reopened.goal_progress.residents.has("marigold")
		and (reopened.goal_progress.last_done.marigold as Dictionary).has("test.chain"),
		"the reopened world finishes the chain with no model")

	# --- A legacy entry without the new fields loads ----------------------------------------------
	var legacy: Dictionary = reopened.goal_ledger.restore_progress({"schema": 1,
		"residents": {"marigold": {"goal": "test.chain", "done": ["core.tend_plot"], "started": 5}}, "last_done": {}})
	var old_entry: Dictionary = legacy.residents.get("marigold", {})
	check((old_entry.done as Array).size() == 1 and int(old_entry.failures) == 0 and float(old_entry.commitment) == 0.0
		and (legacy.abandoned as Dictionary).is_empty(), "a save without failures, commitment or abandoned notes loads with defaults")
	reopened.free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Goal chain runner checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

# Reloads the ledger with the shipped garden pack plus the test pack.
func _load_test_goals(world: GladeWorld) -> void:
	var sources := {"res://resources/goals/test/test.json": TEST_PACK}
	for path: String in ["res://resources/goals/vocabulary.json", "res://resources/goals/core/garden.json"]:
		sources[path] = FileAccess.get_file_as_string(path)
	world.goal_ledger.load_sources(sources,
		{"known_places": WORLD.LANDMARKS.keys(), "known_items": WORLD.INVENTORY_ITEMS.keys()})

func _idle(actor: GladeResident, hunger: float) -> void:
	actor.trail.clear()
	actor.until = -1
	actor.hunger = hunger

func _done_count(world: GladeWorld) -> int:
	return (world.goal_progress.residents.get("marigold", {}).get("done", []) as Array).size()

func _has_context(contexts: Array[Dictionary], resident_id: String) -> bool:
	for context: Dictionary in contexts:
		if context.get("id") == resident_id:
			return true
	return false

func _events_with(world: GladeWorld, text: String) -> int:
	var count := 0
	for event: Dictionary in world.events:
		if str(event.text).to_lower().contains(text):
			count += 1
	return count

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
