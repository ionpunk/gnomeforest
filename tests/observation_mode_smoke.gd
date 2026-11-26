extends SceneTree

const GLADE := preload("res://glade.tscn")
var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://observation-mode-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	var camera := glade.camera as Camera2D
	var initial_position: Vector2 = camera.position
	var saved_info_color := Color(0.9, 0.8, 0.7, 0.83)
	glade.info_panel.modulate = saved_info_color
	glade.info_panel.hide()
	glade._toggle_observation()
	check(camera.observing and glade.observation_button.visible
		and glade.observation_button.text.begins_with("Exit observation"),
		"observation starts with a visible exit control")
	check(glade.pause_button.visible and glade.pause_button.modulate.a == 1.0,
		"pause remains visible and fully readable while passive HUD dims")
	check(is_equal_approx(glade.info_panel.modulate.a, 0.48)
		and is_equal_approx(glade.minimap.modulate.a, 0.48),
		"passive status and minimap are subdued")
	var exit_click := InputEventMouseButton.new()
	exit_click.button_index = MOUSE_BUTTON_LEFT
	exit_click.position = glade.observation_button.get_global_rect().get_center()
	exit_click.pressed = true
	glade._input(exit_click)
	check(camera.observing and glade.observation_button.visible,
		"global action override leaves the visible observation exit reachable")
	glade.observation_button.pressed.emit()
	check(not camera.observing and glade.observation_button.text == "Observe (O)",
		"visible exit control stops observation")
	glade._toggle_observation()
	camera._process(80.0)
	check(camera.position.distance_to(initial_position) > 1.0,
		"observation drift changes camera position")
	var bounds: Rect2 = GladeWorld.GLADE_TERRAIN.WORLD_BOUNDS
	var half_view: Vector2 = Vector2(viewport.size) / (camera.zoom * 2.0)
	check(camera.position.x >= bounds.position.x + half_view.x - 1.0
		and camera.position.x <= bounds.end.x - half_view.x + 1.0
		and camera.position.y >= bounds.position.y + half_view.y - 1.0
		and camera.position.y <= bounds.end.y - half_view.y + 1.0,
		"observation drift remains within camera world bounds")

	camera.focus_on(Vector2(480.0, 400.0))
	check(not camera.observing and glade.observation_button.text == "Observe (O)",
		"camera focus cancels observation and restores the exit label")
	check(glade.info_panel.modulate == saved_info_color and not glade.info_panel.visible,
		"ending observation restores the exact prior color and visibility")
	var followed: GladeResident = glade.world.cast[1]
	var follow_null_events := [0]
	camera.follow_changed.connect(func(resident: GladeResident) -> void:
		if resident == null:
			follow_null_events[0] += 1
	)
	camera.follow_resident(followed)
	var position_before_observation: Vector2 = camera.position
	var null_events_before_observation: int = follow_null_events[0]
	glade._toggle_observation()
	check(camera.observing and camera._followed_resident == followed,
		"entering observation preserves the current follow target")
	camera.stop_observing()
	check(not camera.observing and camera._followed_resident == followed
		and camera.is_processing() and camera.position == position_before_observation,
		"ordinary observation exit resumes the same resident follow without snapping")
	check(follow_null_events[0] == null_events_before_observation,
		"observation start and exit do not emit a false stop-follow signal")

	glade._toggle_observation()
	var pan := InputEventKey.new()
	pan.keycode = KEY_D
	pan.physical_keycode = KEY_D
	pan.pressed = true
	camera._unhandled_key_input(pan)
	check(not camera.observing and camera._followed_resident == null,
		"keyboard pan cancels observation and keeps its established stop-follow behavior")

	camera.follow_resident(followed)
	glade._toggle_observation()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = Vector2(600.0, 380.0)
	wheel.pressed = true
	camera.handle_pointer(wheel)
	check(not camera.observing and camera._followed_resident == followed,
		"mouse zoom cancels observation and keeps its established follow behavior")
	camera.stop_following()
	glade._toggle_observation()
	var pointer_press := InputEventMouseButton.new()
	pointer_press.button_index = MOUSE_BUTTON_LEFT
	pointer_press.position = Vector2(500.0, 400.0)
	pointer_press.pressed = true
	camera.handle_pointer(pointer_press)
	check(not camera.observing, "manual map pointer navigation cancels observation")

	glade._toggle_observation()
	glade._toggle_pause()
	check(not camera.observing and glade.is_paused,
		"pause action cancels observation and still pauses the simulation")
	glade._toggle_pause()

	glade._toggle_observation()
	glade._open_note()
	glade.note_entry.text = "O stays ordinary note text"
	var observation_shortcut := InputEventKey.new()
	observation_shortcut.keycode = KEY_O
	observation_shortcut.physical_keycode = KEY_O
	observation_shortcut.pressed = true
	glade._input(observation_shortcut)
	glade._unhandled_key_input(observation_shortcut)
	check(camera.observing and glade.note_entry.text == "O stays ordinary note text",
		"O does not toggle observation or alter text while the note editor has focus")
	glade.note_dialog.hide()
	camera.stop_observing()
	glade.settings_panel.open()
	glade.settings_panel.model_field.grab_focus()
	var model_text_before: String = glade.settings_panel.model_field.text
	glade._toggle_observation()
	glade._input(observation_shortcut)
	glade._unhandled_key_input(observation_shortcut)
	check(camera.observing and glade.settings_panel.model_field.text == model_text_before,
		"O remains available as ordinary model text while settings has focus")
	glade.settings_panel.dialog.hide()
	camera.stop_observing()

	glade.free()
	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Observation mode checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
