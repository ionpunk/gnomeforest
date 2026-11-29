extends SceneTree

const TERRAIN := preload("res://scripts/glade_terrain.gd")
const WORLD := preload("res://scripts/world.gd")
const PLOT_CELLS: Array[Vector2i] = [Vector2i(7, 2), Vector2i(7, 3), Vector2i(8, 3)]

var passed := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _run()
	print("Garden visual smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _run() -> void:
	var directory := "user://garden-visual-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	var terrain := world.terrain
	var garden_art := terrain.get_node("Landmarks") as TileMapLayer
	var state_layer := terrain.get_node("LandmarkState") as TileMapLayer
	var forest_floor := terrain.get_node("ForestFloor") as TileMapLayer
	_check(state_layer.get_index() > garden_art.get_index()
		and state_layer.z_index == garden_art.z_index,
		"transparent garden state cues draw above the garden footprint")
	_check(not state_layer.collision_enabled and not state_layer.navigation_enabled
		and not forest_floor.collision_enabled and not forest_floor.navigation_enabled,
		"garden cues and floor remain outside physics and navigation")
	_check(world.persist(), "write baseline save before visual refresh checks")
	var save_revision: int = world.journal.revision
	var start := world._cell(WORLD.LANDMARKS.home)
	var destination := world._cell(WORLD.LANDMARKS.lookout)
	var baseline_path := world.map_grid.get_point_path(start, destination)
	var baseline_route_solids := _route_solidity(world, baseline_path)
	var before_minute: int = world.minute
	var before_foods: Dictionary = world.foods.duplicate(true)
	var before_garden: int = world.garden
	var before_actor_positions: Dictionary = {}
	for actor: Node in world.cast:
		before_actor_positions[actor.id] = actor.position
	for crop_id: String in ["carrot", "turnip"]:
		for plot_index in PLOT_CELLS.size():
			for stage in range(4):
				_set_bed_crop(world, plot_index, crop_id, stage)
				world._refresh_decor()
				_check(_cell_matches_crop_stage(state_layer, plot_index, crop_id, stage),
					"%s bed %d maps growth stage %d to its authored tile" % [crop_id, plot_index, stage])
				_check(world.map_grid.get_point_path(start, destination) == baseline_path
					and _route_solidity(world, baseline_path) == baseline_route_solids,
					"%s bed %d stage %d leaves AStar route and collision points unchanged" % [crop_id, plot_index, stage])
				_check(world.minute == before_minute and world.foods == before_foods
					and world.garden == before_garden and _actor_positions(world) == before_actor_positions,
					"%s bed %d stage %d visual refresh leaves simulation state unchanged" % [crop_id, plot_index, stage])
				_check(world.journal.revision == save_revision,
					"%s bed %d stage %d visual refresh writes no save" % [crop_id, plot_index, stage])

	world.garden_lifecycle.reset()
	world.garden_plot_growth = [0, 0, 0]
	_check(world.garden_lifecycle.sort_seeds("bed_0", "carrot"),
		"sorting seeds produces a pending garden-bed state")
	world._refresh_decor()
	_check(state_layer.get_cell_source_id(PLOT_CELLS[0]) == 1
		and state_layer.get_cell_atlas_coords(PLOT_CELLS[0])
			== TERRAIN.GARDEN_SEED_TRAY_ATLAS,
		"sorted seeds appear as a tray on the selected empty bed")
	_check(world.map_grid.get_point_path(start, destination) == baseline_path
		and _route_solidity(world, baseline_path) == baseline_route_solids,
		"the seed tray leaves garden navigation and collision unchanged")

	world.garden_plot_growth = [0, 3, 3]
	world.garden_lifecycle.sync_growth_stages(world.garden_plot_growth)
	var himp: GladeResident = world.cast[0]
	for expected_stage in range(1, 4):
		himp.intent = "garden"
		world._arrive(himp)
		world._refresh_decor()
		_check(world.garden_plot_growth == [expected_stage, 3, 3]
			and _cell_matches_crop_stage(state_layer, 0, "carrot", expected_stage),
			"offline tending displays bed 0 stage %d after its visit" % expected_stage)
	_check(world.minute == before_minute and world.garden == before_garden + 3,
		"visible progression retains exactly three tendings without advancing the clock")
	_set_bed_crop(world, 0, "turnip", 1)
	_set_bed_crop(world, 1, "carrot", 2)
	_set_bed_crop(world, 2, "turnip", 3)
	world._refresh_decor()
	_check(world.persist(), "save mixed crop identities and visible garden stages")
	# Reopening catches up real elapsed seconds; pin the save time so a slow, busy machine cannot move the clock.
	var pinned: Dictionary = world.journal.read("world")
	pinned["saved_at"] = Time.get_unix_time_from_system() + 3600.0
	_check(world.journal.write("world", pinned), "pin the save time so reopening adds no catch-up")
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	reopened.set_process(false)
	var reopened_layer := reopened.terrain.get_node("LandmarkState") as TileMapLayer
	var reopened_mapping := true
	var saved_crops: Array[String] = ["turnip", "carrot", "turnip"]
	for plot_index in PLOT_CELLS.size():
		reopened_mapping = reopened_mapping and _cell_matches_crop_stage(
			reopened_layer, plot_index, saved_crops[plot_index], plot_index + 1)
	_check(reopened_mapping and reopened.garden_plot_growth == [1, 2, 3],
		"save/reopen rebuilds the correct crop-specific seedling, leafing, and ripe cues")
	_check(reopened.minute == before_minute,
		"garden visual state does not change the world clock on reopen")
	await process_frame
	world.free()
	reopened.free()
	for file_name: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _set_bed_crop(world: GladeWorld, plot_index: int, crop_id: String, stage: int) -> void:
	var beds: Dictionary = world.garden_lifecycle.beds.duplicate(true)
	var state := "empty" if stage == 0 else ("ripe" if stage == 3 else "growing")
	beds["bed_%d" % plot_index] = {"state": state, "growth_stage": stage,
		"crop_id": crop_id if stage > 0 else ""}
	world.garden_lifecycle.restore_state({"beds": beds})
	world.garden_plot_growth = world.garden_lifecycle.growth_stages()

func _cell_matches_crop_stage(layer: TileMapLayer, plot_index: int, crop_id: String, stage: int) -> bool:
	var cell: Vector2i = PLOT_CELLS[plot_index]
	if stage == 0:
		return layer.get_cell_source_id(cell) < 0
	var expected: Vector2i
	if crop_id == "turnip":
		expected = Vector2i(plot_index + (stage - 1) * PLOT_CELLS.size(), 11)
	else:
		expected = Vector2i(plot_index, 7) if stage == 3 \
			else Vector2i(6 + plot_index + (stage - 1) * PLOT_CELLS.size(), 10)
	return layer.get_cell_source_id(cell) == 0 and layer.get_cell_atlas_coords(cell) == expected

func _route_solidity(world: GladeWorld, path: PackedVector2Array) -> Array[bool]:
	var solids: Array[bool] = []
	for point: Vector2 in path:
		solids.append(world.map_grid.is_point_solid(world._cell(point)))
	return solids

func _actor_positions(world: GladeWorld) -> Dictionary:
	var positions: Dictionary = {}
	for actor: Node in world.cast:
		positions[actor.id] = actor.position
	return positions

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL " + label)
