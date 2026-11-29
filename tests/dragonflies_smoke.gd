extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://dragonflies-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var flies = world.dragonflies
	check(flies != null and flies.dragonflies.size() == 8, "the world has eight dragonflies")
	world.minute = 12 * 60
	world._refresh_decor()
	check(flies.visible and is_equal_approx(flies.activity, 1.0), "dragonflies fly at noon")
	world.minute = 0
	world._refresh_decor()
	check(not flies.visible and flies.activity == 0.0, "dragonflies are gone at midnight, when fireflies take over")
	check(world.firefly_lights.visible, "fireflies are out at midnight")
	world.minute = 6 * 60 + 30
	world._refresh_decor()
	check(flies.visible and flies.activity > 0.0 and flies.activity < 1.0, "dragonflies fade in at dawn")
	# Residents near the water can notice them.
	world.minute = 12 * 60
	world._refresh_decor()
	var sightings := world._awareness_sightings()
	var dragonfly_sightings := sightings.filter(func(entry: Dictionary) -> bool: return entry.kind == &"dragonflies")
	check(dragonfly_sightings.size() == 8, "each flying dragonfly is a sighting")
	var summary := SituationalAwareness.summarize(sightings, Vector2(688, 144), SituationalAwareness.KINDS, "pip")
	check(str(summary).contains("dragonflies"), "a resident at the pond is told about dragonflies (%s)" % str(summary).left(200))
	var far := SituationalAwareness.summarize(sightings, Vector2(-300, -300), SituationalAwareness.KINDS, "pip")
	check(not str(far).contains("dragonflies"), "a resident far from the water is not")
	flies.set_present_count(3)
	check(flies.flying_count() == 3 and flies.nearest_spot(Vector2(688, 144)) != Vector2.INF,
		"the world can set how many are in flight")
	flies.set_present_count(0)
	check(flies.nearest_spot(Vector2(688, 144)) == Vector2.INF, "none flying means no nearest spot")
	world.free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Dragonfly checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
