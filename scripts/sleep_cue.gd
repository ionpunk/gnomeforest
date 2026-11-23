class_name GladeSleepCue
extends Label

var _elapsed := 0.0

func _ready() -> void:
	text = "Zzz"
	add_theme_font_size_override("font_size", 13)
	add_theme_color_override("font_color", Color("f2db9d"))
	add_theme_color_override("font_shadow_color", Color("554b39"))
	add_theme_constant_override("shadow_offset_x", 1)
	add_theme_constant_override("shadow_offset_y", 1)
	position = Vector2(0, -49)
	size = Vector2(36, 20)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	z_index = 1
	hide()

func _process(delta: float) -> void:
	_elapsed += delta
	position.y = -49.0 + sin(_elapsed * 2.2) * 1.5
	modulate.a = 0.85 + sin(_elapsed * 1.6) * 0.12
