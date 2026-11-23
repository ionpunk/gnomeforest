class_name GladeRegionSightings
extends RefCounted

const MAX_SIGHTINGS := 64

func record(region: String, day: int, point: Vector2, sightings: Dictionary) -> bool:
	var key := region.strip_edges()
	if key.is_empty() or sightings.has(key):
		return false
	sightings[key] = {"region": key, "day": maxi(day, 0), "x": point.x, "y": point.y}
	while sightings.size() > MAX_SIGHTINGS:
		sightings.erase(sightings.keys()[0])
	return true

func restore_state(raw: Variant) -> Dictionary:
	var restored: Dictionary = {}
	if not raw is Dictionary:
		return restored
	for raw_key: Variant in raw:
		if not raw_key is String or not raw.get(raw_key) is Dictionary:
			continue
		var key: String = raw_key.strip_edges()
		var entry: Dictionary = raw[raw_key]
		var region := str(entry.get("region", key)).strip_edges()
		if key.is_empty() or region != key:
			continue
		var raw_day: Variant = entry.get("day", null)
		var raw_x: Variant = entry.get("x", null)
		var raw_y: Variant = entry.get("y", null)
		if not _is_number(raw_day) or not _is_number(raw_x) or not _is_number(raw_y):
			continue
		var day := int(raw_day)
		var x := float(raw_x)
		var y := float(raw_y)
		if day < 0 or absf(x) > 10000.0 or absf(y) > 10000.0:
			continue
		restored[key] = {"region": key, "day": day, "x": x, "y": y}
		if restored.size() >= MAX_SIGHTINGS:
			break
	return restored

func _is_number(value: Variant) -> bool:
	return value is int or value is float
