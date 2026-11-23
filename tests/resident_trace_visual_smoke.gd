extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const LEDGER := preload("res://scripts/resident_trace_ledger.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _run_visual_checks()
	print("Resident trace visual smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _run_visual_checks() -> void:
	var directory := _directory("resident-trace-visual")
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var layer: ResidentTraceLayer = world.terrain.resident_trace_layer
	check(layer.name == "ResidentTraces"
		and world.terrain.get_node("LandmarkState").get_index() < layer.get_index()
		and layer.get_index() < world.terrain.get_node("VisitorAcorn").get_index()
		and world.terrain.z_index + layer.z_index < world.cast[0].z_index,
		"transparent trace layer draws after landmarks and below root-level residents")
	check(not layer.collision_enabled and not layer.navigation_enabled,
		"trace atlas has collision and navigation disabled")
	var original_minute := world.minute
	var original_foods: Dictionary = world.foods.duplicate(true)
	var original_positions: Array[Vector2] = []
	for resident: GladeResident in world.cast:
		if resident is Node2D:
			original_positions.append(resident.position)
	var original_path := world.map_grid.get_point_path(world._cell(Vector2(0, 0)),
		world._cell(Vector2(128, 96)))
	var original_solids := _solid_fingerprint(world)
	var terrain_cells := _terrain_fingerprint(world.terrain)
	var now := world.minute
	var traces: Array[Dictionary] = []
	for entry: Dictionary in [
		{"action": "forage", "resident_id": "himp", "location": [288.0, 216.0], "minute": now},
		{"action": "graze", "resident_id": "pip", "location": [112.0, 224.0], "minute": now},
		{"action": "den", "resident_id": "bramble", "location": [88.0, 160.0], "minute": now},
		{"action": "garden", "resident_id": "himp", "location": [240.0, 120.0], "minute": now},
		{"action": "harvest", "resident_id": "himp", "location": [240.0, 120.0], "minute": now},
		{"action": "forage_insects", "resident_id": "moss", "location": [352.0, 176.0], "minute": now},
	]:
		traces.append(entry)
	layer.refresh_traces(traces, now, world.cast, world.map_grid, false, Vector2.ZERO)
	check(layer.get_used_cells().size() == 3,
		"forage, graze, and den render; unsupported garden, harvest, and insect actions are omitted")
	var atlas_counts := {0: 0, 1: 0, 2: 0}
	var rendered_cells := layer.get_used_cells()
	for cell: Vector2i in rendered_cells:
		var atlas_x := layer.get_cell_atlas_coords(cell).x
		atlas_counts[atlas_x] += 1
		check(TERRAIN.BOUNDS.has_point(cell), "trace remains within terrain bounds")
		check(not TERRAIN.RESIDENT_SPAWN_CELLS.has(cell) and cell != TERRAIN.VISITOR_ACORN_CELL,
			"trace avoids resident starts and the visitor acorn landing cell")
		check(_cell_has_no_terrain_props(world.terrain, cell),
			"trace uses a clear cell without routes, props, or landmark state")
		for resident: GladeResident in world.cast:
			if resident is Node2D:
				check(not Rect2(Vector2(cell * 32), Vector2(32, 32)).has_point(resident.position),
					"trace does not cover a resident")
	check(atlas_counts == {0: 1, 1: 1, 2: 1},
		"forage, graze, and den/nest map to their factual trace atlas cues")
	var nest_trace: Array[Dictionary] = [{"action": "nest", "resident_id": "owl",
		"location": [288.0, 216.0], "minute": now}]
	layer.refresh_traces(nest_trace, now, world.cast, world.map_grid, false, Vector2.ZERO)
	check(layer.get_used_cells().size() == 1
		and layer.get_cell_atlas_coords(layer.get_used_cells()[0]) == Vector2i(2, 0),
		"nest actions share the factual den/nest scuff cue")
	var deep_nest_trace: Array[Dictionary] = [{"action": "nest", "resident_id": "owl",
		"location": [-432.0, 112.0], "minute": now}]
	layer.refresh_traces(deep_nest_trace, now, world.cast, world.map_grid, false, Vector2.ZERO)
	check(layer.get_used_cells().is_empty(),
		"the crowded deep-forest nest omits a mark when no nearby clear tile exists")
	layer.refresh_traces(traces, now, world.cast, world.map_grid, false, Vector2.ZERO)
	var first_cells := rendered_cells.duplicate()
	layer.refresh_traces(traces, now, world.cast, world.map_grid, false, Vector2.ZERO)
	var rerendered := layer.get_used_cells()
	rerendered.sort()
	first_cells.sort()
	check(rerendered == first_cells, "nearest-clear-cell selection is deterministic")
	var occupied_trace: Array[Dictionary] = [{"action": "forage", "resident_id": "himp",
		"location": [world.cast[0].position.x, world.cast[0].position.y], "minute": now}]
	layer.refresh_traces(occupied_trace, now, world.cast, world.map_grid, false, Vector2.ZERO)
	var resident_cell := Vector2i(floori(world.cast[0].position.x / 32.0),
		floori(world.cast[0].position.y / 32.0))
	check(not layer.get_used_cells().has(resident_cell),
		"resident-occupied action locations shift to another clear cell")
	var visitor_point := Vector2(192, 218)
	var visitor_trace: Array[Dictionary] = [{"action": "graze", "resident_id": "pip",
		"location": [visitor_point.x, visitor_point.y], "minute": now}]
	layer.refresh_traces(visitor_trace, now, world.cast, world.map_grid, true, visitor_point)
	var visitor_cell := Vector2i(floori(visitor_point.x / 32.0), floori(visitor_point.y / 32.0))
	check(not layer.get_used_cells().has(visitor_cell), "trace avoids the moved visitor acorn")
	layer.refresh_traces(traces, now, world.cast, world.map_grid, false, Vector2.ZERO)
	check(world.minute == original_minute and world.foods == original_foods,
		"trace refresh leaves the world clock and food stores unchanged")
	check(_resident_positions(world) == original_positions
		and _solid_fingerprint(world) == original_solids
		and _terrain_fingerprint(world.terrain) == terrain_cells
		and world.map_grid.get_point_path(world._cell(Vector2(0, 0)), world._cell(Vector2(128, 96))) == original_path,
		"trace rendering does not move residents or mutate terrain, collision, or navigation")
	world.resident_trace_ledger.traces = traces.duplicate(true)
	check(world.persist(), "trace visual fixture saves through the existing world ledger")
	world.free()
	await process_frame
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.terrain.resident_trace_layer.get_used_cells().size() == 3,
		"supported visual traces render after save and reopen")
	reopened.minute += LEDGER.MAX_AGE_MINUTES + 1
	reopened._refresh_decor()
	check(reopened.terrain.resident_trace_layer.get_used_cells().is_empty(),
		"trace visuals expire after three glade days")
	reopened.free()
	await process_frame
	await _cleanup(directory)

func _cell_has_no_terrain_props(terrain: Node, cell: Vector2i) -> bool:
	for layer_name: String in ["Trails", "Brook", "ForestFloor", "Forest", "OldGrowth",
			"SharedPathProject", "PondBankPlantsAndStones", "Landmarks", "LandmarkState"]:
		var layer := terrain.get_node(layer_name) as TileMapLayer
		if layer.get_cell_source_id(cell) >= 0:
			return false
	return true

func _resident_positions(world: GladeWorld) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for resident: GladeResident in world.cast:
		if resident is Node2D:
			result.append(resident.position)
	return result

func _solid_fingerprint(world: GladeWorld) -> Array[bool]:
	var result: Array[bool] = []
	for y in range(world.map_grid.region.position.y, world.map_grid.region.end.y, 8):
		for x in range(world.map_grid.region.position.x, world.map_grid.region.end.x, 8):
			result.append(world.map_grid.is_point_solid(Vector2i(x, y)))
	return result

func _terrain_fingerprint(terrain: Node) -> Dictionary:
	var result: Dictionary = {}
	for layer_name: String in ["Trails", "Brook", "ForestFloor", "Forest", "OldGrowth",
			"SharedPathProject", "PondBankPlantsAndStones", "Landmarks", "LandmarkState"]:
		var layer := terrain.get_node(layer_name) as TileMapLayer
		var cells: Dictionary = {}
		for cell: Vector2i in layer.get_used_cells():
			cells[cell] = [layer.get_cell_source_id(cell), layer.get_cell_atlas_coords(cell)]
		result[layer_name] = cells
	return result

func _directory(label: String) -> String:
	var directory := "user://%s-%d" % [label, Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	return directory

func _cleanup(directory: String) -> void:
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directory).path_join(file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
