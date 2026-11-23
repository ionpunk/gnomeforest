class_name GladeWeatherMemories
extends RefCounted

const WEATHER_CYCLE := preload("res://scripts/weather_cycle.gd")
const MINUTES_PER_DAY := 1440
const MAX_FACTS_PER_RESIDENT := 8
const RESTING_STATES := ["rest", "den", "marsh_rest", "pond_rest", "shelter", "sleep", "sleeping"]
const WITNESSED := "witnessed"
const SHARED := "shared"

func observe_minute(world_minute: int, residents: Array[Dictionary], facts_by_resident: Dictionary) -> void:
	var day_number := world_minute / MINUTES_PER_DAY
	if WEATHER_CYCLE.weather_for_day(day_number) != WEATHER_CYCLE.WeatherType.DRIZZLE:
		return
	for resident: Dictionary in residents:
		var intent := str(resident.get("intent", resident.get("activity", "")))
		if not bool(resident.get("outdoors", false)) or intent in RESTING_STATES:
			continue
		var resident_id: String = str(resident.get("id", ""))
		if resident_id.is_empty():
			continue
		var memories: Array = facts_by_resident.get(resident_id, [])
		if _has_witnessed_day(memories, day_number):
			continue
		memories.push_front({
			"kind": WITNESSED,
			"day": day_number,
			"region": str(resident.get("region", "Wild Deep")),
			"source_witness_id": resident_id,
			"fact": "I noticed gentle rain in %s on glade day %d." % [
				str(resident.get("region", "Wild Deep")), day_number + 1]
		})
		if memories.size() > MAX_FACTS_PER_RESIDENT:
			memories.resize(MAX_FACTS_PER_RESIDENT)
		facts_by_resident[resident_id] = memories

func has_firsthand_to_share(speaker_id: String, recipient_id: String, facts_by_resident: Dictionary) -> bool:
	for memory: Variant in facts_by_resident.get(speaker_id, []):
		if not _is_firsthand(memory, speaker_id):
			continue
		var witness_memory: Dictionary = memory
		if not _has_shared_fact(facts_by_resident.get(recipient_id, []), witness_memory):
			return true
	return false

func share_firsthand(speaker_id: String, speaker_label: String, recipient_id: String,
		facts_by_resident: Dictionary) -> bool:
	if speaker_id.is_empty() or recipient_id.is_empty() or speaker_id == recipient_id:
		return false
	var recipient_memories: Array = facts_by_resident.get(recipient_id, [])
	for source_memory: Variant in facts_by_resident.get(speaker_id, []):
		if not _is_firsthand(source_memory, speaker_id):
			continue
		var witness_memory: Dictionary = source_memory
		if _has_shared_fact(recipient_memories, witness_memory):
			continue
		var day_number := int(witness_memory.get("day", -1))
		var region := str(witness_memory.get("region", "Wild Deep"))
		recipient_memories.push_front({
			"kind": SHARED,
			"speaker_id": speaker_id,
			"speaker_label": speaker_label,
			"source_witness_id": str(witness_memory.get("source_witness_id", speaker_id)),
			"day": day_number,
			"region": region,
			"fact": "I heard from %s that gentle rain fell in %s on glade day %d." % [
				speaker_label, region, day_number + 1]
		})
		if recipient_memories.size() > MAX_FACTS_PER_RESIDENT:
			recipient_memories.resize(MAX_FACTS_PER_RESIDENT)
		facts_by_resident[recipient_id] = recipient_memories
		return true
	return false

func recent_for(resident_id: String, facts_by_resident: Dictionary) -> Array[String]:
	var facts: Array[String] = []
	var memories: Array = facts_by_resident.get(resident_id, [])
	for memory: Variant in memories:
		if memory is Dictionary and memory.get("fact") is String:
			facts.append(memory.fact)
	return facts

func restore_state(saved: Variant) -> Dictionary:
	var restored: Dictionary = {}
	if not saved is Dictionary:
		return restored
	for resident_id: Variant in saved:
		if not resident_id is String or not saved[resident_id] is Array:
			continue
		var memories: Array = []
		for value: Variant in saved[resident_id]:
			if not value is Dictionary or not value.get("fact") is String:
				continue
			var saved_day: Variant = value.get("day")
			if not saved_day is int and not saved_day is float:
				continue
			var day_number := int(saved_day)
			var kind := str(value.get("kind", WITNESSED))
			var source_witness_id := str(value.get("source_witness_id", resident_id if kind == WITNESSED else ""))
			if day_number < 0 or kind not in [WITNESSED, SHARED]:
				continue
			if source_witness_id.is_empty() or (kind == WITNESSED and source_witness_id != resident_id):
				continue
			var restored_memory := {
				"kind": kind, "day": day_number, "region": str(value.get("region", "Wild Deep")),
				"source_witness_id": source_witness_id, "fact": value.fact
			}
			if kind == SHARED:
				if not value.get("speaker_id") is String or not value.get("speaker_label") is String:
					continue
				if str(value.speaker_id) != source_witness_id or str(value.speaker_id) == resident_id:
					continue
				restored_memory["speaker_id"] = value.speaker_id
				restored_memory["speaker_label"] = value.speaker_label
			if _has_matching_memory(memories, restored_memory):
				continue
			memories.append(restored_memory)
			if memories.size() == MAX_FACTS_PER_RESIDENT:
				break
		if not memories.is_empty():
			restored[resident_id] = memories
	return restored

func _is_firsthand(memory: Variant, resident_id: String) -> bool:
	if not memory is Dictionary:
		return false
	return str(memory.get("kind", WITNESSED)) == WITNESSED \
		and str(memory.get("source_witness_id", resident_id)) == resident_id

func _has_witnessed_day(memories: Array, day_number: int) -> bool:
	for memory: Variant in memories:
		if memory is Dictionary and str(memory.get("kind", WITNESSED)) == WITNESSED \
			and int(memory.get("day", -1)) == day_number:
			return true
	return false

func _has_shared_fact(memories: Array, source_memory: Dictionary) -> bool:
	for memory: Variant in memories:
		if memory is Dictionary and str(memory.get("kind", "")) == SHARED \
			and str(memory.get("source_witness_id", "")) == str(source_memory.get("source_witness_id", "")) \
			and int(memory.get("day", -1)) == int(source_memory.get("day", -2)) \
			and str(memory.get("region", "")) == str(source_memory.get("region", "")):
			return true
	return false

func _has_matching_memory(memories: Array, candidate: Dictionary) -> bool:
	if str(candidate.kind) == WITNESSED:
		return _has_witnessed_day(memories, int(candidate.day))
	return _has_shared_fact(memories, candidate)
