class_name HomesteadGardens
extends RefCounted

# One small garden per homestead, sized to the household (resources/homestead_gardens.json: bed cells in
# village tiles and the tend spot beside them). Each garden is a GardenLifecycle with that many beds.
# The villagers tend and harvest their own garden through the world's validated actions; Himp's
# original garden stays a separate system until he is removed.

const PATH := "res://resources/homestead_gardens.json"
const TILE := 32
const MAX_STATE_VERSION := 1

# Homestead key -> its garden entry:
#   {"door": landmark id, "beds": Array[Vector2i], "tend": Vector2 (pixels), "lifecycle": GardenLifecycle,
#    "tendings": int}
var gardens: Dictionary = {}

func _init() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		return
	for key: String in parsed:
		var raw: Dictionary = parsed[key]
		var cells: Array[Vector2i] = []
		for cell: Variant in raw.get("beds", []):
			cells.append(Vector2i(int(cell[0]), int(cell[1])))
		var tend_cell: Array = raw.get("tend", [0, 0])
		gardens[key] = {
			"door": str(raw.get("door", "")),
			"beds": cells,
			"tend": Vector2(int(tend_cell[0]), int(tend_cell[1])) * TILE + Vector2.ONE * (TILE * 0.5),
			"lifecycle": GardenLifecycle.new(cells.size()),
			"tendings": 0,
		}

func keys() -> Array:
	return gardens.keys()

func has(key: String) -> bool:
	return gardens.has(key)

# The garden key for a household whose door landmark is `door` ("ashbark_door" -> "ashbark"), or "".
func key_for_door(door: String) -> String:
	for key: String in gardens:
		if str(gardens[key].door) == door:
			return key
	return ""

func lifecycle(key: String) -> GardenLifecycle:
	return gardens[key].lifecycle if gardens.has(key) else null

func tend_spot(key: String) -> Vector2:
	return gardens[key].tend if gardens.has(key) else Vector2.ZERO

func bed_cells(key: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if gardens.has(key):
		out.assign(gardens[key].beds)
	return out

func ready_count(key: String) -> int:
	var count := 0
	if gardens.has(key):
		for stage: int in lifecycle(key).growth_stages():
			if stage >= GardenLifecycle.MAX_GROWTH_STAGE:
				count += 1
	return count

func has_empty_bed(key: String) -> bool:
	return gardens.has(key) and lifecycle(key).growth_stages().has(0)

func capture_state() -> Dictionary:
	var out := {"version": MAX_STATE_VERSION, "gardens": {}}
	for key: String in gardens:
		out.gardens[key] = {"lifecycle": lifecycle(key).capture_state(), "tendings": int(gardens[key].tendings)}
	return out

# Absent or malformed saved data leaves every garden empty (older saves have no homestead gardens).
func restore_state(raw: Variant) -> void:
	for key: String in gardens:
		gardens[key].lifecycle.reset()
		gardens[key].tendings = 0
	if not raw is Dictionary or not (raw as Dictionary).get("gardens") is Dictionary:
		return
	if int((raw as Dictionary).get("version", 0)) > MAX_STATE_VERSION:
		return
	var saved: Dictionary = raw.gardens
	for key: String in gardens:
		var entry: Variant = saved.get(key)
		if not entry is Dictionary:
			continue
		lifecycle(key).restore_state((entry as Dictionary).get("lifecycle"))
		var tendings: Variant = (entry as Dictionary).get("tendings", 0)
		gardens[key].tendings = maxi(0, int(tendings)) if tendings is int or tendings is float else 0
