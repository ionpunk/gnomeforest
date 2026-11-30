extends Node2D

# Draws the baked water (glade_water.gd): one canvas item, the current frame's atlas cut into chunks.

const WATER := preload("res://scripts/glade_water.gd")

const BANK_DIR := "res://art/water/bank/"

var frames: Array[Texture2D] = []
var chunks: Array = []
# Generated bank art laid along the shore: [texture, position (top-left), flip]. Each kind's art is
# every PNG in art/water/bank/<kind>/ (Kevin's picks); a kind with no art yet is skipped.
var bank: Array = []
var frame := 0
var _clock := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	chunks = WATER.index().get("chunks", [])
	for i in WATER.FRAME_COUNT:
		var path := WATER.FRAME_PATH % i
		if ResourceLoader.exists(path):
			frames.append(load(path) as Texture2D)
	_load_bank()
	set_process(frames.size() > 1)
	queue_redraw()

func _load_bank() -> void:
	var art := {}
	var used_counts := {}
	for spot: Array in WATER.index().get("bank", []):
		var kind := str(spot[0])
		if not art.has(kind):
			art[kind] = _bank_textures(kind)
		var choices: Array = art[kind]
		if choices.is_empty():
			continue
		var x := int(spot[1])
		var y := int(spot[2])
		# Kevin 2026-11-30: never the same sprite twice. Each spot takes the next unused art of its
		# kind; once a kind runs out, its remaining spots stay bare.
		var used: int = used_counts.get(kind, 0)
		if used >= choices.size():
			continue
		used_counts[kind] = used + 1
		var texture: Texture2D = choices[used]
		var size := texture.get_size()
		var flip := kind in ["roots", "tangle"] and int(spot[3]) < 0
		bank.append([texture, Vector2(x - floori(size.x / 2.0), y + 2 - size.y), flip])
	bank.sort_custom(func(a: Array, b: Array) -> bool: return a[1].y + a[0].get_height() < b[1].y + b[0].get_height())

static func _bank_textures(kind: String) -> Array:
	var found: Array = []
	var directory := DirAccess.open(BANK_DIR + kind)
	if directory == null:
		return found
	var names: Array = []
	for file_name in directory.get_files():
		if file_name.ends_with(".png"):
			names.append(file_name)
	names.sort()
	for file_name: String in names:
		var texture := load(BANK_DIR + kind + "/" + file_name) as Texture2D
		if texture != null:
			found.append(texture)
	return found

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
	for item: Array in bank:
		var art: Texture2D = item[0]
		var art_size := art.get_size()
		if item[2]:  # mirrored: a negative width draws leftward from the right edge
			draw_texture_rect(art, Rect2(item[1] + Vector2(art_size.x, 0), Vector2(-art_size.x, art_size.y)), false)
		else:
			draw_texture_rect(art, Rect2(item[1], art_size), false)
