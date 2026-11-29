extends SceneTree

const GLADE := preload("res://glade.tscn")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass an absolute PNG output path after --.")
		quit(2)
		return
	var output_path := args[0]
	var output_directory := output_path.get_base_dir()
	var error := DirAccess.make_dir_recursive_absolute(output_directory)
	if error != OK and error != ERR_ALREADY_EXISTS:
		push_error("Could not create capture directory: %s" % output_directory)
		quit(1)
		return
	root.size = Vector2i(1200, 760)
	DisplayServer.window_set_size(Vector2i(1200, 760))
	await process_frame
	var glade: Control = GLADE.instantiate()
	glade.settings_file.directory = "user://wanderlust-traits-capture-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(glade.settings_file.directory))
	root.add_child(glade)
	await process_frame
	glade.world._interactive = false
	glade.call("_open_resident", 7)
	glade.resident_tabs.current_tab = 1
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null:
		push_error("Capture requires a rendering-enabled Godot run.")
		quit(1)
		return
	error = image.save_png(output_path)
	if error != OK:
		push_error("Could not save capture: %s" % output_path)
		quit(1)
		return
	print("CAPTURE %s %dx%d" % [output_path, image.get_width(), image.get_height()])
	quit(0)
