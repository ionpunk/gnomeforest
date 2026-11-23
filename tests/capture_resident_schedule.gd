extends SceneTree

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("Pass an absolute PNG path, width, and height after --.")
		quit(2)
		return
	var output_path: String = args[0]
	var width := int(args[1])
	var height := int(args[2])
	var directory_error := DirAccess.make_dir_recursive_absolute(output_path.get_base_dir())
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		push_error("Could not create screenshot directory: %s" % output_path.get_base_dir())
		quit(1)
		return
	root.size = Vector2i(width, height)
	await process_frame
	DisplayServer.window_set_size(Vector2i(width, height))
	root.size = Vector2i(width, height)
	await process_frame
	var glade := (load("res://glade.tscn") as PackedScene).instantiate()
	glade.settings_file.directory = "user://resident-schedule-capture-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(glade.settings_file.directory))
	root.add_child(glade)
	await process_frame
	glade.world._interactive = false
	glade.call("_open_resident", 0)
	glade.resident_tabs.current_tab = 4
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var result := image.save_png(output_path)
	if result != OK:
		push_error("Could not save schedule capture: %s (error %d)" % [output_path, result])
		quit(1)
		return
	print("CAPTURE %s %dx%d" % [output_path, image.get_width(), image.get_height()])
	quit(0)
