extends SceneTree

const TERRAIN := preload("res://scripts/glade_terrain.gd")
const WORLD := preload("res://scripts/world.gd")
const JOURNAL := preload("res://scripts/journal.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _run()
	print("Seasonal woodland smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _run() -> void:
	var directory := "user://seasonal-woodland-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	var terrain := world.terrain
	var floor_layer := terrain.get_node("ForestFloor") as TileMapLayer
	var route_layer := terrain.get_node("Trails") as TileMapLayer
	var brook_layer := terrain.get_node("Brook") as TileMapLayer
	var forest_layer := terrain.get_node("Forest") as TileMapLayer
	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer
	_check(not floor_layer.collision_enabled and not floor_layer.navigation_enabled,
		"season accents share the collision-free and navigation-free ForestFloor layer")
	_check(world.persist(), "write baseline save before rendering seasons")
	var start := world._cell(WORLD.LANDMARKS.home)
	var destination := world._cell(WORLD.LANDMARKS.lookout)
	var baseline_path := world.map_grid.get_point_path(start, destination)
	var spawn_cells: Array[Vector2i] = [Vector2i(4, 3), Vector2i(3, 7), Vector2i(2, 5), Vector2i(18, 13)]
	var expected := {
		"Spring": Vector2i(10, 6), "Summer": Vector2i(3, 6),
		"Autumn": Vector2i(11, 6), "Winter": Vector2i(2, 6),
	}
	var before_positions: Dictionary = {}
	for resident: Node in world.cast:
		before_positions[resident.id] = resident.position
	var before_minute: int = world.minute
	var before_foods: Dictionary = world.foods.duplicate(true)
	var before_saves := _save_revision(directory)
	world.minute = WORLD.CALENDAR.DAYS_PER_SEASON * WORLD.CALENDAR.DAY_MINUTES
	world._refresh_decor()
	_check(world.current_season() == "Summer" and terrain.seasonal_accent_season == "Summer",
		"calendar rollover refreshes the seasonal art from the saved minute")
	world.minute = before_minute
	world._refresh_decor()
	var spring_cells: Array[Vector2i] = []
	for season: String in ["Spring", "Summer", "Autumn", "Winter"]:
		terrain.set_season(season)
		var cells: Array[Vector2i] = terrain.seasonal_accent_cells.duplicate()
		_check(terrain.seasonal_accent_season == season and not cells.is_empty(),
			"%s places a sparse seasonal accent set" % season)
		var exact_atlas := true
		for cell: Vector2i in cells:
			exact_atlas = exact_atlas and floor_layer.get_cell_source_id(cell) == 1 \
				and floor_layer.get_cell_atlas_coords(cell) == expected[season]
		_check(exact_atlas, "%s uses its authored forest atlas item" % season)
		_check(_cells_are_clear(cells, terrain, route_layer, brook_layer, forest_layer, old_growth,
			spawn_cells), "%s accents avoid routes, brook, landmarks, scenery and spawn/visitor cells" % season)
		_check(world.map_grid.get_point_path(start, destination) == baseline_path,
			"%s leaves AStar connectivity and route path unchanged" % season)
		if season == "Spring":
			spring_cells = cells.duplicate()
		else:
			_check(_no_prior_markers(spring_cells, cells, floor_layer, expected[season]),
				"changing to %s removes only the previous season's markers" % season)
		_check(world.minute == before_minute and world.foods == before_foods,
			"%s does not advance the clock or alter food stores" % season)
		var positions_unchanged := true
		for resident: Node in world.cast:
			positions_unchanged = positions_unchanged and resident.position == before_positions[resident.id]
		_check(positions_unchanged, "%s does not move residents" % season)
	_check(_save_revision(directory) == before_saves,
		"season-only rendering writes no save revision")
	terrain.set_season("Spring")
	_check(terrain.seasonal_accent_cells == spring_cells,
		"returning to Spring reproduces the exact deterministic markers")
	var item_target: Vector2i = terrain.seasonal_accent_cells[0]
	terrain.update_movable_items({"forest_pebble": GladeMovableItem.new("forest_pebble", "forest",
		Vector2(item_target * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0)})
	_check(not terrain.seasonal_accent_cells.has(item_target)
		and floor_layer.get_cell_source_id(item_target) < 0,
		"placing a movable item clears a seasonal marker from its cell")
	terrain.update_movable_items(world.movable_world_items)
	var saved := world.journal.read("world")
	_check(not saved.has("season") and not saved.has("seasonal_accents"),
		"season and decorative markers remain derived rather than saved")
	_check(world.persist(), "save current world for reopen check")
	# Pin the save time so a slow machine cannot trigger real-time catch-up before the reopen.
	var pinned: Dictionary = world.journal.read("world")
	pinned["saved_at"] = Time.get_unix_time_from_system() + 60.0
	world.journal.write("world", pinned)
	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	reopened.set_process(false)
	_check(reopened.current_season() == "Spring"
		and reopened.terrain.seasonal_accent_cells == spring_cells,
		"reopened world derives Spring and rebuilds the same markers")
	_check(reopened.minute == before_minute, "seasonal art does not change the saved clock")
	world.free()
	reopened.free()
	for file_name: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _cells_are_clear(cells: Array[Vector2i], terrain: Node2D, trails: TileMapLayer,
		brook: TileMapLayer, forest: TileMapLayer, old_growth: TileMapLayer,
		spawn_cells: Array[Vector2i]) -> bool:
	for cell: Vector2i in cells:
		var area := Rect2i(cell, Vector2i.ONE)
		if terrain.call("_crosses_route", area, trails, brook) \
				or terrain.call("_crosses_landmarks", area) \
				or terrain.call("_has_tiles", area, forest) \
				or terrain.call("_has_tiles", area, old_growth) \
				or TERRAIN.POND_CLEARING.intersects(area) \
				or cell == TERRAIN.BRIDGE_CELL \
				or spawn_cells.has(cell):
			return false
	return true

func _no_prior_markers(previous: Array[Vector2i], current: Array[Vector2i],
		layer: TileMapLayer, current_atlas: Vector2i) -> bool:
	for cell: Vector2i in previous:
		if current.has(cell):
			continue
		if layer.get_cell_source_id(cell) == 1 and layer.get_cell_atlas_coords(cell) == current_atlas:
			return false
	return true

func _save_revision(directory: String) -> int:
	var journal := JOURNAL.new()
	journal.directory = directory
	return int(journal.read("world").get("revision", -1))

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL " + label)
