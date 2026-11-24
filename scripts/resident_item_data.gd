class_name ResidentItemData
extends Resource

@export var item_id: String = ""
@export var display_name: String = ""
@export_range(1, 99, 1) var max_stack: int = 1
@export_multiline var acquisition_rule: String = ""
@export_multiline var use_rule: String = ""
@export var use_action: StringName = &""
