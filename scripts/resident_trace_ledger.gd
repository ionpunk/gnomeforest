class_name ResidentTraceLedger
extends RefCounted

const MAX_TRACES := 64
const MAX_AGE_MINUTES := 3 * 1440
const MAX_COORDINATE := 8192.0
const TRACE_ACTIONS := ["forage", "graze", "forage_insects", "garden", "harvest", "den", "nest"]

var traces: Array[Dictionary] = []

func record(action: String, resident_id: String, location: Vector2, minute: int) -> bool:
	if not TRACE_ACTIONS.has(action) or resident_id.is_empty() or resident_id.length() > 32 \
			or not _valid_number(location.x) or not _valid_number(location.y) \
			or absf(location.x) > MAX_COORDINATE or absf(location.y) > MAX_COORDINATE or minute < 0:
		return false
	prune(minute)
	traces.append({"action": action, "resident_id": resident_id,
		"location": [location.x, location.y], "minute": minute})
	while traces.size() > MAX_TRACES:
		traces.pop_front()
	return true

func prune(current_minute: int) -> void:
	var kept: Array[Dictionary] = []
	for trace: Dictionary in traces:
		var trace_minute := int(trace.get("minute", current_minute))
		if current_minute - trace_minute <= MAX_AGE_MINUTES:
			kept.append(trace)
	traces = kept

func capture_state(current_minute: int) -> Array[Dictionary]:
	prune(current_minute)
	return traces.duplicate(true)

func restore_state(raw: Variant, known_residents: Array[String], current_minute: int) -> void:
	traces.clear()
	if not raw is Array:
		return
	var start_index := maxi(0, raw.size() - MAX_TRACES)
	for index in range(start_index, raw.size()):
		var candidate: Variant = raw[index]
		if not candidate is Dictionary:
			continue
		var action: Variant = candidate.get("action")
		var resident_id: Variant = candidate.get("resident_id")
		var location: Variant = candidate.get("location")
		var trace_minute: Variant = candidate.get("minute")
		if not action is String or not TRACE_ACTIONS.has(action) \
				or not resident_id is String or not known_residents.has(resident_id) \
				or not location is Array or location.size() != 2 \
				or not (trace_minute is int or trace_minute is float):
			continue
		var minute_value := int(trace_minute)
		if float(minute_value) != float(trace_minute) or minute_value < 0:
			continue
		if not (location[0] is int or location[0] is float) \
				or not (location[1] is int or location[1] is float):
			continue
		var x := float(location[0])
		var y := float(location[1])
		if not _valid_number(x) or not _valid_number(y) \
				or absf(x) > MAX_COORDINATE or absf(y) > MAX_COORDINATE:
			continue
		traces.append({"action": action, "resident_id": resident_id,
			"location": [x, y], "minute": minute_value})
	prune(current_minute)
	while traces.size() > MAX_TRACES:
		traces.pop_front()

func _valid_number(value: float) -> bool:
	return not is_nan(value) and not is_inf(value)
