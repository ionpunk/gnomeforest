extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const OWL := preload("res://scripts/owl_resident.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _check_schedule_and_paths()
	await _check_save_and_catchup()
	print("Owl schedule smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_schedule_and_paths() -> void:
	var world := _open_world("owl-schedule")
	var owl := world.get_node("Sable") as OwlResident
	var himp: GladeResident = world.cast[0]
	check(owl != null and bool(owl.get_meta("nocturnal_schedule", false)),
		"Sable uses the existing nocturnal schedule flag")
	world.minute = 5 * 60 + 59
	check(world._model_schedule_allows(owl, "fern")
		and world.typical_schedule_hint(owl).contains("after dusk"),
		"Sable keeps nighttime activity through 05:59")
	world.minute = 6 * 60
	check(world._can_do(owl, "den") and world.typical_schedule_hint(owl).contains("deep forest nest"),
		"Sable rests at her nest starting at 06:00")
	check(world._can_do(himp, "garden"), "Himp can tend his garden in the morning")
	world._choose(owl, "den")
	check(owl.goal_target == "deep_forest_nest" and not owl.trail.is_empty()
		and owl.trail.back().distance_to(owl.nest) < 1.0,
		"daytime rest routes Sable along a valid path to her nest")
	check(world.activity(owl) == "Walking to the deep forest nest",
		"Sable's travel status names her nest")
	owl.spot = owl.nest
	owl.position = owl.nest
	owl.trail.clear()
	world._arrive(owl)
	check(world.activity(owl) == "Resting in the deep forest nest",
		"arrived daytime rest is described as nest rest")
	world.minute = 18 * 60 - 1
	check(world._can_do(owl, "den"), "Sable continues daytime rest through 17:59")
	check(world.typical_schedule_hint(owl).contains("deep forest nest"), "Sable's daytime schedule hint remains accurate")
	world.minute = 18 * 60
	var first_night_action := "fern"
	check(first_night_action in ["fern", "brook", "social"]
		and world._model_schedule_allows(owl, first_night_action),
		"night exploration becomes available at the 18:00 boundary")
	world._choose(owl, first_night_action)
	var night_target: Vector2 = WORLD.LANDMARKS[WORLD.ACTIONS[first_night_action][0]]
	check(not owl.trail.is_empty() and world.map_grid.get_point_path(
		world._cell(owl.spot), world._cell(night_target)).size() > 1,
		"night exploration selects a reachable travel or social target")
	world.minute = 18 * 60 + 46
	check(world._can_do(owl, "social"), "the nighttime offers include social activity")
	world._choose(owl, "social")
	var social_destination: Vector2 = WORLD.LANDMARKS.stump + Vector2(8 * world.cast.find(owl), 0)
	check(owl.goal_target == "stump" and not owl.trail.is_empty()
		and world.map_grid.get_point_path(world._cell(owl.spot), world._cell(social_destination)).size() > 1,
		"night social activity routes to the reachable meeting stump")
	owl.hunger = 70.0
	check(world._can_do(owl, "forage"), "hungry Sable prioritizes available berries over night exploration")
	world._choose(owl, "forage")
	check(owl.goal_target == "berries" and not owl.trail.is_empty()
		and world.map_grid.get_point_path(world._cell(owl.spot), world._cell(WORLD.LANDMARKS.berries)).size() > 1,
		"night foraging routes Sable to the reachable berry thicket")
	world.foods.berries = 0
	check(world._model_schedule_allows(owl, "fern"),
		"empty berry stock leaves travel available")
	world.free()
	await process_frame

func _check_save_and_catchup() -> void:
	var directory := "user://owl-night-%d" % Time.get_ticks_usec()
	var world := _open_world_at(directory)
	var owl := world.get_node("Sable") as OwlResident
	world.minute = 7 * 60
	world._choose(owl, "den")
	check(world.persist(), "daytime nest route saves with Sable's world state")
	var saved_minute: int = world.minute
	var saved_spot: Vector2 = owl.spot
	var saved_trail: Array[Vector2] = owl.trail.duplicate()
	world.free()
	var reopened := _open_world_at(directory)
	var restored := reopened.get_node("Sable") as OwlResident
	# Opening a world catches up the real seconds spent between persist and reopen (one world minute
	# per STEP), so the clock may advance a few minutes and Sable may have walked part of her trail.
	var reopen_minutes: int = reopened.minute - saved_minute
	var trail_remaining_ok: bool = restored.trail.size() <= saved_trail.size() 		and (restored.trail.is_empty() or restored.trail.back() == saved_trail.back())
	if reopen_minutes == 0:
		trail_remaining_ok = restored.spot == saved_spot and restored.trail == saved_trail
	check(reopen_minutes >= 0 and reopen_minutes <= 20 and restored.intent == "den"
		and trail_remaining_ok and restored.nest == WORLD.OWL_NEST,
		"save and reopen preserves Sable's nest route and world clock")
	var path_to_nest: PackedVector2Array = reopened.map_grid.get_point_path(
		reopened._cell(restored.spot), reopened._cell(restored.nest))
	check(not path_to_nest.is_empty(), "restored Sable can still reach her saved nest")
	var before_catchup: int = reopened.minute
	reopened._catch_up(Time.get_unix_time_from_system() - WORLD.STEP * (WORLD.DAY + 35))
	check(reopened.minute - before_catchup == WORLD.DAY,
		"long offline catch-up remains bounded to one world day")
	var current_goal: Vector2 = restored.nest if restored.intent == "den" else WORLD.LANDMARKS[WORLD.ACTIONS[restored.intent][0]]
	check(reopened.map_grid.get_point_path(reopened._cell(restored.spot), reopened._cell(current_goal)).size() > 0,
		"Sable's post-catch-up route remains reachable")
	check(reopened.persist(), "post-catch-up nocturnal state saves")
	reopened.free()
	var final_world := _open_world_at(directory)
	var final_owl := final_world.get_node("Sable") as OwlResident
	var final_minutes: int = final_world.minute - before_catchup - WORLD.DAY
	check(final_minutes >= 0 and final_minutes <= 20 and final_owl.nest == WORLD.OWL_NEST,
		"bounded catch-up state survives another save and reopen")
	final_world.free()
	await process_frame
	var journal := GladeJournal.new()
	journal.directory = directory
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)

func _open_world(label: String) -> GladeWorld:
	return _open_world_at("user://owl-schedule-%s-%d" % [label, Time.get_ticks_usec()])

func _open_world_at(directory: String) -> GladeWorld:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	return world

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
