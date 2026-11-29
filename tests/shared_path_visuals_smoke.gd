extends SceneTree

const GLADE_TERRAIN := preload("res://scripts/glade_terrain.gd")
const WORLD := preload("res://scripts/world.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _run()
	print("Shared path visuals smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _run() -> void:
	var directory := "user://shared-path-visuals-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	var terrain := world.terrain
	var project_layer := terrain.get_node("SharedPathProject") as TileMapLayer
	_check(project_layer != null and not project_layer.collision_enabled and not project_layer.navigation_enabled,
		"shared path artwork has no physics or navigation layers")
	var start := world._cell(WORLD.LANDMARKS.home)
	var destination := world._cell(WORLD.LANDMARKS.lookout)
	var baseline_path := world.map_grid.get_point_path(start, destination)
	_check(not baseline_path.is_empty(), "the existing route connects the old clearing to the far-bank lookout")
	var route_points := _route_grid_points()
	var route_solids: Array[bool] = []
	for point: Vector2i in route_points:
		route_solids.append(world.map_grid.is_point_solid(point))
	var stage_cells: Array[Array] = []
	for stage in range(4):
		terrain.set_shared_path_stage(stage)
		_check(terrain.shared_path_project_stage == stage, "visual overlay follows saved stage %d exactly" % stage)
		_check(world.map_grid.get_point_path(start, destination) == baseline_path,
			"stage %d leaves route connectivity and AStar path unchanged" % stage)
		var current_cells: Array[Vector2i] = project_layer.get_used_cells()
		stage_cells.append(current_cells.duplicate())
		var route_physics_unchanged := true
		for point_index in route_points.size():
			route_physics_unchanged = route_physics_unchanged \
				and world.map_grid.is_point_solid(route_points[point_index]) == route_solids[point_index]
		_check(route_physics_unchanged, "stage %d preserves all route point physics" % stage)
		_check(_cells_avoid_routes_landmarks(current_cells, terrain),
			"stage %d keeps artwork off route, brook, bridge and landmark cells" % stage)
		_check(_render_matches_stage(current_cells, stage, project_layer),
			"stage %d renders only its authored atlas markers" % stage)
	_check(stage_cells[0].is_empty(), "stage zero keeps the project trace clear")
	_check(not stage_cells[1].is_empty() and stage_cells[2].size() > stage_cells[1].size()
		and stage_cells[3].size() > stage_cells[2].size(),
		"stages one through three add distinct calm shoulder details")
	terrain.set_shared_path_stage(1)
	_check(project_layer.get_used_cells() == stage_cells[1],
		"revisiting a stage restores the same deterministic placement")
	var layer_count := terrain.get_children().filter(func(child: Node) -> bool:
		return child.name == "SharedPathProject").size()
	for _tick in 12:
		world._refresh_decor()
	_check(terrain.get_children().filter(func(child: Node) -> bool:
		return child.name == "SharedPathProject").size() == layer_count,
		"repeated world refreshes reuse one project layer")
	world.shared_path_project = {"stage": 3}
	world._refresh_decor()
	_check(terrain.shared_path_project_stage == 3,
		"the renderer receives the saved world project stage")
	world.free()
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _route_grid_points() -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	var tiles: Dictionary = {}
	var routes: Array = GLADE_TERRAIN.TRAILS.duplicate()
	routes.append(GLADE_TERRAIN.EAST_TRAIL)
	routes.append_array(GLADE_TERRAIN.EXTRA_TRAILS)
	for route: Array in routes:
		for tile: Vector2i in route:
			tiles[tile] = true
	for tile: Vector2i in tiles:
		for y in range(4):
			for x in range(4):
				points.append(tile * 4 + Vector2i(x, y))
	return points

func _cells_avoid_routes_landmarks(cells: Array[Vector2i], terrain: Node2D) -> bool:
	var route_cells: Dictionary = {}
	var routes: Array = GLADE_TERRAIN.TRAILS.duplicate()
	routes.append(GLADE_TERRAIN.EAST_TRAIL)
	routes.append_array(GLADE_TERRAIN.EXTRA_TRAILS)
	for route: Array in routes:
		for tile: Vector2i in route:
			route_cells[tile] = true
	for tile: Vector2i in GLADE_TERRAIN.BROOK:
		route_cells[tile] = true
	for cell in cells:
		if route_cells.has(cell) or terrain.call("_crosses_landmarks", Rect2i(cell, Vector2i.ONE)):
			return false
	return true

func _render_matches_stage(cells: Array[Vector2i], stage: int, layer: TileMapLayer) -> bool:
	for cell in cells:
		var found := false
		for marker: Dictionary in GLADE_TERRAIN.SHARED_PATH_PROJECT_MARKERS:
			if marker.cell == cell and int(marker.stage) <= stage:
				found = layer.get_cell_source_id(cell) == 1 \
					and layer.get_cell_atlas_coords(cell) == marker.atlas
				break
		if not found:
			return false
	return true

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL " + label)

