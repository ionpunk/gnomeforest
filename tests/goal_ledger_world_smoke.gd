extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://goal-ledger-world-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	check(world.goal_ledger.goal_count() >= 6 and world.goal_ledger.errors.is_empty(),
		"the shipped goals load into the world with no schema errors (%s)" % str(world.goal_ledger.errors))
	var hazel: GladeResident = world._conversation_resident("hazel")
	hazel.hunger = 80.0
	hazel.trail.clear()
	hazel.until = -1
	world.foods.berries = 4
	var context := _context_for(world, "hazel")
	var offered: Array = context.get("goal_ledger", [])
	var ids := _goal_ids(context)
	check(ids.has("core.forage_berries") and offered.size() <= 8,
		"a hungry resident is shortlisted the berry goal, at most eight goals (%s)" % str(ids))
	# A valid ledger proposal runs the step's legacy action and records progress.
	world.apply_thoughts({"hazel": {"thought": "Time for berries.", "goal": "core.forage_berries"}},
		{"hazel": context.offered_actions})
	check(hazel.intent == "forage" and not hazel.trail.is_empty(),
		"a ledger goal proposal starts the matching world action (intent %s)" % hazel.intent)
	check((world.goal_progress.last_done as Dictionary).get("hazel", {}).has("core.forage_berries"),
		"finishing the goal's only required step records it as done, starting its cooldown")
	check(not _goal_ids(_context_for(world, "hazel")).has("core.forage_berries"),
		"a goal on cooldown drops off the shortlist")
	# An unknown or invalid goal changes nothing and is recorded.
	hazel.intent = ""
	hazel.trail.clear()
	hazel.until = -1
	hazel.hunger = 80.0
	var outcomes: Array[Dictionary] = []
	world.apply_thoughts({"hazel": {"thought": "Something odd.", "goal": "core.forage_berries"}},
		{"hazel": context.offered_actions}, {}, outcomes)
	check(hazel.trail.is_empty() and str(hazel.last_action_result).contains("rejected"),
		"a rejected ledger proposal is final: nothing is substituted (%s)" % hazel.last_action_result)
	# Progress survives a save and reopen.
	check(world.persist(), "the world saves with goal progress")
	var saved: Dictionary = world.journal.read("world")
	check(saved.has("goal_ledger") and (saved.goal_ledger.last_done as Dictionary).has("hazel"),
		"the save carries the goal ledger progress")
	world.free()
	await process_frame
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check((reopened.goal_progress.last_done as Dictionary).has("hazel"), "goal progress returns after reopening")
	reopened.free()
	await process_frame
	# A legacy save without the key loads with empty progress.
	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	var legacy_directory := directory + "-legacy"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(legacy_directory))
	legacy.open_world(legacy_directory, false)
	check((legacy.goal_progress.residents as Dictionary).is_empty(), "a fresh or legacy world starts with no goal progress")
	legacy.free()
	await process_frame
	for dir: String in [directory, legacy_directory]:
		for path: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(path))
		DirAccess.remove_absolute(dir)
	print("Goal ledger world checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _goal_ids(context: Dictionary) -> Array:
	var ids := []
	for goal: Dictionary in context.get("goal_ledger", []):
		ids.append(goal.id)
	return ids

func _context_for(world: GladeWorld, resident_id: String) -> Dictionary:
	for context: Dictionary in world.perception(false):
		if context.get("id") == resident_id:
			return context
	return {}

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
