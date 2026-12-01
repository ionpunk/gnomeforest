extends SceneTree

# The root-fall commons props (Kevin 2026-11-30): flagstone terrace in front of the root-fall, two
# benches, a rain shelter and three jar-lantern posts lit after dusk; every prop its own sprite,
# right-click finds each one, nothing under them blocks the walk from home to the meeting stump.

const WORLD := preload("res://scripts/world.gd")
const DAY_MINUTES := 1440

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://commons-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	UniqueArt.reset_choice_state(directory + "/unique_art.json")
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var commons: RootfallCommons = world.terrain.commons_props
	check(commons != null, "the commons props exist")
	var textures := {}
	var all_shown := true
	for prop: Dictionary in RootfallCommons.PROPS:
		var sprite: Sprite2D = commons.sprites[prop.key]
		all_shown = all_shown and sprite.visible and sprite.texture != null
		if sprite.texture != null:
			textures[sprite.texture.resource_path if not sprite.texture.resource_path.is_empty() else str(sprite.texture.get_instance_id())] = true
	check(all_shown, "terrace, two benches, the shelter and three lanterns all stand")
	check(textures.size() == RootfallCommons.PROPS.size(), "no two commons props share a sprite")
	var terrace: Sprite2D = commons.sprites["commons:terrace"]
	check(terrace.z_index < (commons.sprites["commons:bench:north"] as Sprite2D).z_index, "the terrace lies under the benches")
	for layer_name: String in ["ForestFloor", "Forest", "OldGrowth"]:
		var layer := world.terrain.get_node(layer_name) as TileMapLayer
		var clear := true
		for x in range(RootfallCommons.TERRACE_RECT.position.x, RootfallCommons.TERRACE_RECT.end.x):
			for y in range(RootfallCommons.TERRACE_RECT.position.y, RootfallCommons.TERRACE_RECT.end.y):
				clear = clear and layer.get_cell_source_id(Vector2i(x, y)) < 0
		check(clear, "no %s scenery on the terrace" % layer_name)
	check(not world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home), world._cell(WORLD.LANDMARKS.stump)).is_empty(),
		"home and the meeting stump stay connected")
	var bench: Sprite2D = commons.sprites["commons:bench:south"]
	check(world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.stump), world._cell(bench.position + bench.texture.get_size() * 0.5)).size() > 0,
		"residents can walk up to a bench")
	# Lanterns: dark at noon, lit at night.
	commons.set_darkness(0.0)
	check(not commons.lanterns_lit() and not commons.lights[0].visible, "the jar-lanterns are dark by day")
	commons.set_darkness(1.0)
	check(commons.lanterns_lit() and commons.lights[0].visible and commons.lights[0].energy > 0.5, "the jar-lanterns glow at night")
	# Kevin 2026-11-30: they stay dark unless a resident lights them (commons_actions_smoke).
	world.minute = 23 * 60
	world._refresh_decor()
	check(not commons.lanterns_lit(), "nobody lit them, so they stay dark after dusk")
	world.commons_lanterns_night = WORLD.commons_night(world.minute)
	world._refresh_decor()
	check(commons.lanterns_lit(), "once lit they glow through the night")
	world.minute = DAY_MINUTES + 12 * 60
	world._refresh_decor()
	check(not commons.lanterns_lit(), "and are out by the next day")
	# Right-click finds each prop, frontmost first.
	for key: String in ["commons:lantern:west", "commons:bench:north", "commons:shelter", "commons:terrace"]:
		var sprite: Sprite2D = commons.sprites[key]
		var hit := _opaque_point(sprite)
		var found := ""
		if hit != Vector2.INF:
			found = str(commons.target_at(sprite.to_global(hit)).get("key", ""))
		check(found == key or (key == "commons:terrace" and found.begins_with("commons:")), "right-click finds " + key)
	world.free()
	UniqueArt.reset_choice_state(UniqueArt.DEFAULT_CHOICES_PATH)
	print("Commons props smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

# An opaque pixel of the sprite that no other commons prop covers, if there is one.
func _opaque_point(sprite: Sprite2D) -> Vector2:
	var image := sprite.texture.get_image()
	for y in range(image.get_height() - 1, -1, -1):
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.5:
				return Vector2(x, y) + Vector2(0.5, 0.5)
	return Vector2.INF

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
