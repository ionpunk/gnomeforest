extends SceneTree

# Forest floor everywhere (Kevin 2026-11-30): a baked floor texture covers the map over the grass and
# under the trails; grass stays in the pasture, Dewmeadow and the Flower Opening, and Rocky Ridge keeps
# its stony ground.

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://forest-floor-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var floor_sprite: Sprite2D = world.terrain.forest_floor_ground
	check(floor_sprite != null and floor_sprite.texture != null, "the forest floor is laid")
	check(floor_sprite.position == TERRAIN.WORLD_BOUNDS.position
		and floor_sprite.texture.get_size() == TERRAIN.WORLD_BOUNDS.size, "it covers the whole map at 1x")
	var trails := world.terrain.get_node("Trails")
	var grass := world.terrain.get_node("Grass")
	check(floor_sprite.get_index() > grass.get_index() and floor_sprite.get_index() < trails.get_index(),
		"it lies over the grass and under the trails")
	var image := floor_sprite.texture.get_image()
	check(_alpha(image, Vector2(TERRAIN.ROOTFALL_RECT.position * TERRAIN.TILE_SIZE) + Vector2(-200, 300)) > 0.5
		and _alpha(image, Vector2(12, 4) * TERRAIN.TILE_SIZE) > 0.5, "the glade and the woods are forest floor")
	for rect: Rect2i in [TERRAIN.PASTURE_RECT, TERRAIN.DEWMEADOW_BOUNDS, Rect2i(4, 9, 12, 7), TERRAIN.ROCKY_RIDGE_BOUNDS]:
		var centre := Vector2(rect.get_center() * TERRAIN.TILE_SIZE) + Vector2(16, 16)
		check(_alpha(image, centre) < 0.5, "grass or stone kept at the middle of %s" % str(rect))
	# Smooth code-drawn paths (Kevin 2026-11-30): the tiles stay as the route map but are hidden.
	var paths: Sprite2D = world.terrain.forest_paths
	check(paths != null and paths.texture.get_size() == TERRAIN.WORLD_BOUNDS.size, "the baked paths are laid")
	check(not trails.visible and paths.get_index() > trails.get_index() and paths.get_index() > floor_sprite.get_index(),
		"they replace the tile trails, over the floor")
	var path_image := paths.texture.get_image()
	var main_cell: Vector2i = TERRAIN.EAST_TRAIL[3]
	var minor_cell: Vector2i = TERRAIN.MARSH_TRAIL[TERRAIN.MARSH_TRAIL.size() / 2]
	var main_cover := _cover(path_image, main_cell)
	var minor_cover := _cover(path_image, minor_cell)
	check(main_cover > 0.25, "a main path is well worn (%.2f of its cell)" % main_cover)
	check(minor_cover > 0.03 and minor_cover < main_cover * 0.6, "a less travelled path is thinner and fainter (%.2f)" % minor_cover)
	check(_cover(path_image, Vector2i(-14, 26)) == 0.0, "no path where no route runs")
	world.free()
	print("Forest floor smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _alpha(image: Image, world_point: Vector2) -> float:
	var p := Vector2i(world_point - TERRAIN.WORLD_BOUNDS.position)
	return image.get_pixelv(p).a

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

# Share of a cell's pixels the path covers.
func _cover(image: Image, cell: Vector2i) -> float:
	var covered := 0
	var corner := Vector2i(Vector2(cell * TERRAIN.TILE_SIZE) - TERRAIN.WORLD_BOUNDS.position)
	for y in TERRAIN.TILE_SIZE:
		for x in TERRAIN.TILE_SIZE:
			if image.get_pixelv(corner + Vector2i(x, y)).a > 0.5:
				covered += 1
	return float(covered) / float(TERRAIN.TILE_SIZE * TERRAIN.TILE_SIZE)
