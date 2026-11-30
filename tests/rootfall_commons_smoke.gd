extends SceneTree

# The root-fall commons (Kevin 2026-11-30): a generated root-fall at the north edge of the old
# clearing by the meeting stump; scenery under it cleared, its lower half solid, the stump and home
# still reachable, right-click finds it.

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://rootfall-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var sprite: Sprite2D = world.terrain.rootfall_sprite
	check(sprite != null and sprite.visible and sprite.texture.get_size() == Vector2(192, 128), "the root-fall stands at the commons")
	var clear := true
	for layer_name: String in ["ForestFloor", "Forest", "OldGrowth"]:
		var layer := world.terrain.get_node(layer_name) as TileMapLayer
		for x in range(TERRAIN.ROOTFALL_RECT.position.x, TERRAIN.ROOTFALL_RECT.end.x):
			for y in range(TERRAIN.ROOTFALL_RECT.position.y, TERRAIN.ROOTFALL_RECT.end.y):
				clear = clear and layer.get_cell_source_id(Vector2i(x, y)) < 0
	check(clear, "no scenery under the root-fall")
	var foot := Vector2(TERRAIN.ROOTFALL_RECT.get_center() * TERRAIN.TILE_SIZE) + Vector2(0, 40)
	check(world.map_grid.is_point_solid(world._cell(foot)), "its lower half blocks walking")
	check(not world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home), world._cell(WORLD.LANDMARKS.stump)).is_empty(),
		"the old clearing and the stump stay connected")
	var image := sprite.texture.get_image()
	var hit := Vector2.ZERO
	for y in range(image.get_height() - 1, -1, -1):
		for x in image.get_width():
			if hit == Vector2.ZERO and image.get_pixel(x, y).a > 0.5:
				hit = Vector2(x, y) + Vector2(0.5, 0.5)
	check(world.terrain.rootfall_target_at(sprite.to_global(hit)).get("key", "") == TERRAIN.ROOTFALL_KEY,
		"right-click finds the root-fall")
	world.free()
	print("Rootfall commons smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
