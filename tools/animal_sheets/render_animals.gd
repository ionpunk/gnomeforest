extends SceneTree
# Animal walk-sheet renderer (C1, preset "k" is the default): lever-driven primitive 3D animals, 3 gait frames, 4 directions.
# Usually run through tools/animal_sheets/animal_sheets.py. Direct: godot --path <repo> -s res://tools/animal_sheets/render_animals.gd -- cfg=<abs json> out=<abs dir> [only=fox]
# cfg JSON = {"name": "...", "levers": {...}}  (see LEVERS below). Writes <out>/<name>_<animal>.png: 3x4 grid of `cell` px cells on a cyan key.
# Animals: fox cat wolf hedgehog rabbit frog owl, and the pond fish (kind "fish": tapered segment body, C-bend swim, forked tail, dorsal and pectoral fins; down/up are head-on and tail-on).
# Rows: down (faces camera), left, right, up. Cols: 3 gait frames (game plays 0,1,2,1).

const KEY := Color(0.0, 1.0, 1.0)

# LEVERS (defaults) -------------------------------------------------------------
var L := {
	"cell": 128,            # render cell px; final sprite is 32 px so factor = cell/32
	"pitch": 24.0,          # camera pitch degrees (0 = pure side, 90 = top down)
	"outline_px": 1.0,      # inverted-hull outline width, in final 32px pixels (0 = none)
	"outline": "fixed",     # "tint" = darkened base colour, "fixed" = outline_col
	"outline_dark": 0.62,   # how much the tint darkens (0..1)
	"bands": [1.0, 0.82, 0.62],   # 3-band toon levels, used only when nbands < 3
	"thresh": [0.45, -0.05],      # toon band cut points
	"light": [-0.5, 0.7, 0.55],
	"px_scale": 1.0,        # global multiplier of the per-animal target size
	"eye": 1.8,             # eye size multiplier
	"detail": 1.0,          # 1 = markings (stripes, spots, masks), 0 = plain
	"slim": 1.0,            # body width multiplier for quadrupeds
	"amp": 1.0,             # leg swing multiplier
	"bob": 1.0,             # body bob multiplier
	"margin_bottom": 2.5,   # px of empty space under the feet in the 32 px cell
	"sat": 1.0,             # colour saturation applied to the animal palette (renderer side)
	"nbands": 6,            # 0-2 = 3-band toon above; N>=3 = N-level ramp with hue-shifted shadow/light
	"light_space": "view", # "view" lights every row the same way relative to the screen
	"shade_mul": 0.55, "hi_mul": 1.12,
	"shade_tint": [0.82, 0.74, 1.0], "light_tint": [1.0, 0.97, 0.9],
	"rim": 1.0,             # rim-light strength (0 = off)
	"noise": 0.12, "noise_freq": 26.0,   # fur-like value jitter in model space
	"outline_col": [0.2, 0.1, 0.15],  # purple-maroon, measured from the humanoid sheets
	"hind": 1.0,            # hind haunch size multiplier for hoppers
}

# per-animal target size in final px (largest side-view dimension) -- the "equivalent size" lever
const PX := {"fox": 30.0, "cat": 27.0, "wolf": 30.0, "hedgehog": 22.0, "rabbit": 24.0, "frog": 21.0, "owl": 24.0, "fish": 24.0,
	"sheep": 28.0, "cow": 31.0}

var animals := {}
var vp: SubViewport
var cam: Camera3D
var cell := 128
var root3d: Node3D
var cur_cfg: Dictionary


func _init_animals() -> void:
	animals = {
		"fox": {"kind": "quad", "body": Vector3(0.2, 0.2, 0.48), "leg": 0.36, "leg_r": 0.052, "leg_x": 0.115, "leg_z": 0.29, "head": 0.17,
			"snout": 0.11, "ears": "point", "ear": 0.2, "tail": "bush", "tail_len": 0.55, "tail_r": 0.1, "gait": "trot", "cheek": true, "sock": true,
			"c": Color(0.82, 0.42, 0.16), "belly": Color(0.96, 0.9, 0.8), "paw": Color(0.2, 0.12, 0.09), "tip": Color(0.97, 0.94, 0.88),
			"inner": Color(0.15, 0.1, 0.08), "nose": Color(0.07, 0.05, 0.05), "eye": Color(0.07, 0.05, 0.04)},
		"cat": {"kind": "quad", "body": Vector3(0.18, 0.17, 0.4), "leg": 0.3, "leg_r": 0.046, "leg_x": 0.1, "leg_z": 0.25, "head": 0.16,
			"snout": 0.05, "ears": "point", "ear": 0.13, "tail": "cat", "tail_len": 0.62, "tail_r": 0.052, "gait": "trot", "stripes": true,
			"c": Color(0.55, 0.55, 0.6), "belly": Color(0.86, 0.84, 0.82), "paw": Color(0.92, 0.9, 0.86), "tip": Color(0.3, 0.3, 0.36),
			"inner": Color(0.9, 0.6, 0.62), "nose": Color(0.85, 0.5, 0.52), "eye": Color(0.12, 0.45, 0.2)},
		"wolf": {"kind": "quad", "body": Vector3(0.22, 0.23, 0.52), "leg": 0.42, "leg_r": 0.058, "leg_x": 0.13, "leg_z": 0.31, "head": 0.2,
			"snout": 0.15, "ears": "point", "ear": 0.17, "tail": "bush", "tail_len": 0.5, "tail_r": 0.085, "gait": "trot", "cheek": true, "saddle": true,
			"c": Color(0.5, 0.5, 0.49), "belly": Color(0.86, 0.84, 0.78), "paw": Color(0.34, 0.34, 0.34), "tip": Color(0.2, 0.2, 0.22),
			"inner": Color(0.3, 0.29, 0.29), "nose": Color(0.05, 0.05, 0.05), "eye": Color(0.95, 0.75, 0.1), "mask": Color(0.2, 0.2, 0.21), "saddle_c": Color(0.36, 0.36, 0.37), "face": Color(0.6, 0.6, 0.58), "eye_k": 1.7},
		"hedgehog": {"kind": "quad", "body": Vector3(0.25, 0.2, 0.32), "leg": 0.1, "leg_r": 0.045, "leg_x": 0.12, "leg_z": 0.15, "head": 0.13,
			"snout": 0.1, "ears": "round", "ear": 0.045, "tail": "none", "gait": "trot", "spines": true,
			"c": Color(0.4, 0.28, 0.2), "belly": Color(0.92, 0.84, 0.7), "paw": Color(0.8, 0.66, 0.52), "tip": Color(0.86, 0.74, 0.55),
			"inner": Color(0.7, 0.5, 0.45), "nose": Color(0.06, 0.04, 0.04), "eye": Color(0.05, 0.04, 0.04)},
		"rabbit": {"kind": "quad", "body": Vector3(0.19, 0.2, 0.32), "leg": 0.17, "leg_r": 0.05, "leg_x": 0.11, "leg_z": 0.18, "head": 0.15,
			"snout": 0.05, "ears": "long", "ear": 0.24, "tail": "ball", "tail_r": 0.085, "hind_big": true, "gait": "hop",
			"c": Color(0.74, 0.66, 0.54), "belly": Color(0.95, 0.92, 0.86), "paw": Color(0.93, 0.9, 0.84), "tip": Color(0.98, 0.96, 0.93),
			"inner": Color(0.9, 0.62, 0.62), "nose": Color(0.85, 0.5, 0.5), "eye": Color(0.07, 0.05, 0.05)},
		"frog": {"kind": "quad", "haunch": 0.55, "body": Vector3(0.2, 0.15, 0.25), "leg": 0.13, "leg_r": 0.05, "leg_x": 0.15, "leg_z": 0.16, "head": 0.15,
			"snout": 0.0, "ears": "eyes", "ear": 0.07, "tail": "none", "hind_big": true, "wide_head": true, "gait": "hop", "spots": true,
			"c": Color(0.33, 0.6, 0.26), "belly": Color(0.85, 0.9, 0.62), "paw": Color(0.28, 0.5, 0.22), "tip": Color(0.15, 0.32, 0.14),
			"inner": Color(0.9, 0.7, 0.15), "nose": Color(0.1, 0.25, 0.1), "eye": Color(0.06, 0.05, 0.04)},
		# Pasture animals (Kevin 2026-11-30): a woolly sheep and a black-and-white cow.
		"sheep": {"kind": "quad", "body": Vector3(0.26, 0.24, 0.42), "leg": 0.26, "leg_r": 0.04, "leg_x": 0.13, "leg_z": 0.25, "head": 0.14,
			"snout": 0.07, "ears": "side", "ear": 0.09, "tail": "ball", "tail_r": 0.07, "gait": "trot", "fleece": true,
			"c": Color(0.9, 0.88, 0.8), "belly": Color(0.82, 0.8, 0.72), "paw": Color(0.2, 0.18, 0.17), "tip": Color(0.95, 0.93, 0.86),
			"inner": Color(0.6, 0.45, 0.42), "nose": Color(0.12, 0.1, 0.1), "eye": Color(0.05, 0.04, 0.04), "face": Color(0.22, 0.2, 0.19)},
		"cow": {"kind": "quad", "body": Vector3(0.3, 0.3, 0.6), "leg": 0.36, "leg_r": 0.07, "leg_x": 0.17, "leg_z": 0.36, "head": 0.19,
			"snout": 0.12, "ears": "side", "ear": 0.1, "tail": "cat", "tail_len": 0.5, "tail_r": 0.03, "gait": "trot", "patches": true, "horns": true,
			"c": Color(0.95, 0.93, 0.88), "belly": Color(0.93, 0.85, 0.82), "paw": Color(0.25, 0.22, 0.2), "tip": Color(0.16, 0.14, 0.14),
			"inner": Color(0.85, 0.6, 0.6), "nose": Color(0.85, 0.62, 0.6), "eye": Color(0.05, 0.04, 0.04)},
		"owl": {"kind": "owl", "gait": "flap",
			"c": Color(0.6, 0.43, 0.26), "belly": Color(0.93, 0.85, 0.68), "paw": Color(0.85, 0.62, 0.2), "tip": Color(0.36, 0.25, 0.16),
			"inner": Color(0.97, 0.92, 0.8), "nose": Color(0.9, 0.65, 0.15), "eye": Color(0.95, 0.65, 0.08)},
		"fish": {"kind": "fish", "gait": "swim",
			"c": Color(0.12, 0.36, 0.34), "belly": Color(0.66, 0.75, 0.6), "paw": Color(0.86, 0.46, 0.16), "tip": Color(0.07, 0.22, 0.24),
			"inner": Color(0.95, 0.78, 0.35), "nose": Color(0.07, 0.2, 0.2), "eye": Color(0.04, 0.04, 0.04)},
	}


# --- materials ---------------------------------------------------------------

func _toon_code() -> String:
	var b: Array = L["bands"]
	var t: Array = L["thresh"]
	var ld: Array = L["light"]
	var n := int(L["nbands"])
	if n < 3:
		var nrm := "normalize(wn)" if L["light_space"] == "world" else "normalize(NORMAL)"
		return "shader_type spatial;
render_mode unshaded;
uniform vec4 base : source_color = vec4(0.8,0.5,0.3,1.0);
varying vec3 wn;
void vertex(){ wn = (MODEL_NORMAL_MATRIX * NORMAL); }
void fragment(){ vec3 n = %s; float d = dot(n, normalize(vec3(%f,%f,%f))); float l = d>%f ? %f : (d>%f ? %f : %f); ALBEDO = base.rgb*l; }
" % [nrm, ld[0], ld[1], ld[2], t[0], b[0], t[1], b[1], b[2]]
	var st: Array = L["shade_tint"]
	var lt: Array = L["light_tint"]
	var nrm2 := "normalize(wn)" if L["light_space"] == "world" else "normalize(NORMAL)"
	var code := "shader_type spatial;
render_mode unshaded;
uniform vec4 base : source_color = vec4(0.8,0.5,0.3,1.0);
varying vec3 wn;
varying vec3 lp;
void vertex(){ wn = (MODEL_NORMAL_MATRIX * NORMAL); lp = VERTEX; }
"
	code += "void fragment(){ vec3 n = %s; float d = dot(n, normalize(vec3(%f,%f,%f)));
" % [nrm2, ld[0], ld[1], ld[2]]
	code += " float t = clamp(d*0.5+0.5, 0.0, 1.0); float lvl = min(floor(t*%f), %f)/%f;
" % [float(n), float(n - 1), float(n - 1)]
	code += " vec3 sh = base.rgb*%f*vec3(%f,%f,%f); vec3 hi = min(base.rgb*%f*vec3(%f,%f,%f), vec3(1.0));
" % [L["shade_mul"], st[0], st[1], st[2], L["hi_mul"], lt[0], lt[1], lt[2]]
	code += " vec3 c = mix(sh, hi, lvl);
"
	code += " float rim = pow(1.0 - clamp(normalize(NORMAL).z, 0.0, 1.0), 2.5); if (rim*%f > 0.5) c = mix(c, min(c*1.35+0.05, vec3(1.0)), 0.7);
" % float(L["rim"])
	code += " float h = fract(sin(dot(floor(lp*%f), vec3(12.9898,78.233,37.719)))*43758.5453); c *= 1.0 + (h-0.5)*%f;
" % [float(L["noise_freq"]), float(L["noise"])]
	code += " ALBEDO = clamp(c, 0.0, 1.0); }
"
	return code


const OUTLINE := "shader_type spatial;\nrender_mode unshaded, cull_front, skip_vertex_transform;\nuniform float width = 0.05;\nuniform vec4 col : source_color = vec4(0.16,0.1,0.07,1.0);\nvoid vertex(){ vec3 vn = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL); VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX,1.0)).xyz + vn*width; }\nvoid fragment(){ ALBEDO = col.rgb; }\n"

var toon_sh: Shader
var out_sh: Shader
var out_width := 0.05


func _sat(c: Color) -> Color:
	var s: float = L["sat"]
	if s == 1.0:
		return c
	var g := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	return Color(clampf(g + (c.r - g) * s, 0, 1), clampf(g + (c.g - g) * s, 0, 1), clampf(g + (c.b - g) * s, 0, 1))


func _mat(col: Color) -> Material:
	col = _sat(col)
	var m := ShaderMaterial.new()
	m.shader = toon_sh
	m.set_shader_parameter("base", col)
	if float(L["outline_px"]) > 0.0:
		var o := ShaderMaterial.new()
		o.shader = out_sh
		o.set_shader_parameter("width", out_width)
		var ocl: Array = L["outline_col"]
		var oc := Color(ocl[0], ocl[1], ocl[2])
		if L["outline"] == "tint":
			var d: float = L["outline_dark"]
			oc = Color(col.r * (1.0 - d), col.g * (1.0 - d), col.b * (1.0 - d))
		o.set_shader_parameter("col", oc)
		m.next_pass = o
	return m


func _part(parent: Node3D, mesh: Mesh, col: Color, pos: Vector3, scl := Vector3.ONE, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(col)
	mi.position = pos
	mi.scale = scl
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _sphere() -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 20
	s.rings = 10
	return s


func _cone() -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 8
	return c


func _ell(parent: Node3D, col: Color, pos: Vector3, r: Vector3, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	return _part(parent, _sphere(), col, pos, r, rot_deg)


func _surf(r: Vector3, az_deg: float, el_deg: float) -> Vector3:
	# point on an ellipsoid with radii r; az 0 = straight ahead (+z), positive = toward +x; el up
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	return r * Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))


func _chain(parent: Node3D, cfg: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3, r0: float, r1: float, bulge: float, n: int, tip_from: float, tip_col: Color, ring_col = null) -> void:
	# tail as a chain of spheres along a quadratic Bezier; bulge adds mid thickness (bush)
	for i in n:
		var t := float(i) / float(n - 1)
		var p := p0 * (1 - t) * (1 - t) + p1 * 2 * (1 - t) * t + p2 * t * t
		var r := lerpf(r0, r1, t) * (1.0 + bulge * sin(PI * t))
		var col: Color = tip_col if t >= tip_from else cfg["c"]
		if ring_col != null and t < tip_from and i % 3 == 2:
			col = ring_col
		_ell(parent, col, p, Vector3(r, r, r))


# --- builders ---------------------------------------------------------------

func build_quad(cfg: Dictionary) -> Node3D:
	var a := Node3D.new()
	var body: Vector3 = cfg["body"]
	body.x *= float(L["slim"])
	var leg_len: float = cfg["leg"]
	var hip_y: float = leg_len + body.y * 0.55
	var rig := Node3D.new()
	rig.name = "rig"
	rig.position = Vector3(0, hip_y, 0)
	a.add_child(rig)
	a.set_meta("hip_y", hip_y)
	var detail: bool = float(L["detail"]) > 0.5
	# body: chest + mid + hips so the silhouette tapers instead of a sausage
	var bl := body.z
	_ell(rig, cfg["c"], Vector3.ZERO, Vector3(body.x * 0.9, body.y * 0.9, bl * 0.75))
	_ell(rig, cfg["c"], Vector3(0, body.y * 0.04, bl * 0.5), Vector3(body.x, body.y * 1.04, bl * 0.5))
	_ell(rig, cfg["c"], Vector3(0, 0, -bl * 0.52), Vector3(body.x * 0.95, body.y * 0.98, bl * 0.46))
	_ell(rig, cfg["belly"], Vector3(0, -body.y * 0.42, bl * 0.1), Vector3(body.x * 0.62, body.y * 0.55, bl * 0.8))
	if cfg.get("hind_big", false):  # haunches
		for sx in [-1, 1]:
			_ell(rig, cfg["c"], Vector3(sx * body.x * 0.8, -body.y * 0.1, -bl * 0.5), Vector3(0.12, 0.16, 0.19) * float(cfg.get("haunch", 1.0)) * float(L["hind"]))
	if detail and cfg.get("saddle", false):  # darker saddle along the back
		_ell(rig, cfg["saddle_c"], Vector3(0, body.y * 0.6, -bl * 0.05), Vector3(body.x * 0.7, body.y * 0.5, bl * 0.58))
	if detail and cfg.get("stripes", false):
		for k in 4:
			_ell(rig, cfg["tip"], Vector3(0, body.y * 0.78, -bl * 0.62 + k * bl * 0.42), Vector3(body.x * 0.97, body.y * 0.3, bl * 0.07))
	if cfg.get("fleece", false):  # woolly puffs over the back and sides
		for k in 34:
			var t := float(k) / 34.0
			var ang := t * TAU * 5.0
			var zz := -bl * 0.85 + t * bl * 1.7
			var p2 := Vector3(cos(ang) * body.x * 0.92, body.y * (0.25 + 0.6 * abs(sin(ang * 0.5))), zz)
			_ell(rig, cfg["tip"] if k % 3 == 0 else cfg["c"], p2, Vector3(0.09, 0.09, 0.09))
	if detail and cfg.get("patches", false):  # black patches on a white coat
		for pc in [Vector3(0.18, 0.12, 0.2), Vector3(-0.2, 0.05, -0.15), Vector3(0.12, 0.2, -0.35), Vector3(-0.1, 0.22, 0.32), Vector3(0.2, -0.02, -0.4)]:
			_ell(rig, cfg["tip"], pc, Vector3(0.13, 0.12, 0.15))
	if detail and cfg.get("spots", false):
		for sp in [Vector3(0.08, 0.1, 0.05), Vector3(-0.1, 0.09, -0.08), Vector3(0.1, 0.07, -0.15), Vector3(-0.06, 0.11, 0.14)]:
			_ell(rig, cfg["tip"], sp, Vector3(0.05, 0.03, 0.05))
	# head
	var hr: float = cfg["head"]
	var hw := 1.3 if cfg.get("wide_head", false) else 1.0
	var hh := 0.8 if cfg.get("wide_head", false) else 1.0
	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0, body.y * 0.5, bl * 0.9)
	rig.add_child(head)
	var hs := Vector3(hr * hw, hr * hh, hr * 1.02)
	_ell(head, cfg.get("face", cfg["c"]), Vector3.ZERO, hs)
	var er: float = hr * 0.16 * float(L["eye"]) * float(cfg.get("eye_k", 1.0))
	if float(cfg["snout"]) > 0.0:
		var sn: float = cfg["snout"]
		var zc := hr * 0.6 + sn * 0.5
		_ell(head, cfg["belly"], Vector3(0, -hr * 0.22, zc), Vector3(hr * 0.52, hr * 0.4, sn))
		_ell(head, cfg["nose"], Vector3(0, -hr * 0.12, hr * 0.6 + sn * 1.45), Vector3(hr * 0.17, hr * 0.15, hr * 0.14))
	else:
		_ell(head, cfg["belly"], Vector3(0, -hr * 0.45 * hh, hr * 0.45), Vector3(hr * 0.9 * hw, hr * 0.3, hr * 0.5))
	if detail and cfg.get("cheek", false):
		for sx in [-1, 1]:
			_ell(head, cfg["belly"], Vector3(sx * hr * 0.62, -hr * 0.25, hr * 0.38), Vector3(hr * 0.34, hr * 0.38, hr * 0.38))
	var ear_kind: String = cfg["ears"]
	for sx in [-1, 1]:
		match ear_kind:
			"point":
				var e: float = cfg["ear"]
				_part(head, _cone(), cfg["c"], Vector3(sx * hr * 0.62, hr * 0.92, -hr * 0.1), Vector3(e * 0.5, e, e * 0.32), Vector3(0, 0, -sx * 8))
				if detail:
					_part(head, _cone(), cfg["inner"], Vector3(sx * hr * 0.62, hr * 0.88, -hr * 0.02), Vector3(e * 0.28, e * 0.7, e * 0.2), Vector3(0, 0, -sx * 8))
			"long":
				var e2: float = cfg["ear"]
				_ell(head, cfg["c"], Vector3(sx * hr * 0.42, hr * 0.95 + e2 * 0.6, -hr * 0.2), Vector3(0.05, e2, 0.03), Vector3(0, 0, -sx * 9))
				if detail:
					_ell(head, cfg["inner"], Vector3(sx * hr * 0.42, hr * 0.95 + e2 * 0.58, -hr * 0.16), Vector3(0.028, e2 * 0.8, 0.02), Vector3(0, 0, -sx * 9))
			"round":
				_ell(head, cfg["c"], Vector3(sx * hr * 0.62, hr * 0.7, -hr * 0.05), Vector3(cfg["ear"], cfg["ear"], cfg["ear"] * 0.6))
			"side":  # ears sticking out sideways (sheep, cow)
				var es: float = cfg["ear"]
				_ell(head, cfg.get("face", cfg["c"]), Vector3(sx * (hr + es * 0.6), hr * 0.35, -hr * 0.1), Vector3(es, es * 0.45, es * 0.6), Vector3(0, 0, sx * 20))
				if cfg.get("horns", false):
					_part(head, _cone(), Color(0.85, 0.8, 0.66), Vector3(sx * hr * 0.55, hr * 0.95, -hr * 0.05), Vector3(0.03, 0.08, 0.03), Vector3(0, 0, -sx * 25))
			"eyes":
				var ep := Vector3(sx * hr * 0.66, hr * 0.62, hr * 0.12)
				_ell(head, cfg["c"], ep, Vector3(cfg["ear"], cfg["ear"], cfg["ear"]))
				_ell(head, cfg["inner"], ep + Vector3(0, 0.005, cfg["ear"] * 0.55), Vector3(cfg["ear"] * 0.7, cfg["ear"] * 0.75, cfg["ear"] * 0.5))
				_ell(head, cfg["eye"], ep + Vector3(0, 0.005, cfg["ear"] * 0.85), Vector3(cfg["ear"] * 0.32, cfg["ear"] * 0.55, cfg["ear"] * 0.3))
		if ear_kind != "eyes":
			var ep2 := _surf(hs, sx * 40.0, 14.0) * 0.97
			if detail and cfg.has("mask"):
				_ell(head, cfg["mask"], ep2 * 0.98, Vector3(er * 1.6, er * 1.4, er * 1.0))
			_ell(head, cfg["eye"], ep2, Vector3(er, er * 1.15, er * 0.8))
	if cfg.get("wide_head", false):  # mouth line
		_ell(head, cfg["tip"], Vector3(0, -hr * 0.18, hr * 0.92), Vector3(hr * 0.75, 0.012, hr * 0.12))
	# hedgehog spines: evenly spread cones over the back dome
	if cfg.get("spines", false):
		var n := 90
		for i in n:
			var y := 0.98 - float(i) / float(n) * 1.15
			var rad := sqrt(maxf(0.0, 1.0 - y * y))
			var th := float(i) * 2.399963
			var u := Vector3(cos(th) * rad, y, sin(th) * rad)
			if u.y < -0.05:
				continue
			if u.z > 0.35 and u.y < 0.78:
				continue  # keep the face clear
			var p: Vector3 = Vector3(body.x, body.y * 1.05, body.z * 0.95) * u * 0.92
			var sp := _part(rig, _cone(), cfg["tip"] if (i % 3 == 1 and detail) else cfg["c"], p, Vector3(0.058, 0.2, 0.058))
			var nrm: Vector3 = (u * Vector3(1.0 / body.x, 1.0 / (body.y * 1.05), 1.0 / body.z)).normalized()
			sp.quaternion = Quaternion(Vector3.UP, nrm)
			sp.position = p + nrm * 0.085
	# tail
	var tail := Node3D.new()
	tail.name = "tail"
	tail.position = Vector3(0, body.y * 0.15, -bl * 0.95)
	rig.add_child(tail)
	match cfg["tail"]:
		"bush":
			var tl: float = cfg["tail_len"]
			_chain(tail, cfg, Vector3(0, 0, 0), Vector3(0, tl * 0.1, -tl * 0.55), Vector3(0, tl * 0.1, -tl), cfg["tail_r"] * 0.7, cfg["tail_r"] * 0.55, 0.55, 8, 0.72, cfg["tip"])
		"cat":
			var tc: float = cfg["tail_len"]
			_chain(tail, cfg, Vector3(0, 0, 0), Vector3(0, tc * 0.15, -tc * 0.5), Vector3(0, tc * 0.62, -tc * 0.62), cfg["tail_r"], cfg["tail_r"] * 0.9, 0.0, 9, 0.85, cfg["tip"], cfg["tip"] if detail else null)
		"ball":
			_ell(tail, cfg["tip"], Vector3(0, 0.0, -cfg["tail_r"] * 0.8), Vector3(cfg["tail_r"], cfg["tail_r"], cfg["tail_r"]))
	# legs
	var pivot_y := -body.y * 0.45
	var leg_h: float = hip_y + pivot_y
	var names := ["fl", "fr", "hl", "hr"]
	for i in 4:
		var front := i < 2
		var sx: float = -1.0 if (i % 2 == 0) else 1.0
		var piv := Node3D.new()
		piv.name = names[i]
		piv.position = Vector3(sx * cfg["leg_x"] * float(L["slim"]), pivot_y, cfg["leg_z"] if front else -cfg["leg_z"])
		rig.add_child(piv)
		var r: float = cfg["leg_r"] * ((1.5 if cfg["kind"] == "quad" and cfg["tail"] != "none" else 1.25) if (not front and cfg.get("hind_big", false)) else 1.0)
		var leg := Node3D.new()
		leg.name = "leg"
		piv.add_child(leg)
		var cap := CapsuleMesh.new()
		cap.radius = r
		cap.height = maxf(leg_h, r * 2.1)
		cap.radial_segments = 8
		cap.rings = 3
		_part(leg, cap, cfg["c"], Vector3(0, -leg_h * 0.5, 0))
		if detail and cfg.get("sock", false):
			var sk := CapsuleMesh.new()
			sk.radius = r * 1.05
			sk.height = maxf(leg_h * 0.42, r * 2.2)
			sk.radial_segments = 8
			sk.rings = 3
			_part(leg, sk, cfg["paw"], Vector3(0, -leg_h + sk.height * 0.5, 0))
		_ell(leg, cfg["paw"], Vector3(0, -leg_h + r * 0.4, r * 0.6), Vector3(r * 1.15, r * 0.7, r * 1.7))
		piv.set_meta("leg_h", leg_h)
	return a


func build_owl(cfg: Dictionary) -> Node3D:
	var a := Node3D.new()
	var rig := Node3D.new()
	rig.name = "rig"
	rig.position = Vector3(0, 0.36, 0)
	a.add_child(rig)
	a.set_meta("hip_y", 0.36)
	var detail: bool = float(L["detail"]) > 0.5
	var er: float = 0.055 * float(L["eye"]) / 1.4 * 1.1
	_ell(rig, cfg["c"], Vector3.ZERO, Vector3(0.27, 0.36, 0.25))
	_ell(rig, cfg["belly"], Vector3(0, -0.03, 0.1), Vector3(0.2, 0.3, 0.17))
	if detail:
		for k in 9:
			var ang := float(k) * 2.4
			_ell(rig, cfg["tip"], Vector3(cos(ang) * 0.09, 0.12 - float(k) * 0.045, 0.26 - float(k) * 0.005), Vector3(0.022, 0.03, 0.015))
	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0, 0.37, 0.02)
	rig.add_child(head)
	_ell(head, cfg["c"], Vector3.ZERO, Vector3(0.26, 0.21, 0.23))
	for sx in [-1, 1]:
		_ell(head, cfg["inner"], Vector3(sx * 0.1, 0.0, 0.1), Vector3(0.115, 0.125, 0.12))  # facial disc
		_part(head, _cone(), cfg["c"], Vector3(sx * 0.15, 0.22, 0.0), Vector3(0.07, 0.14, 0.05), Vector3(0, 0, -sx * 12))
		_part(head, _cone(), cfg["tip"], Vector3(sx * 0.15, 0.2, 0.03), Vector3(0.035, 0.1, 0.03), Vector3(0, 0, -sx * 12))
		_ell(head, cfg["eye"], Vector3(sx * 0.095, 0.02, 0.19), Vector3(er * 1.15, er * 1.15, er * 0.6))
		_ell(head, Color(0.06, 0.05, 0.05), Vector3(sx * 0.095, 0.02, 0.215), Vector3(er * 0.55, er * 0.55, er * 0.4))
	_part(head, _cone(), cfg["nose"], Vector3(0, -0.04, 0.235), Vector3(0.04, 0.07, 0.04), Vector3(100, 0, 0))
	_ell(rig, cfg["tip"], Vector3(0, -0.3, -0.2), Vector3(0.15, 0.1, 0.22), Vector3(-25, 0, 0))
	for sx in [-1, 1]:
		var w := Node3D.new()
		w.name = "wing_l" if sx < 0 else "wing_r"
		w.position = Vector3(sx * 0.24, 0.12, -0.02)
		rig.add_child(w)
		_ell(w, cfg["c"], Vector3(sx * 0.2, 0, 0), Vector3(0.22, 0.05, 0.16))
		_ell(w, cfg["tip"], Vector3(sx * 0.3, 0, -0.02), Vector3(0.13, 0.05, 0.14))
		if detail:
			_ell(w, cfg["belly"], Vector3(sx * 0.18, 0.03, 0.02), Vector3(0.025, 0.03, 0.09))
	for sx in [-1, 1]:
		_ell(a, cfg["paw"], Vector3(sx * 0.1, 0.03, 0.06), Vector3(0.07, 0.04, 0.1))
		_part(a, CapsuleMesh.new(), cfg["paw"], Vector3(sx * 0.1, 0.1, 0.0), Vector3(0.05, 0.1, 0.05))
	return a

const FISH_RY := [0.07, 0.12, 0.15, 0.165, 0.16, 0.135, 0.105, 0.075, 0.05]  # body half-heights, head to tail


func build_fish(cfg: Dictionary) -> Node3D:
	# Pond fish: nine tapered segments head (+z) to tail, laterally flattened, plus forked tail, dorsal and pectoral fins.
	var a := Node3D.new()
	var rig := Node3D.new()
	rig.name = "rig"
	rig.position = Vector3(0, 0.18, 0)
	a.add_child(rig)
	a.set_meta("hip_y", 0.18)
	var detail: bool = float(L["detail"]) > 0.5
	for i in FISH_RY.size():
		var ry: float = FISH_RY[i]
		var rx := ry * 0.86
		var seg := Node3D.new()
		seg.name = "seg%d" % i
		seg.position = Vector3(0, 0, 0.36 - float(i) * 0.085)
		rig.add_child(seg)
		_ell(seg, cfg["c"], Vector3.ZERO, Vector3(rx, ry, 0.085))
		_ell(seg, cfg["belly"], Vector3(0, -ry * 0.5, 0.01), Vector3(rx * 0.97, ry * 0.62, 0.082))
		if detail and i in [3, 5]:  # a touch of orange along the flank
			_ell(seg, cfg["paw"], Vector3(0, ry * 0.05, 0), Vector3(rx * 1.02, ry * 0.1, 0.05))
	var head: Node3D = rig.get_node("seg1")
	var er: float = 0.03 * float(L["eye"]) / 1.8
	for sx in [-1, 1]:
		var ep := Vector3(sx * 0.082, 0.035, 0.06)
		_ell(head, cfg["inner"], ep, Vector3(er * 1.1, er * 1.1, er * 0.9))
		_ell(head, cfg["eye"], ep + Vector3(sx * er * 0.45, 0.004, er * 0.5), Vector3(er * 0.7, er * 0.75, er * 0.6))
	_ell(rig.get_node("seg0"), cfg["nose"], Vector3(0, -0.01, 0.07), Vector3(0.03, 0.025, 0.03))
	# dorsal fin (on the back, mid body) and a small second one
	var dorsal := Node3D.new()
	dorsal.name = "dorsal"
	dorsal.position = Vector3(0, 0.145, 0.04)
	rig.add_child(dorsal)
	_ell(dorsal, cfg["tip"], Vector3(0, 0.05, 0), Vector3(0.028, 0.07, 0.09), Vector3(-22, 0, 0))
	_ell(dorsal, cfg["paw"], Vector3(0, 0.095, -0.03), Vector3(0.024, 0.025, 0.05), Vector3(-30, 0, 0))
	# pectoral fins, low on the flanks
	for sx in [-1, 1]:
		var pf := Node3D.new()
		pf.name = "pec_l" if sx < 0 else "pec_r"
		pf.position = Vector3(sx * 0.1, -0.05, 0.17)
		rig.add_child(pf)
		_ell(pf, cfg["paw"], Vector3(sx * 0.04, 0, -0.04), Vector3(0.05, 0.02, 0.065), Vector3(0, sx * 25, 0))
	# forked tail
	var tail := Node3D.new()
	tail.name = "tail"
	tail.position = Vector3(0, 0, 0.36 - 8.0 * 0.085 - 0.03)
	rig.add_child(tail)
	_ell(tail, cfg["c"], Vector3(0, 0, -0.03), Vector3(0.035, 0.05, 0.05))
	_ell(tail, cfg["paw"], Vector3(0, 0.1, -0.075), Vector3(0.022, 0.095, 0.055), Vector3(42, 0, 0))
	_ell(tail, cfg["paw"], Vector3(0, -0.1, -0.075), Vector3(0.022, 0.095, 0.055), Vector3(-42, 0, 0))
	_ell(tail, cfg["paw"], Vector3(0, 0, -0.09), Vector3(0.02, 0.05, 0.045))
	return a



# --- poses ------------------------------------------------------------------

func pose(a: Node3D, cfg: Dictionary, col: int) -> void:
	var rig: Node3D = a.get_node("rig")
	var hip_y: float = a.get_meta("hip_y")
	var s := 1.0 if col == 0 else (0.0 if col == 1 else -1.0)
	rig.position = Vector3(0, hip_y, 0)
	rig.rotation = Vector3.ZERO
	if cfg["kind"] == "owl":
		var wl: Node3D = rig.get_node("wing_l")
		var wr: Node3D = rig.get_node("wing_r")
		# col 3 is the folded rest pose (wings hang along the body); the render loop uses it in place of column 1
		# when the "owl_fold" lever is set, so the idle owl is not holding its arms out
		var ang: float = [55.0, 0.0, -50.0, -82.0][col]
		wr.rotation_degrees = Vector3(0, 0, ang)
		wl.rotation_degrees = Vector3(0, 0, -ang)
		rig.position.y += [0.04, 0.1, -0.02, 0.1][col] * float(L["bob"])
		return
	if cfg["kind"] == "fish":
		# swim: the body bends into a C and the tail sweeps; columns are left, straight (idle), right
		var sw := s * float(L["amp"])
		for i in FISH_RY.size():
			var w := pow(float(i) / float(FISH_RY.size() - 1), 1.6)
			var seg: Node3D = rig.get_node("seg%d" % i)
			seg.position.x = -0.09 * w * sw
			seg.rotation_degrees = Vector3(0, -14.0 * w * sw, 0)
		var tl: Node3D = rig.get_node("tail")
		tl.position.x = -0.09 * sw
		tl.rotation_degrees = Vector3(0, -34.0 * sw, 0)
		rig.get_node("dorsal").position.x = -0.012 * sw
		rig.get_node("pec_l").rotation_degrees = Vector3(0, 0, 14.0 * sw)
		rig.get_node("pec_r").rotation_degrees = Vector3(0, 0, 14.0 * sw)
		rig.rotation_degrees = Vector3(0, 5.0 * sw, 0)
		return
	var names := ["fl", "fr", "hl", "hr"]
	if cfg["gait"] == "trot":
		var amp := (22.0 if cfg["leg"] > 0.2 else 30.0) * float(L["amp"])
		for i in 4:
			var piv: Node3D = rig.get_node(names[i])
			var pair := 1.0 if (i == 0 or i == 3) else -1.0
			var ang := amp * s * pair
			piv.rotation_degrees = Vector3(ang, 0, 0)
			var leg: Node3D = piv.get_node("leg")
			leg.scale = Vector3(1, 1.0 - 0.14 * maxf(0.0, -ang / maxf(amp, 0.001)), 1)
			leg.position = Vector3.ZERO
		rig.position.y += (0.025 * (1.0 if col == 1 else 0.0) - 0.01) * float(L["bob"])
		rig.rotation_degrees = Vector3(0, 4.0 * s, 3.0 * s)
		rig.get_node("tail").rotation_degrees = Vector3(0, 14.0 * s, 0)
		rig.get_node("head").rotation_degrees = Vector3(-2.0 * s, -4.0 * s, 0)
	else:  # hop: crouch, stretch in air, land
		var dy: float = [-0.05, 0.3, -0.08][col] * float(L["bob"])
		var pitch: float = [8.0, -22.0, 12.0][col]
		var front_rot: float = [18.0, -50.0, 28.0][col] * float(L["amp"])
		var hind_rot: float = [-35.0, 60.0, -45.0][col] * float(L["amp"])
		var lscale: float = [0.65, 1.1, 0.6][col]
		rig.position.y += dy
		rig.rotation_degrees = Vector3(pitch, 0, 0)
		for i in 4:
			var piv: Node3D = rig.get_node(names[i])
			piv.rotation_degrees = Vector3(front_rot if i < 2 else hind_rot, 0, 0)
			var leg: Node3D = piv.get_node("leg")
			leg.scale = Vector3(1, lscale, 1)
		rig.get_node("head").rotation_degrees = Vector3(-pitch * 0.5, 0, 0)


# --- fit + render -----------------------------------------------------------

func _meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)


func _extent(a: Node3D, right: Vector3, up: Vector3) -> Rect2:
	# world extents (x along cam right, y along cam up) relative to the ground origin, supports for sphere / box
	var ms: Array = []
	_meshes(a, ms)
	var xmin := 1e9
	var xmax := -1e9
	var ymin := 1e9
	var ymax := -1e9
	for mi in ms:
		var mesh: Mesh = mi.mesh
		var bb: AABB = mesh.get_aabb()
		var t: Transform3D = mi.global_transform
		var ctr: Vector3 = t * (bb.position + bb.size * 0.5)
		var h := bb.size * 0.5
		var is_sph := mesh is SphereMesh
		for axis in [right, up]:
			var d: Vector3 = axis
			var ext := 0.0
			if is_sph:
				var v := Vector3(t.basis.x.dot(d) * h.x, t.basis.y.dot(d) * h.y, t.basis.z.dot(d) * h.z)
				ext = v.length()
			else:
				ext = absf(t.basis.x.dot(d)) * h.x + absf(t.basis.y.dot(d)) * h.y + absf(t.basis.z.dot(d)) * h.z
			var c := ctr.dot(d)
			if d == right:
				xmin = minf(xmin, c - ext)
				xmax = maxf(xmax, c + ext)
			else:
				ymin = minf(ymin, c - ext)
				ymax = maxf(ymax, c + ext)
	return Rect2(Vector2(xmin, ymin), Vector2(xmax - xmin, ymax - ymin))


func _build(cfg: Dictionary) -> Node3D:
	match cfg["kind"]:
		"owl": return build_owl(cfg)
		"fish": return build_fish(cfg)
	return build_quad(cfg)


func _render_animal(name: String, out_dir: String, tag: String) -> void:
	var cfg: Dictionary = animals[name]
	cur_cfg = cfg
	var a: Node3D = _build(cfg)
	vp.add_child(a)
	var yaws := [0.0, -90.0, 90.0, 180.0]
	var pitch := deg_to_rad(float(L["pitch"]))
	var bm: float = float(L["margin_bottom"]) / 32.0
	var tf: float = PX[name] * float(L["px_scale"]) / 32.0
	# camera frame (orientation only); position is set per row below
	cam.look_at_from_position(Vector3(0, sin(pitch), cos(pitch)) * 6.0, Vector3.ZERO)
	var right := cam.global_transform.basis.x
	var up := cam.global_transform.basis.y
	var back := cam.global_transform.basis.z
	var origin_x := Vector3.ZERO.dot(right)
	var origin_y := Vector3.ZERO.dot(up)
	# measure every row/col
	var rects := []
	for row in 4:
		var rr := []
		for col in 3:
			a.rotation_degrees = Vector3(0, yaws[row], 0)
			pose(a, cfg, col)
			var r := _extent(a, right, up)
			rr.append(Rect2(r.position - Vector2(origin_x, origin_y), r.size))
		rects.append(rr)
	var walk_cols := [0, 2] if cfg["gait"] == "hop" else [0, 1, 2]
	var side_w := 0.0
	var side_h := 0.0
	for row in [1, 2]:
		for col in walk_cols:
			side_w = maxf(side_w, rects[row][col].size.x)
			side_h = maxf(side_h, rects[row][col].end.y)
	var s_size := maxf(side_w, side_h) / tf
	var s_fit := s_size
	for row in 4:
		for col in 3:
			var rc: Rect2 = rects[row][col]
			s_fit = maxf(s_fit, rc.end.y / (1.0 - bm - 0.01))
			s_fit = maxf(s_fit, rc.size.x / 0.99)
	var S := s_fit
	out_width = float(L["outline_px"]) * S / 32.0 * 0.5   # hull offset ~= half the line width each side... tuned so 1.0 ~ 1 px line
	print(name, " side_w=", snappedf(side_w, 0.001), " side_h=", snappedf(side_h, 0.001), " S=", snappedf(S, 0.001), " fit_by_size=", s_size >= s_fit - 1e-6)
	# rebuild materials with the real outline width
	a.queue_free()
	await process_frame
	a = _build(cfg)
	vp.add_child(a)
	var sheet := Image.create(cell * 3, cell * 4, false, Image.FORMAT_RGB8)
	for row in 4:
		# union x-centre of this row
		var xmin := 1e9
		var xmax := -1e9
		for col in 3:
			xmin = minf(xmin, rects[row][col].position.x)
			xmax = maxf(xmax, rects[row][col].end.x)
		var cx := (xmin + xmax) * 0.5
		if row == 0 or row == 3:
			cx = 0.0
		cam.size = S
		var pos := right * (origin_x + cx) + up * (origin_y + S * (0.5 - bm)) + back * 6.0
		cam.global_transform = Transform3D(Basis(right, up, back), pos)
		for col in 3:
			a.rotation_degrees = Vector3(0, yaws[row], 0)
			pose(a, cfg, 3 if (col == 1 and cfg["kind"] == "owl" and float(L.get("owl_fold", 0)) > 0.5) else col)
			await process_frame
			await RenderingServer.frame_post_draw
			await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(0, 0, cell, cell), Vector2i(col * cell, row * cell))
	var path := out_dir + "/" + tag + "_" + name + ".png"
	sheet.save_png(path)
	print("wrote ", path)
	a.queue_free()
	await process_frame


func _initialize() -> void:
	var cfg_path := ""
	var out_dir := ""
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("cfg="): cfg_path = arg.substr(4)
		elif arg.begins_with("out="): out_dir = arg.substr(4)
		elif arg.begins_with("only="): only = arg.substr(5)
	var tag := "v"
	if cfg_path != "":
		var j = JSON.parse_string(FileAccess.get_file_as_string(cfg_path))
		tag = j.get("name", "v")
		for k in j.get("levers", {}).keys():
			L[k] = j["levers"][k]
	DirAccess.make_dir_recursive_absolute(out_dir)
	cell = int(L["cell"])
	toon_sh = Shader.new(); toon_sh.code = _toon_code()
	out_sh = Shader.new(); out_sh.code = OUTLINE
	_init_animals()
	vp = SubViewport.new()
	vp.size = Vector2i(cell, cell)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_DISABLED
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = KEY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.5
	cam.near = 0.1
	cam.far = 30.0
	vp.add_child(cam)
	await process_frame
	for name in animals.keys():
		if only != "" and name != only:
			continue
		await _render_animal(name, out_dir, tag)
	quit()
