extends Node2D

# Field mice scurrying about the hunting grounds of Scratchy (birch trail), Wolfy (Rocky Ridge cairn)
# and Rowan (thicket path) (Kevin 2026-11-30). Like the dragonflies they are code-drawn ambience, not
# residents: a mouse dashes a short way, stops to sniff, and dashes again. The world owns how many are
# about in each area (prey stock "mouse_<patrol>"); a caught mouse disappears until the stock regrows.

const WATER := preload("res://scripts/glade_water.gd")
const RANGE := 34.0
const DASH_SPEED := 64.0
const BODY := Color("#6e5a48")
const BELLY := Color("#a08a72")
const EAR := Color("#c49a8a")
const TAIL := Color("#8a6f60")
const EYE := Color("#1c1612")
# Three mice per hunting ground, keyed by the hunter's patrol landmark.
const AREAS := {
	"birch_trail": Vector2(368, -80),
	"ridge_cairn": Vector2.ZERO,  # filled from the world's landmark at _ready
	"thicket_path": Vector2(-432, 464),
}
const PER_AREA := 3

class Mouse:
	var area: String
	var anchor: Vector2
	var spot: Vector2
	var target: Vector2
	var pause_left := 0.0
	var facing := 1
	var phase := 0.0
	var present := true

var mice: Array[Mouse] = []
var _elapsed := 0.0

func setup(area_positions: Dictionary) -> void:
	mice.clear()
	var index := 0
	for area: String in AREAS:
		var centre: Vector2 = area_positions.get(area, AREAS[area])
		for n in PER_AREA:
			var mouse := Mouse.new()
			mouse.area = area
			mouse.phase = float(index) * 1.73
			var offset := Vector2(cos(mouse.phase * 2.1), sin(mouse.phase * 1.3)) * (10.0 + 6.0 * n)
			mouse.anchor = centre + offset
			mouse.spot = mouse.anchor
			mouse.target = mouse.anchor
			mouse.pause_left = 0.3 + 0.4 * n
			mice.append(mouse)
			index += 1
	queue_redraw()

func _ready() -> void:
	z_index = 1

# The world sets how many mice are about in one hunting ground.
func set_area_count(area: String, count: int) -> void:
	var shown := 0
	for mouse in mice:
		if mouse.area == area:
			mouse.present = shown < count
			shown += 1
	queue_redraw()

func present_in(area: String) -> int:
	var count := 0
	for mouse in mice:
		if mouse.area == area and mouse.present:
			count += 1
	return count

func _process(delta: float) -> void:
	_elapsed = fposmod(_elapsed + delta, 4096.0)
	for mouse in mice:
		if not mouse.present:
			continue
		if mouse.pause_left > 0.0:
			mouse.pause_left -= delta
			if mouse.pause_left <= 0.0:
				var angle := fposmod(_elapsed * 2.3 + mouse.phase * 4.0, TAU)
				var reach := RANGE * (0.3 + 0.7 * fposmod(_elapsed * 0.61 + mouse.phase, 1.0))
				var next := mouse.anchor + Vector2(cos(angle), sin(angle) * 0.7) * reach
				if WATER.contains_water(next):
					next = mouse.anchor
				mouse.target = next
				mouse.facing = 1 if mouse.target.x >= mouse.spot.x else -1
			continue
		var to_target := mouse.target - mouse.spot
		var step := DASH_SPEED * delta
		if to_target.length() <= step:
			mouse.spot = mouse.target
			mouse.pause_left = 0.4 + 2.0 * fposmod(_elapsed * 1.7 + mouse.phase, 1.0)
		else:
			mouse.spot += to_target.normalized() * step
	queue_redraw()

func _draw() -> void:
	for mouse in mice:
		if not mouse.present:
			continue
		var p := mouse.spot.round()
		var f := mouse.facing
		var moving := mouse.pause_left <= 0.0
		var hop := -1.0 if moving and int(_elapsed * 18.0 + mouse.phase) % 2 == 0 else 0.0
		var sniff := 1.0 if not moving and int(_elapsed * 6.0 + mouse.phase) % 3 == 0 else 0.0
		# A 4 x 2 body, paler belly, ear, eye, nose tip and a curling 3 px tail behind.
		var body := Rect2(p + Vector2(-2, -2 + hop), Vector2(4, 2))
		draw_rect(body, BODY)
		draw_rect(Rect2(p + Vector2(-1, -1 + hop), Vector2(2, 1)), BELLY)
		var head_x := 2.0 if f > 0 else -3.0
		draw_rect(Rect2(p + Vector2(head_x + f * sniff, -2 + hop), Vector2(1, 1)), BODY)
		draw_rect(Rect2(p + Vector2(head_x - f, -3 + hop), Vector2(1, 1)), EAR)
		draw_rect(Rect2(p + Vector2(head_x + f * sniff, -2 + hop), Vector2(1, 1)), EYE if sniff == 0.0 else BODY)
		var tail_x := -3.0 if f > 0 else 2.0
		draw_rect(Rect2(p + Vector2(tail_x, -1 + hop), Vector2(1, 1)), TAIL)
		draw_rect(Rect2(p + Vector2(tail_x - f, 0 + hop), Vector2(1, 1)), TAIL)
		draw_rect(Rect2(p + Vector2(tail_x - 2 * f, 0 + hop), Vector2(1, 1)), TAIL)
