extends SceneTree

const GLADE := preload("res://glade.tscn")
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var directory := "user://camera-transition-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var viewport_container := SubViewportContainer.new()
	viewport_container.size = Vector2(viewport.size)
	viewport_container.stretch = false
	root.add_child(viewport_container)
	viewport_container.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	var camera := glade.camera as Camera2D
	var first_target := Vector2(420, 300)
	camera.focus_on(first_target)
	await process_frame
	check(camera.position.distance_to(first_target) > 1.0,
		"focus begins as a transition instead of a camera jump")
	var replacement_target := Vector2(340, 250)
	camera.focus_on(replacement_target)
	await _finish_transition(camera)
	check(camera.position.distance_to(replacement_target) < 0.1 and not camera.is_processing(),
		"a new focus replaces the old transition and settles without a competing tween")
	check(camera.position == camera.position.round(),
		"camera transitions settle on whole world pixels to keep nearest-filtered art crisp")
	check(_camera_in_bounds(viewport, camera), "focus remains inside world bounds")
	_capture(viewport, "focus-settled")
	camera.focus_on(Vector2(760, 520))
	viewport.size = Vector2i(1600, 900)
	viewport_container.size = Vector2(viewport.size)
	await _finish_transition(camera)
	check(_camera_in_bounds(viewport, camera)
		and camera.zoom.x >= camera._minimum_zoom(),
		"resizing during focus preserves viewport fit and world bounds")
	viewport.size = Vector2i(1200, 760)
	viewport_container.size = Vector2(viewport.size)
	await process_frame

	var anchor := Vector2(430, 280)
	var anchor_world := viewport.get_canvas_transform().affine_inverse() * anchor
	_zoom(camera, anchor, MOUSE_BUTTON_WHEEL_UP)
	for _frame in 8:
		await process_frame
	_capture(viewport, "cursor-zoom-transition")
	_zoom(camera, anchor, MOUSE_BUTTON_WHEEL_DOWN)
	await _finish_transition(camera)
	var anchor_after := viewport.get_canvas_transform().affine_inverse() * anchor
	check(anchor_world.distance_to(anchor_after) < 1.0,
		"rapid opposing wheel zoom events preserve the cursor anchor within one world pixel")
	check(_camera_in_bounds(viewport, camera), "wheel zoom remains inside world bounds")
	_capture(viewport, "cursor-zoom")

	var picked: Array[Vector2] = []
	camera.focus_on(Vector2(500, 360))
	for _frame in 4:
		await process_frame
	var pick_screen := Vector2(470, 330)
	var rendered_point := viewport.get_canvas_transform().affine_inverse() * pick_screen
	camera.map_clicked.connect(func(point: Vector2) -> void: picked.append(point))
	var pointer := InputEventMouseButton.new()
	pointer.button_index = MOUSE_BUTTON_LEFT
	pointer.position = pick_screen
	pointer.pressed = true
	camera.handle_pointer(pointer)
	pointer.pressed = false
	camera.handle_pointer(pointer)
	check(picked.size() == 1 and picked[0].distance_to(rendered_point) < 0.01,
		"map picking follows the currently rendered camera transform during focus")

	var resident := GladeResident.new()
	resident.position = Vector2(260, 240)
	glade.add_child(resident)
	var start := Vector2(200, 200)
	var target := Vector2(260, 240)
	camera._cancel_view_transition()
	camera.stop_following()
	camera.position = start
	camera.follow_resident(resident)
	check(camera.position == start, "following starts smoothly without snapping to a resident")
	camera.set_process(false)
	camera._process(0.1)
	var one_step := camera.position
	camera.position = start
	for _step in 3:
		camera._process(1.0 / 30.0)
	var thirty_hz := camera.position
	camera.position = start
	for _step in 12:
		camera._process(1.0 / 120.0)
	var one_twenty_hz := camera.position
	check(one_step.distance_to(thirty_hz) < 0.001 and one_step.distance_to(one_twenty_hz) < 0.001,
		"follow smoothing uses elapsed time consistently at different render rates")
	check(thirty_hz.distance_to(target) > 1.0, "follow remains smooth instead of snapping to its target")
	var visible_resident: GladeResident = glade.world.cast[0]
	visible_resident.set_process(false)
	visible_resident.set_physics_process(false)
	visible_resident.position = Vector2(340, 250)
	camera.position = Vector2(260, 250)
	camera.follow_resident(visible_resident)
	visible_resident.position = Vector2(400, 250)
	await create_timer(0.8).timeout
	# Under a loaded machine the follow can take longer to settle; wait up to 3 s more for it.
	var previous := camera.position
	for _wait in 30:
		await create_timer(0.1).timeout
		if camera.position == previous:
			break
		previous = camera.position
	_capture(viewport, "resident-follow")
	var settled_follow := camera.position
	await create_timer(0.2).timeout
	check(camera.position == settled_follow, "follow does not keep drifting after the resident arrives")
	camera.stop_following()

	camera.set_process(true)
	camera.focus_on(Vector2(360, 250))
	await process_frame
	var pan := InputEventKey.new()
	pan.keycode = KEY_D
	pan.physical_keycode = KEY_D
	pan.pressed = true
	camera._unhandled_key_input(pan)
	var manually_panned := camera.position
	check(camera._view_tween == null and manually_panned.x > 0.0,
		"direct keyboard input takes control and interrupts focus immediately")
	await process_frame
	check(camera.position == manually_panned, "an interrupted focus cannot resume after manual pan")
	camera.focus_on(Vector2(420, 300))
	await process_frame
	var drag_start := Vector2(600, 380)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = drag_start
	press.pressed = true
	camera.handle_pointer(press)
	var before_drag := camera.position
	var drag := InputEventMouseMotion.new()
	drag.position = drag_start + Vector2(32, 16)
	drag.relative = Vector2(32, 16)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	camera.handle_pointer(drag)
	var dragged_position := camera.position
	check(camera._view_tween == null and dragged_position != before_drag,
		"direct drag input cancels a focus transition and pans immediately")
	press.pressed = false
	camera.handle_pointer(press)

	camera.follow_resident(resident)
	resident.queue_free()
	await process_frame
	await process_frame
	check(camera.followed_resident() == null and not camera.is_processing(),
		"removing the followed resident ends follow without a stale camera target")

	glade.queue_free()
	await process_frame
	viewport_container.queue_free()
	await process_frame
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)
	print("Camera transition checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _finish_transition(camera: Camera2D) -> void:
	await create_timer(0.4).timeout
	await process_frame
	await process_frame

func _zoom(camera: Camera2D, point: Vector2, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.pressed = true
	camera.handle_pointer(event)

func _camera_in_bounds(viewport: Viewport, camera: Camera2D) -> bool:
	var inverse := viewport.get_canvas_transform().affine_inverse()
	var visible := Rect2(inverse * Vector2.ZERO, Vector2.ZERO)
	visible.end = inverse * viewport.get_visible_rect().size
	return camera.WORLD_BOUNDS.encloses(visible.grow(0.5))

func _capture(viewport: Viewport, name: String) -> void:
	if DisplayServer.get_name() == "headless" or viewport.get_texture() == null:
		return
	var capture_dir := ProjectSettings.globalize_path("res://.development/gnome-192/captures")
	DirAccess.make_dir_recursive_absolute(capture_dir)
	viewport.get_texture().get_image().save_png(capture_dir.path_join(name + ".png"))

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
