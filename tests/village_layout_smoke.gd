extends SceneTree

const GLADE := preload("res://glade.tscn")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const VILLAGE := preload("res://scripts/glade_village.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		print("FAIL: " + message)

func _run() -> void:
	var directory := "user://village-layout-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	var world: GladeWorld = glade.world
	var terrain: Node2D = world.terrain
	var data: Dictionary = VILLAGE.data()
	_check(not data.is_empty(), "village manifest loads")
	var sprites: Dictionary = data.sprites
	var placements: Array = data.placements
	_check(sprites.size() >= 150 and placements.size() >= 100, "catalogue and placements are populated")
	_check(not data.group_colors.is_empty(), "group colours exist")

	# Catalogue entries are complete and use the pixel sizes the art session will generate.
	for sprite_id: String in sprites:
		var entry: Dictionary = sprites[sprite_id]
		_check(entry.size.size() == 2 and int(entry.size[0]) > 0 and int(entry.size[1]) > 0
			and entry.footprint.size() == 2 and data.group_colors.has(entry.group),
			"%s has size, footprint and a group colour" % sprite_id)
		_check(int(entry.size[0]) % 8 == 0 and int(entry.size[1]) % 8 == 0, "%s size is a multiple of 8" % sprite_id)

	# Open areas match the named regions.
	var region_rects: Array[Rect2i] = [TERRAIN.LANTERNFOLD_BOUNDS, TERRAIN.DEWMEADOW_BOUNDS]
	# Homesteads are spread across the map: the forest ones lie outside the Lanternfold brook region.
	var forest_homesteads: Array = data.get("forest_homesteads", [])
	_check(forest_homesteads.size() >= 4, "homesteads are spread out into the forest")
	var forest_rects: Array[Rect2i] = []
	for area_id: String in data.open_areas:
		var raw: Array = data.open_areas[area_id]
		var area := Rect2i(int(raw[0]), int(raw[1]), int(raw[2]), int(raw[3]))
		var inside := area_id in forest_homesteads
		if inside:
			forest_rects.append(area)
			_check(not area.intersects(TERRAIN.LANTERNFOLD_BOUNDS), "%s is apart from the brook hamlet" % area_id)
		else:
			for other_id: String in forest_homesteads:
				var o: Array = data.open_areas.get(other_id, [0, 0, 0, 0])
				var other := Rect2i(int(o[0]), int(o[1]), int(o[2]), int(o[3])).grow(3)
				_check(not other.intersects(area), "%s keeps forest between it and %s" % [area_id, other_id])
		for region: Rect2i in region_rects:
			inside = inside or region.encloses(area)
		_check(inside, "open area %s lies inside a terrain region" % area_id)
	_check(VILLAGE.open_areas().size() >= 8, "Lanternfold is several separate homestead clearings")
	for i in forest_rects.size():
		for j in range(i + 1, forest_rects.size()):
			_check(not forest_rects[i].grow(3).intersects(forest_rects[j]), "forest homesteads are at least 3 tiles apart")

	# Placements: known sprites, inside the world, no overlaps, solid props off lanes and landmarks.
	var occupied: Dictionary = {}
	var lane_cells: Dictionary = {}
	for route: Array in VILLAGE.lane_routes():
		for cell: Vector2i in route:
			lane_cells[cell] = true
	var hut: Rect2i = TERRAIN.HUT_FOOTPRINT
	for placement: Dictionary in placements:
		_check(sprites.has(placement.sprite), "%s uses a catalogued sprite" % placement.name)
		_check(sprites[placement.sprite].kind == "prop", "%s is a placeable prop" % placement.name)
		for cell: Vector2i in VILLAGE.footprint_cells(placement):
			_check(TERRAIN.BOUNDS.has_point(cell), "%s stays inside the world at %s" % [placement.name, str(cell)])
			_check(not occupied.has(cell), "%s does not overlap %s" % [placement.name, str(occupied.get(cell, ""))])
			occupied[cell] = placement.name
			if VILLAGE.is_solid(placement):
				_check(not lane_cells.has(cell), "%s keeps lane %s open" % [placement.name, str(cell)])
				_check(not hut.has_point(cell), "%s stays off the hut" % placement.name)

	# Placeholders exist for every placement and sit on their footprint.
	var village: Node2D = terrain.village
	_check(village != null and village.props.size() == placements.size(), "one prop node per placement")
	var ashbark: Dictionary = {}
	for placement: Dictionary in placements:
		if placement.sprite == "house_ashbark":
			ashbark = placement
	for prop in village.props:
		if prop.prop_name == ashbark.name:
			var expected := Vector2(VILLAGE.cell_of(ashbark.cell) * 32) + Vector2(48.0, 96.0)
			_check(prop.position.is_equal_approx(expected), "house_ashbark is anchored at its footprint's bottom centre")
			_check(prop.solid and prop.footprint_size == Vector2(96, 96), "house_ashbark is a solid 3x3 footprint")

	# Art swap-in: a real PNG loads, a missing one stays a placeholder.
	_check(VILLAGE.load_texture_file("res://art/himp.png") != null, "an existing PNG loads as a texture")
	_check(VILLAGE.load_texture_file("res://art/village/__no_such_sprite__.png") == null, "a missing PNG is a placeholder")

	# Region names and navigation.
	var door_cells := VILLAGE.landmark_cells()
	var positions := VILLAGE.landmark_positions()
	_check(door_cells.size() >= 20, "village landmarks exist")
	for key: String in positions:
		var cell: Vector2i = door_cells[key]
		var expected_region := "Dewmeadow" if key in ["dewmeadow", "deer_lieup"] else "Lanternfold"
		var in_forest := false
		for rect: Rect2i in forest_rects:
			in_forest = in_forest or rect.has_point(cell)
		if in_forest:
			_check(terrain.region_name_at(positions[key]) != "Lanternfold", "%s lies in the surrounding forest" % key)
		else:
			_check(terrain.region_name_at(positions[key]) == expected_region, "%s is in %s" % [key, expected_region])
		_check(not world.map_grid.is_point_solid(world._cell(positions[key])), "%s is walkable" % key)
		var path := world.map_grid.get_point_path(world._cell(GladeWorld.LANDMARKS.home), world._cell(positions[key]))
		_check(not path.is_empty(), "%s is reachable from Himp's hut" % key)
	var water := VILLAGE.water_cells()
	_check(water.has(Vector2i(41, 8)) and not water.has(Vector2i(43, 8)) and not water.has(Vector2i(38, 8))
		and water.has(Vector2i(54, 8)), "brook blocks walking except under the bridge and dock")
	var north := world._cell(VILLAGE.landmark_positions().bridge_north)
	var south := world._cell(VILLAGE.landmark_positions().bridge_south)
	_check(not world.map_grid.get_point_path(north, south).is_empty(), "the bridge joins the north and south banks")
	var west_of_bridge := world._cell(Vector2(41 * 32 + 16, 8 * 32 + 16))
	_check(world.map_grid.is_point_solid(west_of_bridge), "open brook water is not walkable")

	print("Village layout smoke: %d checks, %d failed" % [checks, failed])
	glade.free()
	quit(1 if failed > 0 else 0)
