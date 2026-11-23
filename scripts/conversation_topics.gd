class_name ConversationTopics
extends RefCounted

const MAX_AGE_DAYS := 7
const MAX_CANDIDATES := 12
const DAY_MINUTES := 1440
const MEMORY_SHARED := "shared"
const TRACE_ACTIONS := ["forage", "graze", "forage_insects", "garden", "harvest", "den", "nest"]
const RAIN_TOPIC := "shared_rain"
const ACTION_TOPIC := "resident_action"

func resolve(shared_memories: Dictionary, shared_events: Array[Dictionary],
		known_residents: Array[String], current_day: int) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	var seen: Dictionary = {}
	if current_day < 0:
		return candidates
	_add_shared_weather_topics(candidates, seen, shared_memories, known_residents, current_day)
	_add_action_topics(candidates, seen, shared_events, known_residents, current_day)
	candidates.sort_custom(_topic_before)
	if candidates.size() > MAX_CANDIDATES:
		candidates.resize(MAX_CANDIDATES)
	return candidates

func _add_shared_weather_topics(candidates: Array[Dictionary], seen: Dictionary,
		facts_by_resident: Dictionary, known_residents: Array[String], current_day: int) -> void:
	for recipient_value: Variant in facts_by_resident:
		if not recipient_value is String or not known_residents.has(recipient_value):
			continue
		var memories_value: Variant = facts_by_resident[recipient_value]
		if not memories_value is Array:
			continue
		for memory_value: Variant in memories_value:
			if not memory_value is Dictionary:
				continue
			var memory: Dictionary = memory_value
			var speaker_value: Variant = memory.get("speaker_id")
			var witness_value: Variant = memory.get("source_witness_id")
			var region_value: Variant = memory.get("region")
			var day_value: Variant = memory.get("day")
			if memory.get("kind") != MEMORY_SHARED or not speaker_value is String \
					or not witness_value is String or not region_value is String \
					or not _is_integer(day_value):
				continue
			var speaker_id: String = speaker_value
			var witness_id: String = witness_value
			var region: String = region_value.strip_edges()
			var day := int(day_value)
			if speaker_id.is_empty() or speaker_id == recipient_value \
					or not known_residents.has(speaker_id) or witness_id != speaker_id \
					or region.is_empty() or region.length() > 64 or not _day_is_recent(day, current_day):
				continue
			var topic_id := "rain:%s:%d:%s" % [witness_id, day, region]
			if seen.has(topic_id):
				continue
			seen[topic_id] = true
			candidates.append({"topic_id": topic_id, "kind": RAIN_TOPIC, "day": day,
				"resident_id": witness_id, "shared_by": speaker_id, "region": region})

func _add_action_topics(candidates: Array[Dictionary], seen: Dictionary,
		traces: Array[Dictionary], known_residents: Array[String], current_day: int) -> void:
	var current_minute := (current_day + 1) * DAY_MINUTES - 1
	for trace: Dictionary in traces:
		var action_value: Variant = trace.get("action")
		var resident_value: Variant = trace.get("resident_id")
		var minute_value: Variant = trace.get("minute")
		var location_value: Variant = trace.get("location")
		if not action_value is String or not TRACE_ACTIONS.has(action_value) \
				or not resident_value is String or not known_residents.has(resident_value) \
				or not _is_integer(minute_value) or not location_value is Array \
				or location_value.size() != 2 or not _valid_coordinate(location_value[0]) \
				or not _valid_coordinate(location_value[1]):
			continue
		var action: String = action_value
		var resident_id: String = resident_value
		var minute := int(minute_value)
		if minute > current_minute or current_minute - minute > MAX_AGE_DAYS * DAY_MINUTES:
			continue
		var day := int(minute / DAY_MINUTES)
		var topic_id := "action:%s:%d:%s" % [resident_id, day, action]
		if seen.has(topic_id):
			continue
		seen[topic_id] = true
		candidates.append({"topic_id": topic_id, "kind": ACTION_TOPIC, "day": day,
			"resident_id": resident_id, "action": action})

func _day_is_recent(day: int, current_day: int) -> bool:
	return day >= 0 and day <= current_day and current_day - day <= MAX_AGE_DAYS

func _is_integer(value: Variant) -> bool:
	if not value is int and not value is float:
		return false
	var numeric := float(value)
	return not is_nan(numeric) and not is_inf(numeric) and float(int(numeric)) == numeric

func _valid_coordinate(value: Variant) -> bool:
	if not value is int and not value is float:
		return false
	var numeric := float(value)
	return not is_nan(numeric) and not is_inf(numeric) and absf(numeric) <= 8192.0

func _topic_before(first: Dictionary, second: Dictionary) -> bool:
	var first_day: int = first.day
	var second_day: int = second.day
	if first_day != second_day:
		return first_day > second_day
	return str(first.topic_id) < str(second.topic_id)
