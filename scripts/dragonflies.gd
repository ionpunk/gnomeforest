extends Node2D

# Dragonflies by day over the water and reeds; the fireflies take over at dusk. Like the fireflies
# they are code-drawn pixel art with no image asset. They hover, dart to a new spot nearby and
# hover again. Residents can notice them (awareness kind "dragonflies"), and the frog may eat one
# (GladeWorld prey rules); the world owns how many are about, this node only draws them.
const DAWN_START := 360
const DUSK_END := 1080
const FADE_MINUTES := 60
const HOVER_RADIUS := 26.0
const DART_SPEED := 70.0
const BODY_COLOR := Color("#2f6f73")
const TAIL_COLOR := Color("#4aa0a0")
const WING_COLOR := Color(0.85, 0.95, 0.95, 0.55)
# Hover anchors over the pond shallows, the brook, the reeds of the fern marsh and the far bank.
const ANCHORS: Array[Vector2] = [
	Vector2(688, 144), Vector2(660, 120), Vector2(716, 170),
	Vector2(328, 152), Vector2(300, 186),
	Vector2(592, 432), Vector2(566, 452), Vector2(620, 410),
]

class Dragonfly:
	var anchor: Vector2
	var spot: Vector2
	var target: Vector2
	var hover_left := 0.0
	var phase := 0.0
	var present := true

var dragonflies: Array[Dragonfly] = []
var activity := 0.0  # 0 at night, 1 in full day
var _elapsed := 0.0

func _ready() -> void:
	z_index = 1
	visible = false
	set_process(false)
	for index in ANCHORS.size():
		var fly := Dragonfly.new()
		fly.anchor = ANCHORS[index]
		fly.spot = fly.anchor
		fly.target = fly.anchor
		fly.phase = float(index) * 2.37
		fly.hover_left = 0.4 + 0.3 * float(index % 4)
		dragonflies.append(fly)

static func activity_for_minute(world_minute: int) -> float:
	var minute_of_day := posmod(world_minute, 1440)
	if minute_of_day < DAWN_START or minute_of_day >= DUSK_END:
		return 0.0
	var fade_in := clampf(float(minute_of_day - DAWN_START) / FADE_MINUTES, 0.0, 1.0)
	var fade_out := clampf(float(DUSK_END - minute_of_day) / FADE_MINUTES, 0.0, 1.0)
	return minf(fade_in, fade_out)

func set_world_minute(world_minute: int) -> void:
	activity = activity_for_minute(world_minute)
	visible = activity > 0.0
	set_process(visible)
	queue_redraw()

# How many are flying right now: the world's count of dragonflies not currently caught.
func flying_count() -> int:
	var count := 0
	for fly in dragonflies:
		if fly.present:
			count += 1
	return count

# Called by the world when a dragonfly is eaten or returns (the stock regrows slowly).
func set_present_count(count: int) -> void:
	var remaining := clampi(count, 0, dragonflies.size())
	for index in dragonflies.size():
		dragonflies[index].present = index < remaining
	queue_redraw()

# Position of the nearest dragonfly in flight, or Vector2.INF when none.
func nearest_spot(from: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_distance := INF
	for fly in dragonflies:
		if not fly.present:
			continue
		var distance := from.distance_to(fly.spot)
		if distance < best_distance:
			best = fly.spot
			best_distance = distance
	return best

func _process(delta: float) -> void:
	if activity <= 0.0:
		return
	_elapsed = fposmod(_elapsed + delta, 4096.0)
	for fly in dragonflies:
		if fly.hover_left > 0.0:
			fly.hover_left -= delta
			var hover := Vector2(sin(_elapsed * 3.1 + fly.phase), cos(_elapsed * 2.3 + fly.phase)) * 1.5
			fly.spot = fly.target + hover
			if fly.hover_left <= 0.0:
				var angle := fposmod(_elapsed * 1.9 + fly.phase * 3.0, TAU)
				var reach := HOVER_RADIUS * (0.35 + 0.65 * fposmod(_elapsed * 0.77 + fly.phase, 1.0))
				fly.target = fly.anchor + Vector2(cos(angle), sin(angle) * 0.6) * reach
			continue
		var to_target := fly.target - fly.spot
		var step := DART_SPEED * delta
		if to_target.length() <= step:
			fly.spot = fly.target
			fly.hover_left = 0.5 + 0.9 * fposmod(_elapsed + fly.phase, 1.0)
		else:
			fly.spot += to_target.normalized() * step
	queue_redraw()

func _draw() -> void:
	if activity <= 0.0:
		return
	for fly in dragonflies:
		if not fly.present:
			continue
		var spot := fly.spot.round()
		var flap := 2 if int(_elapsed * 22.0 + fly.phase) % 2 == 0 else 3
		var body := BODY_COLOR
		body.a = activity
		var tail := TAIL_COLOR
		tail.a = activity
		var wings := WING_COLOR
		wings.a *= activity
		# Four wings in two pairs, a short thorax and a long thin tail.
		draw_rect(Rect2(spot + Vector2(-flap - 1, -2), Vector2(flap, 1)), wings)
		draw_rect(Rect2(spot + Vector2(1, -2), Vector2(flap, 1)), wings)
		draw_rect(Rect2(spot + Vector2(-flap, 0), Vector2(flap - 1, 1)), wings)
		draw_rect(Rect2(spot + Vector2(1, 0), Vector2(flap - 1, 1)), wings)
		draw_rect(Rect2(spot + Vector2(0, -2), Vector2(1, 3)), body)
		draw_rect(Rect2(spot + Vector2(0, 1), Vector2(1, 4)), tail)
