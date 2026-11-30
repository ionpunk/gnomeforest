extends Node2D

const TILE := 32.0
const BRIDGE := Vector2(320.0, 6.0 * TILE)
const LOOKOUT := Vector2(16.0 * TILE, 6.0 * TILE)
const BRIDGE_TEXTURE: Texture2D = preload("res://art/bridge.png")
const WATER := preload("res://scripts/glade_water.gd")

func _ready() -> void:
	z_index = 1
	queue_redraw()

func _draw() -> void:
	# The eastbound bridge follows the same three terrain cells as before.
	draw_texture(BRIDGE_TEXTURE, BRIDGE)
	# The two trails over the upper rapids get the same three-cell bridge.
	for origin: Vector2i in WATER.BRIDGE_ORIGINS:
		draw_texture(BRIDGE_TEXTURE, Vector2(origin) * TILE)

	# A small timber platform and marker sit just beyond the east bank.
	draw_rect(Rect2(LOOKOUT + Vector2(3.0, 11.0), Vector2(26.0, 16.0)), Color("#75583e"))
	for index in range(6):
		draw_rect(Rect2(LOOKOUT + Vector2(4.0 + index * 4.0, 12.0), Vector2(2.0, 14.0)), Color("#b28a5e"))
	draw_rect(Rect2(LOOKOUT + Vector2(3.0, 9.0), Vector2(26.0, 3.0)), Color("#493b2e"))
	draw_rect(Rect2(LOOKOUT + Vector2(3.0, 27.0), Vector2(26.0, 3.0)), Color("#493b2e"))
	draw_rect(Rect2(LOOKOUT + Vector2(14.0, 2.0), Vector2(3.0, 12.0)), Color("#493b2e"))
	draw_colored_polygon(PackedVector2Array([
		LOOKOUT + Vector2(17.0, 2.0), LOOKOUT + Vector2(27.0, 5.0),
		LOOKOUT + Vector2(17.0, 8.0)
	]), Color("#d6ae70"))
