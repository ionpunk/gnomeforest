class_name WorldHistoryLedger
extends RefCounted

const MAX_RECORDS := 128
const MAX_KEY_LENGTH := 96
const MAX_REGION_LENGTH := 64
const MAX_PARTICIPANTS := 9
const ALLOWED_KEY_CHARS := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:_-"
# The visitor acorn kinds are kept only so older saves still load; nothing records them now.
const ALLOWED_KINDS := ["rain_memory", "shared_path_stage", "shared_path_completion",
	"flower_stewardship_stage", "resident_milestone", "garden_harvest", "stump_meeting",
	"garden_seed_sorting", "mine_work", "seasonal_change", "visitor_note_submission",
	"visitor_acorn_placed", "visitor_acorn_moved"]
const KNOWN_RESIDENTS := ["himp", "pip", "bramble", "moss", "ripple", "owl", "scratchy", "wolfy", "rowan",
	"grum", "alder", "tobias", "marigold", "wren", "hazel", "pebble", "fen", "posy", "juni", "woolly", "daisy"]

var records: Array[Dictionary] = []

func append_record(idempotency_key: String, kind: String, day: int,
		resident_ids: Array[String] = [], region: String = "", subject_id: String = "",
		value: int = -1) -> bool:
	var normalized_key := idempotency_key.strip_edges()
	var normalized_region := region.strip_edges()
	if not _valid_key(normalized_key) or not ALLOWED_KINDS.has(kind) or day < 0 \
			or day > 1000000 or normalized_region.length() > MAX_REGION_LENGTH \
			or not _valid_token(subject_id, 48) or value < -1 or value > 1000 \
			or resident_ids.size() > MAX_PARTICIPANTS:
		return false
	if _has_key(normalized_key):
		return false
	var participants: Array[String] = []
	for resident_id: String in resident_ids:
		if not KNOWN_RESIDENTS.has(resident_id) or participants.has(resident_id):
			return false
		participants.append(resident_id)
	participants.sort()
	records.append({"key": normalized_key, "kind": kind, "day": day,
		"resident_ids": participants, "region": normalized_region,
		"subject_id": subject_id, "value": value})
	if records.size() > MAX_RECORDS:
		records.pop_front()
	return true

func capture_state() -> Array[Dictionary]:
	return records.duplicate(true)

func restore_state(raw: Variant) -> Array[Dictionary]:
	var restored: Array[Dictionary] = []
	if not raw is Array:
		records = restored
		return restored
	for value_record: Variant in raw:
		if not value_record is Dictionary:
			continue
		var clean := _validated_record(value_record)
		if clean.is_empty() or _contains_key(restored, str(clean.key)):
			continue
		restored.append(clean)
		if restored.size() > MAX_RECORDS:
			restored.pop_front()
	records = restored
	return records.duplicate(true)

func _validated_record(raw: Dictionary) -> Dictionary:
	var key_value: Variant = raw.get("key")
	var kind_value: Variant = raw.get("kind")
	var day_value: Variant = raw.get("day")
	var ids_value: Variant = raw.get("resident_ids", [])
	var region_value: Variant = raw.get("region", "")
	var subject_value: Variant = raw.get("subject_id", "")
	var value_value: Variant = raw.get("value", -1)
	if not key_value is String or not kind_value is String or not _is_integer(day_value) \
			or not ids_value is Array or not region_value is String \
			or not subject_value is String or not _is_integer(value_value):
		return {}
	var ids: Array[String] = []
	for resident_value: Variant in ids_value:
		if not resident_value is String or not KNOWN_RESIDENTS.has(resident_value) \
				or ids.has(resident_value):
			return {}
		ids.append(resident_value)
	ids.sort()
	var key: String = key_value.strip_edges()
	var kind: String = kind_value
	var day := int(day_value)
	var region: String = region_value.strip_edges()
	var subject_id: String = subject_value
	var record_value := int(value_value)
	if not _valid_key(key) or not ALLOWED_KINDS.has(kind) or day < 0 or day > 1000000 \
			or ids.size() > MAX_PARTICIPANTS or region.length() > MAX_REGION_LENGTH \
			or not _valid_token(subject_id, 48) or record_value < -1 or record_value > 1000:
		return {}
	return {"key": key, "kind": kind, "day": day, "resident_ids": ids,
		"region": region, "subject_id": subject_id, "value": record_value}

func _valid_key(value: String) -> bool:
	if value.is_empty() or value.length() > MAX_KEY_LENGTH:
		return false
	for character: String in value:
		if not ALLOWED_KEY_CHARS.contains(character):
			return false
	return true

func _valid_token(value: String, max_length: int) -> bool:
	if value.is_empty():
		return true
	if value.length() > max_length:
		return false
	for character: String in value:
		if not ALLOWED_KEY_CHARS.contains(character):
			return false
	return true

func _is_integer(value: Variant) -> bool:
	if not value is int and not value is float:
		return false
	var numeric := float(value)
	return not is_nan(numeric) and not is_inf(numeric) and float(int(numeric)) == numeric

func _has_key(key: String) -> bool:
	return _contains_key(records, key)

func _contains_key(items: Array[Dictionary], key: String) -> bool:
	for item: Dictionary in items:
		if str(item.get("key", "")) == key:
			return true
	return false
