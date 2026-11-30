extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const MAP := preload("res://scripts/glade_minimap.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	_check_thicket()
	print("Berry Thicket checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_thicket() -> void:
	var directory := ProjectSettings.globalize_path("res://.development/berry-thicket-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var terrain := world.terrain
	var region: Dictionary = {}
	for candidate: Dictionary in TERRAIN.REGIONS:
		if candidate.id == "berry_thicket":
			region = candidate
	check(not region.is_empty() and region.name == "Berry Thicket"
		and region.bounds == TERRAIN.BERRY_THICKET_BOUNDS, "Berry Thicket is a named southwest pocket within the current map")
	check(terrain._inside_region_shape(TERRAIN.BERRY_THICKET_BOUNDS, Vector2i(-12, 17))
		and not terrain._inside_region_shape(TERRAIN.BERRY_THICKET_BOUNDS, Vector2i(-16, 13)),
		"the berry ground footprint has an irregular feathered edge")
	var grass := terrain.get_node("Grass") as TileMapLayer
	var grass_atlas := (grass.tile_set.get_source(0) as TileSetAtlasSource).texture.get_image()
	var ground := terrain.get_node("BerryThicketGround") as Sprite2D
	var image := ground.texture.get_image()
	var bounds: Rect2i = TERRAIN.BERRY_THICKET_GROUND_BOUNDS
	check(image.get_size() == bounds.size * TERRAIN.TILE_SIZE
		and image.get_data() == TERRAIN._berry_thicket_ground_image().get_data(),
		"the warm berry ground palette reproduces deterministically")
	var center_cell := Vector2i(-11, 18)
	var center_pixel := (center_cell - bounds.position) * TERRAIN.TILE_SIZE + Vector2i(4, 4)
	var base_tile := grass.get_cell_atlas_coords(center_cell)
	var base_sample := base_tile * TERRAIN.TILE_SIZE + Vector2i(4, 4)
	check(image.get_pixelv(center_pixel) != grass_atlas.get_pixelv(base_sample),
		"the thicket core has a distinct berry-warm ground color")
	var edge_matches := _ground_edge_matches(image, grass, grass_atlas)
	check(edge_matches, "the blended thicket ground meets its authored grass without a rectangular seam")
	randi()
	check(image.get_data() == TERRAIN._berry_thicket_ground_image().get_data(),
		"global random calls do not change the thicket palette")

	var trails := terrain.get_node("Trails") as TileMapLayer
	var brook := terrain.get_node("Brook") as TileMapLayer
	var floor_details := terrain.get_node("ForestFloor") as TileMapLayer
	var forest := terrain.get_node("Forest") as TileMapLayer
	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer
	var connected_route: bool = TERRAIN.WEST_TRAIL.has(TERRAIN.BERRY_THICKET_MAIN_TRAIL.front())
	for route: Array in TERRAIN.BERRY_THICKET_TRAILS:
		for index in range(1, route.size()):
			var from: Vector2i = route[index - 1]
			var to: Vector2i = route[index]
			var delta := to - from
			connected_route = connected_route and absi(delta.x) + absi(delta.y) == 1
			connected_route = connected_route and trails.get_cell_source_id(to) == 0
			connected_route = connected_route and brook.get_cell_source_id(to) < 0
			connected_route = connected_route and floor_details.get_cell_source_id(to) < 0
			connected_route = connected_route and forest.get_cell_source_id(to) < 0
			connected_route = connected_route and old_growth.get_cell_source_id(to) < 0
			var route_center := Vector2(to * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
			connected_route = connected_route and not world.map_grid.is_point_solid(world._cell(route_center))
	check(connected_route, "the branching west-trail route is cardinal, dry, clear, and walkable")
	var bushes_valid := true
	for cell: Vector2i in TERRAIN.BERRY_THICKET_BUSHES:
		bushes_valid = bushes_valid and floor_details.get_cell_source_id(cell) == 0
		bushes_valid = bushes_valid and floor_details.get_cell_atlas_coords(cell) == TERRAIN.BERRY_THICKET_BUSHES[cell]
		bushes_valid = bushes_valid and trails.get_cell_source_id(cell) < 0
	check(bushes_valid, "existing berry-bush atlas tiles dress clear ground inside the thicket")
	var log_cell := TERRAIN.BERRY_THICKET_LOG
	check(_has_unique_log(floor_details.get_parent(), log_cell) or (floor_details.get_cell_atlas_coords(log_cell) == Vector2i(10, 8)
		and floor_details.get_cell_atlas_coords(log_cell + Vector2i.RIGHT) == Vector2i(11, 8)),
		"the log-seat landmark has a log (its own generated sprite, or the atlas log tiles)")

	var destination: Vector2 = TERRAIN.BERRY_THICKET_LANDMARK
	var path := world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home), world._cell(destination))
	check(not path.is_empty() and path[path.size() - 1] == destination
		and not world.map_grid.is_point_solid(world._cell(destination)),
		"the resident grid reaches the berry landmark over dry paths")
	var map := MAP.new()
	root.add_child(map)
	map.size = Vector2(230, 144)
	var inner := map._inner_rect()
	var outline := map._region_polygon("berry_thicket", inner)
	var marker := map._map_point(destination, TERRAIN.WORLD_BOUNDS, inner)
	check(outline.size() > 4 and Geometry2D.is_point_in_polygon(marker, outline),
		"the minimap shows the thicket outline around its landmark anchor")
	var region_caption: Dictionary = {}
	for candidate: Dictionary in TERRAIN.REGIONS:
		if candidate.id == "berry_thicket":
			region_caption = candidate
	var caption := map._region_label_rect(region_caption, inner)
	check(inner.encloses(caption), "Berry Thicket’s minimap label stays within the map frame")
	map.free()

	var resident = world.cast[0]
	var food_before: Dictionary = world.foods.duplicate(true)
	for actor in world.cast:
		actor.until = world.minute + 10000
	resident.intent = "brook"
	resident.trail.assign(Array(path).slice(1))
	while not resident.trail.is_empty():
		world.advance()
	check(resident.spot == destination, "an offline resident walks the dry branch into the thicket")
	check(world.foods == food_before, "the decorative thicket does not change shared forage stocks")
	check(world.persist(), "save a resident at the Berry Thicket landmark")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var reopened_path := reopened.map_grid.get_point_path(reopened._cell(WORLD.LANDMARKS.home),
		reopened._cell(TERRAIN.BERRY_THICKET_LANDMARK))
	check(reopened.cast[0].spot == destination and not reopened_path.is_empty()
		and reopened_path[reopened_path.size() - 1] == destination,
		"the landmark position and offline route survive save and reopen")
	reopened.free()
	for path_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path_name))
	DirAccess.remove_absolute(directory)

func _ground_edge_matches(image: Image, grass: TileMapLayer, atlas: Image) -> bool:
	var size := image.get_size()
	for x in size.x:
		if not _matches_grass_pixel(image, grass, atlas, Vector2i(x, 0)) \
				or not _matches_grass_pixel(image, grass, atlas, Vector2i(x, size.y - 1)):
			return false
	for y in size.y:
		if not _matches_grass_pixel(image, grass, atlas, Vector2i(0, y)) \
				or not _matches_grass_pixel(image, grass, atlas, Vector2i(size.x - 1, y)):
			return false
	return true

func _matches_grass_pixel(image: Image, grass: TileMapLayer, atlas: Image, pixel: Vector2i) -> bool:
	var cell := TERRAIN.BERRY_THICKET_GROUND_BOUNDS.position + pixel / TERRAIN.TILE_SIZE
	var tile := grass.get_cell_atlas_coords(cell)
	var sample := tile * TERRAIN.TILE_SIZE + pixel % TERRAIN.TILE_SIZE
	return image.get_pixelv(pixel) == atlas.get_pixelv(sample)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func _has_unique_log(terrain_node: Node, cell: Vector2i) -> bool:
	for log_prop: Dictionary in terrain_node.log_props:
		if log_prop.cell == cell:
			return true
	return false
