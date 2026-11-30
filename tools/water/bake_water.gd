extends SceneTree

# Bakes every body of water in scripts/glade_water.gd into art/water/:
#   water_mask.png      world-sized L8 mask, value = GladeWater.Kind * 64
#   water_frame_N.png   8 animation frames, each an atlas of 64 px chunks (water plus a soft wet bank)
#   water_chunks.json   chunk placement, Brook layer cells and the geometry hash
# Also writes 1x previews to .development/water/ and prints any trail cell the water would block.
#
# Run: godot --headless --path . -s tools/water/bake_water.gd
# Method: docs/knowledge/water-renderer.md. Palette from the pond prototype (deep forest, a step lighter).

const WATER := preload("res://scripts/glade_water.gd")
const POND := preload("res://scripts/glade_pond.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

const OUT_DIR := "res://art/water"
const PREVIEW_DIR := "res://.development/water"
const CHUNK := 64
const ATLAS_COLUMNS := 16
const SHORE := 6.0

const DEEP := Color("#1f4244")
const DEEP_2 := Color("#24494a")
const MID := Color("#2c5653")
const MID_2 := Color("#326058")
const SHALLOW := Color("#3d6656")
const SHALLOW_BED := Color("#4a6248")
const GLINT := Color("#6f9a86")
const GLINT_SOFT := Color("#4f7a6c")
const FOAM := Color("#a9c8b4")
const FOAM_SOFT := Color("#7fa894")
const WET_EDGE := Color("#232a1c")
const MUD := Color("#3a3524")
const MOSS_DARK := Color("#2f4a26")
const LITTER_DARK := Color("#3a2e1f")
const STONE_DARK := Color("#3e4139")
const STONE := Color("#5b5e52")
const STONE_LIGHT := Color("#7f816f")
const MOSS := Color("#3f6130")
const LILY_DARK := Color("#2f5a2c")
const LILY := Color("#4f7c3a")
const LILY_LIGHT := Color("#6c9846")
const LILY_FLOWER := Color("#e2d6b4")
const LILY_FLOWER_CORE := Color("#c9a24a")
const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

var origin := Vector2i.ZERO
var size := Vector2i.ZERO
var kind := PackedByteArray()
var flow := PackedFloat32Array()     # flow angle of the nearest centre-line sample
var nearest := PackedFloat32Array()  # distance to that sample
var din := PackedFloat32Array()
var dout := PackedFloat32Array()
var noise := PackedFloat32Array()
var overlay := {}                     # pixel index -> Color drawn in every frame (lilies, stones)

func _initialize() -> void:
	var started := Time.get_ticks_msec()
	origin = Vector2i(TERRAIN.WORLD_BOUNDS.position)
	size = Vector2i(TERRAIN.WORLD_BOUNDS.size)
	var count := size.x * size.y
	kind.resize(count)
	flow.resize(count)
	nearest.resize(count)
	nearest.fill(1e6)
	_rasterise_pond()
	for river: Dictionary in WATER.RIVERS:
		_stamp_river(river)
	print("mask %d ms" % (Time.get_ticks_msec() - started))
	din = _distance(true)
	dout = _distance(false)
	print("distances %d ms" % (Time.get_ticks_msec() - started))
	noise.resize(count)
	for i in count:
		if kind[i] != 0 or dout[i] <= SHORE:
			noise[i] = _fbm(Vector2(i % size.x, i / size.x) * 0.035, 3)
	_place_lilies()
	_place_ford_stones()
	_place_boulders()
	_write()
	_report_crossings()
	print("baked in %d ms" % (Time.get_ticks_msec() - started))
	quit(0)

# --- noise --------------------------------------------------------------------------------------
func _hash(x: int, y: int, salt := 0) -> float:
	var h := (x * 374761393 + y * 668265263 + (7 + salt) * 2147483647) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0

func _value(p: Vector2, salt := 0) -> float:
	var i := Vector2i(floori(p.x), floori(p.y))
	var f := p - Vector2(i)
	var u := f * f * (Vector2(3, 3) - 2.0 * f)
	return lerpf(lerpf(_hash(i.x, i.y, salt), _hash(i.x + 1, i.y, salt), u.x),
		lerpf(_hash(i.x, i.y + 1, salt), _hash(i.x + 1, i.y + 1, salt), u.x), u.y)

func _fbm(p: Vector2, salt := 0) -> float:
	return 0.6 * _value(p, salt) + 0.3 * _value(p * 2.1, salt + 1) + 0.1 * _value(p * 4.3, salt + 2)

func _dither(x: int, y: int, amount: float) -> bool:
	return float(BAYER[y % 4][x % 4]) / 16.0 < amount

# --- mask -----------------------------------------------------------------------------------------
func _rasterise_pond() -> void:
	var bounds := Rect2i(POND.WATER_BOUNDS)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			if POND.contains_water(Vector2(x, y) + Vector2(0.5, 0.5)):
				kind[(y - origin.y) * size.x + (x - origin.x)] = WATER.Kind.POND

func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

func _centre_line(points: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in points.size() - 1:
		var p0: Vector2 = points[maxi(i - 1, 0)] * WATER.TILE
		var p1: Vector2 = points[i] * WATER.TILE
		var p2: Vector2 = points[i + 1] * WATER.TILE
		var p3: Vector2 = points[mini(i + 2, points.size() - 1)] * WATER.TILE
		var steps := maxi(2, ceili(p1.distance_to(p2)))
		for s in steps:
			line.append(_catmull(p0, p1, p2, p3, float(s) / steps))
	line.append(points[-1] * WATER.TILE)
	return line

func _stamp_river(river: Dictionary) -> void:
	var line := _centre_line(river.points)
	var total := 0.0
	for i in range(1, line.size()):
		total += line[i].distance_to(line[i - 1])
	var arc := 0.0
	var salt := hash(river.id) % 997
	for i in line.size():
		if i > 0:
			arc += line[i].distance_to(line[i - 1])
		var tangent := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var base := lerpf(river.width[0], river.width[1], arc / maxf(total, 1.0)) * 0.5
		var swell := 1.0 + 0.14 * sin(arc * 0.011 + salt) + 0.06 * sin(arc * 0.029 + salt * 0.3)
		var left := base * swell * (1.0 + 0.3 * (_fbm(Vector2(arc * 0.018, 1.5), salt) - 0.5))
		var right := base * swell * (1.0 + 0.3 * (_fbm(Vector2(arc * 0.018, 7.5), salt + 5) - 0.5))
		var reach := ceili(maxf(left, right)) + 1
		var c := line[i]
		var angle := tangent.angle()
		for y in range(floori(c.y) - reach, ceili(c.y) + reach + 1):
			for x in range(floori(c.x) - reach, ceili(c.x) + reach + 1):
				var px := x - origin.x
				var py := y - origin.y
				if px < 0 or py < 0 or px >= size.x or py >= size.y:
					continue
				var offset := Vector2(x, y) + Vector2(0.5, 0.5) - c
				var d := offset.length()
				var radius := left if tangent.cross(offset) < 0.0 else right
				if d > radius:
					continue
				var index := py * size.x + px
				if d < nearest[index]:
					nearest[index] = d
					flow[index] = angle
				if kind[index] == WATER.Kind.LAND or (kind[index] != WATER.Kind.POND and river.kind > kind[index]):
					kind[index] = river.kind

func _distance(inside: bool) -> PackedFloat32Array:
	# Chamfer distance (1, 1.414): inside = distance from water to land, else from land to water.
	var d := PackedFloat32Array()
	var w := size.x
	d.resize(w * size.y)
	for i in d.size():
		var wet := kind[i] != 0
		d[i] = 1e6 if wet == inside else 0.0
	for y in size.y:
		for x in w:
			var i := y * w + x
			var v := d[i]
			if v == 0.0:
				continue
			if x > 0: v = minf(v, d[i - 1] + 1.0)
			if y > 0:
				v = minf(v, d[i - w] + 1.0)
				if x > 0: v = minf(v, d[i - w - 1] + 1.414)
				if x < w - 1: v = minf(v, d[i - w + 1] + 1.414)
			d[i] = v
	for y in range(size.y - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var v := d[i]
			if v == 0.0:
				continue
			if x < w - 1: v = minf(v, d[i + 1] + 1.0)
			if y < size.y - 1:
				v = minf(v, d[i + w] + 1.0)
				if x < w - 1: v = minf(v, d[i + w + 1] + 1.414)
				if x > 0: v = minf(v, d[i + w - 1] + 1.414)
			d[i] = v
	return d

# --- static details -------------------------------------------------------------------------------
func _place_lilies() -> void:
	var placed: Array[Vector2] = []
	var bounds := Rect2(POND.WATER_BOUNDS)
	for attempt in 1400:
		var p := bounds.position + Vector2(_hash(attempt, 1, 80) * bounds.size.x, _hash(attempt, 2, 81) * bounds.size.y)
		var i := (int(p.y) - origin.y) * size.x + (int(p.x) - origin.x)
		if kind[i] != WATER.Kind.POND or din[i] < 6.0 or din[i] > 30.0:
			continue
		if _value(p * 0.03, 82) < 0.62:
			continue
		var crowded := false
		for other in placed:
			if other.distance_to(p) < 11.0:
				crowded = true
		if crowded:
			continue
		placed.append(p)
		_lily(p, 3.0 + 2.5 * _hash(attempt, 3, 83), attempt)

func _lily(p: Vector2, r: float, salt: int) -> void:
	var notch := _hash(salt, 4, 84) * TAU
	for y in range(floori(p.y - r * 0.65) - 1, ceili(p.y + r * 0.65) + 2):
		for x in range(floori(p.x - r) - 1, ceili(p.x + r) + 2):
			var q := Vector2((x - p.x) / r, (y - p.y) / (r * 0.62))
			if q.length() > 1.0 or (absf(angle_difference(q.angle(), notch)) < 0.35 and q.length() > 0.2):
				continue
			var color := LILY
			if q.y < -0.35:
				color = LILY_LIGHT
			elif q.y > 0.45 or q.length() > 0.85:
				color = LILY_DARK
			_overlay(x, y, color)
	if _hash(salt, 5, 85) > 0.8:
		var c := Vector2i(roundi(p.x), roundi(p.y))
		for offset: Vector2i in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
			_overlay(c.x + offset.x, c.y + offset.y, LILY_FLOWER)
		_overlay(c.x, c.y, LILY_FLOWER_CORE)

func _overlay(x: int, y: int, color: Color) -> void:
	var px := x - origin.x
	var py := y - origin.y
	if px >= 0 and py >= 0 and px < size.x and py < size.y:
		overlay[py * size.x + px] = color

func _place_ford_stones() -> void:
	# Three or four flat stepping stones across the water, along the trail through the ford cell.
	for cell: Vector2i in WATER.FORDS:
		var centre := Vector2(cell) * WATER.TILE + Vector2(16, 16)
		var i := (int(centre.y) - origin.y) * size.x + (int(centre.x) - origin.x)
		var across := Vector2.from_angle(flow[i]).orthogonal()
		for step in range(-2, 3):
			var p := centre + across * step * 8.5 + Vector2(_hash(cell.x, step, 90) - 0.5, _hash(cell.y, step, 91) - 0.5) * 2.0
			var pi := (int(p.y) - origin.y) * size.x + (int(p.x) - origin.x)
			if kind[pi] == 0 and absi(step) == 2:
				continue
			_stone(p, Vector2(4.6 + 1.2 * _hash(cell.x, step, 92), 3.2 + 0.6 * _hash(cell.y, step, 93)))

func _place_boulders() -> void:
	# A few mossy boulders mid-stream in the rapids, each with a foam collar on its upstream side.
	for river: Dictionary in WATER.RIVERS:
		if river.kind != WATER.Kind.RAPIDS:
			continue
		var line := _centre_line(river.points)
		var next := 40
		for i in line.size():
			if i < next:
				continue
			next = i + 45 + int(40.0 * _hash(i, 1, 95))
			var tangent := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
			var p := line[i] + tangent.orthogonal() * 10.0 * (_hash(i, 2, 96) - 0.5) * 2.0
			var index := (int(p.y) - origin.y) * size.x + (int(p.x) - origin.x)
			if index < 0 or index >= kind.size() or kind[index] != WATER.Kind.RAPIDS or din[index] < 9.0:
				continue
			var r := Vector2(3.0 + 2.0 * _hash(i, 3, 97), 2.4 + 1.2 * _hash(i, 4, 98))
			for s in range(-4, 5):
				var collar := p - tangent * (r.x + 1.5) + tangent.orthogonal() * s * 1.2 + tangent * absf(s) * 0.5
				_overlay(roundi(collar.x), roundi(collar.y), FOAM if absi(s) < 3 else FOAM_SOFT)
			_stone(p, r)

func _stone(p: Vector2, r: Vector2) -> void:
	for y in range(floori(p.y - r.y) - 1, ceili(p.y + r.y) + 2):
		for x in range(floori(p.x - r.x) - 1, ceili(p.x + r.x) + 2):
			var q := Vector2((x + 0.5 - p.x) / r.x, (y + 0.5 - p.y) / r.y)
			var d := q.length()
			if d > 1.0:
				if d < 1.25 and y + 0.5 > p.y:
					_overlay(x, y, WET_EDGE)
				continue
			var light := -q.x * 0.5 - q.y * 0.8
			var color := STONE
			if light > 0.35:
				color = STONE_LIGHT
			elif light < -0.35 or d > 0.85:
				color = STONE_DARK
			if q.y < -0.4 and _hash(x, y, 44) > 0.7:
				color = MOSS
			_overlay(x, y, color)

# --- colour ---------------------------------------------------------------------------------------
func _pixel(i: int, frame: int) -> Color:
	if overlay.has(i):
		return overlay[i]
	var x := i % size.x
	var y := i / size.x
	var k := kind[i]
	if k == 0:
		return _shore(x, y, dout[i])
	var n := noise[i]
	var depth := din[i]
	if k != WATER.Kind.POND:
		depth *= 1.6
	var d := depth + 8.0 * (n - 0.5)
	var color: Color
	if k == WATER.Kind.RAPIDS:
		d = d * 0.8 + 1.0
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
	match k:
		WATER.Kind.POND:
			# A slow two-state shimmer: sparse ripple glints that shift a few pixels.
			if d > 7.0:
				var shift := 3 * ((frame / 4) % 2)
				var streak := _value(Vector2((x + shift) * 0.18, y), 21)
				if streak > 0.955 and _hash((x + shift) / 4, y, 22) > 0.6:
					color = GLINT if streak > 0.985 else GLINT_SOFT
		WATER.Kind.CALM:
			if din[i] > 1.5:
				var dash := _flow_dash(x, y, flow[i], 2 * ((frame / 2) % 4), 8.0, 2.0, 0.84)
				if dash > 0.0:
					color = GLINT_SOFT if dash < 0.95 else GLINT
		WATER.Kind.RAPIDS:
			var phase := 3 * (frame % 4)
			var dash := _flow_dash(x, y, flow[i], phase, 12.0, 4.0, 0.68)
			if dash > 0.0:
				color = FOAM if dash > 0.85 else FOAM_SOFT if dash > 0.5 else GLINT
			if din[i] < 2.5 and _hash(x, y, 30 + frame % 4) > 0.45:
				color = FOAM_SOFT if _hash(x, y, 40) > 0.5 else FOAM
	return color

# Downstream-moving dashes in lanes one pixel wide across the flow. Returns 0 for no dash, else the
# lane's brightness. period = steps * step so the cycle loops without a jump.
func _flow_dash(x: int, y: int, angle: float, shift: int, period: float, length: float, lanes: float) -> float:
	var along := Vector2.from_angle(angle)
	var p := Vector2(x, y)
	var lane := roundi(p.dot(along.orthogonal()))
	var lane_light := _hash(lane, 0, 61)
	if lane_light < lanes:
		return 0.0
	var u := p.dot(along) - shift + _hash(lane, 1, 62) * period
	if fposmod(u, period) >= length:
		return 0.0
	return (lane_light - lanes) / (1.0 - lanes)

func _shore(x: int, y: int, distance: float) -> Color:
	if distance > SHORE:
		return Color(0, 0, 0, 0)
	if distance < 1.5:
		return WET_EDGE
	var speck := _hash(x, y, 8)
	if distance < 3.5:
		return MUD if speck > 0.3 else WET_EDGE
	if not _dither(x, y, (SHORE - distance) / (SHORE - 3.0) * 0.85):
		return Color(0, 0, 0, 0)
	var patch := _value(Vector2(x, y) * 0.08, 9)
	if patch > 0.6:
		return MOSS_DARK
	return LITTER_DARK if patch < 0.35 else MUD

# --- output ---------------------------------------------------------------------------------------
func _write() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW_DIR))
	var mask_image := Image.create(size.x, size.y, false, Image.FORMAT_L8)
	for i in kind.size():
		if kind[i] != 0:
			mask_image.set_pixel(i % size.x, i / size.x, Color8(kind[i] * 64, kind[i] * 64, kind[i] * 64))
	mask_image.save_png(OUT_DIR.path_join("water_mask.png"))
	# Chunks with anything to draw.
	var chunks: Array = []
	for cy in range(0, size.y, CHUNK):
		for cx in range(0, size.x, CHUNK):
			if _chunk_has_art(cx, cy):
				chunks.append(Vector2i(cx, cy))
	var rows := ceili(float(chunks.size()) / ATLAS_COLUMNS)
	var atlas_size := Vector2i(ATLAS_COLUMNS * CHUNK, rows * CHUNK)
	var placements: Array = []
	for n in chunks.size():
		var c: Vector2i = chunks[n]
		placements.append([c.x + origin.x, c.y + origin.y, (n % ATLAS_COLUMNS) * CHUNK, (n / ATLAS_COLUMNS) * CHUNK, CHUNK])
	var preview := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	preview.fill(Color("#3f5a31"))
	for frame in WATER.FRAME_COUNT:
		var atlas := Image.create(atlas_size.x, atlas_size.y, false, Image.FORMAT_RGBA8)
		for n in chunks.size():
			var c: Vector2i = chunks[n]
			var a := Vector2i((n % ATLAS_COLUMNS) * CHUNK, (n / ATLAS_COLUMNS) * CHUNK)
			for y in CHUNK:
				for x in CHUNK:
					var px := c.x + x
					var py := c.y + y
					if px >= size.x or py >= size.y:
						continue
					var color := _pixel(py * size.x + px, frame)
					if color.a > 0.0:
						atlas.set_pixel(a.x + x, a.y + y, color)
						if frame == 0:
							preview.set_pixel(px, py, color)
		atlas.save_png(OUT_DIR.path_join("water_frame_%d.png" % frame))
	preview.save_png(PREVIEW_DIR.path_join("water_preview_frame0.png"))
	var index := {
		"note": "Baked by tools/water/bake_water.gd from scripts/glade_water.gd. Do not edit.",
		"origin": [origin.x, origin.y], "size": [size.x, size.y], "chunk": CHUNK,
		"frames": WATER.FRAME_COUNT, "fps": WATER.FPS, "geometry_hash": WATER.geometry_hash(),
		"chunks": placements, "brook_cells": _brook_cells(), "bank": _bank_spots(),
	}
	var file := FileAccess.open(OUT_DIR.path_join("water_chunks.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(index, "\t"))
	file.close()
	print("%d chunks, atlas %s" % [chunks.size(), atlas_size])

# Spots along the shore for the generated bank art (Kevin 2026-11-30: roots, stones, ferns, reeds as
# spritegen art over the code-drawn water). One spot per 34 px grid square at most, on dry land right
# at the water's edge, never on a trail, crossing or village prop. Each spot: [kind, x, y, water_side]
# where water_side is -1 when the water lies to the left (the art flips to face it), else 1.
func _bank_spots() -> Array:
	var blocked := {}
	for route: Array in TERRAIN.all_routes():
		for cell: Vector2i in route:
			blocked[cell] = true
	for cell: Vector2i in WATER.crossing_cells():
		blocked[cell] = true
	for placement: Dictionary in TERRAIN.VILLAGE.data().get("placements", []):
		for cell: Vector2i in TERRAIN.VILLAGE.footprint_cells(placement):
			blocked[cell] = true
	var spots: Array = []
	var step := 34
	for gy in range(0, size.y, step):
		for gx in range(0, size.x, step):
			var best := -1
			var best_d := 1e9
			for y in range(gy, mini(gy + step, size.y)):
				for x in range(gx, mini(gx + step, size.x)):
					var i := y * size.x + x
					if kind[i] != 0 or dout[i] < 1.0 or dout[i] > 1.5:
						continue
					var d := Vector2(x - gx - step / 2, y - gy - step / 2).length_squared()
					if d < best_d:
						best_d = d
						best = i
			if best < 0:
				continue
			var p := Vector2i(best % size.x, best / size.x)
			var world := p + origin
			if blocked.has(Vector2i(floori(world.x / 32.0), floori(world.y / 32.0))):
				continue
			var water_kind := _nearest_water_kind(p)
			var water_dir := _water_direction(p)
			var roll := _hash(world.x, world.y, 120)
			var kind_name := ""
			match water_kind:
				WATER.Kind.POND:
					kind_name = "roots" if roll < 0.3 else "tangle" if roll < 0.42 else "reeds" if roll < 0.66 						else "ferns" if roll < 0.82 else "stones"
				WATER.Kind.RAPIDS:
					kind_name = "stones" if roll < 0.45 else "ferns" if roll < 0.65 else "roots" if roll < 0.8 else ""
				_:
					kind_name = "" if roll < 0.45 else "reeds" if roll < 0.6 else "ferns" if roll < 0.75 						else "roots" if roll < 0.88 else "stones"
			if kind_name.is_empty():
				continue
			spots.append([kind_name, world.x, world.y, -1 if water_dir.x < 0.0 else 1, water_kind])
	# The pond first, then the rapids, then the calm streams: art runs out in that order, because
	# each sprite is used only once (Kevin 2026-11-30).
	var order := {WATER.Kind.POND: 0, WATER.Kind.RAPIDS: 1, WATER.Kind.CALM: 2}
	spots.sort_custom(func(a: Array, b: Array) -> bool:
		return order[a[4]] < order[b[4]] if a[4] != b[4] else (a[2] < b[2] if a[2] != b[2] else a[1] < b[1]))
	return spots

func _nearest_water_kind(p: Vector2i) -> int:
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := p + Vector2i(dx, dy)
				if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y and kind[q.y * size.x + q.x] != 0:
					return kind[q.y * size.x + q.x]
	return WATER.Kind.CALM

func _water_direction(p: Vector2i) -> Vector2:
	var sum := Vector2.ZERO
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var q := p + Vector2i(dx, dy)
			if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y and kind[q.y * size.x + q.x] != 0:
				sum += Vector2(dx, dy)
	return sum.normalized()

func _chunk_has_art(cx: int, cy: int) -> bool:
	for y in range(cy, mini(cy + CHUNK, size.y)):
		for x in range(cx, mini(cx + CHUNK, size.x)):
			var i := y * size.x + x
			if kind[i] != 0 or dout[i] <= SHORE:
				return true
	return false

func _brook_cells() -> Array:
	var crossings := WATER.crossing_cells()
	var cells: Array = []
	var bounds: Rect2i = TERRAIN.BOUNDS
	for cy in range(bounds.position.y, bounds.end.y):
		for cx in range(bounds.position.x, bounds.end.x):
			if crossings.has(Vector2i(cx, cy)):
				continue
			var wet := 0
			for sy in 8:
				for sx in 8:
					var i := (cy * 32 + sy * 4 + 2 - origin.y) * size.x + (cx * 32 + sx * 4 + 2 - origin.x)
					if kind[i] == WATER.Kind.CALM or kind[i] == WATER.Kind.RAPIDS:
						wet += 1
			if wet >= 16:
				cells.append([cx, cy])
	return cells

func _report_crossings() -> void:
	# Trail cells the walking grid would block (it samples every 8 px), other than the crossings.
	var allowed := WATER.crossing_cells()
	allowed[TERRAIN.BRIDGE_CELL] = true
	for placement: Dictionary in TERRAIN.VILLAGE.data().get("placements", []):
		if bool(TERRAIN.VILLAGE.data().sprites[placement.sprite].walkable):
			for cell: Vector2i in TERRAIN.VILLAGE.footprint_cells(placement):
				allowed[cell] = true
	var blocked := {}
	for route: Array in TERRAIN.all_routes():
		for cell: Vector2i in route:
			if allowed.has(cell):
				continue
			for sy in 4:
				for sx in 4:
					var i := (cell.y * 32 + sy * 8 - origin.y) * size.x + (cell.x * 32 + sx * 8 - origin.x)
					if i >= 0 and i < kind.size() and kind[i] != 0:
						blocked[cell] = true
	print("BLOCKED TRAIL CELLS: ", blocked.keys())
	var solid := {}
	for placement: Dictionary in TERRAIN.VILLAGE.data().get("placements", []):
		if not TERRAIN.VILLAGE.is_solid(placement):
			continue
		for cell: Vector2i in TERRAIN.VILLAGE.footprint_cells(placement):
			var i := (cell.y * 32 + 16 - origin.y) * size.x + (cell.x * 32 + 16 - origin.x)
			if kind[i] != 0:
				solid[cell] = placement.sprite
	print("SOLID PROPS IN WATER: ", solid)
