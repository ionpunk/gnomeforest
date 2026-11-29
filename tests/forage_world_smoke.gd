extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const ECOLOGY := preload("res://scripts/forage_ecology.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://forage-world-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	check(world.foods.berries == 4 and world.foods.clover == 4, "world opens with stocked forage patches")
	var expected_berry_west: Array[int] = [-1, 3, 4, 4, 4]
	var expected_berry_east: Array[int] = [-1, -1, -1, 5, 6]
	var expected_clover: Array[int] = [-1, 7, 8, 9, 10]
	for stock in range(5):
		world.foods.berries = stock
		world.foods.clover = stock
		var expected_foods := world.foods.duplicate()
		var expected_meals := world.meals_eaten.duplicate()
		var expected_minute := world.minute
		var expected_revision := world.journal.revision
		world._refresh_decor()
		var berry_west := Vector2i(8, 6)
		var berry_east := Vector2i(9, 6)
		var clover_cell := Vector2i(3, 6)
		if expected_berry_west[stock] < 0:
			check(world.terrain.state_tiles.get_cell_source_id(berry_west) < 0,
				"berry stock 0 clears the west cue")
		else:
			check(world.terrain.state_tiles.get_cell_source_id(berry_west) == 0
				and world.terrain.state_tiles.get_cell_atlas_coords(berry_west)
					== Vector2i(expected_berry_west[stock], 7),
				"berry stock %d selects its generated west cue" % stock)
		if expected_berry_east[stock] < 0:
			check(world.terrain.state_tiles.get_cell_source_id(berry_east) < 0,
				"berry stock %d leaves the east cue empty" % stock)
		else:
			check(world.terrain.state_tiles.get_cell_source_id(berry_east) == 0
				and world.terrain.state_tiles.get_cell_atlas_coords(berry_east)
					== Vector2i(expected_berry_east[stock], 7),
				"berry stock %d selects its generated east cue" % stock)
		if expected_clover[stock] < 0:
			check(world.terrain.state_tiles.get_cell_source_id(clover_cell) < 0,
				"clover stock 0 clears its cue")
		else:
			check(world.terrain.state_tiles.get_cell_source_id(clover_cell) == 0
				and world.terrain.state_tiles.get_cell_atlas_coords(clover_cell)
					== Vector2i(expected_clover[stock], 7),
				"clover stock %d selects its generated cue" % stock)
		check(world.foods == expected_foods and world.meals_eaten == expected_meals
			and world.minute == expected_minute and world.journal.revision == expected_revision,
			"stock %d visual refresh changes no counts, meal totals, clock, or save revision" % stock)
	world.foods.berries = 4
	world.foods.clover = 4
	var moss: GladeResident = world._conversation_resident("moss")
	check(world._can_do(moss, "forage_insects"), "Moss keeps his existing offline insect-foraging action")
	check(world.terrain.state_tiles.get_cell_source_id(Vector2i(8, 6)) >= 0,
		"stocked berry patch has its existing visible bush cue")
	world.foods.berries = 0
	world._refresh_decor()
	check(not world._can_do(moss, "forage"), "residents cannot forage an empty berry patch")
	check(world.terrain.state_tiles.get_cell_source_id(Vector2i(8, 6)) < 0,
		"empty berry patch removes the visible berry cue")
	var recovery_start: int = world.forage_ecology.last_update_minute.berries
	var next_recovery: int = recovery_start + int(ECOLOGY.regrowth_minutes("berries", recovery_start))
	check(world.forage_ecology.available("berries", next_recovery - 1, world.foods) == 0,
		"the world does not restore berries early")
	world.minute = next_recovery
	check(world.forage_ecology.available("berries", world.minute, world.foods) == 1,
		"the world restores one berry after one simulation interval")
	check(world.foods.clover == 4, "berry recovery does not consume or reduce clover")
	var pip: GladeResident = world._conversation_resident("pip")
	pip.hunger = 50.0
	pip.intent = "forage"
	world._arrive(pip)
	check(world.foods.berries == 0 and pip.hunger < 50.0,
		"a normal forage action consumes a patch stock and feeds its resident")
	world._refresh_decor()
	check(world.terrain.state_tiles.get_cell_source_id(Vector2i(8, 6)) < 0,
		"the berry cue disappears again after the patch is consumed")
	world.minute += 1
	check(world.persist(), "world saves patch stock and recovery timing")
	var saved: Dictionary = world.journal.read("world")
	check(saved.get("forage_patches", {}).get("berries", {}).get("stock", -1) == 0,
		"the saved world includes per-patch stock")
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.foods.berries == 0 and not reopened._can_do(reopened._conversation_resident("moss"), "forage"),
		"an empty patch remains empty after reopening")
	var reopened_start: int = reopened.forage_ecology.last_update_minute.berries
	var reopened_interval: float = ECOLOGY.regrowth_minutes("berries", reopened_start)
	var remaining_minutes: int = ceili((1.0 - reopened.forage_ecology.recovery_progress.berries) * reopened_interval)
	var next_tick: int = reopened_start + remaining_minutes
	check(reopened.forage_ecology.available("berries", next_tick - 1, reopened.foods) == 0,
		"a reopened patch keeps the remaining recovery time")
	check(reopened.forage_ecology.available("berries", next_tick, reopened.foods) == 1,
		"a reopened patch recovers at its persisted boundary")
	var legacy_state: Dictionary = reopened.journal.read("world")
	legacy_state.erase("forage_patches")
	legacy_state["foods"] = {"berries": 1, "clover": 0}
	check(reopened.journal.write("world", legacy_state), "test writes an older food-counter save")
	var migrated: GladeWorld = WORLD.new()
	root.add_child(migrated)
	migrated.open_world(directory, false)
	check(migrated.foods.berries == 1 and migrated.foods.clover == 0,
		"older saves migrate their food counts into patch stock")
	check(migrated.forage_ecology.available("berries", migrated.minute, migrated.foods) == 1,
		"legacy migration does not grant an extra berry on load")
	print("Forage world checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
