extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _check_routine_arrival_and_rate_limit()
	print("Flower seed spreading smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_routine_arrival_and_rate_limit() -> void:
	var directory := _directory("flower-spread-seeds")
	var world := _open_world(directory)
	var pip: GladeResident = world._conversation_resident("pip")
	var endpoint: Vector2 = WORLD.LANDMARKS.flower_opening
	var flower_path: PackedVector2Array = world.map_grid.get_point_path(
		world._cell(pip.spot), world._cell(endpoint))
	world.minute = 3 * WORLD.DAY + 8 * 60
	pip.hunger = 60.0
	check(world._can_do(pip, "graze"),
		"Pip's meal need stays ahead of low-priority seed spreading")
	pip.hunger = 0.0
	world.minute = 3 * WORLD.DAY + 15 * 60
	check(world._can_do(pip, "lookout"),
		"Pip's scheduled lookout visit stays ahead of seed spreading")
	world.minute = 3 * WORLD.DAY + 8 * 60
	check(flower_path.size() > 1 and flower_path[flower_path.size() - 1] == endpoint,
		"the Flower Opening endpoint is connected by the existing trail grid")
	check(world._can_do(pip, "spread_seeds"),
		"a calm Pip is eligible to spread seeds")
	var pip_context := _resident_context(world.perception(false), "pip")
	check(pip_context.offered_actions.has("spread_seeds"),
		"the model receives seed spreading as an option when eligible")
	world.apply_thoughts({"pip": {"action": "spread_seeds", "thought": ""}}, {}, {"pip": pip_context})
	check(pip.goal_target == "flower_opening" and not pip.trail.is_empty()
		and world.flower_stewardship.stage == 0,
		"choosing the action routes to the opening without changing stewardship before arrival")
	var food_before: Dictionary = world.foods.duplicate(true)
	var garden_before: Array[int] = world.garden_plot_growth.duplicate()
	var garden_count_before: int = world.garden
	var meals_before: Dictionary = world.meals_eaten.duplicate(true)
	var hunger_before: float = pip.hunger
	pip.spot = endpoint
	pip.trail.clear()
	world._arrive(pip)
	check(world.flower_stewardship.stage == 1
		and world.flower_stewardship.last_transition_day == 3
		and _event_count(world, "Pip spread seeds in the Flower Opening.") == 1,
		"successful Pip arrival advances one stage and records one factual event")
	check(world.foods == food_before and world.garden_plot_growth == garden_before
		and world.garden == garden_count_before and world.meals_eaten == meals_before
		and pip.hunger == hunger_before,
		"seed spreading changes no food, meals, garden, or hunger")
	world._arrive(pip)
	check(world.flower_stewardship.stage == 1
		and _event_count(world, "Pip spread seeds in the Flower Opening.") == 1,
		"repeated arrival on the same day cannot advance or recount the event")
	var saved_minute: int = world.minute
	check(world.persist(), "the first stewardship transition saves")
	var save: Dictionary = world.journal.read("world")
	save.saved_at = Time.get_unix_time_from_system() - WORLD.STEP * (WORLD.DAY + 30)
	check(world.journal.write("world", save), "test ages the resident save for bounded catch-up")
	world.free()
	var reopened := _open_world(directory)
	pip = reopened._conversation_resident("pip")
	check(reopened.minute - saved_minute == WORLD.DAY
		and reopened.flower_stewardship.stage == 1
		and reopened.flower_stewardship.last_transition_day == 3,
		"save/reopen and one-day catch-up preserve stage one without extra progress")
	pip.hunger = 0.0
	reopened.minute = 5 * WORLD.DAY + 8 * 60
	check(not reopened._can_do(pip, "spread_seeds")
		and reopened.flower_stewardship.stage == 1,
		"the three-day rate limit prevents another spreading before day six")
	reopened.minute = 6 * WORLD.DAY + 15 * 60
	check(reopened._can_do(pip, "lookout"),
		"urgent scheduled activity retains priority when stewardship becomes eligible")
	reopened.minute = 6 * WORLD.DAY + 8 * 60
	pip.spot = WORLD.LANDMARKS.clover
	check(reopened._can_do(pip, "spread_seeds"),
		"Pip can spread seeds again when the three-day interval ends")
	var events_before_second := _event_count(reopened, "Pip spread seeds in the Flower Opening.")
	reopened._choose(pip, "spread_seeds")
	pip.spot = endpoint
	pip.trail.clear()
	reopened._arrive(pip)
	check(reopened.flower_stewardship.stage == 2
		and _event_count(reopened, "Pip spread seeds in the Flower Opening.") == events_before_second + 1,
		"a second successful arrival observes the helper's rate limit and records once")
	var not_pip: GladeResident = reopened._conversation_resident("moss")
	not_pip.spot = endpoint
	not_pip.intent = "spread_seeds"
	reopened.minute = 9 * WORLD.DAY + 8 * 60
	reopened._arrive(not_pip)
	check(reopened.flower_stewardship.stage == 2,
		"a non-Pip resident cannot advance Flower Opening stewardship")
	pip.spot = WORLD.LANDMARKS.clover
	pip.hunger = 0.0
	check(reopened._can_do(pip, "spread_seeds"),
		"the third stage remains available at its next eligible interval")
	reopened.minute = 9 * WORLD.DAY + 8 * 60
	var events_before_third := _event_count(reopened, "Pip spread seeds in the Flower Opening.")
	reopened._choose(pip, "spread_seeds")
	pip.spot = endpoint
	pip.trail.clear()
	reopened._arrive(pip)
	check(reopened.flower_stewardship.stage == 3
		and _event_count(reopened, "Pip spread seeds in the Flower Opening.") == events_before_third + 1,
		"the third completed arrival reaches the stewardship cap")
	reopened.minute = 12 * WORLD.DAY + 8 * 60
	check(not reopened._can_do(pip, "spread_seeds"),
		"the capped opening no longer offers a seed-spreading routine")
	reopened.free()
	await _cleanup(directory)

func _resident_context(contexts: Array[Dictionary], resident_id: String) -> Dictionary:
	for context: Dictionary in contexts:
		if context.get("id") == resident_id:
			return context
	return {}

func _event_count(world: GladeWorld, text: String) -> int:
	var count := 0
	for event: Dictionary in world.events:
		if event.get("text") == text:
			count += 1
	return count

func _directory(label: String) -> String:
	var directory := "user://%s-%d" % [label, Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	return directory

func _open_world(directory: String) -> GladeWorld:
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	return world

func _cleanup(directory: String) -> void:
	await process_frame
	var absolute_directory := ProjectSettings.globalize_path(directory)
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file))
	DirAccess.remove_absolute(absolute_directory)

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
