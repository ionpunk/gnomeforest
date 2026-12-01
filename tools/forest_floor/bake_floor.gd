extends SceneTree

# Bakes the forest floor for the whole map (Kevin 2026-11-30: "Forest floor everywhere", from the
# approved prototype render_floor_section.gd). The code-drawn base (soil, moss and leaf-litter drifts)
# plus scattered decals from art/ground/floor_decals/<kind>/ (code-drawn leaves, moss, needles and
# pebbles by draw_decals.py, generated twigs). Grass stays where Kevin kept it (the pasture, Dewmeadow
# and the Flower Opening) and Rocky Ridge keeps its stony ground: the floor is transparent there, with
# a dithered edge. 1 px = 1 world px; nothing is scaled.
#
# Run: godot --headless --path . -s tools/forest_floor/bake_floor.gd
# Output: art/ground/forest_floor.png (WORLD_BOUNDS size), then `godot --headless --path . --import`.

const TERRAIN := preload("res://scripts/glade_terrain.gd")
const OUT_PATH := "res://art/ground/forest_floor.png"
const DECAL_DIR := "res://art/ground/floor_decals"
const SEED := 11
const EDGE := 10.0  # px of dithered fade into a kept area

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
# Decals per 480 x 320 px, as in the prototype section.
const DECAL_COUNTS := {"leaves": 26, "moss": 18, "needles": 22, "pebbles": 10, "twig": 8}

var img: Image
var origin: Vector2i
var kept: Array[Rect2] = []

static func kept_areas() -> Array[Rect2]:
	var areas: Array[Rect2] = []
	for rect: Rect2i in [TERRAIN.PASTURE_RECT, TERRAIN.DEWMEADOW_BOUNDS, Rect2i(4, 9, 12, 7), TERRAIN.ROCKY_RIDGE_BOUNDS]:
		areas.append(Rect2(Vector2(rect.position * TERRAIN.TILE_SIZE), Vector2(rect.size * TERRAIN.TILE_SIZE)))
	return areas

func _initialize() -> void:
	var bounds: Rect2 = TERRAIN.WORLD_BOUNDS
	origin = Vector2i(bounds.position)
	var size := Vector2i(bounds.size)
	kept = kept_areas()
	img = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var wx := x + origin.x
			var wy := y + origin.y
			var fade := _kept_fade(Vector2(wx, wy))
			if fade >= 1.0 or (fade > 0.0 and _dither(wx & 3, wy & 3, fade)):
				continue
			img.set_pixel(x, y, _ground(wx, wy))
	_scatter()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_PATH.get_base_dir()))
	img.save_png(OUT_PATH)
	print("Wrote ", ProjectSettings.globalize_path(OUT_PATH), " ", size)
	quit(0)

# 0 on the floor, rising to 1 EDGE px inside a kept area. The boundary wanders up to WOBBLE px either
# side of the area's rectangle (slow noise), so grass and stone meet the floor in an organic line.
const WOBBLE := 22.0

func _kept_fade(p: Vector2) -> float:
	var best := 0.0
	var wobble := WOBBLE * (2.0 * _fbm(p * 0.035, 51) - 1.0)
	for area in kept:
		# Signed distance into the rectangle (negative outside).
		var dx := minf(p.x - area.position.x, area.end.x - p.x)
		var dy := minf(p.y - area.position.y, area.end.y - p.y)
		var inside := minf(dx, dy) if dx >= 0.0 and dy >= 0.0 else -Vector2(maxf(-dx, 0.0), maxf(-dy, 0.0)).length()
		best = maxf(best, clampf((inside + wobble) / EDGE, 0.0, 1.0))
	return best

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

# Same base as the approved prototype section.
func _ground(x: int, y: int) -> Color:
	var p := Vector2(x, y)
	var speck := _hash(x, y, 8)
	var moss := _fbm(p * 0.022, 35) + 0.1 * (_value(p * 0.2, 36) - 0.5)
	var litter := _fbm(p * 0.03, 31) + 0.1 * (_value(p * 0.25, 34) - 0.5)
	if moss > 0.64:
		if speck > 0.93:
			return MOSS_LIGHT
		return MOSS if moss > 0.7 and speck > 0.35 else MOSS_DARK
	if moss > 0.59 and _dither(posmod(x, 4), posmod(y, 4), (moss - 0.59) / 0.05):
		return MOSS_DARK
	if litter > 0.63:
		if speck > 0.95:
			return LITTER_RED if _hash(x, y, 33) > 0.5 else LITTER_LIGHT
		return LITTER if speck > 0.75 else LITTER_DARK
	if litter > 0.58 and _dither(posmod(x, 4), posmod(y, 4), (litter - 0.58) / 0.05):
		return LITTER_DARK
	var warm := _value(p * 0.012, 40)
	if speck > 0.993:
		return NEEDLE
	if warm > 0.62:
		return SOIL_WARM if speck > 0.4 else SOIL
	return SOIL if speck > 0.55 else SOIL_DARK

func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var area_scale := float(img.get_width() * img.get_height()) / (480.0 * 320.0)
	for kind: String in DECAL_COUNTS:
		var dir_path := DECAL_DIR.path_join(kind)
		var directory := DirAccess.open(dir_path)
		if directory == null:
			continue
		var decals: Array[Image] = []
		for file_name in directory.get_files():
			if file_name.ends_with(".png"):
				var decal := Image.load_from_file(ProjectSettings.globalize_path(dir_path.path_join(file_name)))
				if decal != null:
					decal.convert(Image.FORMAT_RGBA8)
					decals.append(decal)
		if decals.is_empty():
			continue
		for n in int(round(float(DECAL_COUNTS[kind]) * area_scale)):
			var decal: Image = decals[rng.randi() % decals.size()]
			if rng.randf() < 0.5:
				decal = decal.duplicate()
				decal.flip_x()
			var at := Vector2i(rng.randi_range(-8, img.get_width() - 8), rng.randi_range(-8, img.get_height() - 8))
			var centre := Vector2(at + origin) + Vector2(decal.get_size()) * 0.5
			if _kept_fade(centre) > 0.0 or _kept_fade(centre + Vector2(12, 12)) > 0.0 or _kept_fade(centre - Vector2(12, 12)) > 0.0:
				continue
			img.blend_rect(decal, Rect2i(Vector2i.ZERO, decal.get_size()), at)
