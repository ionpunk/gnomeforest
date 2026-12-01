extends SceneTree

# Bakes the walking paths (Kevin 2026-11-30: code-drawn, smooth and organic; less travelled paths
# thinner and more blended into the forest). Each route from GladeTerrain.path_routes() is a chain of
# grid cells; its cell centres are rounded off by Chaikin corner cutting, given a slow sideways wander,
# and swept with a varying width into a distance field. Main paths get a packed-earth core with a
# dithered rim; minor paths are narrower and only partly cover the floor. 1 px = 1 world px.
#
# Run: godot --headless --path . -s tools/forest_floor/bake_paths.gd
# Output: art/ground/forest_paths.png (WORLD_BOUNDS size), then `godot --headless --path . --import`.

const TERRAIN := preload("res://scripts/glade_terrain.gd")
const OUT_PATH := "res://art/ground/forest_paths.png"
const SEED := 23
const MAIN_WIDTH := 8.5   # half-width in px
const MINOR_WIDTH := 4.5
const WANDER := 3.0       # px of sideways drift

const EARTH_DARK := Color("#4a3d2a")
const EARTH := Color("#5d4c34")
const EARTH_LIGHT := Color("#716046")
const EARTH_PALE := Color("#857254")
const PEBBLE := Color("#6f6f64")

var size: Vector2i
var origin: Vector2i
var main_field: PackedFloat32Array  # distance / half-width, 9 = far
var minor_field: PackedFloat32Array

func _initialize() -> void:
	var bounds: Rect2 = TERRAIN.WORLD_BOUNDS
	origin = Vector2i(bounds.position)
	size = Vector2i(bounds.size)
	main_field = PackedFloat32Array()
	main_field.resize(size.x * size.y)
	main_field.fill(9.0)
	minor_field = main_field.duplicate()
	for entry: Array in TERRAIN.path_routes():
		var cells: Array = entry[0]
		if cells.size() < 2:
			continue
		_sweep(_smooth(cells), MINOR_WIDTH if bool(entry[1]) else MAIN_WIDTH, minor_field if bool(entry[1]) else main_field)
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var i := y * size.x + x
			var color := _paint(x + origin.x, y + origin.y, main_field[i], minor_field[i])
			if color.a > 0.0:
				img.set_pixel(x, y, color)
	img.save_png(OUT_PATH)
	print("Wrote ", ProjectSettings.globalize_path(OUT_PATH), " ", size)
	quit(0)

# Cell centres, corners cut three times, then a slow sideways wander (not at the ends, so paths
# still meet their landmarks and each other).
func _smooth(cells: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for cell: Vector2i in cells:
		points.append(Vector2(cell * TERRAIN.TILE_SIZE) + Vector2(16, 16))
	for _pass in 3:
		var cut := PackedVector2Array([points[0]])
		for i in points.size() - 1:
			cut.append(points[i].lerp(points[i + 1], 0.25))
			cut.append(points[i].lerp(points[i + 1], 0.75))
		cut.append(points[points.size() - 1])
		points = cut
	var wandered := PackedVector2Array()
	for i in points.size():
		var p := points[i]
		var ahead := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var normal := Vector2(-ahead.y, ahead.x).normalized() if ahead.length() > 0.01 else Vector2.ZERO
		var end_ease := minf(1.0, minf(float(i), float(points.size() - 1 - i)) / 6.0)
		wandered.append(p + normal * WANDER * end_ease * (2.0 * _value(p * 0.03, 3) - 1.0))
	return wandered

func _sweep(points: PackedVector2Array, half_width: float, field: PackedFloat32Array) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var steps := maxi(1, int(a.distance_to(b)))
		for s in steps:
			var p := a.lerp(b, float(s) / steps)
			var r := half_width * (0.85 + 0.3 * _value(p * 0.05, 5))
			var reach := int(ceil(r + 1.0))
			var cx := int(p.x) - origin.x
			var cy := int(p.y) - origin.y
			for dy in range(-reach, reach + 1):
				var y := cy + dy
				if y < 0 or y >= size.y:
					continue
				for dx in range(-reach, reach + 1):
					var x := cx + dx
					if x < 0 or x >= size.x:
						continue
					var d := Vector2(x + origin.x + 0.5, y + origin.y + 0.5).distance_to(p) / r
					var index := y * size.x + x
					if d < field[index]:
						field[index] = d

func _paint(x: int, y: int, main_d: float, minor_d: float) -> Color:
	var grain := _hash(x, y, 1)
	if main_d < 1.0:
		# Rim: thinning dither from 0.6 outwards, broken up by grain so it frays into the floor.
		if main_d > 0.6 and grain < (main_d - 0.6) / 0.4 * 1.1:
			return Color(0, 0, 0, 0)
		return _earth(x, y, grain, main_d, 1.0)
	if minor_d < 1.0:
		# Minor paths: a worn line that only partly covers the floor, densest along the middle.
		var cover := 0.85 - minor_d * 0.75
		if grain > cover:
			return Color(0, 0, 0, 0)
		return _earth(x, y, grain, minor_d, 0.0)
	return Color(0, 0, 0, 0)

func _earth(x: int, y: int, grain: float, d: float, main: float) -> Color:
	var speck := _hash(x, y, 2)
	if speck > 0.985 and main > 0.5:
		return PEBBLE
	var tone := _value(Vector2(x, y) * 0.08, 7) + 0.25 * (1.0 - d) * main
	if tone > 0.78:
		return EARTH_PALE if main > 0.5 else EARTH_LIGHT
	if tone > 0.55:
		return EARTH_LIGHT if main > 0.5 else EARTH
	if tone > 0.3:
		return EARTH
	return EARTH_DARK

func _hash(x: int, y: int, salt := 0) -> float:
	var h := (x * 374761393 + y * 668265263 + (SEED + salt) * 2147483647) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0

func _value(p: Vector2, salt := 0) -> float:
	var i := Vector2i(floori(p.x), floori(p.y))
	var f := p - Vector2(i)
	var u := f * f * (Vector2(3, 3) - 2.0 * f)
	return lerpf(lerpf(_hash(i.x, i.y, salt), _hash(i.x + 1, i.y, salt), u.x),
		lerpf(_hash(i.x, i.y + 1, salt), _hash(i.x + 1, i.y + 1, salt), u.x), u.y)
