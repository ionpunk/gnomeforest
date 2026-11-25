class_name GladeResident
extends AnimatedSprite2D

const ROWS := ["down", "left", "right", "up"]
const VISUAL_STEP_SECONDS := 0.55
const PATH_NODE_SPACING := 8.0
const THOUGHT_HISTORY_LIMIT := 10
# Native-pixel contact shadow: 26 x 11 world pixels, drawn crisp under the feet.
const SHADOW_SIZE := Vector2i(26, 11)
const SHADOW_OFFSET := Vector2(0, 3)
const SHADOW_TINT := Color(0.13, 0.17, 0.12)
const SHADOW_ALPHA_STEPS: Array[float] = [0.50, 0.34, 0.16]
const PROFILE_TRAITS: Array[String] = ["Chattiness", "Openness", "Conscientiousness", "Extraversion",
	"Agreeableness", "Neuroticism"]

# Authored resident profiles use 1–5 ratings and are available without inference or saved fields.
const PROFILE_RATINGS := {
	"himp": {"Chattiness": 4, "Openness": 4, "Conscientiousness": 5, "Extraversion": 3, "Agreeableness": 5, "Neuroticism": 2},
	"pip": {"Chattiness": 5, "Openness": 4, "Conscientiousness": 3, "Extraversion": 5, "Agreeableness": 4, "Neuroticism": 3},
	"bramble": {"Chattiness": 2, "Openness": 3, "Conscientiousness": 4, "Extraversion": 2, "Agreeableness": 4, "Neuroticism": 2},
	"moss": {"Chattiness": 3, "Openness": 5, "Conscientiousness": 2, "Extraversion": 3, "Agreeableness": 4, "Neuroticism": 1},
	"ripple": {"Chattiness": 1, "Openness": 4, "Conscientiousness": 3, "Extraversion": 2, "Agreeableness": 3, "Neuroticism": 2},
	"owl": {"Chattiness": 2, "Openness": 4, "Conscientiousness": 4, "Extraversion": 2, "Agreeableness": 4, "Neuroticism": 2},
}
const PROFILE_ABILITIES := {
	"himp": "Tends carrots, reads notes, and shares berries",
	"pip": "Grazes clover and visits the lookout",
	"bramble": "Rests in a root den and explores the western pines",
	"moss": "Catches insects in the marsh and plays by the pond",
	"ripple": "Swims the pond, catches midges, and shelters in a quiet pool",
	"owl": "Keeps a nest along the deep forest trail",
}
const THOUGHT_VOICES := {
	"himp": "Practical and neighborly. Notices work that needs doing and small ways to help.",
	"pip": "Quick, sociable, and eager to see what is around the bend. Uses plain, lively words.",
	"bramble": "Reserved and observant. Favors short, dry remarks about familiar places and comforts.",
	"moss": "Curious and playful. Notices insects, damp ground, and places to splash.",
	"ripple": "Quiet and sensory. Pays attention to currents, ripples, shelter, and movement in the water.",
	"owl": "Patient and precise. Notices the light and the sounds of the deep forest. Uses an occasional image.",
}

var id: String
var label: String
var species: String
var spot: Vector2
var trail: Array[Vector2] = []
var last_action_result := ""
var intent := ""
var goal_activity := ""
var goal_target := ""
var until := 0
var hunger := 24.0
var thought := ""
var thought_history: Array[String] = []
var thought_bubble: PanelContainer
var thought_bubble_label: Label
var ground_shadow: Sprite2D
static var _shared_ground_shadow: ImageTexture
var _thought_bubble_remaining := 0.0
var last_companion_id := ""
var preferred_companion_id := ""
var relationships: Dictionary = {}
var last_item_action := ""
var visitor_disturbance_sequence := 0
var facing := "down"
var _visual_target := Vector2.ZERO
var _visual_step_start := Vector2.ZERO
var _visual_step_elapsed := VISUAL_STEP_SECONDS

func configure(identity: String, display_name: String, kind: String, sheet: Texture2D) -> void:
	id = identity
	label = display_name
	species = kind
	name = display_name
	sprite_frames = SpriteFrames.new()
	offset = Vector2(0, -11)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for row in range(ROWS.size()):
		var direction: String = ROWS[row]
		for moving: bool in [false, true]:
			var clip := ("walk_" if moving else "idle_") + direction
			sprite_frames.add_animation(clip)
			sprite_frames.set_animation_speed(clip, 7.0)
			for column: int in ([0, 1, 2, 1] if moving else [1]):
				var frame_texture := AtlasTexture.new()
				frame_texture.atlas = sheet
				frame_texture.region = Rect2(column * 32, row * 32, 32, 32)
				frame_texture.filter_clip = true
				sprite_frames.add_frame(clip, frame_texture)
	_build_ground_shadow()
	play("idle_down")
	_build_thought_bubble()

func _build_ground_shadow() -> void:
	if _shared_ground_shadow == null:
		_shared_ground_shadow = _author_ground_shadow()
	ground_shadow = Sprite2D.new()
	ground_shadow.name = "GroundShadow"
	ground_shadow.texture = _shared_ground_shadow
	ground_shadow.position = SHADOW_OFFSET
	ground_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# A y-sorted child at z_index -1 still draws over the frame; this keeps it under the feet.
	ground_shadow.show_behind_parent = true
	add_child(ground_shadow)

func set_sun_angle(_angle_degrees: float) -> void:
	# Resident contact shadows stay centered; only the tree's cast responds to the sun.
	ground_shadow.rotation = 0.0

static func _author_ground_shadow() -> ImageTexture:
	var image := Image.create_empty(SHADOW_SIZE.x, SHADOW_SIZE.y, false, Image.FORMAT_RGBA8)
	var center := (Vector2(SHADOW_SIZE) - Vector2.ONE) * 0.5
	var radius := Vector2(SHADOW_SIZE) * 0.5
	for y in SHADOW_SIZE.y:
		for x in SHADOW_SIZE.x:
			var distance := Vector2((x - center.x) / radius.x, (y - center.y) / radius.y).length()
			var alpha := 0.0
			if distance < 0.55:
				alpha = SHADOW_ALPHA_STEPS[0]
			elif distance < 0.82:
				alpha = SHADOW_ALPHA_STEPS[1]
			elif distance < 1.0:
				alpha = SHADOW_ALPHA_STEPS[2]
			image.set_pixel(x, y, Color(SHADOW_TINT, alpha))
	return ImageTexture.create_from_image(image)

func profile_rating(trait_name: String) -> int:
	var ratings: Dictionary = PROFILE_RATINGS.get(id, {})
	return int(ratings.get(trait_name, 3))

func profile_personality() -> Dictionary:
	var ratings: Dictionary = PROFILE_RATINGS.get(id, {})
	return ratings.duplicate()

func profile_abilities() -> String:
	return str(PROFILE_ABILITIES.get(id, "Follows local routines"))

func thought_voice() -> String:
	return str(THOUGHT_VOICES.get(id, "Speaks plainly about familiar surroundings."))

func mood_cue() -> String:
	if trail.is_empty() and intent in ["rest", "den", "pond_rest"]:
		return "Sleepy"
	if hunger >= 45.0:
		return "Looking for a bite"
	if intent in ["fern", "lookout", "western_walk", "marsh", "pond_play"]:
		return "Curious"
	return "Content"

func recent_thoughts() -> Array[String]:
	var recent := thought_history.duplicate()
	# Older saves can have a current thought outside the history array.
	if not thought.is_empty() and (recent.is_empty() or recent[0] != thought):
		recent.push_front(thought)
	if recent.size() > THOUGHT_HISTORY_LIMIT:
		recent.resize(THOUGHT_HISTORY_LIMIT)
	recent.reverse()
	return recent

func portrait_texture() -> Texture2D:
	return sprite_frames.get_frame_texture("idle_down", 0)

func add_thought(value: String, show_bubble: bool) -> void:
	if value.is_empty() or thought == value:
		return
	thought = value
	thought_history.push_front(value)
	if thought_history.size() > THOUGHT_HISTORY_LIMIT:
		thought_history.resize(THOUGHT_HISTORY_LIMIT)
	if show_bubble:
		thought_bubble_label.text = value.left(54) + ("…" if value.length() > 54 else "")
		thought_bubble.modulate.a = 1.0
		thought_bubble.show()
		_thought_bubble_remaining = 3.0
	else:
		thought_bubble.hide()
		_thought_bubble_remaining = 0.0

func restore_thought(value: String, history: Array) -> void:
	thought = value
	thought_history.clear()
	for entry: Variant in history:
		if entry is String and not entry.is_empty():
			thought_history.append(entry)
			if thought_history.size() == THOUGHT_HISTORY_LIMIT:
				break

func _process(delta: float) -> void:
	if _thought_bubble_remaining <= 0.0:
		return
	_thought_bubble_remaining = maxf(0.0, _thought_bubble_remaining - delta)
	thought_bubble.modulate.a = minf(1.0, _thought_bubble_remaining)
	if _thought_bubble_remaining == 0.0:
		thought_bubble.hide()

func _build_thought_bubble() -> void:
	thought_bubble = PanelContainer.new()
	thought_bubble.name = "ThoughtBubble"
	thought_bubble.position = Vector2(-64, -57)
	thought_bubble.custom_minimum_size = Vector2(128, 32)
	thought_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thought_bubble.z_index = 10
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#efe4c5")
	style.border_color = Color("#594d39")
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	thought_bubble.add_theme_stylebox_override("panel", style)
	thought_bubble_label = Label.new()
	thought_bubble_label.add_theme_color_override("font_color", Color("#30372c"))
	thought_bubble_label.add_theme_font_size_override("font_size", 12)
	thought_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thought_bubble_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	thought_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thought_bubble_label.max_lines_visible = 2
	thought_bubble.add_child(thought_bubble_label)
	add_child(thought_bubble)
	thought_bubble.hide()

func begin_visual_step(next_spot: Vector2) -> void:
	_visual_step_start = position
	spot = next_spot
	_visual_target = next_spot
	_visual_step_elapsed = 0.0

func reset_visual_position() -> void:
	position = spot
	_visual_target = spot
	_visual_step_start = spot
	_visual_step_elapsed = VISUAL_STEP_SECONDS
	play("idle_" + facing)

func movement_speed() -> float:
	# A* can advance diagonally, so this is the fastest per-step pace shown in Attributes.
	return PATH_NODE_SPACING * sqrt(2.0) / VISUAL_STEP_SECONDS

func step_visual(delta: float, elapsed_in_step := -1.0) -> void:
	# Keep direct spot updates (including the pond fish) on the same smooth cadence.
	if spot != _visual_target:
		_visual_target = spot
		_visual_step_start = position
		_visual_step_elapsed = 0.0
	if position.distance_squared_to(spot) < 0.25:
		position = spot
		_visual_step_start = spot
		_visual_step_elapsed = VISUAL_STEP_SECONDS
		play("idle_" + facing)
		return
	var step_movement := spot - _visual_step_start
	if elapsed_in_step >= 0.0:
		_visual_step_elapsed = clampf(elapsed_in_step, 0.0, VISUAL_STEP_SECONDS)
	else:
		_visual_step_elapsed = minf(VISUAL_STEP_SECONDS, _visual_step_elapsed + delta)
	position = _visual_step_start.lerp(spot, _visual_step_elapsed / VISUAL_STEP_SECONDS)
	if absf(step_movement.x) > absf(step_movement.y):
		facing = "left" if step_movement.x < 0 else "right"
	else:
		facing = "up" if step_movement.y < 0 else "down"
	if _visual_step_elapsed >= VISUAL_STEP_SECONDS:
		position = spot
		play("idle_" + facing)
	else:
		play("walk_" + facing)
