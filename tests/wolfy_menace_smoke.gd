extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://wolfy-menace-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var notes := {}
	for context: Dictionary in world.perception(false):
		var character: Dictionary = context.get("character", {})
		notes[str(context.get("id"))] = str(character.get("wolfy", ""))
	check(str(notes.get("pip", "")).contains("frightens"), "a gnome-side resident is told Wolfy frightens them")
	check(str(notes.get("rowan", "")).contains("friend"), "Rowan the fox is told Wolfy is a friend")
	check(str(notes.get("owl", "")).contains("friend"), "the owl is told Wolfy is a friend")
	check(str(notes.get("wolfy", "")).contains("keeps clear"), "Wolfy knows the forest keeps clear of him")
	# Unease is felt only by non-friends, and only near him.
	var wolfy: GladeResident = world._conversation_resident("wolfy")
	var pip: GladeResident = world._conversation_resident("pip")
	var rowan: GladeResident = world._conversation_resident("rowan")
	pip.spot = wolfy.spot + Vector2(40, 0)
	rowan.spot = wolfy.spot + Vector2(40, 0)
	check(world._near_menace(pip) and not world._near_menace(rowan) and not world._near_menace(wolfy),
		"only non-friends are unsettled by being near Wolfy")
	world.free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Wolfy menace checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
