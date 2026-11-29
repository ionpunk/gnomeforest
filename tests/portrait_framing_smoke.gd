extends SceneTree

var failed := 0

func _initialize() -> void:
	await process_frame
	var world: GladeWorld = preload("res://scripts/world.gd").new()
	root.add_child(world)
	var directory := "user://portrait-framing-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	world.open_world(directory, false)
	var bottoms := {}
	for resident: GladeResident in world.cast:
		var texture := resident.portrait_texture()
		var used := texture.get_image().get_used_rect()
		check(texture.get_size() == Vector2(GladeResident.PORTRAIT_CANVAS),
			"%s's portrait uses the shared canvas" % resident.label)
		check(used.size.x > 0 and absi((used.position.x + used.size.x / 2) - GladeResident.PORTRAIT_CANVAS.x / 2) <= 1,
			"%s's portrait is centred horizontally" % resident.label)
		bottoms[used.end.y] = true
	check(bottoms.size() == 1 and bottoms.keys()[0] == GladeResident.PORTRAIT_GROUND_ROW + 1,
		"every portrait rests on the same ground line")
	world.free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Portrait framing checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
