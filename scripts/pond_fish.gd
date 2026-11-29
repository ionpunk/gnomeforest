extends GladeResident

# A convex area inside the shoreline, inset far enough for the full fish sprite.
const SWIM_BOUNDS := Rect2(756, 18, 148, 78)
const DEFAULT_HABITAT := Vector2(834, 72)
const SHALLOWS := Vector2(767, 52)
const SWIM_STOPS: Array[Vector2] = [
	Vector2(775, 76), Vector2(801, 28), Vector2(874, 32), Vector2(892, 81), Vector2(821, 94),
]
const SWIM_STEP := 13.0
const ROUTINES := {
	"pond_swim": ["Drifting between ripples", 3],
	"pond_feed": ["Feeding in the shallows", 8],
	"pond_rest": ["Sheltering in the quiet pool", 34],
}

var habitat := DEFAULT_HABITAT
var _swim_index := SWIM_STOPS.size() - 1

func start_in_pond() -> void:
	configure("ripple", "Ripple", "fish", preload("res://art/fish.png"))
	directional_shadow.hide()
	offset = Vector2.ZERO
	spot = habitat
	position = spot
	goal_target = "pond_water"
	restore_thought("", [])

func movement_speed() -> float:
	return 24.0

func portrait_texture() -> Texture2D:
	if _portrait_cache == null:
		_portrait_cache = GladeResident.framed_portrait(sprite_frames.get_frame_texture("idle_right", 0).get_image())
	return _portrait_cache

func ready_in_pond(minute: int) -> bool:
	return intent.is_empty() or (spot == _destination() and minute >= until)

func choose_pond_action(action: String, minute: int) -> bool:
	if not ROUTINES.has(action):
		return false
	intent = action
	goal_activity = action
	if action == "pond_swim":
		_swim_index = (_swim_index + 1) % SWIM_STOPS.size()
	return spot == _destination() and _finish_in_pond(minute)

func advance_in_pond(minute: int) -> bool:
	hunger = minf(100.0, hunger + 0.32)
	if intent.is_empty() or spot == _destination():
		return false
	spot = spot.move_toward(_destination(), SWIM_STEP)
	return spot == _destination() and _finish_in_pond(minute)

func _finish_in_pond(minute: int) -> bool:
	until = minute + int(ROUTINES[intent][1])
	last_action_result = ROUTINES[intent][0]
	if intent == "pond_feed":
		hunger = maxf(0.0, hunger - 58.0)
		last_item_action = intent
		last_action_result = "Caught a midge in the pond shallows."
		return true
	return false

func pond_activity() -> String:
	if not ROUTINES.has(intent):
		return "Floating in the quiet pool"
	if spot != _destination():
		match intent:
			"pond_feed":
				return "Swimming to the shallows"
			"pond_rest":
				return "Swimming back to the quiet pool"
			_:
				return "Circling the pond"
	return ROUTINES[intent][0]

func _destination() -> Vector2:
	match intent:
		"pond_swim":
			return SWIM_STOPS[_swim_index]
		"pond_feed":
			return SHALLOWS
		_:
			return habitat

func capture_pond_state() -> Dictionary:
	return {"habitat": [habitat.x, habitat.y], "swim_index": _swim_index, "facing": facing}

func restore_pond_state(state: Dictionary) -> void:
	var saved_habitat: Variant = state.get("habitat")
	if saved_habitat is Array and saved_habitat.size() == 2:
		habitat = _saved_water_point(saved_habitat[0], saved_habitat[1], DEFAULT_HABITAT)
	spot = _saved_water_point(state.get("x"), state.get("y"), habitat)
	var saved_intent := str(state.get("intent", ""))
	intent = saved_intent if ROUTINES.has(saved_intent) else ""
	goal_activity = intent
	var saved_index: Variant = state.get("swim_index")
	if (saved_index is int or saved_index is float) and saved_index >= 0 and saved_index < SWIM_STOPS.size():
		_swim_index = int(saved_index)
	var saved_until: Variant = state.get("until")
	if saved_until is int or saved_until is float:
		until = int(saved_until)
	var saved_hunger: Variant = state.get("hunger")
	if saved_hunger is int or saved_hunger is float:
		hunger = clampf(float(saved_hunger), 0.0, 100.0)
	var saved_facing := str(state.get("facing", "down"))
	if saved_facing in ROWS:
		facing = saved_facing
		play("idle_" + facing)
	var history: Variant = state.get("thought_history", [])
	restore_thought(str(state.get("thought", thought)), history if history is Array else [])
	last_item_action = "pond_feed" if state.get("last_item_action") == "pond_feed" else ""

func _saved_water_point(x: Variant, y: Variant, fallback: Vector2) -> Vector2:
	if (x is int or x is float) and (y is int or y is float):
		var point := Vector2(x, y)
		if SWIM_BOUNDS.has_point(point):
			return point
	return fallback
