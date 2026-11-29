extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const MAP := preload("res://scripts/glade_minimap.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const POND := preload("res://scripts/glade_pond.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	if not _check_pond():
		failed += 1
	print("Expanded pond smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_pond() -> bool:
	var directory := "user://expanded-pond-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var pond := world.get_node("Terrain/Pond") as Sprite2D
	var art := pond.texture.get_image()
	check(art.get_size() == POND.ART_BOUNDS.size and pond.position == Vector2(POND.ART_BOUNDS.position)
		and art.get_size().x > 2 * 96 and art.get_size().y > 2 * 80,
		"the world draws a substantially expanded pixel pond at its shoreline coordinates")
	check(POND.contains_water(Vector2(824, -16)) and not POND.contains_water(Vector2(704, -16))
		and POND.contains_water(Vector2(944, 56)) and not POND.contains_water(Vector2(944, 120)),
		"the expanded water has irregular north and east banks")
	var props := world.get_node("Terrain/PondBankPlantsAndStones") as TileMapLayer
	check(props.get_cell_atlas_coords(Vector2i(23, -1)) == Vector2i(14, 6)
		and props.get_cell_atlas_coords(Vector2i(21, 2)) == Vector2i(3, 6)
		and props.get_cell_atlas_coords(Vector2i(23, 4)) == Vector2i(12, 6),
		"the shoreline reuses cattails, ferns, and flat mossy slabs")
	var pad_sample := Vector2i(740, 53) - POND.ART_BOUNDS.position
	check(art.get_pixelv(pad_sample).is_equal_approx(POND.LILY_EDGE), "lily leaves are painted on the water")
	var water_cells := 0
	var open_water_cells := 0
	for y in range(-4, 20):
		for x in range(87, 122):
			var world_point := Vector2(x, y) * world.map_grid.cell_size
			if POND.contains_water(world_point):
				water_cells += 1
				if not world.map_grid.is_point_solid(Vector2i(x, y)):
					open_water_cells += 1
	check(water_cells > 400 and open_water_cells == 0,
		"all %d water cells in both basins are blocked" % water_cells)
	var home: Vector2 = WORLD.LANDMARKS.home
	var old_shore: Vector2 = WORLD.LANDMARKS.pond_shore
	var east_shore := Vector2(TERRAIN.POND_BANK_TRAIL.back() * TERRAIN.TILE_SIZE) + Vector2(16, 16)
	var old_path := world.map_grid.get_point_path(world._cell(home), world._cell(old_shore))
	var east_path := world.map_grid.get_point_path(world._cell(old_shore), world._cell(east_shore))
	check(old_shore == Vector2(688, 144) and old_path.size() > 1 and old_path[-1] == old_shore,
		"the original shoreline landmark and its walking route are preserved")
	check(east_path.size() > 1 and east_path[-1] == east_shore and _avoids_water(east_path),
		"the new bank route reaches the east shore while staying on dry land")
	var map := MAP.new()
	root.add_child(map)
	var inner := map._inner_rect()
	var outline := map._region_polygon("pond", inner)
	var inlet := map._map_point(Vector2(944, 56), TERRAIN.WORLD_BOUNDS, inner)
	var shore := map._map_point(east_shore, TERRAIN.WORLD_BOUNDS, inner)
	check(outline.size() == POND.OUTLINE.size() and Geometry2D.is_point_in_polygon(inlet, outline)
		and not Geometry2D.is_point_in_polygon(shore, outline), "the minimap shows the expanded water without swallowing the bank")
	map.free()
	var resident := world.cast[0]
	resident.trail.assign(Array(old_path).slice(1))
	resident.intent = "rest"
	# Travel pace is distance based, so diagonal steps take more than one advance.
	var advances := 0
	while not resident.trail.is_empty() and advances < resident.trail.size() * 4 + 200:
		world.advance()
		advances += 1
	check(resident.spot == old_shore and resident.trail.is_empty(), "a resident reaches the old shore during offline simulation")
	check(world.persist(), "save the resident at the original shore")
	world.free()
	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.cast[0].spot == old_shore and not reopened.map_grid.is_point_solid(reopened._cell(old_shore)),
		"reopening keeps the saved resident on the same walkable shore")
	reopened.free()
	return true

func _avoids_water(path: PackedVector2Array) -> bool:
	for point in path:
		if POND.contains_water(point):
			return false
	return true

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
