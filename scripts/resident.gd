class_name GladeResident
extends AnimatedSprite2D

const ROWS := ["down", "left", "right", "up"]
const VISUAL_STEP_SECONDS := 0.55
const PATH_NODE_SPACING := 8.0
const THOUGHT_HISTORY_LIMIT := 10
const DAYLIGHT_SHADOW_OFFSET := Vector2(0, 5)
const DAYLIGHT_SHADOW_ALPHA := 0.28
const DAYLIGHT_SHADOW_FOOT_DROP := 0.0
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
	"scratchy": {"Chattiness": 2, "Openness": 4, "Conscientiousness": 3, "Extraversion": 2, "Agreeableness": 3, "Neuroticism": 2},
	"wolfy": {"Chattiness": 3, "Openness": 3, "Conscientiousness": 5, "Extraversion": 3, "Agreeableness": 4, "Neuroticism": 1},
	"rowan": {"Chattiness": 4, "Openness": 5, "Conscientiousness": 2, "Extraversion": 4, "Agreeableness": 3, "Neuroticism": 3},
	"woolly": {"Chattiness": 3, "Openness": 2, "Conscientiousness": 3, "Extraversion": 4, "Agreeableness": 5, "Neuroticism": 4},
	"daisy": {"Chattiness": 2, "Openness": 2, "Conscientiousness": 4, "Extraversion": 2, "Agreeableness": 5, "Neuroticism": 1},
}
const PROFILE_ABILITIES := {
	"himp": "Tends carrots, reads notes, and shares berries",
	"pip": "Grazes clover and visits the lookout",
	"bramble": "Rests in a root den and explores the western pines",
	"moss": "Catches insects in the marsh and plays by the pond",
	"ripple": "Swims the pond, catches midges, and shelters in a quiet pool",
	"owl": "Keeps a nest along the deep forest trail",
	"scratchy": "Watches the birch trail and catches insects in the marsh",
	"wolfy": "Keeps watch on Rocky Ridge and forages for berries",
	"rowan": "Explores the Berry Thicket and forages for berries",
	"woolly": "Grazes the short-grass pasture by the root-fall commons and stays close to Daisy",
	"daisy": "Grazes the short-grass pasture by the root-fall commons at an unhurried pace",
}
const THOUGHT_VOICES := {
	"himp": "Practical and neighborly. Notices work that needs doing and small ways to help.",
	"pip": "Quick, sociable, and eager to see what is around the bend. Uses plain, lively words.",
	"bramble": "Reserved and observant. Favors short, dry remarks about familiar places and comforts.",
	"moss": "Curious and playful. Notices insects, damp ground, and places to splash.",
	"ripple": "Quiet and sensory. Pays attention to currents, ripples, shelter, and movement in the water.",
	"owl": "Patient and precise. Notices the light and the sounds of the deep forest. Uses an occasional image.",
	"scratchy": "Dry and deliberate. Takes an interest in small movements, insects, and quiet lookout spots.",
	"wolfy": "Steady and protective. Thinks about clear routes and keeping company without crowding anyone.",
	"rowan": "Quick-witted and curious. Notices bends in trails and likes checking what changed since the last visit.",
	"woolly": "Soft-hearted and a little nervous. Notices sounds at the pasture edge and likes company close by.",
	"daisy": "Calm and unhurried. Thinks about good grass, warm sun and the comings and goings at the commons.",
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
# Thirst, fatigue and social need (0-100, higher is more urgent). Wanderlust stays derived from
# wanderlust_progress; see NeedsTraits.
var needs: Dictionary = NeedsTraits.default_stored()
# Things this resident has seen, "what@area" keys for the curiosity moodlet (saved with the world).
var seen_things: Array = []
var has_looked_around := false
var thought := ""
var thought_history: Array[String] = []
const THOUGHT_BUBBLE_WIDTH := 176.0
const THOUGHT_BUBBLE_MAX_CHARACTERS := 140
var thought_bubble: PanelContainer
var thought_bubble_label: Label
var directional_shadow: Sprite2D
var _shadow_foot := Vector2(0, 5)
var _thought_bubble_remaining := 0.0
var last_companion_id := ""
var preferred_companion_id := ""
var relationships: Dictionary = {}
var last_item_action := ""
var visitor_disturbance_sequence := 0
var wanderlust_progress := 0.0
# The frog glows briefly after eating a firefly: world minute the glow ends (0 = not glowing).
var glow_until := 0
var _glow_light: PointLight2D
var wanderlust_phase := ""
var wanderlust_destination := Vector2.ZERO
var wanderlust_stay_until := -1
var wanderlust_trips := 0
var facing := "down"
var _visual_target := Vector2.ZERO
var _visual_step_start := Vector2.ZERO
var _visual_step_elapsed := VISUAL_STEP_SECONDS
var _visual_step_active := false

func configure(identity: String, display_name: String, kind: String, sheet: Texture2D) -> void:
	id = identity
	label = display_name
	species = kind
	name = display_name
	sprite_frames = SpriteFrames.new()
	offset = Vector2(0, -11)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var single_pose := sheet.get_size() == Vector2(32, 32)
	for row in range(ROWS.size()):
		var direction: String = ROWS[row]
		for moving: bool in [false, true]:
			var clip := ("walk_" if moving else "idle_") + direction
			sprite_frames.add_animation(clip)
			sprite_frames.set_animation_speed(clip, 7.0)
			if single_pose:
				sprite_frames.add_frame(clip, sheet)
				continue
			for column: int in ([0, 1, 2, 1] if moving else [1]):
				var frame_texture := AtlasTexture.new()
				frame_texture.atlas = sheet
				frame_texture.region = Rect2(column * 32, row * 32, 32, 32)
				frame_texture.filter_clip = true
				sprite_frames.add_frame(clip, frame_texture)
	play("idle_down")
	_build_directional_shadow()
	animation_changed.connect(_sync_directional_shadow)
	frame_changed.connect(_sync_directional_shadow)
	_build_thought_bubble()

func _build_directional_shadow() -> void:
	directional_shadow = Sprite2D.new()
	directional_shadow.name = "DirectionalShadow"
	directional_shadow.position = DAYLIGHT_SHADOW_OFFSET
	directional_shadow.centered = false
	directional_shadow.offset = Vector2(-16, -27)
	directional_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	directional_shadow.self_modulate = Color(0.10, 0.16, 0.13, DAYLIGHT_SHADOW_ALPHA)
	# This sprite uses the resident's current native frame; it is not a ground ellipse.
	directional_shadow.show_behind_parent = true
	add_child(directional_shadow)
	_sync_directional_shadow()

func _sync_directional_shadow() -> void:
	if directional_shadow == null or sprite_frames == null or animation.is_empty():
		return
	var frame_texture := sprite_frames.get_frame_texture(animation, frame)
	directional_shadow.texture = frame_texture
	_ground_directional_shadow(frame_texture)

# Anchors the cast to the lowest opaque pixel of the current frame, so it starts at the feet.
func _ground_directional_shadow(frame_texture: Texture2D) -> void:
	var foot_row := lowest_opaque_row(frame_texture)
	var frame_height := frame_texture.get_height() if frame_texture != null else 32
	directional_shadow.offset = Vector2(-frame_texture.get_width() / 2.0 if frame_texture != null else -16.0,
		-float(foot_row + 1))
	_shadow_foot = Vector2(0, float(foot_row + 1) - frame_height / 2.0 + offset.y + DAYLIGHT_SHADOW_FOOT_DROP)
	directional_shadow.position = _shadow_foot

static var _foot_rows := {}

static func lowest_opaque_row(frame_texture: Texture2D) -> int:
	if frame_texture == null:
		return 31
	var key := frame_texture.get_instance_id()
	if _foot_rows.has(key):
		return _foot_rows[key]
	var row := frame_texture.get_height() - 1
	var image := frame_texture.get_image()
	if image != null:
		row = 0
		for y in range(image.get_height() - 1, -1, -1):
			var found := false
			for x in image.get_width():
				if image.get_pixel(x, y).a > 0.1:
					found = true
					break
			if found:
				row = y
				break
	_foot_rows[key] = row
	return row

func set_sun_angle(angle_degrees: float) -> void:
	if directional_shadow == null:
		return
	var sweep := sin(deg_to_rad(angle_degrees))
	directional_shadow.transform = Transform2D(Vector2.RIGHT,
		Vector2(sweep * 0.92, 0.32), _shadow_foot)

func _ratings() -> Dictionary:
	return PROFILE_RATINGS.get(id, NeedsTraits.VILLAGER_TRAITS.get(id, {}))

func profile_rating(trait_name: String) -> int:
	var ratings: Dictionary = _ratings()
	return int(ratings.get(trait_name, 3))

func profile_personality() -> Dictionary:
	var ratings: Dictionary = _ratings()
	return ratings.duplicate()

func traits_line() -> String:
	return NeedsTraits.traits_line(_ratings())

func profile_abilities() -> String:
	if VillagerCast.has(id):
		return VillagerCast.abilities(id)
	return str(PROFILE_ABILITIES.get(id, "Follows local routines"))

func thought_voice() -> String:
	if VillagerCast.has(id):
		return VillagerCast.voice(id)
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

# Every portrait uses the same canvas and framing: the sprite's visible pixels are centred
# horizontally and rest on one ground line. Pixels are copied, never scaled.
const PORTRAIT_CANVAS := Vector2i(32, 32)
const PORTRAIT_GROUND_ROW := 30

var _portrait_cache: Texture2D

var _lantern_light: PointLight2D
# The carried hand lantern (16 x 16 item art, Kevin 2026-11-30), hanging at the resident's side.
var carried_lantern: Sprite2D

func set_carrying_lantern(on: bool) -> void:
	if on and carried_lantern == null:
		var texture := UniqueArt.item_texture("hand_lantern")
		if texture == null:
			return
		carried_lantern = Sprite2D.new()
		carried_lantern.name = "CarriedLantern"
		carried_lantern.texture = texture
		carried_lantern.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(carried_lantern)
		animation_changed.connect(_sync_carried_lantern)
	if carried_lantern != null:
		carried_lantern.visible = on
		_sync_carried_lantern()

func refresh_carried_lantern_art() -> void:
	if carried_lantern != null:
		carried_lantern.texture = UniqueArt.item_texture("hand_lantern")

func is_carrying_lantern() -> bool:
	return carried_lantern != null and carried_lantern.visible

# Held on the side the resident faces; behind them when they walk away.
func _sync_carried_lantern() -> void:
	if carried_lantern == null:
		return
	var side := -1.0 if facing == "left" else 1.0
	carried_lantern.position = Vector2(9.0 * side, -6.0)
	carried_lantern.show_behind_parent = facing == "up"
	if _lantern_light != null:
		_lantern_light.position = carried_lantern.position

# A carried hand lantern's warm light (world.lantern_lit_for).
func set_lantern_light(on: bool) -> void:
	if on and _lantern_light == null:
		_lantern_light = PointLight2D.new()
		_lantern_light.name = "HandLantern"
		_lantern_light.color = Color("#ffc46b")
		_lantern_light.energy = 0.7
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.width = 64
		texture.height = 64
		_lantern_light.texture = texture
		_lantern_light.texture_scale = 1.6
		_lantern_light.position = carried_lantern.position if carried_lantern != null else Vector2(9, -6)
		add_child(_lantern_light)
	if _lantern_light != null:
		_lantern_light.visible = on

func lantern_light_on() -> bool:
	return _lantern_light != null and _lantern_light.visible

func set_glow(on: bool) -> void:
	if on and _glow_light == null:
		_glow_light = PointLight2D.new()
		_glow_light.name = "FireflyGlow"
		_glow_light.color = Color("#c8ed77")
		_glow_light.energy = 0.55
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.width = 64
		texture.height = 64
		_glow_light.texture = texture
		_glow_light.texture_scale = 0.9
		_glow_light.position = Vector2(0, -8)
		add_child(_glow_light)
	if _glow_light != null:
		_glow_light.visible = on

func portrait_texture() -> Texture2D:
	if _portrait_cache == null:
		var frame := sprite_frames.get_frame_texture("idle_down", 0)
		if frame == null:
			return null
		_portrait_cache = framed_portrait(frame.get_image())
	return _portrait_cache

static func framed_portrait(source: Image) -> Texture2D:
	if source.get_format() != Image.FORMAT_RGBA8:
		source.convert(Image.FORMAT_RGBA8)
	var used := source.get_used_rect()
	var canvas := Image.create_empty(PORTRAIT_CANVAS.x, PORTRAIT_CANVAS.y, false, Image.FORMAT_RGBA8)
	if used.size.x > 0 and used.size.y > 0:
		var target := Vector2i((PORTRAIT_CANVAS.x - used.size.x) / 2,
			PORTRAIT_GROUND_ROW + 1 - used.size.y)
		canvas.blit_rect(source, used, target)
	return ImageTexture.create_from_image(canvas)

func add_thought(value: String, show_bubble: bool) -> void:
	if value.is_empty() or thought == value:
		return
	thought = value
	thought_history.push_front(value)
	if thought_history.size() > THOUGHT_HISTORY_LIMIT:
		thought_history.resize(THOUGHT_HISTORY_LIMIT)
	if show_bubble:
		thought_bubble_label.text = value.left(THOUGHT_BUBBLE_MAX_CHARACTERS)
		thought_bubble.modulate.a = 1.0
		thought_bubble.show()
		thought_bubble.reset_size()
		_place_thought_bubble()
		# Longer thoughts stay up a little longer so they can be read.
		_thought_bubble_remaining = clampf(2.0 + value.length() / 20.0, 3.0, 8.0)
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
	thought_bubble.position = Vector2(-THOUGHT_BUBBLE_WIDTH / 2.0, -57)
	thought_bubble.custom_minimum_size = Vector2(THOUGHT_BUBBLE_WIDTH, 22)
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
	thought_bubble_label.add_theme_font_size_override("font_size", 9)
	thought_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thought_bubble_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	thought_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thought_bubble_label.custom_minimum_size = Vector2(THOUGHT_BUBBLE_WIDTH - 8, 0)
	thought_bubble.add_child(thought_bubble_label)
	add_child(thought_bubble)
	thought_bubble.hide()

# The bubble grows upward from just above the head, so a long thought never covers the resident.
func _place_thought_bubble() -> void:
	thought_bubble.position = Vector2(-thought_bubble.size.x / 2.0, -35.0 - thought_bubble.size.y)

func begin_visual_step(next_spot: Vector2) -> void:
	_visual_step_start = spot
	_visual_target = next_spot
	_visual_step_elapsed = 0.0
	_visual_step_active = true

func advance_trail(delta: float) -> bool:
	var remaining := delta
	while remaining > 0.0 and not trail.is_empty():
		if not _visual_step_active:
			begin_visual_step(trail.front())
		var duration := _visual_target.distance_to(_visual_step_start) / movement_speed()
		var time_to_arrival := duration - _visual_step_elapsed
		var step_time := minf(remaining, time_to_arrival)
		_visual_step_elapsed += step_time
		remaining -= step_time
		if _visual_step_elapsed + 0.000001 < duration:
			break
		spot = _visual_target
		trail.pop_front()
		_visual_step_start = spot
		_visual_target = spot
		_visual_step_elapsed = 0.0
		_visual_step_active = false
	_update_path_presentation(remaining)
	return trail.is_empty() and not _visual_step_active

func reset_visual_position() -> void:
	position = spot
	_visual_target = spot
	_visual_step_start = spot
	_visual_step_elapsed = 0.0
	_visual_step_active = false
	play("idle_" + facing)

func movement_speed() -> float:
	return PATH_NODE_SPACING / VISUAL_STEP_SECONDS

func _update_path_presentation(preview_seconds: float) -> void:
	var start: Vector2 = spot
	var target: Vector2 = _visual_target
	if not _visual_step_active:
		target = trail[0] if not trail.is_empty() else spot
	var elapsed := _visual_step_elapsed if _visual_step_active else 0.0
	var time_left: float = preview_seconds
	var next_index := 1
	while target != start:
		var duration := start.distance_to(target) / movement_speed()
		var available := duration - elapsed
		if time_left + 0.000001 < available:
			elapsed += time_left
			time_left = 0.0
			break
		time_left = maxf(0.0, time_left - available)
		start = target
		if next_index >= trail.size():
			target = start
			break
		target = trail[next_index]
		next_index += 1
		elapsed = 0.0
	var movement := target - start
	if movement.length_squared() > 0.0:
		position = start.lerp(target, clampf(elapsed / (movement.length() / movement_speed()), 0.0, 1.0))
		if absf(movement.x) > absf(movement.y):
			facing = "left" if movement.x < 0 else "right"
		else:
			facing = "up" if movement.y < 0 else "down"
		play("walk_" + facing)
	else:
		position = spot
		play("idle_" + facing)

func step_visual(delta: float, elapsed_in_step := -1.0) -> void:
	if species != "fish":
		_update_path_presentation(maxf(0.0, elapsed_in_step))
		return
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
