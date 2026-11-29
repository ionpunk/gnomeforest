extends SceneTree

const GLADE := preload("res://glade.tscn")
const MAP := preload("res://scripts/glade_minimap.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const WORLD := preload("res://scripts/world.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var directory := "user://fernlight-grove-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	var world: GladeWorld = glade.world
	var terrain: Node2D = world.terrain
	var region: Dictionary = {}
	for candidate: Dictionary in TERRAIN.REGIONS:
		if candidate.id == "fernlight_grove":
			region = candidate
	var region_rect := Rect2(TERRAIN.FERNLIGHT_GROVE_BOUNDS.position * TERRAIN.TILE_SIZE,
		TERRAIN.FERNLIGHT_GROVE_BOUNDS.size * TERRAIN.TILE_SIZE)
	_check(region.name == "Fernlight Grove" and region.bounds == TERRAIN.FERNLIGHT_GROVE_BOUNDS
		and TERRAIN.WORLD_BOUNDS.encloses(region_rect),
		"Fernlight Grove is inside the expanded forest bounds")
	_check(TERRAIN._inside_region_shape(TERRAIN.FERNLIGHT_GROVE_BOUNDS, Vector2i(39, -6))
		and terrain.region_name_at(Vector2(39 * 32 + 16, -6 * 32 + 16)) == "Fernlight Grove"
		and terrain.region_name_at(Vector2(48 * 32 + 16, -7 * 32 + 16)) == "Fernlight Grove",
		"the connected trail enters one named grove without an unnamed transition tile")

	var grass := terrain.get_node("Grass") as TileMapLayer
	var trails := terrain.get_node("Trails") as TileMapLayer
	var brook := terrain.get_node("Brook") as TileMapLayer
	var floor_details := terrain.get_node("ForestFloor") as TileMapLayer
	var forest := terrain.get_node("Forest") as TileMapLayer
	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer
	var route_clear := TERRAIN.ROCKY_RIDGE_MAIN_TRAIL.has(TERRAIN.FERNLIGHT_GROVE_TRAIL[0])
	for index in range(TERRAIN.FERNLIGHT_GROVE_TRAIL.size()):
		var cell: Vector2i = TERRAIN.FERNLIGHT_GROVE_TRAIL[index]
		if not TERRAIN.BOUNDS.has_point(cell):
			route_clear = false
		if index == 0:
			continue
		var previous: Vector2i = TERRAIN.FERNLIGHT_GROVE_TRAIL[index - 1]
		var center := Vector2(cell * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
		route_clear = route_clear and absi(cell.x - previous.x) + absi(cell.y - previous.y) == 1
		route_clear = route_clear and trails.get_cell_source_id(cell) == 0
		route_clear = route_clear and brook.get_cell_source_id(cell) < 0
		route_clear = route_clear and floor_details.get_cell_source_id(cell) < 0
		route_clear = route_clear and forest.get_cell_source_id(cell) < 0
		route_clear = route_clear and old_growth.get_cell_source_id(cell) < 0
		route_clear = route_clear and not world.map_grid.is_point_solid(world._cell(center))
	_check(route_clear, "the dry cardinal trail connects Rocky Ridge through the grove without blocked cells")
	_check(grass.get_cell_atlas_coords(Vector2i(48, -7)).x in range(8, 12),
		"the grove uses the existing warm woodland grass palette")
	var decorated := 0
	for cell: Vector2i in TERRAIN.FERNLIGHT_GROVE_PROPS:
		if floor_details.get_cell_source_id(cell) == 1 \
				and floor_details.get_cell_atlas_coords(cell) == TERRAIN.FERNLIGHT_GROVE_PROPS[cell]:
			decorated += 1
	_check(decorated >= 3, "reused fern understory atlas props decorate the new region")
	var trees_in_grove := 0
	for cell: Vector2i in TERRAIN.VETERAN_TREES:
		var tree_key := "tree:%d:%d" % [cell.x, cell.y]
		if TERRAIN.FERNLIGHT_GROVE_BOUNDS.has_point(cell) \
				and terrain.prop_feedback._prop_index_for_key(tree_key) >= 0:
			trees_in_grove += 1
	_check(trees_in_grove == 3, "three existing tree atlas variants form a grove canopy")

	var destination := Vector2(TERRAIN.FERNLIGHT_GROVE_TRAIL.back() * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
	var path := world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home), world._cell(destination))
	_check(not path.is_empty() and path[path.size() - 1].is_equal_approx(destination),
		"the resident navigation grid reaches the far end of the new trail")
	var map := MAP.new()
	root.add_child(map)
	map.size = Vector2(230, 144)
	var inner := map._inner_rect()
	var outline := map._region_polygon("fernlight_grove", inner)
	var marker := map._map_point(Vector2(48, -7) * TERRAIN.TILE_SIZE,
		TERRAIN.WORLD_BOUNDS, inner)
	var caption := map._region_label_rect(region, inner)
	_check(outline.size() > 4 and Geometry2D.is_point_in_polygon(marker, outline)
		and inner.encloses(caption), "the minimap draws a bounded grove outline and caption")
	map.free()

	var camera: Camera2D = glade.camera
	_check(camera.limit_right == TERRAIN.WORLD_BOUNDS.end.x
		and camera.limit_left == TERRAIN.WORLD_BOUNDS.position.x,
		"camera limits follow the expanded world bounds")
	var original_zoom := camera.zoom
	var far_map_point: Vector2 = glade.minimap._map_point(destination, TERRAIN.WORLD_BOUNDS,
		glade.minimap._inner_rect())
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = far_map_point
	glade.minimap._gui_input(click)
	# Minimap focus is an animated view transition; let it settle before reading the camera.
	await create_timer(0.4).timeout
	await process_frame
	await process_frame
	_check(camera.position.x > 40.0 * TERRAIN.TILE_SIZE and camera.zoom == original_zoom,
		"minimap navigation pans to the expanded east edge and preserves zoom")

	var resident: GladeResident = world.cast[0]
	for actor: GladeResident in world.cast:
		actor.until = world.minute + 10000
	resident.intent = "brook"
	resident.trail.assign(Array(path).slice(1))
	var steps := 0
	while not resident.trail.is_empty() and steps <= path.size() * 4:
		world.advance()
		steps += 1
	_check(resident.spot.is_equal_approx(destination), "an offline resident walks the connected route into Fernlight Grove")
	_check(world.persist(), "save a resident in Fernlight Grove")
	glade.queue_free()
	await process_frame
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var reopened_path := reopened.map_grid.get_point_path(reopened._cell(WORLD.LANDMARKS.home),
		reopened._cell(destination))
	_check(reopened.cast[0].spot.is_equal_approx(destination) and not reopened_path.is_empty()
		and TERRAIN.WORLD_BOUNDS.encloses(region_rect),
		"the resident save reopens with a valid route into the expanded world")
	reopened.free()
	await process_frame
	await _cleanup(directory)
	print("Fernlight Grove smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _cleanup(directory: String) -> void:
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
