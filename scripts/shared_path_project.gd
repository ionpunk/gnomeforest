class_name GladeSharedPathProject
extends RefCounted

const MAX_STAGE := 3

func observe_meeting(resident_ids: Array[String], day: int, state: Dictionary) -> bool:
	if day < 0:
		return false
	if state.is_empty():
		var pair := select_pair(resident_ids)
		if pair.size() != 2:
			return false
		state.merge({"pair": pair, "first_meeting_day": day, "start_day": -1,
			"last_progress_day": -1, "stage": 0, "completion_day": -1})
		return true
	var locked_pair: Array = state.get("pair", [])
	if locked_pair.size() != 2 or not resident_ids.has(str(locked_pair[0])) or not resident_ids.has(str(locked_pair[1])):
		return false
	var stage := int(state.get("stage", 0))
	var first_day := int(state.get("first_meeting_day", -1))
	if stage == 0:
		if day <= first_day:
			return false
		state["stage"] = 1
		state["start_day"] = day
		state["last_progress_day"] = day
		return true
	if stage >= MAX_STAGE or day <= int(state.get("last_progress_day", -1)):
		return false
	state["stage"] = stage + 1
	state["last_progress_day"] = day
	if stage + 1 == MAX_STAGE and int(state.get("completion_day", -1)) < 0:
		state["completion_day"] = day
	return true

func select_pair(resident_ids: Array[String]) -> Array[String]:
	var unique_ids: Array[String] = []
	for resident_id in resident_ids:
		if not resident_id.is_empty() and not unique_ids.has(resident_id):
			unique_ids.append(resident_id)
	unique_ids.sort()
	if unique_ids.size() < 2:
		return []
	return [unique_ids[0], unique_ids[1]]

func restore_state(raw: Variant, valid_resident_ids: Array[String] = []) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var pair_value: Variant = raw.get("pair", null)
	if not pair_value is Array or pair_value.size() != 2:
		return {}
	var first_id := str(pair_value[0])
	var second_id := str(pair_value[1])
	if first_id.is_empty() or second_id.is_empty() or first_id == second_id or first_id > second_id:
		return {}
	if not valid_resident_ids.is_empty() and (
		not valid_resident_ids.has(first_id) or not valid_resident_ids.has(second_id)):
		return {}
	var stage_value: Variant = raw.get("stage", null)
	var first_day_value: Variant = raw.get("first_meeting_day", null)
	var start_day_value: Variant = raw.get("start_day", null)
	var progress_day_value: Variant = raw.get("last_progress_day", null)
	var completion_day_value: Variant = raw.get("completion_day", -1)
	if (not _is_number(stage_value) or not _is_number(first_day_value)
		or not _is_number(start_day_value) or not _is_number(progress_day_value)
		or not _is_number(completion_day_value)):
		return {}
	var stage := int(stage_value)
	var first_day := int(first_day_value)
	var start_day := int(start_day_value)
	var progress_day := int(progress_day_value)
	var completion_day := int(completion_day_value)
	if stage < 0 or stage > MAX_STAGE or first_day < 0:
		return {}
	if stage == 0 and (start_day != -1 or progress_day != -1):
		return {}
	if stage > 0 and (start_day <= first_day or progress_day < start_day):
		return {}
	if stage < MAX_STAGE and completion_day != -1:
		return {}
	if stage == MAX_STAGE and completion_day != -1 and completion_day != progress_day:
		return {}
	return {"pair": [first_id, second_id], "first_meeting_day": first_day,
		"start_day": start_day, "last_progress_day": progress_day, "stage": stage,
		"completion_day": completion_day}

func _is_number(value: Variant) -> bool:
	return value is int or value is float
