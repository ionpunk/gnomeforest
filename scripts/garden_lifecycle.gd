class_name GardenLifecycle
extends RefCounted

const BED_IDS: Array[String] = ["bed_0", "bed_1", "bed_2"]
const MAX_GROWTH_STAGE := 3
const ACTIONS := ["weed", "till", "plant", "water", "grow", "harvest"]
const CROP_IDS: Array[String] = ["carrot", "turnip", "winter_kale"]
# Winter stalls ordinary crops (Kevin 2026-11-30): nothing new is sown and carrots and turnips do not
# grow, except Marigold's hardy winter kale, which only she can sow. Anyone may tend kale once sown.
const WINTER_CROP := "winter_kale"
const WINTER_GROWER := "marigold"

var beds: Dictionary = {}
var bed_ids: Array[String] = []

# A garden has `bed_count` beds named bed_0, bed_1, ... (Himp's garden has three; homestead gardens are
# sized to the household).
func _init(bed_count := 3) -> void:
	for bed_index in bed_count:
		bed_ids.append("bed_%d" % bed_index)
	reset()

func reset() -> void:
	beds.clear()
	for bed_id: String in bed_ids:
		beds[bed_id] = _empty_bed()

func capture_state() -> Dictionary:
	return {"version": 1, "beds": beds.duplicate(true)}

func sync_growth_stages(growth_stages: Array[int]) -> void:
	var previous_beds := beds.duplicate(true)
	beds.clear()
	for bed_index in bed_ids.size():
		var stage := clampi(growth_stages[bed_index] if bed_index < growth_stages.size() else 0,
			0, MAX_GROWTH_STAGE)
		var previous: Dictionary = previous_beds.get(bed_ids[bed_index], {})
		var crop_id := str(previous.get("crop_id", ""))
		var state := "empty"
		if stage > 0 and not CROP_IDS.has(crop_id):
			crop_id = "carrot"
		if stage == 0:
			if str(previous.get("state", "")) == "seed_sorted" and CROP_IDS.has(crop_id):
				state = "seed_sorted"
			else:
				crop_id = ""
		if state == "seed_sorted":
			beds[bed_ids[bed_index]] = {"state": state, "growth_stage": 0, "crop_id": crop_id}
		else:
			beds[bed_ids[bed_index]] = _bed_from_growth(stage, crop_id)

func growth_stages() -> Array[int]:
	var result: Array[int] = []
	for bed_id: String in bed_ids:
		var bed: Dictionary = beds.get(bed_id, _empty_bed())
		result.append(clampi(int(bed.get("growth_stage", 0)), 0, MAX_GROWTH_STAGE))
	return result

func next_bed_to_tend(start_index: int) -> int:
	var stages := growth_stages()
	for offset in bed_ids.size():
		var bed_index := posmod(start_index + offset, bed_ids.size())
		if stages[bed_index] < MAX_GROWTH_STAGE:
			return bed_index
	return -1

func next_empty_bed() -> int:
	for bed_index in bed_ids.size():
		var bed: Dictionary = beds.get(bed_ids[bed_index], _empty_bed())
		if str(bed.get("state", "")) == "empty" and int(bed.get("growth_stage", 0)) == 0:
			return bed_index
	return -1

func sort_seeds(bed_id: String, crop_id: String) -> bool:
	if not bed_ids.has(bed_id) or not CROP_IDS.has(crop_id):
		return false
	var bed: Dictionary = beds.get(bed_id, _empty_bed()).duplicate(true)
	if str(bed.get("state", "")) != "empty" or int(bed.get("growth_stage", -1)) != 0:
		return false
	bed["state"] = "seed_sorted"
	bed["crop_id"] = crop_id
	beds[bed_id] = bed
	return true

func first_ripe_bed() -> int:
	var stages := growth_stages()
	for bed_index in stages.size():
		if stages[bed_index] >= MAX_GROWTH_STAGE:
			return bed_index
	return -1

# The crop a gardener would sow now; "" when nothing can be sown (winter, unless it is Marigold).
static func crop_for_season(season: String, gardener_id := "") -> String:
	if season == "Winter":
		return WINTER_CROP if gardener_id == WINTER_GROWER else ""
	return "turnip" if season == "Autumn" else "carrot"

static func crop_name(crop_id: String) -> String:
	return crop_id.replace("_", " ")

# Like next_bed_to_tend, but in winter only kale beds grow, and only the winter grower may start one.
func next_bed_to_tend_in_season(start_index: int, season: String, gardener_id := "") -> int:
	if season != "Winter":
		return next_bed_to_tend(start_index)
	var can_sow := not crop_for_season(season, gardener_id).is_empty()
	for offset in bed_ids.size():
		var bed_index := posmod(start_index + offset, bed_ids.size())
		var bed: Dictionary = beds.get(bed_ids[bed_index], _empty_bed())
		var stage := int(bed.get("growth_stage", 0))
		var crop := str(bed.get("crop_id", ""))
		if stage >= MAX_GROWTH_STAGE:
			continue
		if crop == WINTER_CROP:
			return bed_index
		if can_sow and stage == 0 and str(bed.get("state", "empty")) == "empty":
			return bed_index
	return -1

func tend_existing_crop(bed_id: String, new_crop_id: String = "carrot") -> bool:
	if not bed_ids.has(bed_id):
		return false
	var bed: Dictionary = beds.get(bed_id, _empty_bed()).duplicate(true)
	var stage := int(bed.get("growth_stage", 0))
	if stage >= MAX_GROWTH_STAGE:
		return false
	var starts_crop := stage == 0 and str(bed.get("state", "empty")) == "empty" \
		and str(bed.get("crop_id", "")).is_empty()
	stage += 1
	bed.growth_stage = stage
	bed.state = "ripe" if stage >= MAX_GROWTH_STAGE else "growing"
	if starts_crop:
		bed.crop_id = new_crop_id if CROP_IDS.has(new_crop_id) else "carrot"
	elif not CROP_IDS.has(str(bed.get("crop_id", ""))):
		bed.crop_id = "carrot"
	beds[bed_id] = bed
	return true

func restore_state(saved_state: Variant, legacy_plots: Variant = null,
		legacy_carrot_growth: Variant = 0) -> Array[int]:
	if saved_state is Dictionary and saved_state.get("beds", null) is Dictionary:
		_restore_beds(saved_state.beds)
	elif legacy_plots is Array:
		_restore_growth_array(legacy_plots)
	else:
		var legacy_stage := clampi(int(legacy_carrot_growth), 0, MAX_GROWTH_STAGE)
		_restore_growth_array([legacy_stage, 0, 0])
	return growth_stages()

func can_transition(bed_id: String, action: String) -> bool:
	if not bed_ids.has(bed_id) or not ACTIONS.has(action):
		return false
	var bed: Dictionary = beds.get(bed_id, _empty_bed())
	var state: String = str(bed.get("state", "empty"))
	match action:
		"weed": return state == "empty"
		"till": return state == "weeded"
		"plant": return state == "tilled"
		"water": return state == "planted" or state == "watered" or state == "growing"
		"grow": return state == "watered" or state == "growing"
		"harvest": return state == "ripe"
	return false

func transition(bed_id: String, action: String) -> bool:
	if not can_transition(bed_id, action):
		return false
	var bed: Dictionary = beds[bed_id].duplicate(true)
	match action:
		"weed": bed.state = "weeded"
		"till": bed.state = "tilled"
		"plant":
			bed.state = "planted"
			if not CROP_IDS.has(str(bed.get("crop_id", ""))):
				bed.crop_id = "carrot"
		"water": bed.state = "watered"
		"grow":
			bed.growth_stage = mini(int(bed.get("growth_stage", 0)) + 1, MAX_GROWTH_STAGE)
			bed.state = "ripe" if int(bed.growth_stage) >= MAX_GROWTH_STAGE else "growing"
		"harvest": bed = _empty_bed()
	beds[bed_id] = bed
	return true

func _restore_beds(saved_beds: Dictionary) -> void:
	reset()
	for bed_id: String in bed_ids:
		var raw: Variant = saved_beds.get(bed_id, null)
		if not raw is Dictionary:
			continue
		var stage := clampi(int(raw.get("growth_stage", 0)), 0, MAX_GROWTH_STAGE)
		var state := str(raw.get("state", ""))
		if not _valid_state_for_stage(state, stage):
			continue
		var crop_id := ""
		if state != "empty":
			var raw_crop_id: Variant = raw.get("crop_id", "carrot")
			crop_id = raw_crop_id if raw_crop_id is String and CROP_IDS.has(raw_crop_id) else "carrot"
		beds[bed_id] = {"state": state, "growth_stage": stage, "crop_id": crop_id}

func _restore_growth_array(values: Array) -> void:
	reset()
	for bed_index in mini(values.size(), bed_ids.size()):
		beds[bed_ids[bed_index]] = _bed_from_growth(clampi(int(values[bed_index]), 0, MAX_GROWTH_STAGE))

func _valid_state_for_stage(state: String, stage: int) -> bool:
	match state:
		"empty", "weeded", "tilled", "planted", "seed_sorted": return stage == 0
		"watered": return stage < MAX_GROWTH_STAGE
		"growing": return stage >= 1 and stage < MAX_GROWTH_STAGE
		"ripe": return stage == MAX_GROWTH_STAGE
	return false

func _bed_from_growth(stage: int, crop_id: String = "") -> Dictionary:
	var state := "empty"
	if stage == MAX_GROWTH_STAGE:
		state = "ripe"
	elif stage > 0:
		state = "growing"
	var resolved_crop := crop_id if stage > 0 and CROP_IDS.has(crop_id) else ("carrot" if stage > 0 else "")
	return {"state": state, "growth_stage": stage, "crop_id": resolved_crop}

func _empty_bed() -> Dictionary:
	return {"state": "empty", "growth_stage": 0, "crop_id": ""}
