class_name GladeSleepCue
extends Node2D

const BUBBLE_TEXTURE: Texture2D = preload("res://art/sleep_bubbles.png")
const BUBBLE_POSITIONS: Array[Vector2] = [Vector2(4, -4), Vector2(-4, -10), Vector2(-8, -14)]
const BUBBLE_SCALES: Array[float] = [1.0, 0.75, 0.5]

var _elapsed := 0.0
var _bubbles: Array[Sprite2D] = []


func _ready() -> void:
	z_index = 1
	for index in BUBBLE_POSITIONS.size():
		var bubble := Sprite2D.new()
		bubble.texture = BUBBLE_TEXTURE
		bubble.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bubble.position = BUBBLE_POSITIONS[index]
		bubble.scale = Vector2.ONE * BUBBLE_SCALES[index]
		bubble.modulate.a = 0.82
		add_child(bubble)
		_bubbles.append(bubble)
	position = Vector2(0, -21)
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	_elapsed += delta
	for index in _bubbles.size():
		var phase := TAU * float(index) / float(_bubbles.size())
		var bob := float(roundi(sin(_elapsed * 2.2 + phase)))
		var bubble := _bubbles[index]
		bubble.position = BUBBLE_POSITIONS[index] + Vector2(0, bob)
		bubble.modulate.a = 0.72 + sin(_elapsed * 1.6 + phase) * 0.12
