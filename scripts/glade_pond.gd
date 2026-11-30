extends RefCounted

# The pond's outline. OUTLINE is the authored rough shape; outline() rounds it (three Chaikin passes)
# and nudges each point in or out with a little noise so the bank reads as organic. The water art,
# mask and every body of water live in glade_water.gd; this file only answers "is it the pond".

const WATER_BOUNDS := Rect2(690, -42, 290, 204)
const ART_BOUNDS := Rect2i(689, -42, 290, 204)
const OUTLINE: Array[Vector2] = [
	Vector2(708, 22), Vector2(724, -4), Vector2(759, -10), Vector2(783, -32),
	Vector2(831, -32), Vector2(863, -16), Vector2(896, -20), Vector2(930, -7),
	Vector2(949, 18), Vector2(950, 39), Vector2(968, 57), Vector2(956, 82),
	Vector2(928, 101), Vector2(917, 126), Vector2(887, 134), Vector2(856, 151),
	Vector2(818, 148), Vector2(796, 129), Vector2(777, 118), Vector2(744, 117),
	Vector2(725, 102), Vector2(718, 78), Vector2(700, 69), Vector2(699, 49),
]
# Largest in-or-out nudge of the rounded outline, in pixels.
const SHORE_NOISE := 5.0

static var _outline := PackedVector2Array()

static func outline() -> PackedVector2Array:
	if not _outline.is_empty():
		return _outline
	var points := PackedVector2Array(OUTLINE)
	for _pass in 3:
		var rounded := PackedVector2Array()
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			rounded.append(a.lerp(b, 0.25))
			rounded.append(a.lerp(b, 0.75))
		points = rounded
	var center := Vector2.ZERO
	for point in points:
		center += point
	center /= points.size()
	for i in points.size():
		var before := points[(i - 1 + points.size()) % points.size()]
		var after := points[(i + 1) % points.size()]
		var normal := (after - before).orthogonal().normalized()
		if normal.dot(points[i] - center) < 0.0:
			normal = -normal
		var wave := sin(i * 0.13) * 0.55 + sin(i * 0.31 + 1.1) * 0.45
		_outline.append((points[i] + normal * SHORE_NOISE * wave).round())
	return _outline

static func contains_water(point: Vector2) -> bool:
	return WATER_BOUNDS.has_point(point) and Geometry2D.is_point_in_polygon(point, outline())
