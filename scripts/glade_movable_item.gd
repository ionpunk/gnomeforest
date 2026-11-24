class_name GladeMovableItem
extends RefCounted

var item_id: String
var owner: String
var position: Vector2
var last_moved_by := ""

func _init(id: String, original_owner: String, initial_position: Vector2) -> void:
	item_id = id
	owner = original_owner
	position = initial_position

func capture_state() -> Dictionary:
	return {"owner": owner, "x": position.x, "y": position.y,
		"last_moved_by": last_moved_by}

static func restore(id: String, original_owner: String, default_position: Vector2,
		raw: Variant) -> GladeMovableItem:
	var item := GladeMovableItem.new(id, original_owner, default_position)
	if not raw is Dictionary:
		return item
	if raw.get("owner", original_owner) == original_owner:
		var x: Variant = raw.get("x", default_position.x)
		var y: Variant = raw.get("y", default_position.y)
		if _finite_number(x) and _finite_number(y):
			item.position = Vector2(float(x), float(y))
	var moved_by: Variant = raw.get("last_moved_by", "")
	if moved_by is String and moved_by.length() <= 32:
		item.last_moved_by = moved_by
	return item

static func _finite_number(value: Variant) -> bool:
	if not value is int and not value is float:
		return false
	var number := float(value)
	return not is_nan(number) and not is_inf(number)
