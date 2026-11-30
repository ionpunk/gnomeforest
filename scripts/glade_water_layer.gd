extends Node2D

# Draws the baked water (glade_water.gd): one canvas item, the current frame's atlas cut into chunks.

const WATER := preload("res://scripts/glade_water.gd")

var frames: Array[Texture2D] = []
var chunks: Array = []
var frame := 0
var _clock := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	chunks = WATER.index().get("chunks", [])
	for i in WATER.FRAME_COUNT:
		var path := WATER.FRAME_PATH % i
		if ResourceLoader.exists(path):
			frames.append(load(path) as Texture2D)
	set_process(frames.size() > 1)
	queue_redraw()

func _process(delta: float) -> void:
	_clock += delta
	var next := int(_clock * WATER.FPS) % frames.size()
	if next != frame:
		frame = next
		queue_redraw()

func _draw() -> void:
	if frames.is_empty():
		return
	var texture := frames[frame % frames.size()]
	for chunk: Array in chunks:
		# [world_x, world_y, atlas_x, atlas_y, size]
		var size := float(chunk[4])
		draw_texture_rect_region(texture, Rect2(float(chunk[0]), float(chunk[1]), size, size),
			Rect2(float(chunk[2]), float(chunk[3]), size, size))
