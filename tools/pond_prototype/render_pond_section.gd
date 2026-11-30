extends SceneTree

# Prototype of the mask-driven deep-forest pond renderer (docs/knowledge/seamless-large-scene-tiles.md,
# Kevin's decision 2026-11-28: option A, dark forest pond a step lighter than the inspiration image,
# no grass at the water). Renders ONE section at 1x for Kevin to judge: a deep middle, a mossy-root
# bank, a fern-and-stone stretch and a leaf-litter edge that meets the water directly, with reeds
# and lily pads, and a gnome at 1x for scale. Nothing in the game uses it yet.
#
# Run: godot --headless --path . -s tools/pond_prototype/render_pond_section.gd
# Output: .development/pond-prototype/pond_section_1x.png (and _mask.png for the outline only).

const SIZE := Vector2i(480, 320)
const OUT_DIR := "res://.development/pond-prototype"
const SEED := 7

# Palette: guided by docs/concept/inspiration/deep_forest_pond.webp, one step lighter.
const DEEP := Color("#1f4244")
const DEEP_2 := Color("#24494a")
const MID := Color("#2c5653")
const MID_2 := Color("#326058")
const SHALLOW := Color("#3d6656")
const SHALLOW_BED := Color("#4a6248")  # silt and leaves showing through the shallows
const GLINT := Color("#6f9a86")
const GLINT_SOFT := Color("#4f7a6c")
const WET_EDGE := Color("#232a1c")
const MUD := Color("#3a3524")
const MOSS_DARK := Color("#2f4a26")
const MOSS := Color("#3f6130")
const MOSS_LIGHT := Color("#5c8040")
const MOSS_TIP := Color("#7d9c4c")
const ROOT_DARK := Color("#2a2219")
const ROOT := Color("#4a3a28")
const ROOT_LIGHT := Color("#7a6242")
const STONE_DARK := Color("#3e4139")
const STONE := Color("#5b5e52")
const STONE_LIGHT := Color("#7f816f")
const FERN_DARK := Color("#244a24")
const FERN := Color("#3b6b30")
const FERN_LIGHT := Color("#5a8c40")
const LITTER_DARK := Color("#3a2e1f")
const LITTER := Color("#5a4630")
const LITTER_LIGHT := Color("#7c6040")
const LITTER_RED := Color("#6e3f26")
const FLOOR_DARK := Color("#1f2c1c")
const FLOOR := Color("#28361f")
const LILY_DARK := Color("#2f5a2c")
const LILY := Color("#4f7c3a")
const LILY_LIGHT := Color("#6c9846")
const LILY_FLOWER := Color("#e2d6b4")
const LILY_FLOWER_CORE := Color("#c9a24a")
const REED := Color("#5e6e34")
const REED_LIGHT := Color("#7e8a44")
const CATTAIL := Color("#4e3220")

const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

var mask := PackedByteArray()     # 1 = water
var din := PackedFloat32Array()   # inside: distance to the shore (px)
var dout := PackedFloat32Array()  # outside: distance to the water (px)
var img: Image
var center := Vector2(250, 165)

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_build_mask()
	din = _distance(1)
	dout = _distance(0)
	img = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	_paint_floor_and_water()
	_paint_stones()
	_paint_roots()
	_paint_ferns()
	_paint_reeds()
	_paint_lilies()
	_place_gnome()
	img.save_png(OUT_DIR.path_join("pond_section_1x.png"))
	var mask_img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_L8)
	for y in SIZE.y:
		for x in SIZE.x:
			mask_img.set_pixel(x, y, Color.WHITE if mask[y * SIZE.x + x] == 1 else Color.BLACK)
	mask_img.save_png(OUT_DIR.path_join("pond_section_mask.png"))
	print("Wrote ", ProjectSettings.globalize_path(OUT_DIR.path_join("pond_section_1x.png")))
	quit(0)

# --- noise ---------------------------------------------------------------------------------------
func _hash(x: int, y: int, salt := 0) -> float:
	var h := (x * 374761393 + y * 668265263 + (SEED + salt) * 2147483647) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0

func _value(p: Vector2, salt := 0) -> float:
	var i := Vector2i(floori(p.x), floori(p.y))
	var f := p - Vector2(i)
	var u := f * f * (Vector2(3, 3) - 2.0 * f)
	var a := _hash(i.x, i.y, salt)
	var b := _hash(i.x + 1, i.y, salt)
	var c := _hash(i.x, i.y + 1, salt)
	var d := _hash(i.x + 1, i.y + 1, salt)
	return lerpf(lerpf(a, b, u.x), lerpf(c, d, u.x), u.y)

func _fbm(p: Vector2, salt := 0) -> float:
	return 0.6 * _value(p, salt) + 0.3 * _value(p * 2.1, salt + 1) + 0.1 * _value(p * 4.3, salt + 2)

func _dither(x: int, y: int, amount: float) -> bool:
	return float(BAYER[y % 4][x % 4]) / 16.0 < amount

# --- mask and distances --------------------------------------------------------------------------
func _build_mask() -> void:
	mask.resize(SIZE.x * SIZE.y)
	for y in SIZE.y:
		for x in SIZE.x:
			var offset := Vector2(x, y) - center
			var angle := offset.angle()
			# An irregular lobed outline: radius varies with angle and low-frequency noise.
			var radius := 122.0 + 16.0 * sin(angle * 2.0 + 0.7) + 10.0 * sin(angle * 5.0 + 1.9) \
				+ 26.0 * (_fbm(Vector2(cos(angle), sin(angle)) * 2.2, 11) - 0.5)
			var squash := Vector2(offset.x, offset.y * 1.45)
			mask[y * SIZE.x + x] = 1 if squash.length() < radius else 0

func _distance(target: int) -> PackedFloat32Array:
	# Chamfer distance (1, 1.414) from every pixel with mask == target to the nearest other pixel.
	var d := PackedFloat32Array()
	d.resize(SIZE.x * SIZE.y)
	var big := 1e6
	for i in d.size():
		d[i] = big if mask[i] == target else 0.0
	for y in SIZE.y:
		for x in SIZE.x:
			var i := y * SIZE.x + x
			if d[i] == 0.0:
				continue
			if x > 0: d[i] = minf(d[i], d[i - 1] + 1.0)
			if y > 0: d[i] = minf(d[i], d[i - SIZE.x] + 1.0)
			if x > 0 and y > 0: d[i] = minf(d[i], d[i - SIZE.x - 1] + 1.414)
			if x < SIZE.x - 1 and y > 0: d[i] = minf(d[i], d[i - SIZE.x + 1] + 1.414)
	for y in range(SIZE.y - 1, -1, -1):
		for x in range(SIZE.x - 1, -1, -1):
			var i := y * SIZE.x + x
			if d[i] == 0.0:
				continue
			if x < SIZE.x - 1: d[i] = minf(d[i], d[i + 1] + 1.0)
			if y < SIZE.y - 1: d[i] = minf(d[i], d[i + SIZE.x] + 1.0)
			if x < SIZE.x - 1 and y < SIZE.y - 1: d[i] = minf(d[i], d[i + SIZE.x + 1] + 1.414)
			if x > 0 and y < SIZE.y - 1: d[i] = minf(d[i], d[i + SIZE.x - 1] + 1.414)
	return d

# Which stretch of shore a point belongs to, by angle around the pond: roots (north and west),
# fern-and-stone (east), leaf litter meeting the water (south).
func _stretch(p: Vector2) -> String:
	var a := fposmod(rad_to_deg((p - center).angle()) + 18.0 * (_value(p * 0.02, 5) - 0.5), 360.0)
	if a >= 300.0 or a < 20.0:
		return "stones"
	if a >= 20.0 and a < 150.0:
		return "litter"
	return "roots"

# --- painting ------------------------------------------------------------------------------------
func _paint_floor_and_water() -> void:
	for y in SIZE.y:
		for x in SIZE.x:
			var i := y * SIZE.x + x
			var p := Vector2(x, y)
			if mask[i] == 1:
				img.set_pixel(x, y, _water_color(x, y, din[i]))
			else:
				img.set_pixel(x, y, _ground_color(x, y, dout[i], _stretch(p)))

func _water_color(x: int, y: int, depth: float) -> Color:
	var n := _fbm(Vector2(x, y) * 0.035, 3)
	var d := depth + 8.0 * (n - 0.5)
	var color: Color
	if d < 3.0:
		color = SHALLOW_BED if _dither(x, y, 0.55 + 0.3 * (n - 0.5)) else SHALLOW
	elif d < 9.0:
		color = SHALLOW if _dither(x, y, clampf((9.0 - d) / 6.0, 0.0, 1.0)) else MID_2
	elif d < 20.0:
		color = MID_2 if _dither(x, y, clampf((20.0 - d) / 11.0, 0.0, 1.0)) else MID
	elif d < 38.0:
		color = MID if _dither(x, y, clampf((38.0 - d) / 18.0, 0.0, 1.0)) else DEEP_2
	else:
		color = DEEP_2 if _dither(x, y, clampf((52.0 - d) / 14.0, 0.0, 1.0)) else DEEP
	# Sparse horizontal ripples, 2 to 4 px, never in the shallows.
	if d > 7.0:
		var streak := _value(Vector2(x * 0.18, y * 1.0), 21)
		if streak > 0.955 and _hash(x / 4, y, 22) > 0.6:
			color = GLINT if streak > 0.985 else GLINT_SOFT
	return color

func _ground_color(x: int, y: int, distance: float, stretch: String) -> Color:
	var n := _fbm(Vector2(x, y) * 0.05, 7)
	var speck := _hash(x, y, 8)
	if distance < 1.5:
		return WET_EDGE if stretch != "litter" else LITTER_DARK
	match stretch:
		"roots":
			if distance < 4.0:
				return MUD if speck > 0.25 else WET_EDGE
			if distance < 13.0 + 5.0 * n:
				var light := _fbm(Vector2(x, y) * 0.12, 9)
				if light > 0.62 and speck > 0.4:
					return MOSS_TIP if speck > 0.92 else MOSS_LIGHT
				return MOSS if light > 0.4 else MOSS_DARK
		"stones":
			if distance < 3.0:
				return MUD
			if distance < 9.0 + 4.0 * n:
				return MOSS_DARK if speck > 0.3 else MUD
		"litter":
			if distance < 4.0 + 3.0 * n:
				return LITTER_DARK if speck > 0.55 else LITTER
	return _forest_floor(x, y, n, speck)

func _forest_floor(x: int, y: int, _n: float, speck: float) -> Color:
	# Dark soil with soft moss patches and drifts of leaf litter, no grass. Patches are small and
	# their edges dithered so nothing reads as a blob.
	var litter := _fbm(Vector2(x, y) * 0.06, 31) + 0.08 * (_hash(x, y, 34) - 0.5)
	var moss := _fbm(Vector2(x, y) * 0.07, 35) + 0.08 * (_hash(x, y, 36) - 0.5)
	if litter > 0.6:
		if speck > 0.96:
			return LITTER_RED if _hash(x, y, 33) > 0.55 else LITTER_LIGHT
		return LITTER if speck > 0.7 else LITTER_DARK
	if litter > 0.54 and _dither(x, y, (litter - 0.54) / 0.06):
		return LITTER_DARK
	if moss > 0.6:
		if speck > 0.97:
			return MOSS_LIGHT
		return MOSS if speck > 0.72 or moss > 0.7 else MOSS_DARK
	if moss > 0.53 and _dither(x, y, (moss - 0.53) / 0.07):
		return MOSS_DARK
	return FLOOR if speck > 0.6 else FLOOR_DARK

func _put(x: int, y: int, color: Color) -> void:
	if x >= 0 and y >= 0 and x < SIZE.x and y < SIZE.y:
		img.set_pixel(x, y, color)

func _is_water(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < SIZE.x and y < SIZE.y and mask[y * SIZE.x + x] == 1

# Shore points of one stretch, sampled along the outline, each with the outward normal.
func _shore_points(stretch: String, step: int) -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	for degrees in range(0, 360, step):
		var direction := Vector2.from_angle(deg_to_rad(float(degrees)))
		var p := center
		while _is_water(roundi(p.x), roundi(p.y)):
			p += direction
		if p.x < 4 or p.y < 4 or p.x > SIZE.x - 5 or p.y > SIZE.y - 5:
			continue
		if _stretch(p) == stretch:
			points.append({"pos": p, "out": direction})
	return points

func _paint_stones() -> void:
	var index := 0
	for point: Dictionary in _shore_points("stones", 7):
		index += 1
		var p: Vector2 = point.pos + point.out * (2.0 + 6.0 * _hash(index, 1, 40)) - point.out * 3.0
		var r := Vector2(4.0 + 4.0 * _hash(index, 2, 41), 3.0 + 2.5 * _hash(index, 3, 42))
		_stone(p, r)
		if _hash(index, 4, 43) > 0.5:
			_stone(p + point.out * (r.x + 3.0) + point.out.orthogonal() * 4.0, r * 0.6)

func _stone(p: Vector2, r: Vector2) -> void:
	for y in range(floori(p.y - r.y) - 1, ceili(p.y + r.y) + 2):
		for x in range(floori(p.x - r.x) - 1, ceili(p.x + r.x) + 2):
			var q := Vector2((x - p.x) / r.x, (y - p.y) / r.y)
			var d := q.length()
			if d > 1.0:
				# A 1 px dark waterline or shadow under the stone.
				if d < 1.18 and y > p.y:
					_put(x, y, WET_EDGE if not _is_water(x, y) else DEEP)
				continue
			var light := -q.x * 0.5 - q.y * 0.8  # light from the upper left
			var color := STONE
			if light > 0.35:
				color = STONE_LIGHT
			elif light < -0.35 or d > 0.85:
				color = STONE_DARK
			if q.y < -0.3 and _hash(x, y, 44) > 0.55:
				color = MOSS_LIGHT if _hash(x, y, 45) > 0.5 else MOSS  # moss cap
			_put(x, y, color)

func _paint_roots() -> void:
	var index := 0
	for point: Dictionary in _shore_points("roots", 9):
		index += 1
		if _hash(index, 1, 50) < 0.2:
			continue
		var out: Vector2 = point.out
		# Roots come in from the forest at a slant, run along the bank and dip into the water.
		var slant := out.orthogonal() * (1.0 if _hash(index, 7, 58) > 0.5 else -1.0)
		var start: Vector2 = point.pos + out * (14.0 + 10.0 * _hash(index, 2, 51)) + slant * (18.0 + 8.0 * _hash(index, 8, 59))
		var end: Vector2 = point.pos - out * (2.0 + 3.0 * _hash(index, 3, 52)) - slant * 4.0
		var bend: Vector2 = point.pos + out * (5.0 + 3.0 * _hash(index, 4, 53)) + slant * 7.0
		var width := 3.0 + 2.5 * _hash(index, 5, 54)
		_root(start, bend, end, width)
		if _hash(index, 6, 55) > 0.55:  # a thinner side root
			var mid := start.lerp(end, 0.35) + bend * 0.5
			_root(mid, mid - out * 6.0 + out.orthogonal() * 8.0, mid - out * 12.0 + out.orthogonal() * 12.0, width * 0.6)

func _root(a: Vector2, b: Vector2, c: Vector2, width: float) -> void:
	var steps := 48
	for s in steps + 1:
		var t := float(s) / steps
		var p := a.lerp(b, t).lerp(b.lerp(c, t), t)
		var w := lerpf(width, maxf(0.8, width * 0.45), t)
		for y in range(floori(p.y - w) - 1, ceili(p.y + w) + 2):
			for x in range(floori(p.x - w) - 1, ceili(p.x + w) + 2):
				var dy := float(y) - p.y
				var dx := float(x) - p.x
				var d := sqrt(dx * dx + dy * dy)
				if d > w + 0.9:
					continue
				if d > w:
					if not _is_water(x, y):
						_put(x, y, ROOT_DARK)  # 1 px outline on land only
					continue
				var color := ROOT
				if dy < -w * 0.05:
					color = ROOT_LIGHT
				elif dy > w * 0.55:
					color = ROOT_DARK
				if dy < -w * 0.3 and t < 0.8 and _hash(x, y, 56) > 0.45:
					color = MOSS_LIGHT if _hash(x, y, 57) > 0.6 else MOSS  # moss on the root's back
				if _is_water(x, y) and dy > 0.0:
					color = ROOT_DARK  # the wet underside where it dips in
				_put(x, y, color)

func _paint_ferns() -> void:
	var index := 0
	for stretch: String in ["stones", "roots"]:
		for point: Dictionary in _shore_points(stretch, 11):
			index += 1
			if _hash(index, 1, 60) < 0.35:
				continue
			var base: Vector2 = point.pos + point.out * (10.0 + 8.0 * _hash(index, 2, 61))
			_fern(base, 5 + roundi(4.0 * _hash(index, 3, 62)), index)

func _fern(base: Vector2, size: int, salt: int) -> void:
	# A small clump of fronds: each frond a curved spine with alternating leaflets.
	for frond in 5:
		var angle := deg_to_rad(-150.0 + frond * 30.0 + 12.0 * (_hash(salt, frond, 63) - 0.5))
		var direction := Vector2.from_angle(angle)
		var length := size + 2 * (frond % 2)
		for s in length:
			var p := base + direction * s + Vector2(0, 0.08 * s * s)
			var color := FERN_LIGHT if s < length / 2 else FERN
			_put(roundi(p.x), roundi(p.y), color)
			if s % 2 == 1 and s < length - 1:
				var side := direction.orthogonal() * (1.0 + (1.0 if s < length - 3 else 0.0))
				_put(roundi(p.x + side.x), roundi(p.y + side.y), FERN)
				_put(roundi(p.x - side.x), roundi(p.y - side.y), FERN_DARK)

func _paint_reeds() -> void:
	var index := 0
	for stretch: String in ["litter", "stones"]:
		for point: Dictionary in _shore_points(stretch, 4):
			index += 1
			if _hash(index, 1, 70) < (0.45 if stretch == "litter" else 0.75):
				continue
			var base: Vector2 = point.pos - point.out * (1.0 + 3.0 * _hash(index, 2, 71))
			for stalk in 3:
				var x := roundi(base.x) + stalk * 2 - 2
				var height := 7 + roundi(6.0 * _hash(index, stalk, 72))
				var lean := 1 if _hash(index, stalk, 73) > 0.5 else -1
				for h in height:
					var px := x + (lean if h > height * 0.7 else 0)
					_put(px, roundi(base.y) - h, REED_LIGHT if h > height / 2 else REED)
				if stalk == 1 and _hash(index, 9, 74) > 0.4:
					for h in 3:
						_put(x, roundi(base.y) - height + h, CATTAIL)
				_put(x, roundi(base.y) + 1, GLINT_SOFT if _is_water(x, roundi(base.y) + 1) else WET_EDGE)

func _paint_lilies() -> void:
	var placed: Array[Vector2] = []
	for attempt in 900:
		var p := Vector2(_hash(attempt, 1, 80) * SIZE.x, _hash(attempt, 2, 81) * SIZE.y)
		var i := int(p.y) * SIZE.x + int(p.x)
		if mask[i] == 0 or din[i] < 5.0 or din[i] > 34.0:
			continue
		# Lilies gather in the calm south-west, by the leaf litter and roots.
		if _value(p * 0.025, 82) < 0.55:
			continue
		var crowded := false
		for other in placed:
			if other.distance_to(p) < 8.0:
				crowded = true
		if crowded:
			continue
		placed.append(p)
		_lily(p, 3.0 + 3.0 * _hash(attempt, 3, 83), attempt)

func _lily(p: Vector2, r: float, salt: int) -> void:
	var notch := _hash(salt, 4, 84) * TAU
	for y in range(floori(p.y - r * 0.65) - 1, ceili(p.y + r * 0.65) + 2):
		for x in range(floori(p.x - r) - 1, ceili(p.x + r) + 2):
			var q := Vector2((x - p.x) / r, (y - p.y) / (r * 0.62))
			if q.length() > 1.0:
				continue
			if absf(angle_difference(q.angle(), notch)) < 0.35 and q.length() > 0.2:
				continue  # the notch
			var color := LILY
			if q.y < -0.35:
				color = LILY_LIGHT
			elif q.y > 0.45 or q.length() > 0.85:
				color = LILY_DARK
			_put(x, y, color)
	if _hash(salt, 5, 85) > 0.82:
		_put(roundi(p.x), roundi(p.y) - 1, LILY_FLOWER)
		_put(roundi(p.x) - 1, roundi(p.y), LILY_FLOWER)
		_put(roundi(p.x) + 1, roundi(p.y), LILY_FLOWER)
		_put(roundi(p.x), roundi(p.y), LILY_FLOWER_CORE)

func _place_gnome() -> void:
	# One 32x32 frame of a villager sheet at 1x, standing on the litter shore, for scale.
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://art/villagers/hazel_underhill.png"))
	if sheet == null:
		return
	sheet.convert(Image.FORMAT_RGBA8)
	var frame := sheet.get_region(Rect2i(32, 0, 32, 32))
	var spot := Vector2i(214, 292)
	for point: Dictionary in _shore_points("litter", 3):
		var p: Vector2 = point.pos + point.out * 6.0
		if absf(p.x - center.x + 30.0) < 20.0:
			spot = Vector2i(p)
			break
	img.blend_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), spot - Vector2i(16, 30))
