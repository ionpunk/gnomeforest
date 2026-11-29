extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

var failures := 0

func _initialize() -> void:
	await process_frame
	if not await _check_pockets():
		failures += 1
	print("Deep forest pockets smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check_pockets() -> bool:
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world("user://deep-forest-pockets-%d" % Time.get_ticks_usec(), false)
	await process_frame
	var terrain := world.terrain
	var ground := terrain.get_node("DeepForestGround") as Sprite2D
	var image := ground.texture.get_image()
	var bounds: Rect2i = TERRAIN.DEEP_FOREST_GROUND_BOUNDS
	check(image.get_size() == bounds.size * TERRAIN.TILE_SIZE and image.detect_alpha() == Image.ALPHA_NONE,
		"the woodland ground is opaque native-scale pixel art")
	randi()
	check(image.get_data() == TERRAIN._deep_forest_ground_image().get_data(),
		"independent renders produce identical woodland pixels")
	var grass := terrain.get_node("Grass") as TileMapLayer
	var trails := terrain.get_node("Trails") as TileMapLayer
	var floor_details := terrain.get_node("ForestFloor") as TileMapLayer
	var forest := terrain.get_node("Forest") as TileMapLayer
	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer
	var landmarks := terrain.get_node("Landmarks") as TileMapLayer
	var atlas := (grass.tile_set.get_source(0) as TileSetAtlasSource).texture.get_image()
	check(_edges_match(image, grass, atlas), "woodland ground joins surrounding grass without a raster seam")
	check(_has_feathered_edge(image, atlas), "outer woodland shade feathers across native pixels inside tiles")
	var palettes: Array[Color] = []
	for pocket: Dictionary in TERRAIN.DEEP_FOREST_POCKETS:
		var center: Vector2 = pocket.center
		var pixel := Vector2i((center - Vector2(bounds.position)) * TERRAIN.TILE_SIZE)
		palettes.append(image.get_pixelv(pixel))
		var matched := 0
		for cell: Vector2i in pocket.props:
			var tile: Vector2i = pocket.props[cell]
			if _has_prop(terrain, floor_details, cell, tile) and forest.get_cell_source_id(cell) < 0 \
					and trails.get_cell_source_id(cell) < 0 and landmarks.get_cell_source_id(cell) < 0:
				matched += 1
		check(matched == pocket.props.size(), "%s displays all themed props on clear ground" % pocket.name)
	check(palettes[0].r > palettes[1].r + 0.05 and palettes[1].g > palettes[0].g + 0.03 \
		and palettes[2].b > palettes[1].b + 0.05, "mushroom, fern, and lichen cores have distinct palettes")
	var clear_route := true
	for cell: Vector2i in TERRAIN.DEEP_FOREST_TRAIL:
		var position := Vector2(cell * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
		clear_route = clear_route and trails.get_cell_source_id(cell) == 0 and floor_details.get_cell_source_id(cell) < 0 \
			and forest.get_cell_source_id(cell) < 0 and old_growth.get_cell_source_id(cell) < 0 \
			and not world.map_grid.is_point_solid(world._cell(position))
	check(clear_route, "every deep forest trail tile stays painted, unobstructed, and walkable")
	var trail_end: Vector2i = TERRAIN.DEEP_FOREST_TRAIL.back()
	var destination := Vector2(trail_end * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
	var path := world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home), world._cell(destination))
	check(not path.is_empty() and path[-1] == destination, "the offline resident grid connects the old clearing to the forest trail end")
	world.free()
	return true

func _has_prop(terrain: Node2D, layer: TileMapLayer, cell: Vector2i, tile: Vector2i) -> bool:
	if tile.y == TERRAIN.LOCAL_PROPS_ROW and GladePropFeedback.MUSHROOM_COLUMNS.has(tile.x):
		var key := "mushroom:%d:%d" % [cell.x, cell.y]
		for item: Dictionary in terrain.prop_feedback.props:
			if item.key == key:
				var texture := item.sprite.texture as AtlasTexture
				return texture.region.position == Vector2(tile * TERRAIN.TILE_SIZE)
		return false
	var source := 1 if tile.y == TERRAIN.LOCAL_PROPS_ROW else 0
	return layer.get_cell_source_id(cell) == source and layer.get_cell_atlas_coords(cell) == tile

func _edges_match(image: Image, grass: TileMapLayer, atlas: Image) -> bool:
	var size := image.get_size()
	for x in size.x:
		if not _matches_grass(image, grass, atlas, Vector2i(x, 0)) \
				or not _matches_grass(image, grass, atlas, Vector2i(x, size.y - 1)):
			return false
	for y in size.y:
		if not _matches_grass(image, grass, atlas, Vector2i(size.x - 1, y)):
			return false
	return true

func _matches_grass(image: Image, grass: TileMapLayer, atlas: Image, pixel: Vector2i) -> bool:
	@warning_ignore("integer_division")
	var cell := TERRAIN.DEEP_FOREST_GROUND_BOUNDS.position + pixel / TERRAIN.TILE_SIZE
	var tile := grass.get_cell_atlas_coords(cell)
	var sample := tile * TERRAIN.TILE_SIZE + pixel % TERRAIN.TILE_SIZE
	return image.get_pixelv(pixel) == atlas.get_pixelv(sample)

func _has_feathered_edge(image: Image, atlas: Image) -> bool:
	# Probe the north edge where the untouched grass fades toward the forest palette.
	var column := -10 - TERRAIN.DEEP_FOREST_GROUND_BOUNDS.position.x
	var x := column * TERRAIN.TILE_SIZE + 1
	var reds: Dictionary = {}
	for y in range(0, 148):
		reds[image.get_pixel(x, y).r8] = true
	return reds.size() > 12 and reds.has(atlas.get_pixel(1, 0).r8)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
