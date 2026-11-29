extends SceneTree

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://dev-tools-false-time-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	var world: GladeWorld = glade.world
	world._interactive = false
	var button: Button = glade.dev_tools.false_time_button
	check(button != null and button.text.contains("natural"), "the dev panel offers a light button, starting natural")
	world.minute = 5 * world.DAY + 180
	world._refresh_decor()
	var night_light := world.moonlight_light.energy
	check(night_light > 0.5, "the natural clock at 3 am is dark")
	var clock := world.minute
	glade.dev_tools.cycle_false_time()
	check(world.false_time == "day" and world.moonlight_light.energy < 0.01, "one press lights the grove as false day")
	check(button.text.contains("false day"), "the button names the false day")
	world.persist()
	check(not world.journal.read("world").has("false_time"), "false time is not saved")
	glade.dev_tools.cycle_false_time()
	check(world.false_time == "night" and world.moonlight_light.energy > 0.5, "the next press lights the grove as false night")
	world.minute = 5 * world.DAY + 720
	world._refresh_decor()
	check(world.moonlight_light.energy > 0.5, "false night holds at midday")
	glade.dev_tools.cycle_false_time()
	check(world.false_time == "" and world.moonlight_light.energy < 0.01, "the third press returns to natural time")
	check(world.minute == 5 * world.DAY + 720 and clock == 5 * world.DAY + 180, "the world clock was never moved")
	for child in root.get_children():
		child.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Dev tools false time smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
