class_name FlowerStewardship
extends RefCounted

const MAX_STAGE := 3
const DAYS_PER_STAGE := 3
const STATE_VERSION := 1

var stage := 0
var last_transition_day := 0

func reset(current_day: int = 0) -> void:
	stage = 0
	last_transition_day = maxi(0, current_day)

func advance_to_day(current_day: int) -> bool:
	if not can_advance_on_day(current_day):
		return false
	stage += 1
	last_transition_day = current_day
	return true

func can_advance_on_day(current_day: int) -> bool:
	return current_day >= last_transition_day and stage < MAX_STAGE \
		and current_day - last_transition_day >= DAYS_PER_STAGE

func capture_state() -> Dictionary:
	return {"version": STATE_VERSION, "stage": stage,
		"last_transition_day": last_transition_day}

func restore_state(raw: Variant, current_day: int) -> void:
	reset(current_day)
	if not raw is Dictionary or raw.get("version") != STATE_VERSION:
		return
	var raw_stage: Variant = raw.get("stage")
	var raw_day: Variant = raw.get("last_transition_day")
	if not _is_integer(raw_stage) or not _is_integer(raw_day):
		return
	var restored_stage := int(raw_stage)
	var restored_day := int(raw_day)
	if restored_stage < 0 or restored_stage > MAX_STAGE or restored_day < 0 \
			or (restored_stage == 0 and restored_day > current_day):
		return
	stage = restored_stage
	last_transition_day = restored_day

func _is_integer(value: Variant) -> bool:
	if not value is int and not value is float:
		return false
	var numeric := float(value)
	return not is_nan(numeric) and not is_inf(numeric) and float(int(numeric)) == numeric
