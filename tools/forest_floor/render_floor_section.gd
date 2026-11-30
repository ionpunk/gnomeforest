extends SceneTree

# Prototype for "Forest floor everywhere" (Kevin 2026-11-28): one 480 x 320 section at 1x of the ground
# that would replace the grass: a code-drawn base of dark soil with dithered moss and leaf-litter drifts,
# with generated decals (leaves, moss cushions, needles, pebbles, twigs) scattered over it. Mood per
# docs/concept/inspiration/deep_forest_pond.webp, a step lighter. Nothing in game uses it yet.
#
# Run: godot --headless --path . -s tools/forest_floor/render_floor_section.gd -- [decal_dir]
# decal_dir holds <kind>/*.png decals (leaves, moss, needles, pebbles, twig); missing kinds are skipped.
# Output: .development/forest-floor/floor_section_1x.png

const SIZE := Vector2i(480, 320)
const OUT_DIR := "res://.development/forest-floor"
const SEED := 11

const SOIL_DARK := Color("#232c1d")
const SOIL := Color("#2c3722")
const SOIL_WARM := Color("#363224")
const MOSS_DARK := Color("#34502a")
const MOSS := Color("#45672f")
const MOSS_LIGHT := Color("#62853f")
const LITTER_DARK := Color("#3e3121")
const LITTER := Color("#5e4a31")
const LITTER_LIGHT := Color("#7f6342")
const LITTER_RED := Color("#74432a")
const NEEDLE := Color("#6b5434")
const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
# How many of each decal kind per section, roughly.
const DECAL_COUNTS := {"leaves": 26, "moss": 18, "needles": 22, "pebbles": 10, "twig": 8}

var img: Image

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	img = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	for y in SIZE.y:
		for x in SIZE.x:
			img.set_pixel(x, y, _ground(x, y))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_scatter(args[0])
	_place_gnome()
	img.save_png(OUT_DIR.path_join("floor_section_1x.png"))
	print("Wrote ", ProjectSettings.globalize_path(OUT_DIR.path_join("floor_section_1x.png")))
	quit(0)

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

func _fbm(p: Vector2, salt := 0) -> float:
	return 0.55 * _value(p, salt) + 0.3 * _value(p * 2.3, salt + 1) + 0.15 * _value(p * 5.1, salt + 2)

func _dither(x: int, y: int, amount: float) -> bool:
	return float(BAYER[y % 4][x % 4]) / 16.0 < amount

# The base: soil with a slow warm/cool drift, moss where the moss field is high, leaf litter where the
# litter field is high. Patch edges are dithered over 0.06 of the field so nothing reads as a blob, and
# a fine speckle field breaks up flat areas.
func _ground(x: int, y: int) -> Color:
	var p := Vector2(x, y)
	var speck := _hash(x, y, 8)
	var moss := _fbm(p * 0.022, 35) + 0.1 * (_value(p * 0.2, 36) - 0.5)
	var litter := _fbm(p * 0.03, 31) + 0.1 * (_value(p * 0.25, 34) - 0.5)
	if moss > 0.64:
		if speck > 0.93:
			return MOSS_LIGHT
		return MOSS if moss > 0.7 and speck > 0.35 else MOSS_DARK
	if moss > 0.59 and _dither(x, y, (moss - 0.59) / 0.05):
		return MOSS_DARK
	if litter > 0.63:
		if speck > 0.95:
			return LITTER_RED if _hash(x, y, 33) > 0.5 else LITTER_LIGHT
		return LITTER if speck > 0.75 else LITTER_DARK
	if litter > 0.58 and _dither(x, y, (litter - 0.58) / 0.05):
		return LITTER_DARK
	var warm := _value(p * 0.012, 40)
	if speck > 0.993:
		return NEEDLE
	if warm > 0.62:
		return SOIL_WARM if speck > 0.4 else SOIL
	return SOIL if speck > 0.55 else SOIL_DARK

func _scatter(decal_dir: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for kind: String in DECAL_COUNTS:
		var dir_path := decal_dir.path_join(kind)
		var directory := DirAccess.open(dir_path)
		if directory == null:
			continue
		var decals: Array[Image] = []
		for file_name in directory.get_files():
			if file_name.ends_with(".png"):
				var decal := Image.load_from_file(dir_path.path_join(file_name))
				if decal != null:
					decal.convert(Image.FORMAT_RGBA8)
					decals.append(decal)
		if decals.is_empty():
			continue
		for n in int(DECAL_COUNTS[kind]):
			var decal: Image = decals[rng.randi() % decals.size()]
			if rng.randf() < 0.5:
				decal = decal.duplicate()
				decal.flip_x()
			var at := Vector2i(rng.randi_range(-8, SIZE.x - 8), rng.randi_range(-8, SIZE.y - 8))
			img.blend_rect(decal, Rect2i(Vector2i.ZERO, decal.get_size()), at)

func _place_gnome() -> void:
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://art/villagers/hazel_underhill.png"))
	if sheet == null:
		return
	sheet.convert(Image.FORMAT_RGBA8)
	var frame := sheet.get_region(Rect2i(32, 0, 32, 32))
	img.blend_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), Vector2i(220, 150))
