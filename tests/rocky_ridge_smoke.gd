extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const MAP := preload("res://scripts/glade_minimap.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	await _check_ridge()
	print("Rocky Ridge checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_ridge() -> void:
	var directory := ProjectSettings.globalize_path("res://.development/rocky-ridge-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var terrain := world.terrain
	var region: Dictionary = {}
	for candidate: Dictionary in TERRAIN.REGIONS:
		if candidate.id == "rocky_ridge":
			region = candidate
	check(not region.is_empty() and region.name == "Rocky Ridge"
		and region.bounds == TERRAIN.ROCKY_RIDGE_BOUNDS
		and TERRAIN.WORLD_BOUNDS.encloses(Rect2(TERRAIN.ROCKY_RIDGE_BOUNDS.position * TERRAIN.TILE_SIZE,
			TERRAIN.ROCKY_RIDGE_BOUNDS.size * TERRAIN.TILE_SIZE)),
		"Rocky Ridge is a named northeast region inside current map bounds")
	check(terrain._inside_region_shape(TERRAIN.ROCKY_RIDGE_BOUNDS, Vector2i(33, -8))
		and not terrain._inside_region_shape(TERRAIN.ROCKY_RIDGE_BOUNDS, Vector2i(26, -12)),
		"the ridge has an organic ground boundary")

	var grass := terrain.get_node("Grass") as TileMapLayer
	var grass_atlas := (grass.tile_set.get_source(0) as TileSetAtlasSource).texture.get_image()
	var ground := terrain.get_node("RockyRidgeGround") as Sprite2D
	var image := ground.texture.get_image()
	var bounds: Rect2i = TERRAIN.ROCKY_RIDGE_GROUND_BOUNDS
	check(image.get_size() == bounds.size * TERRAIN.TILE_SIZE
		and image.get_data() == TERRAIN._rocky_ridge_ground_image().get_data(),
		"the cool slate ground palette reproduces deterministically")
	var core_cell := Vector2i(33, -8)
	var core_pixel := (core_cell - bounds.position) * TERRAIN.TILE_SIZE + Vector2i(4, 4)
	var base_tile := grass.get_cell_atlas_coords(core_cell)
	var base_sample := base_tile * TERRAIN.TILE_SIZE + Vector2i(4, 4)
	check(image.get_pixelv(core_pixel) != grass_atlas.get_pixelv(base_sample),
		"the ridge core has a distinct slate-cool ground color")
	randi()
	check(image.get_data() == TERRAIN._rocky_ridge_ground_image().get_data(),
		"global random calls do not change ridge terrain")
	check(_ground_edge_matches(image, grass, grass_atlas),
		"the ridge palette blends into authored grass without a rectangular seam")
	check(grass.get_cell_atlas_coords(core_cell).x >= 4 and grass.get_cell_atlas_coords(core_cell).x <= 7,
		"ridge uses the cool authored grass family")

	var trails := terrain.get_node("Trails") as TileMapLayer
	var brook := terrain.get_node("Brook") as TileMapLayer
	var floor_details := terrain.get_node("ForestFloor") as TileMapLayer
	var forest := terrain.get_node("Forest") as TileMapLayer
	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer
	var route_clear: bool = TERRAIN.POND_TRAIL.has(TERRAIN.ROCKY_RIDGE_MAIN_TRAIL.front())
	for route: Array in TERRAIN.ROCKY_RIDGE_TRAILS:
		for index in range(1, route.size()):
			var from: Vector2i = route[index - 1]
			var to: Vector2i = route[index]
			var delta := to - from
			route_clear = route_clear and absi(delta.x) + absi(delta.y) == 1
			route_clear = route_clear and trails.get_cell_source_id(to) == 0
			route_clear = route_clear and brook.get_cell_source_id(to) < 0
			route_clear = route_clear and not TERRAIN.POND.contains_water(Vector2(to * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0)
			route_clear = route_clear and floor_details.get_cell_source_id(to) < 0
			route_clear = route_clear and forest.get_cell_source_id(to) < 0
			route_clear = route_clear and old_growth.get_cell_source_id(to) < 0
			var center := Vector2(to * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
			route_clear = route_clear and not world.map_grid.is_point_solid(world._cell(center))
	check(route_clear, "the dry cardinal branch from the east trail clears brook, pond water, trees, and props")

	var stones_clear := true
	for cell: Vector2i in TERRAIN.ROCKY_RIDGE_STONES:
		stones_clear = stones_clear and TERRAIN.ROCKY_RIDGE_BOUNDS.has_point(cell)
		stones_clear = stones_clear and floor_details.get_cell_source_id(cell) == 1
		stones_clear = stones_clear and floor_details.get_cell_atlas_coords(cell) == Vector2i(TERRAIN.ROCKY_RIDGE_STONES[cell], 6)
		stones_clear = stones_clear and trails.get_cell_source_id(cell) < 0
	check(stones_clear, "existing stone and slate atlas props decorate clear ridge ground")
	check(floor_details.get_cell_source_id(Vector2i(32, -8)) == 1
		and floor_details.get_cell_source_id(Vector2i(33, -9)) == 1
		and floor_details.get_cell_source_id(Vector2i(34, -8)) == 1
		and trails.get_cell_source_id(Vector2i(33, -8)) == 0,
		"the accessible high-ground stand is framed by an authored stone cairn")

	var destination: Vector2 = TERRAIN.ROCKY_RIDGE_LANDMARK
	var path := world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home), world._cell(destination))
	check(not path.is_empty() and path[path.size() - 1] == destination
		and not world.map_grid.is_point_solid(world._cell(destination)),
		"the high-ground landmark is reachable over dry paths")
	var map := MAP.new()
	root.add_child(map)
	map.size = Vector2(230, 144)
	var inner := map._inner_rect()
	var outline := map._region_polygon("rocky_ridge", inner)
	var marker := map._map_point(destination, TERRAIN.WORLD_BOUNDS, inner)
	check(outline.size() > 4 and Geometry2D.is_point_in_polygon(marker, outline),
		"the minimap outline contains the ridge landmark marker")
	var caption := map._region_label_rect(region, inner)
	check(inner.encloses(caption), "Rocky Ridge's minimap name fits inside the frame")
	map.free()

	var resident = world.cast[0]
	for actor in world.cast:
		actor.until = world.minute + 10000
	resident.intent = "brook"
	resident.trail.assign(Array(path).slice(1))
	while not resident.trail.is_empty():
		world.advance()
	check(resident.spot == destination, "an offline resident walks to the high-ground landmark")
	check(world.persist(), "save a resident at Rocky Ridge")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var reopened_path := reopened.map_grid.get_point_path(reopened._cell(WORLD.LANDMARKS.home),
		reopened._cell(TERRAIN.ROCKY_RIDGE_LANDMARK))
	check(reopened.cast[0].spot == destination and not reopened_path.is_empty()
		and reopened_path[reopened_path.size() - 1] == destination,
		"landmark position and dry route survive save and reopen")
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
	var cell := TERRAIN.ROCKY_RIDGE_GROUND_BOUNDS.position + pixel / TERRAIN.TILE_SIZE
	var tile := grass.get_cell_atlas_coords(cell)
	var sample := tile * TERRAIN.TILE_SIZE + pixel % TERRAIN.TILE_SIZE
	return image.get_pixelv(pixel) == atlas.get_pixelv(sample)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
