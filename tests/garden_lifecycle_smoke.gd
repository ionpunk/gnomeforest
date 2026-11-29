extends SceneTree

const LIFECYCLE := preload("res://scripts/garden_lifecycle.gd")
const WORLD := preload("res://scripts/world.gd")

var failed := 0
var checks := 0

func _initialize() -> void:
	_check_helper_transitions()
	_check_helper_persistence()
	await _check_world_state()
	await _check_routine_actions()
	await _check_clock_bounds()
	print("Garden lifecycle checks: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_helper_transitions() -> void:
	var lifecycle: GardenLifecycle = LIFECYCLE.new()
	lifecycle.reset()
	_check(lifecycle.growth_stages() == [0, 0, 0], "new garden beds start empty")
	_check(not lifecycle.transition("bed_0", "plant"), "planting cannot skip bed preparation")
	_check(lifecycle.transition("bed_0", "weed"), "an empty bed can be weeded")
	_check(lifecycle.transition("bed_0", "till"), "a weeded bed can be tilled")
	_check(lifecycle.transition("bed_0", "plant"), "a tilled bed can be planted")
	_check(not lifecycle.transition("bed_0", "grow"), "a crop must be watered before growth")
	_check(lifecycle.transition("bed_0", "water"), "a planted bed can be watered")
	_check(not lifecycle.transition("bed_1", "grow"), "growth in one bed cannot advance another bed")
	_check(lifecycle.transition("bed_0", "grow"), "watered crop advances into growth")
	_check(lifecycle.transition("bed_0", "grow"), "growing crop advances independently")
	_check(lifecycle.transition("bed_0", "grow"), "third growth stage makes the crop ripe")
	_check(not lifecycle.transition("bed_0", "grow"), "ripe crop cannot exceed its growth cap")
	_check(not lifecycle.transition("bed_0", "weed"), "ripe bed cannot skip directly to weeding")
	_check(lifecycle.transition("bed_0", "harvest"), "ripe crop can be harvested")
	_check(lifecycle.growth_stages() == [0, 0, 0], "harvest resets only the selected bed")
	_check(not lifecycle.transition("unknown", "weed"), "unknown beds are rejected")
	_check(not lifecycle.transition("bed_1", "unknown"), "unknown lifecycle actions are rejected")
	var seed_sorting: GardenLifecycle = LIFECYCLE.new()
	_check(seed_sorting.next_empty_bed() == 0, "seed sorting selects the first empty bed deterministically")
	_check(not seed_sorting.sort_seeds("bed_0", "unknown"),
		"seed sorting rejects an unknown crop")
	_check(seed_sorting.sort_seeds("bed_0", "carrot")
		and seed_sorting.next_empty_bed() == 1,
		"sorting marks only the selected empty bed and advances to the next one")
	_check(not seed_sorting.sort_seeds("bed_0", "turnip"),
		"a sorted bed cannot be sorted a second time")
	_check(seed_sorting.tend_existing_crop("bed_0", "turnip")
		and seed_sorting.beds.bed_0.crop_id == "carrot",
		"ordinary tending grows the sorted crop without replacing its selected variety")

func _check_helper_persistence() -> void:
	var lifecycle: GardenLifecycle = LIFECYCLE.new()
	lifecycle.sync_growth_stages([1, 3, 2])
	var saved := lifecycle.capture_state()
	var reopened: GardenLifecycle = LIFECYCLE.new()
	_check(reopened.restore_state(saved) == [1, 3, 2], "per-bed lifecycle survives save and restore")
	_check(reopened.beds.bed_0.state == "growing" and reopened.beds.bed_1.state == "ripe",
		"restored state labels match each crop stage")
	_check(reopened.capture_state() == saved, "repeated capture is deterministic and does not advance state")
	var watered: GardenLifecycle = LIFECYCLE.new()
	watered.transition("bed_0", "weed")
	watered.transition("bed_0", "till")
	watered.transition("bed_0", "plant")
	watered.transition("bed_0", "water")
	watered.transition("bed_0", "grow")
	watered.transition("bed_0", "water")
	var watered_reopen: GardenLifecycle = LIFECYCLE.new()
	_check(watered_reopen.restore_state(watered.capture_state()) == [1, 0, 0]
		and watered_reopen.beds.bed_0.state == "watered", "watered crop stages remain valid across restore")
	_check(reopened.restore_state(null, [2, 1, 3]) == [2, 1, 3], "existing per-bed growth saves remain compatible")
	_check(reopened.restore_state(null, null, 2) == [2, 0, 0], "legacy shared carrot growth migrates to one planted bed")
	_check(reopened.restore_state(null, null, 99) == [3, 0, 0], "legacy crop progress is clamped to the ripe stage")
	var malformed := {"version": 1, "beds": {"bed_0": {"state": "ripe", "growth_stage": 1}, "bed_1": "bad"}}
	_check(reopened.restore_state(malformed) == [0, 0, 0], "malformed lifecycle beds safely restore empty")
	_check(reopened.restore_state(null, [9, -4, "bad"]) == [3, 0, 0], "malformed legacy bed values are bounded")
	var seed_sorted: GardenLifecycle = LIFECYCLE.new()
	seed_sorted.sort_seeds("bed_1", "turnip")
	var seed_sorted_reopen: GardenLifecycle = LIFECYCLE.new()
	seed_sorted_reopen.restore_state(seed_sorted.capture_state())
	_check(seed_sorted_reopen.beds.bed_1.state == "seed_sorted"
		and seed_sorted_reopen.beds.bed_1.crop_id == "turnip"
		and seed_sorted_reopen.growth_stages() == [0, 0, 0],
		"a sorted but not yet growing seed bed survives the existing garden save schema")
	seed_sorted_reopen.sync_growth_stages([0, 0, 0])
	_check(seed_sorted_reopen.beds.bed_1.state == "seed_sorted",
		"growth synchronization preserves sorted seeds in an otherwise empty bed")

func _check_world_state() -> void:
	await process_frame
	var base_directory := "user://garden-lifecycle-%d" % Time.get_ticks_usec()
	var world_directory := base_directory.path_join("current")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(world_directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(world_directory, false)
	world.garden_lifecycle.transition("bed_1", "weed")
	world.garden_lifecycle.transition("bed_1", "till")
	world.garden_lifecycle.transition("bed_1", "plant")
	_check(world.persist(), "world saves a planted but not-yet-growing lifecycle bed")
	var planted_save: Dictionary = world.journal.read("world")
	_check(planted_save.get("garden_lifecycle", {}).get("beds", {}).get("bed_1", {}).get("state", "") == "planted",
		"save keeps a planted bed distinct from an empty bed")
	world.garden_plot_growth = [1, 3, 2]
	_check(world.persist(), "world saves current independent bed progress")
	var saved: Dictionary = world.journal.read("world")
	_check(saved.get("garden_lifecycle", {}).get("beds", {}).get("bed_1", {}).get("state", "") == "ripe"
		and saved.get("garden_lifecycle", {}).get("beds", {}).get("bed_1", {}).get("growth_stage", -1) == 3,
		"world save stores lifecycle state per bed")
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(world_directory, false)
	_check(reopened.garden_plot_growth == [1, 3, 2], "world reopens the saved bed growth without routine changes")

	var legacy_directory := base_directory.path_join("legacy")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(legacy_directory))
	var legacy_journal := GladeJournal.new()
	legacy_journal.directory = legacy_directory
	_check(legacy_journal.write("world", {"minute": GladeWorld.START, "carrot_growth": 2,
		"garden": 0, "saved_at": Time.get_unix_time_from_system()}), "legacy garden fixture is written")
	var legacy_world: GladeWorld = WORLD.new()
	root.add_child(legacy_world)
	legacy_world.open_world(legacy_directory, false)
	_check(legacy_world.garden_plot_growth == [2, 0, 0], "legacy shared carrot becomes one planted bed")
	_check(legacy_world.persist(), "migrated garden state saves in the new schema")
	var migrated: Dictionary = legacy_world.journal.read("world")
	_check(migrated.get("garden_lifecycle", {}).get("beds", {}).get("bed_0", {}).get("growth_stage", -1) == 2,
		"migrated crop progress is stored in the lifecycle schema")

	var malformed_directory := base_directory.path_join("malformed")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(malformed_directory))
	var malformed_journal := GladeJournal.new()
	malformed_journal.directory = malformed_directory
	_check(malformed_journal.write("world", {"minute": GladeWorld.START, "garden_lifecycle": {"beds": {
		"bed_0": {"state": "ripe", "growth_stage": 1}}}, "garden_plots": [2, 1, 0],
		"saved_at": Time.get_unix_time_from_system()}), "malformed lifecycle fixture is written")
	var malformed_world: GladeWorld = WORLD.new()
	root.add_child(malformed_world)
	malformed_world.open_world(malformed_directory, false)
	_check(malformed_world.garden_plot_growth == [0, 0, 0], "malformed new schema does not crash or import contradictory legacy beds")
	await process_frame
	world.queue_free()
	reopened.queue_free()
	legacy_world.queue_free()
	malformed_world.queue_free()

func _check_clock_bounds() -> void:
	await process_frame
	var directory := "user://garden-clock-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.garden_plot_growth = [1, 0, 0]
	var starting_minute: int = world.minute
	var starting_tendings: int = world.garden
	_check(world._catch_up(Time.get_unix_time_from_system() + 60.0).is_empty(), "future save timestamp cannot move the garden clock backward")
	_check(world.minute == starting_minute and world.garden == starting_tendings and world.garden_plot_growth == [1, 0, 0],
		"negative catch-up leaves saved bed state unchanged")
	world._catch_up(Time.get_unix_time_from_system() - world.STEP * (world.DAY + 50))
	_check(world.minute - starting_minute == world.DAY, "long offline catch-up is bounded to one world day")
	_check(world.garden_plot_growth.size() == 3 and world.garden_plot_growth.all(func(stage: int) -> bool: return stage >= 0 and stage <= 3),
		"bounded catch-up preserves valid per-bed growth stages")
	await process_frame
	world.queue_free()

func _check_routine_actions() -> void:
	await process_frame
	var directory := "user://garden-actions-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var himp: GladeResident = world._conversation_resident("marigold")
	var gardens = world.homestead_gardens
	var lifecycle: GardenLifecycle = gardens.lifecycle("burrowes")
	himp.spot = gardens.tend_spot("burrowes")
	himp.hunger = 70.0
	_check(world._can_do(himp, "forage"), "hungry Marigold keeps berries available while every carrot bed is empty")
	himp.hunger = 0.0
	lifecycle.sync_growth_stages([0, 3, 3])
	_check(not world._can_do(himp, "harvest"), "Marigold cannot harvest when she is not hungry")
	for expected_stage in range(1, GladeWorld.CARROT_TENDINGS + 1):
		himp.intent = "garden"
		himp.spot = gardens.tend_spot("burrowes")
		world._arrive(himp)
		_check(lifecycle.growth_stages() == [expected_stage, 3, 3],
			"each garden arrival advances only the selected eligible bed to stage %d" % expected_stage)
	himp.hunger = 70.0
	_check(world._can_do(himp, "harvest"), "hungry Marigold may select a ripe bed for a meal")
	var meals_before: int = int(world.meals_eaten.carrot)
	himp.hunger = 70.0
	himp.intent = "harvest"
	himp.spot = gardens.tend_spot("burrowes")
	world._arrive(himp)
	_check(lifecycle.growth_stages() == [0, 3, 3], "harvesting clears only the first ripe bed")
	_check(int(world.meals_eaten.carrot) == meals_before + 1 and is_equal_approx(himp.hunger, 12.0),
		"carrot harvest increments meal count and reduces Marigold's hunger")
	_check(gardens.ready_count("burrowes") == 2, "other ripe beds remain available after one meal")
	world.garden_plot_growth = [3, 3, 3]
	world.garden = 0
	_check(world._next_garden_plot() == -1, "tending selection rejects a garden with no unripe beds")
	_check(world._first_ripe_garden_plot() == 0, "harvest selection is deterministic among ripe beds")
	world.garden_plot_growth = [0, 1, 0]
	_check(world.persist(), "world persists routine growth between garden visits")
	await process_frame
	world.queue_free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	_check(reopened.garden_plot_growth == [0, 1, 0], "mid-growth bed survives routine save and reopen")
	await process_frame
	reopened.queue_free()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
