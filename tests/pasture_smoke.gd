extends SceneTree

# Woolly the sheep and Daisy the cow (Kevin 2026-11-30) live on the short-grass pasture beside the
# root-fall commons: reachable by a trail, grazing eases hunger, and they know each other.

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://pasture-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var woolly: GladeResident = world._conversation_resident("woolly")
	var daisy: GladeResident = world._conversation_resident("daisy")
	check(woolly != null and daisy != null and woolly.species == "sheep" and daisy.species == "cow"
		and woolly.label == "Woolly" and daisy.label == "Daisy", "Woolly and Daisy live in the grove")
	check(woolly.relationships.get("daisy", 0) > 0, "they know each other")
	var clear := true
	for layer_name: String in ["ForestFloor", "Forest", "OldGrowth"]:
		var layer := world.terrain.get_node(layer_name) as TileMapLayer
		for x in range(TERRAIN.PASTURE_RECT.position.x, TERRAIN.PASTURE_RECT.end.x):
			for y in range(TERRAIN.PASTURE_RECT.position.y, TERRAIN.PASTURE_RECT.end.y):
				clear = clear and layer.get_cell_source_id(Vector2i(x, y)) < 0
	check(clear, "the pasture is open grass")
	check(not world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.pasture), world._cell(WORLD.LANDMARKS.stump)).is_empty()
		and not world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.pasture_shelter), world._cell(WORLD.LANDMARKS.pasture)).is_empty(),
		"the pasture connects to the commons by a trail")
	daisy.hunger = 60.0
	daisy.intent = ""
	daisy.until = 0
	daisy.trail.clear()
	check(world._can_do(daisy, "graze_pasture") and not world._can_do(world._conversation_resident("wolfy"), "graze_pasture"),
		"a hungry cow may graze; the wolf may not")
	daisy.spot = WORLD.LANDMARKS.pasture
	daisy.intent = "graze_pasture"
	world._arrive(daisy)
	check(daisy.hunger < 60.0, "grazing eases hunger")
	world.free()
	print("Pasture smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
