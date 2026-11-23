extends SceneTree

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass an absolute PNG path after --.")
		quit(2)
		return
	var output_path: String = args[0]
	var output_directory: String = output_path.get_base_dir()
	var directory_error := DirAccess.make_dir_recursive_absolute(output_directory)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		push_error("Could not create screenshot directory: %s" % output_directory)
		quit(1)
		return
	root.size = Vector2i(1200, 760)
	await process_frame
	DisplayServer.window_set_size(Vector2i(1200, 760))
	root.size = Vector2i(1200, 760)
	await process_frame
	var scene: PackedScene = load("res://glade.tscn") as PackedScene
	var glade := scene.instantiate()
	glade.settings_file.directory = "user://visitor-acorn-move-capture-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(glade.settings_file.directory))
	root.add_child(glade)
	await process_frame
	var world: GladeWorld = glade.world
	if not world.leave_visitor_acorn() or not world.move_visitor_acorn(Vector2(280, 248)):
		push_error("Could not stage the visitor acorn at a nearby forest tile.")
		quit(1)
		return
	var himp: GladeResident = world.cast[0]
	himp.spot = GladeWorld.LANDMARKS.post
	himp.position = himp.spot
	himp.intent = "read"
	himp.until = world.minute - 1
	world._process(GladeWorld.STEP)
	himp.spot = GladeWorld.LANDMARKS.home
	himp.position = himp.spot
	himp.thought_bubble.hide()
	for actor: GladeResident in world.cast:
		actor.thought_bubble.hide()
	glade.call("_open_resident", 0)
	glade.resident_tabs.current_tab = 2
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var result := image.save_png(output_path)
	if result != OK:
		push_error("Could not save acorn move capture: %s (error %d)" % [output_path, result])
		quit(1)
		return
	print("CAPTURE %s %dx%d" % [output_path, image.get_width(), image.get_height()])
	quit(0)
