extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const STEWARDSHIP := preload("res://scripts/flower_stewardship.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	_check_helper_rules()
	await _check_world_integration_and_legacy()
	await _check_catchup()
	print("Flower stewardship smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_helper_rules() -> void:
	var stewardship: FlowerStewardship = STEWARDSHIP.new()
	check(stewardship.stage == 0 and stewardship.last_transition_day == 0,
		"new stewardship begins at stage zero")
	check(not stewardship.advance_to_day(2) and stewardship.stage == 0,
		"the first transition waits for three complete glade days")
	check(stewardship.advance_to_day(3) and stewardship.stage == 1,
		"stage one begins on the first eligible day")
	check(not stewardship.advance_to_day(3) and not stewardship.advance_to_day(5),
		"the stage cannot advance twice inside one three-day interval")
	check(stewardship.advance_to_day(6) and stewardship.stage == 2
		and stewardship.advance_to_day(9) and stewardship.stage == 3,
		"stages two and three progress deterministically at three-day intervals")
	check(not stewardship.advance_to_day(12) and stewardship.stage == 3,
		"stewardship caps at stage three")
	var backward: FlowerStewardship = STEWARDSHIP.new()
	backward.advance_to_day(3)
	check(not backward.advance_to_day(2) and backward.stage == 1,
		"a backward glade-day value cannot advance stewardship")
	var restored: FlowerStewardship = STEWARDSHIP.new()
	restored.restore_state(stewardship.capture_state(), 9)
	check(restored.stage == 3 and restored.last_transition_day == 9,
		"valid stewardship state captures and restores")
	var malformed: FlowerStewardship = STEWARDSHIP.new()
	malformed.restore_state({"version": 1, "stage": 4, "last_transition_day": 2}, 12)
	check(malformed.stage == 0 and malformed.last_transition_day == 12
		and not malformed.advance_to_day(14) and malformed.advance_to_day(15),
		"malformed state defaults to zero and anchors its rate limit at the current day")
	malformed.restore_state(null, 7)
	check(malformed.stage == 0 and malformed.last_transition_day == 7,
		"missing legacy state defaults to stage zero")
	var state := {"food": {"berries": 4, "clover": 4}, "garden": [1, 0, 2],
		"route": [Vector2(24, 8), Vector2(32, 8)]}
	var before := state.duplicate(true)
	malformed.advance_to_day(10)
	check(state == before,
		"pure stewardship progression does not change food, garden, or route state")
	var jumped: FlowerStewardship = STEWARDSHIP.new()
	check(jumped.advance_to_day(30) and jumped.stage == 1
		and not jumped.advance_to_day(30) and not jumped.advance_to_day(32)
		and jumped.advance_to_day(33) and jumped.stage == 2,
		"a catch-up jump advances at most once and restarts the three-day rate limit")

func _check_world_integration_and_legacy() -> void:
	var directory := _directory("flower-stewardship")
	var world := _open_world(directory)
	world.minute = 3 * WORLD.DAY - 1
	world.forage_ecology.advance_to(world.minute, world.foods)
	for actor in world.cast:
		if actor.id == "ripple":
			continue
		actor.until = world.minute + 10000
		actor.trail.clear()
	var food_before: Dictionary = world.foods.duplicate(true)
	var garden_before: Array[int] = world.garden_plot_growth.duplicate()
	var routes_before: Dictionary = {}
	for actor in world.cast:
		if actor.id != "ripple":
			routes_before[actor.id] = actor.trail.duplicate()
	world.advance()
	check(world.flower_stewardship.stage == 0,
		"world time alone does not advance resident stewardship")
	var routes_unchanged := true
	for actor in world.cast:
		if actor.id != "ripple" and actor.trail != routes_before[actor.id]:
			routes_unchanged = false
	check(world.foods == food_before and world.garden_plot_growth == garden_before and routes_unchanged,
		"world-day rollover leaves food, garden growth, and routes unchanged")
	check(world.flower_stewardship.advance_to_day(3)
		and world.flower_stewardship.stage == 1,
		"a resident-driven event can advance the world-held stewardship ledger")
	check(world.persist(), "world saves Flower Opening stewardship state")
	world.free()
	var reopened := _open_world(directory)
	check(reopened.flower_stewardship.stage == 1
		and reopened.flower_stewardship.last_transition_day == 3,
		"stewardship state survives world save and reopen")
	var old_save: Dictionary = reopened.journal.read("world")
	old_save.erase("flower_stewardship")
	check(reopened.journal.write("world", old_save), "test removes stewardship from a legacy save")
	reopened.free()
	var legacy := _open_world(directory)
	check(legacy.flower_stewardship.stage == 0
		and legacy.flower_stewardship.last_transition_day == int(legacy.minute / WORLD.DAY),
		"legacy world restore starts at zero without an instant catch-up transition")
	legacy.free()
	await _cleanup(directory)

func _check_catchup() -> void:
	var directory := _directory("flower-stewardship-catchup")
	var world := _open_world(directory)
	world.minute = 2 * WORLD.DAY
	world.garden_plot_growth = [1, 0, 2]
	world.garden_lifecycle.sync_growth_stages(world.garden_plot_growth)
	for actor in world.cast:
		if actor.id == "ripple":
			continue
		actor.until = world.minute + 2 * WORLD.DAY
		actor.trail.clear()
	check(world.persist(), "catch-up fixture saves before the day-three threshold")
	var saved: Dictionary = world.journal.read("world")
	var saved_minute: int = world.minute
	saved.saved_at = Time.get_unix_time_from_system() - WORLD.STEP * (WORLD.DAY + 30)
	check(world.journal.write("world", saved), "catch-up fixture requests an over-cap interval")
	world.free()
	var reopened := _open_world(directory)
	check(reopened.minute - saved_minute == WORLD.DAY
		and reopened.flower_stewardship.stage == 0
		and reopened.garden_plot_growth == [1, 0, 2],
		"one-day bounded catch-up does not auto-advance stewardship or alter garden stages")
	var second: FlowerStewardship = STEWARDSHIP.new()
	second.restore_state(reopened.flower_stewardship.capture_state(),
		int(reopened.minute / WORLD.DAY))
	check(second.stage == reopened.flower_stewardship.stage
		and not second.advance_to_day(second.last_transition_day + 2)
		and second.advance_to_day(second.last_transition_day + 3),
		"catch-up state advances only when a later resident event invokes the helper")
	reopened.free()
	await _cleanup(directory)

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
