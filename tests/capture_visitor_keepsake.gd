extends SceneTree

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("Pass an absolute PNG path, width, and height after --.")
		quit(2)
		return
	var output_path: String = args[0]
	var width: int = int(args[1])
	var height: int = int(args[2])
	var output_directory: String = output_path.get_base_dir()
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(output_directory)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		push_error("Could not create screenshot directory: %s" % output_directory)
		quit(1)
		return
	root.size = Vector2i(width, height)
	await process_frame
	DisplayServer.window_set_size(Vector2i(width, height))
	root.size = Vector2i(width, height)
	await process_frame
	var scene: PackedScene = load("res://glade.tscn") as PackedScene
	var glade: Node = scene.instantiate()
	var settings: GladeJournal = glade.get("settings_file") as GladeJournal
	settings.directory = "user://visitor-keepsake-capture-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(settings.directory))
	root.add_child(glade)
	await process_frame
	var world: GladeWorld = glade.get("world") as GladeWorld
	print("KEEPSAKE_CAPTURE leave_result=", world.leave_visitor_acorn(), " save_ok=", world.save_ok)
	var himp: GladeResident = world.cast[0]
	himp.spot = GladeWorld.LANDMARKS.post
	himp.position = himp.spot
	himp.intent = "read"
	himp.until = world.minute - 1
	glade.call("_open_resident", 0)
	(glade.get("resident_tabs") as TabContainer).current_tab = 2
	world._process(GladeWorld.STEP)
	himp.spot = GladeWorld.LANDMARKS.home
	himp.position = himp.spot
	himp.thought_bubble.hide()
	world._refresh_decor()
	glade.call("_refresh")
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var result: Error = image.save_png(output_path)
	if result != OK:
		push_error("Could not save keepsake capture: %s (error %d)" % [output_path, result])
		quit(1)
		return
	print("CAPTURE %s %dx%d" % [output_path, image.get_width(), image.get_height()])
	quit(0)
