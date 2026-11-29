extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://no-schedule-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var pip: GladeResident = world._conversation_resident("pip")
	check(not world.has_method("typical_schedule_hint") and not world.has_method("_model_schedule_allows"),
		"the world no longer has authored schedule hints or time-of-day action gating")
	# A model suggestion for a normally daytime action is applied in the small hours: the world only
	# validates (can the actor do it, is there a route), it never refuses on the clock.
	world.minute = 3 * 60
	pip.hunger = 10.0
	pip.trail.clear()
	pip.until = -1
	world.apply_thoughts({"pip": {"thought": "The fern trail looks inviting.", "action": "fern"}},
		{"pip": ["fern"]})
	check(not pip.trail.is_empty() or pip.intent == "fern",
		"a model-chosen daytime action is accepted at 03:00 when the world can do it")
	world.queue_free()
	await process_frame

	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	glade.portrait_buttons[0].pressed.emit()
	var titles: Array[String] = []
	for index in glade.resident_tabs.get_tab_count():
		titles.append(glade.resident_tabs.get_tab_title(index))
	check(not titles.has("Schedule"), "the resident card has no Schedule tab")
	glade.queue_free()
	viewport.queue_free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("No schedule checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
