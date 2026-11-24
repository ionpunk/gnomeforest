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
	settings.directory = "user://clover-inventory-capture-%d" % Time.get_ticks_usec()
	root.add_child(glade)
	await process_frame
	var world: GladeWorld = glade.get("world") as GladeWorld
	world.try_add_inventory_item("pip", "clover_sprig", 2)
	world.changed.emit()
	glade.call("_open_resident", 1)
	var tabs: TabContainer = glade.get("resident_tabs") as TabContainer
	for index in tabs.get_tab_count():
		if tabs.get_tab_title(index) == "Inventory":
			tabs.current_tab = index
			break
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var result: Error = image.save_png(output_path)
	if result != OK:
		push_error("Could not save inventory capture: %s (error %d)" % [output_path, result])
		quit(1)
		return
	print("CAPTURE %s %dx%d" % [output_path, image.get_width(), image.get_height()])
	quit(0)
