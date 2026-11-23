extends RefCounted

const WATER_BOUNDS := Rect2(699, -32, 270, 184)
const ART_BOUNDS := Rect2i(689, -42, 290, 204)
const OUTLINE: Array[Vector2] = [
	Vector2(708, 22), Vector2(724, -4), Vector2(759, -10), Vector2(783, -32),
	Vector2(831, -32), Vector2(863, -16), Vector2(896, -20), Vector2(930, -7),
	Vector2(949, 18), Vector2(950, 39), Vector2(968, 57), Vector2(956, 82),
	Vector2(928, 101), Vector2(917, 126), Vector2(887, 134), Vector2(856, 151),
	Vector2(818, 148), Vector2(796, 129), Vector2(777, 118), Vector2(744, 117),
	Vector2(725, 102), Vector2(718, 78), Vector2(700, 69), Vector2(699, 49),
]

const WATER_DEEP := Color("#286b75")
const WATER_MID := Color("#337b80")
const WATER_SHALLOW := Color("#588d7b")
const RIPPLE := Color("#6ca9a0")
const BANK_DAMP := Color("#546447")
const BANK_DRY := Color("#768453")
const LILY_DARK := Color("#335f48")
const LILY_LEAF := Color("#6c9a56")
const LILY_EDGE := Color("#8db569")
const LILY_PADS := [
	[Vector2i(742, 53), Vector2i(8, 5)], [Vector2i(755, 44), Vector2i(5, 3)],
	[Vector2i(891, 6), Vector2i(8, 5)], [Vector2i(901, 17), Vector2i(5, 4)],
	[Vector2i(836, 128), Vector2i(8, 5)], [Vector2i(849, 118), Vector2i(6, 4)],
	[Vector2i(928, 61), Vector2i(7, 4)],
]

static var _texture: ImageTexture
static var _water_polygon := PackedVector2Array(OUTLINE)

static func contains_water(point: Vector2) -> bool:
	return WATER_BOUNDS.has_point(point) and Geometry2D.is_point_in_polygon(point, _water_polygon)

static func texture() -> ImageTexture:
	if _texture != null:
		return _texture
	var size := ART_BOUNDS.size
	var mask := PackedByteArray()
	mask.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			if contains_water(Vector2(ART_BOUNDS.position + Vector2i(x, y))):
				mask[y * size.x + x] = 1
	var art := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in range(8, size.y - 8):
		for x in range(8, size.x - 8):
			var index := y * size.x + x
			if mask[index] == 0:
				var bank_width := 4 + roundi(2.0 * sin(float(x + y) * 0.12))
				if _edge_near(mask, index, size.x, bank_width, 1):
					var bank := BANK_DAMP if (x + y * 2) % 7 > 1 else BANK_DRY
					art.set_pixel(x, y, bank)
				continue
			var shallow_width := 5 + roundi(2.0 * sin(float(x - y) * 0.14))
			var water_variation := sin(float(x) * 0.089 + cos(float(y) * 0.107)) + 0.7 * cos(float(y) * 0.076 - sin(float(x) * 0.113))
			var color := WATER_DEEP
			if _edge_near(mask, index, size.x, shallow_width, 0):
				color = WATER_SHALLOW
			elif _edge_near(mask, index, size.x, 8, 0) or water_variation > 1.35:
				color = WATER_MID
			if (y + x / 37 * 5) % 23 == 0 and (x + (y / 23) * 19) % 48 < 8:
				color = RIPPLE
			art.set_pixel(x, y, color)
	for pad: Array in LILY_PADS:
		_draw_lily_pad(art, pad[0] - ART_BOUNDS.position, pad[1])
	_texture = ImageTexture.create_from_image(art)
	return _texture

static func _edge_near(mask: PackedByteArray, index: int, stride: int, radius: int, target: int) -> bool:
	return (mask[index - radius] == target or mask[index + radius] == target
		or mask[index - stride * radius] == target or mask[index + stride * radius] == target)

static func _draw_lily_pad(art: Image, center: Vector2i, radius: Vector2i) -> void:
	for y in range(-radius.y, radius.y + 1):
		for x in range(-radius.x, radius.x + 1):
			var offset := Vector2(x, y) / Vector2(radius)
			var distance := offset.length_squared()
			if distance > 1.0 or (x >= 0 and y <= 0 and float(-y) <= float(x) * 0.48):
				continue
			var color := LILY_LEAF
			if distance > 0.75:
				color = LILY_EDGE if y < 0 else LILY_DARK
			elif y == 0 and x < 0:
				color = LILY_EDGE
			art.set_pixelv(center + Vector2i(x, y), color)
