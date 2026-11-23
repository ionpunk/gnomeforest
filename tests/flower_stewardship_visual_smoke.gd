extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const OPENING := Rect2i(4, 9, 12, 7)
const EXPECTED_COUNTS: Array[int] = [0, 2, 5, 8]
const STATIC_LAYER_NAMES: Array[String] = [
	"Trails", "Brook", "ForestFloor", "Forest", "OldGrowth", "Landmarks",
	"LandmarkState", "SharedPathProject", "ResidentTraces",
]

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _run_visual_checks()
	print("Flower stewardship visual smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _run_visual_checks() -> void:
	var directory := _directory()
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	world._refresh_decor()
	var terrain := world.terrain
	var layer := terrain.get_node("FlowerStewardship") as TileMapLayer
	check(layer != null, "the persistent flower stewardship layer exists")
	check(layer.get_index() > terrain.get_node("LandmarkState").get_index()
		and layer.get_index() < terrain.get_node("ResidentTraces").get_index(),
		"the overlay has its own render layer between landmark state and resident traces")
	check(not layer.collision_enabled and not layer.navigation_enabled,
		"the flower overlay is excluded from collision and navigation")
	var a_star_before := _astar_snapshot(world)
	var route_start := world._cell(WORLD.LANDMARKS.home)
	var route_end := world._cell(WORLD.LANDMARKS.flower_opening)
	var path_before := world.map_grid.get_point_path(route_start, route_end)
	var static_before := _static_snapshot(terrain)
	var minute_before: int = world.minute
	var residents_before := _resident_snapshot(world)
	var events_before: Array = world.events.duplicate(true)
	var revision_before: int = world.journal.revision
	var prior_cells: Array[Vector2i] = []
	var stage_three_cells: Array[Vector2i] = []
	for stage in range(4):
		world.flower_stewardship.stage = stage
		world._refresh_decor()
		var cells := layer.get_used_cells()
		var once := _tile_snapshot(layer)
		world._refresh_decor()
		check(_tile_snapshot(layer) == once,
			"stage %d refresh deterministically reproduces its clover/sorrel layout" % stage)
		if stage == 0:
			check(cells.is_empty(), "stage 0 leaves the Flower Opening unchanged")
		else:
			check(cells.size() == EXPECTED_COUNTS[stage],
				"stage %d renders its expected increasing flower density" % stage)
		for cell: Vector2i in cells:
			check(OPENING.has_point(cell),
				"stage %d placement %s remains inside the Flower Opening" % [stage, cell])
			check(terrain.get_node("Trails").get_cell_source_id(cell) < 0
				and terrain.get_node("Brook").get_cell_source_id(cell) < 0
				and terrain.get_node("Landmarks").get_cell_source_id(cell) < 0,
				"placement %s stays clear of routes and landmarks" % cell)
			check(terrain.get_node("ForestFloor").get_cell_source_id(cell) < 0
				and terrain.get_node("Forest").get_cell_source_id(cell) < 0
				and terrain.get_node("OldGrowth").get_cell_source_id(cell) < 0
				and terrain.get_node("SharedPathProject").get_cell_source_id(cell) < 0
				and terrain.get_node("LandmarkState").get_cell_source_id(cell) < 0
				and terrain.get_node("ResidentTraces").get_cell_source_id(cell) < 0,
				"placement %s does not cover existing static or trace marks" % cell)
			var expected_source := 0 if (cell.x + cell.y) % 2 == 0 else 1
			var expected_atlas := Vector2i(2, 6) if expected_source == 0 else Vector2i(10, 6)
			check(layer.get_cell_source_id(cell) == expected_source
				and layer.get_cell_atlas_coords(cell) == expected_atlas,
				"placement %s uses the authored clover or wood-sorrel tile" % cell)
			var center := (Vector2(cell) + Vector2(0.5, 0.5)) * 32.0
			var landmarks_clear := true
			for landmark_id: String in WORLD.LANDMARKS:
				landmarks_clear = landmarks_clear \
					and center.distance_to(WORLD.LANDMARKS[landmark_id]) > 20.0
			check(landmarks_clear,
				"placement %s stays clear of every resident landmark and action point" % cell)
			check(center.distance_to(WORLD.VISITOR_ACORN_DEFAULT_POSITION) > 20.0,
				"placement %s stays clear of the default visitor acorn position" % cell)
			for resident: GladeResident in world.cast:
				check(center.distance_to(resident.position) >= 20.0,
					"placement %s stays clear of resident %s" % [cell, resident.id])
		check(static_before == _static_snapshot(terrain),
			"stage %d leaves every static layer and ResidentTraces untouched" % stage)
		check(_astar_snapshot(world) == a_star_before and world.map_grid.get_point_path(
			route_start, route_end) == path_before,
			"stage %d leaves AStar passability and the Flower Opening route unchanged" % stage)
		check(world.minute == minute_before and _resident_snapshot(world) == residents_before
			and world.events == events_before and world.journal.revision == revision_before,
			"stage %d visual refresh changes no resident, clock, event, or save state" % stage)
		if stage > 0:
			if stage > 1:
				for prior_cell: Vector2i in prior_cells:
					check(cells.has(prior_cell),
						"stage %d retains the earlier fixed placement %s" % [stage, prior_cell])
			check(cells.size() > prior_cells.size(),
				"stage %d increases visible planting density" % stage)
			prior_cells = cells.duplicate()
			if stage == 3:
				stage_three_cells = cells.duplicate()
	var has_clover := false
	var has_wood_sorrel := false
	for cell: Vector2i in stage_three_cells:
		has_clover = has_clover or layer.get_cell_source_id(cell) == 0
		has_wood_sorrel = has_wood_sorrel or layer.get_cell_source_id(cell) == 1
	check(has_clover and has_wood_sorrel,
		"stage 3 visibly mixes the existing clover and wood-sorrel atlas cells")
	var acorn_cell: Vector2i = stage_three_cells[0]
	var acorn_center := (Vector2(acorn_cell) + Vector2(0.5, 0.5)) * 32.0
	world.has_visitor_acorn = true
	world.visitor_acorn_position = acorn_center
	world._refresh_decor()
	check(not layer.get_used_cells().has(acorn_cell),
		"the stewardship layer leaves a moved visitor acorn unobscured")
	world.has_visitor_acorn = false
	world.visitor_acorn_position = WORLD.VISITOR_ACORN_DEFAULT_POSITION
	world.flower_stewardship.stage = 3
	world._refresh_decor()
	var stage_three := _tile_snapshot(layer)
	check(world.persist(), "stage-three stewardship and world state save")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	reopened.set_process(false)
	var reopened_layer := reopened.terrain.get_node("FlowerStewardship") as TileMapLayer
	check(reopened.flower_stewardship.stage == 3
		and _tile_snapshot(reopened_layer) == stage_three,
		"save/reopen restores stage-three clover and wood-sorrel placements")
	check(_astar_snapshot(reopened) == a_star_before
		and reopened.map_grid.get_point_path(route_start, route_end) == path_before,
		"save/reopen retains the same route and AStar collision/navigation behavior")
	reopened.free()
	await _cleanup(directory)

func _tile_snapshot(layer: TileMapLayer) -> Dictionary:
	var snapshot: Dictionary = {}
	for cell: Vector2i in layer.get_used_cells():
		snapshot[cell] = [layer.get_cell_source_id(cell), layer.get_cell_atlas_coords(cell)]
	return snapshot

func _static_snapshot(terrain: Node) -> Dictionary:
	var snapshot: Dictionary = {}
	for layer_name: String in STATIC_LAYER_NAMES:
		snapshot[layer_name] = _tile_snapshot(terrain.get_node(layer_name) as TileMapLayer)
	return snapshot

func _astar_snapshot(world: GladeWorld) -> Dictionary:
	var snapshot: Dictionary = {}
	for y in range(world.map_grid.region.position.y, world.map_grid.region.end.y):
		for x in range(world.map_grid.region.position.x, world.map_grid.region.end.x):
			var point := Vector2i(x, y)
			snapshot[point] = world.map_grid.is_point_solid(point)
	return snapshot

func _resident_snapshot(world: GladeWorld) -> Dictionary:
	var snapshot: Dictionary = {}
	for resident: GladeResident in world.cast:
		snapshot[resident.id] = resident.position
	return snapshot

func _directory() -> String:
	var path := "user://flower-stewardship-visual-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	return path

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
