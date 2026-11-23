extends Camera2D

signal map_clicked(world_point: Vector2)
signal follow_changed(resident: GladeResident)
signal observation_changed(enabled: bool)
signal visitor_center_changed(world_point: Vector2)

const WORLD_BOUNDS: Rect2 = GladeWorld.GLADE_TERRAIN.WORLD_BOUNDS
const START_POSITION := Vector2(208.0, 152.0)
const START_ZOOM := 2.6
const MIN_ZOOM := 1.5
const MAX_ZOOM := 4.0
const ZOOM_FACTOR := 1.12
const KEYBOARD_PAN_DISTANCE := 96.0
const DRAG_THRESHOLD := 7.0
const OBSERVATION_RADIUS := Vector2(168.0, 104.0)
const OBSERVATION_RATE := 0.008

var _pointer_down := false
var _dragging := false
var _press_position := Vector2.ZERO
var _last_pointer_position := Vector2.ZERO
var _followed_resident: GladeResident
var observing := false
var _observation_origin := Vector2.ZERO
var _observation_time := 0.0

func _ready() -> void:
	position = START_POSITION
	zoom = Vector2.ONE * START_ZOOM
	limit_left = roundi(WORLD_BOUNDS.position.x)
	limit_top = roundi(WORLD_BOUNDS.position.y)
	limit_right = roundi(WORLD_BOUNDS.end.x)
	limit_bottom = roundi(WORLD_BOUNDS.end.y)
	limit_smoothed = false
	make_current()
	set_process(false)
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_on_viewport_size_changed()

func _process(_delta: float) -> void:
	if observing:
		_observation_time += _delta
		position = _observation_origin + Vector2(
			OBSERVATION_RADIUS.x * sin(_observation_time * OBSERVATION_RATE),
			OBSERVATION_RADIUS.y * sin(_observation_time * OBSERVATION_RATE * 0.71)
		)
		_clamp_to_world()
		return
	if not is_instance_valid(_followed_resident):
		stop_following()
		return
	position = _followed_resident.position
	_clamp_to_world()

func _unhandled_key_input(event: InputEvent) -> void:
	var direction := Vector2.ZERO
	if event.is_action_pressed(&"camera_left", true):
		direction.x -= 1.0
	if event.is_action_pressed(&"camera_right", true):
		direction.x += 1.0
	if event.is_action_pressed(&"camera_up", true):
		direction.y -= 1.0
	if event.is_action_pressed(&"camera_down", true):
		direction.y += 1.0
	if direction == Vector2.ZERO:
		return
	stop_observing()
	stop_following()
	position += direction.normalized() * KEYBOARD_PAN_DISTANCE / zoom.x
	_clamp_to_world()
	visitor_center_changed.emit(position)
	get_viewport().set_input_as_handled()

func handle_pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			stop_observing()
			_zoom_at(button.position, ZOOM_FACTOR)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			stop_observing()
			_zoom_at(button.position, 1.0 / ZOOM_FACTOR)
		elif button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				stop_observing()
				_pointer_down = true
				_dragging = false
				_press_position = button.position
				_last_pointer_position = button.position
			else:
				if _pointer_down and not _dragging:
					map_clicked.emit(_screen_to_world(button.position))
				_pointer_down = false
				_dragging = false
	elif event is InputEventMouseMotion and _pointer_down:
		var motion := event as InputEventMouseMotion
		if not _dragging and motion.position.distance_to(_press_position) >= DRAG_THRESHOLD:
			_dragging = true
			stop_observing()
			stop_following()
		if _dragging:
			position -= (motion.position - _last_pointer_position) / zoom
			_clamp_to_world()
			visitor_center_changed.emit(position)
		_last_pointer_position = motion.position

func suppress_pending_click() -> void:
	if _pointer_down:
		_dragging = true

func center_on_glade() -> void:
	stop_observing()
	zoom = Vector2.ONE * maxf(START_ZOOM, _minimum_zoom())
	focus_on(START_POSITION)

func focus_on(point: Vector2) -> void:
	stop_observing()
	stop_following()
	position = point
	_clamp_to_world()
	visitor_center_changed.emit(position)

func follow_resident(resident: GladeResident) -> void:
	stop_observing()
	_followed_resident = resident
	position = resident.position
	_clamp_to_world()
	set_process(true)
	follow_changed.emit(resident)

func followed_resident() -> GladeResident:
	return _followed_resident if is_instance_valid(_followed_resident) else null

func stop_following() -> void:
	if not is_processing():
		return
	_followed_resident = null
	set_process(false)
	follow_changed.emit(null)

func start_observing() -> void:
	_observation_origin = position
	_observation_time = 0.0
	observing = true
	set_process(true)
	observation_changed.emit(true)

func stop_observing() -> void:
	if not observing:
		return
	observing = false
	var has_follow_target := is_instance_valid(_followed_resident)
	set_process(has_follow_target)
	if has_follow_target:
		position = _followed_resident.position
		_clamp_to_world()
	_observation_origin = Vector2.ZERO
	_observation_time = 0.0
	observation_changed.emit(false)

func _zoom_at(screen_position: Vector2, multiplier: float) -> void:
	var world_before := _screen_to_world(screen_position)
	var next_zoom := clampf(zoom.x * multiplier, _minimum_zoom(), maxf(MAX_ZOOM, _minimum_zoom()))
	if is_equal_approx(next_zoom, zoom.x):
		return
	zoom = Vector2.ONE * next_zoom
	if is_instance_valid(_followed_resident):
		position = _followed_resident.position
	else:
		position += world_before - _screen_to_world(screen_position)
	_clamp_to_world()

func _screen_to_world(screen_position: Vector2) -> Vector2:
	var viewport_size := get_viewport_rect().size
	return position + (screen_position - viewport_size * 0.5) / zoom

func _on_viewport_size_changed() -> void:
	var fit_zoom := _minimum_zoom()
	if zoom.x < fit_zoom:
		zoom = Vector2.ONE * fit_zoom
	_clamp_to_world()
	force_update_scroll()

func _minimum_zoom() -> float:
	var viewport_size := get_viewport_rect().size
	return maxf(MIN_ZOOM, maxf(viewport_size.x / WORLD_BOUNDS.size.x, viewport_size.y / WORLD_BOUNDS.size.y))

func _clamp_to_world() -> void:
	var half_view := get_viewport_rect().size / (zoom * 2.0)
	var min_center := WORLD_BOUNDS.position + half_view
	var max_center := WORLD_BOUNDS.end - half_view
	var clamped := position
	clamped.x = WORLD_BOUNDS.get_center().x if min_center.x > max_center.x else clampf(position.x, min_center.x, max_center.x)
	clamped.y = WORLD_BOUNDS.get_center().y if min_center.y > max_center.y else clampf(position.y, min_center.y, max_center.y)
	position = clamped
	force_update_scroll()
