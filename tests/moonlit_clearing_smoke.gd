extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const MAP := preload("res://scripts/glade_minimap.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	await _check_clearing()
	print("Moonlit Clearing checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_clearing() -> void:
	var directory := ProjectSettings.globalize_path("res://.development/moonlit-clearing-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var terrain := world.terrain
	var region: Dictionary = {}
	for candidate: Dictionary in TERRAIN.REGIONS:
		if candidate.id == "moonlit_clearing":
			region = candidate
	check(not region.is_empty() and region.name == "Moonlit Clearing"
		and region.bounds == TERRAIN.MOONLIT_CLEARING_BOUNDS
		and TERRAIN.WORLD_BOUNDS.encloses(Rect2(region.bounds.position * TERRAIN.TILE_SIZE,
			region.bounds.size * TERRAIN.TILE_SIZE)),
		"Moonlit Clearing is a named southern pocket within the map")
	check(terrain._inside_region_shape(TERRAIN.MOONLIT_CLEARING_BOUNDS, Vector2i(29, 24))
		and not terrain._inside_region_shape(TERRAIN.MOONLIT_CLEARING_BOUNDS, Vector2i(20, 16)),
		"the clearing has an organic boundary")

	var grass := terrain.get_node("Grass") as TileMapLayer
	var grass_atlas := (grass.tile_set.get_source(0) as TileSetAtlasSource).texture.get_image()
	var ground := terrain.get_node("MoonlitClearingGround") as Sprite2D
	var image := ground.texture.get_image()
	var bounds: Rect2i = TERRAIN.MOONLIT_CLEARING_GROUND_BOUNDS
	check(image.get_size() == bounds.size * TERRAIN.TILE_SIZE
		and image.get_data() == TERRAIN._moonlit_clearing_ground_image().get_data(),
		"the cool moonlit ground reproduces deterministically")
	var core_cell := Vector2i(29, 24)
	var core_pixel := (core_cell - bounds.position) * TERRAIN.TILE_SIZE + Vector2i(4, 4)
	var base_tile := grass.get_cell_atlas_coords(core_cell)
	var base_sample := base_tile * TERRAIN.TILE_SIZE + Vector2i(4, 4)
	var moonlight_pixel := image.get_pixelv(core_pixel)
	var base_pixel := grass_atlas.get_pixelv(base_sample)
	check(moonlight_pixel != base_pixel and moonlight_pixel.b > base_pixel.b,
		"the clearing gains a pale-blue ground cue from the authored grass texture")
	randi()
	check(image.get_data() == TERRAIN._moonlit_clearing_ground_image().get_data(),
		"global random calls do not change the moonlit palette")
	check(_ground_edge_matches(image, grass, grass_atlas),
		"the clearing palette blends into authored grass without a rectangular seam")
	check(ground.modulate == Color.WHITE, "moonlit ground keeps full sprite color under the existing global day/night light")

	var trails := terrain.get_node("Trails") as TileMapLayer
	var brook := terrain.get_node("Brook") as TileMapLayer
	var floor_details := terrain.get_node("ForestFloor") as TileMapLayer
	var forest := terrain.get_node("Forest") as TileMapLayer
	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer
	var route_clear: bool = TERRAIN.MARSH_TRAIL.back() == TERRAIN.MOONLIT_CLEARING_MAIN_TRAIL.front()
	for route: Array in TERRAIN.MOONLIT_CLEARING_TRAILS:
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
	check(route_clear, "the Fern Marsh branch and clearing loop are cardinal, dry, clear, and walkable")

	var props_valid := true
	for cell: Vector2i in TERRAIN.MOONLIT_CLEARING_STONES:
		props_valid = props_valid and TERRAIN.MOONLIT_CLEARING_BOUNDS.has_point(cell)
		props_valid = props_valid and floor_details.get_cell_source_id(cell) == 1
		props_valid = props_valid and floor_details.get_cell_atlas_coords(cell) == Vector2i(TERRAIN.MOONLIT_CLEARING_STONES[cell], 6)
		props_valid = props_valid and trails.get_cell_source_id(cell) < 0
	check(props_valid, "sparse authored stones frame the moonlit landmark")

	var open_area := TERRAIN.MOONLIT_CLEARING_OPEN_AREA
	var open_cells := 0
	var clear_cells := 0
	var grass_patch_clear := true
	for cell: Vector2i in terrain.tall_grass.patch_cells:
		grass_patch_clear = grass_patch_clear and not open_area.has_point(cell)
	for y in range(open_area.position.y, open_area.end.y):
		for x in range(open_area.position.x, open_area.end.x):
			var cell := Vector2i(x, y)
			open_cells += 1
			if forest.get_cell_source_id(cell) < 0 and old_growth.get_cell_source_id(cell) < 0:
				clear_cells += 1
	check(clear_cells == open_cells and grass_patch_clear,
		"the landmark clearing stays open to residents with no tree canopy or tall grass")
	var landmark_cell := Vector2i(TERRAIN.MOONLIT_CLEARING_LANDMARK / TERRAIN.TILE_SIZE)
	var landmark_open := floor_details.get_cell_source_id(landmark_cell) < 0
	for actor in world.cast:
		landmark_open = landmark_open and actor.visible and actor.sprite_frames != null
	check(landmark_open, "residents remain visible at the unobstructed moonlit stand")
	var destination: Vector2 = TERRAIN.MOONLIT_CLEARING_LANDMARK
	var path := world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home), world._cell(destination))
	check(not path.is_empty() and path[path.size() - 1] == destination
		and not world.map_grid.is_point_solid(world._cell(destination)),
		"the moonstone landmark is reachable from home")

	var map := MAP.new()
	root.add_child(map)
	map.size = Vector2(230, 144)
	var inner := map._inner_rect()
	var outline := map._region_polygon("moonlit_clearing", inner)
	var marker := map._map_point(destination, TERRAIN.WORLD_BOUNDS, inner)
	check(outline.size() > 4 and Geometry2D.is_point_in_polygon(marker, outline),
		"the minimap outline contains the moonstone marker")
	check(inner.encloses(map._region_label_rect(region, inner)),
		"Moonlit Clearing's minimap name fits inside the frame")
	map.free()

	world.minute = 720
	world._refresh_decor()
	var day_shade := world.shade.color
	var day_moonlight := world.moonlight_light.energy
	world.minute = 0
	world._refresh_decor()
	var night_shade := world.shade.color
	var night_moonlight := world.moonlight_light.energy
	check(day_shade == Color.WHITE and night_shade == Color("#607298")
		and is_zero_approx(day_moonlight) and is_equal_approx(night_moonlight, 0.52),
		"the clearing light follows existing sunlight and fades in only at night")

	var resident = world.cast[0]
	for actor in world.cast:
		actor.until = world.minute + 10000
	resident.intent = "brook"
	resident.trail.assign(Array(path).slice(1))
	while not resident.trail.is_empty():
		world.advance()
	check(resident.spot == destination, "an offline resident walks into the clearing")
	check(world.persist(), "save a resident at the moonstone landmark")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var reopened_path := reopened.map_grid.get_point_path(reopened._cell(WORLD.LANDMARKS.home),
		reopened._cell(TERRAIN.MOONLIT_CLEARING_LANDMARK))
	check(reopened.cast[0].spot == destination and not reopened_path.is_empty()
		and reopened_path[reopened_path.size() - 1] == destination,
		"landmark position and resident route survive save and reopen")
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
	var cell := TERRAIN.MOONLIT_CLEARING_GROUND_BOUNDS.position + pixel / TERRAIN.TILE_SIZE
	var tile := grass.get_cell_atlas_coords(cell)
	var sample := tile * TERRAIN.TILE_SIZE + pixel % TERRAIN.TILE_SIZE
	return image.get_pixelv(pixel) == atlas.get_pixelv(sample)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
