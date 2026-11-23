extends SceneTree


func _initialize() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if user_args.is_empty():
		push_error("Pass an absolute PNG output path after --.")
		quit(2)
		return

	var output_path: String = user_args[0]
	var output_directory: String = output_path.get_base_dir()
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(output_directory)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		push_error("Could not create screenshot directory: %s (error %d)" % [output_directory, directory_error])
		quit(1)
		return

	await process_frame
	var scene_path: String = str(ProjectSettings.get_setting("application/run/main_scene"))
	var packed_scene: PackedScene = load(scene_path) as PackedScene
	if packed_scene == null:
		push_error("Could not load main scene: " + scene_path)
		quit(1)
		return

	var glade := packed_scene.instantiate()
	root.add_child(glade)
	await process_frame
	if user_args.size() >= 3:
		var camera := glade.get_node("GladeCamera") as Camera2D
		camera.position = Vector2(user_args[1].to_float(), user_args[2].to_float())
		camera.force_update_scroll()
	if user_args.size() >= 4:
		var portrait_index := user_args[3].to_int()
		if portrait_index >= 0 and portrait_index < glade.portrait_buttons.size():
			glade.portrait_buttons[portrait_index].pressed.emit()
			await process_frame
	if user_args.size() >= 5 and user_args[4] == "dev-tools":
		glade._set_dev_tools_visible(true)
		if user_args.size() >= 6:
			var weather_index: int = clampi(user_args[5].to_int(), 0, 3)
			glade.dev_weather_option.select(weather_index)
			glade._on_dev_weather_selected(weather_index)
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var result: Error = image.save_png(output_path)
	if result != OK:
		push_error("Could not save screenshot: %s (error %d)" % [output_path, result])
		quit(1)
		return

	print("CAPTURE %s %dx%d" % [output_path, image.get_width(), image.get_height()])
	quit(0)
