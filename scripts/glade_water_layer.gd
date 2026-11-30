extends Node2D

# Draws the baked water (glade_water.gd): one canvas item, the current frame's atlas cut into chunks.

const WATER := preload("res://scripts/glade_water.gd")

const BANK_DIR := "res://art/water/bank/"

var frames: Array[Texture2D] = []
var chunks: Array = []
# Generated bank art laid along the shore: [texture, top-left, flip, key, pool, kind]. Each kind's
# pool is art/water/bank/<kind>/; UniqueArt gives every spot its own sprite (right-click to choose).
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
	bank.clear()
	var spots: Array = WATER.index().get("bank", [])
	var keys: Array = []
	for spot: Array in spots:
		keys.append([bank_key(spot), BANK_DIR + str(spot[0]) + "/"])
	var assigned := UniqueArt.assign(keys)
	for spot: Array in spots:
		var key := bank_key(spot)
		if not assigned.has(key):
			continue
		var kind := str(spot[0])
		var pool := BANK_DIR + kind + "/"
		var texture := GladeVillage.load_texture_file(UniqueArt.path_of(pool, assigned[key]))
		if texture == null:
			continue
		var size := texture.get_size()
		var x := int(spot[1])
		var y := int(spot[2])
		var flip := kind in ["roots", "tangle"] and int(spot[3]) < 0
		bank.append([texture, Vector2(x - floori(size.x / 2.0), y + 2 - size.y), flip, key, pool, kind])
	bank.sort_custom(func(a: Array, b: Array) -> bool: return a[1].y + a[0].get_height() < b[1].y + b[0].get_height())

static func bank_key(spot: Array) -> String:
	return "bank:%s:%d,%d" % [str(spot[0]), int(spot[1]), int(spot[2])]

func refresh_bank() -> void:
	_load_bank()
	queue_redraw()

# The frontmost bank sprite with an opaque pixel under the point, as a chooser target, or {}.
func bank_target_at(world_point: Vector2) -> Dictionary:
	var local := world_point - global_position
	for index in range(bank.size() - 1, -1, -1):
		var item: Array = bank[index]
		var art: Texture2D = item[0]
		var rect := Rect2(item[1], art.get_size())
		if not rect.has_point(local):
			continue
		var pixel := Vector2i(local - rect.position)
		if item[2]:
			pixel.x = art.get_width() - 1 - pixel.x
		var image := art.get_image()
		if image != null and image.get_pixelv(pixel).a > 0.1:
			return {"key": item[3], "pool": item[4], "label": "Shore %s" % item[5],
				"asset_id": item[3], "on_change": refresh_bank}
	return {}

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
