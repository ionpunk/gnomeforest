class_name GladeDaylightCastLayer
extends Node2D

var casts: Dictionary = {}
var sun_angle_degrees := 0.0
var alpha := 0.0

func set_sun(angle: float, opacity: float) -> void:
	if is_equal_approx(sun_angle_degrees, angle) and is_equal_approx(alpha, opacity):
		return
	sun_angle_degrees = angle
	alpha = opacity
	queue_redraw()

func register(atlas: Texture2D, region: Rect2, origin: Vector2,
		foot_offset: Vector2, key: String) -> void:
	var trim := mini(8, maxi(2, int(region.size.y / 10.0)))
	var source_region := Rect2(region.position, Vector2(region.size.x, region.size.y - trim))
	var entry := {"atlas": atlas, "region": source_region,
		"origin": origin, "offset": foot_offset}
	if casts.get(key, {}) == entry:
		return
	casts[key] = entry
	queue_redraw()

func unregister(key: String) -> void:
	if casts.erase(key):
		queue_redraw()

func _draw() -> void:
	if is_zero_approx(alpha):
		return
	var sweep := sin(deg_to_rad(sun_angle_degrees))
	var color := Color(0.10, 0.16, 0.13, alpha)
	for cast: Dictionary in casts.values():
		draw_set_transform_matrix(Transform2D(Vector2.RIGHT,
			Vector2(sweep * 0.92, 0.32), cast.origin))
		draw_texture_rect_region(cast.atlas,
			Rect2(cast.offset, cast.region.size), cast.region, color)
	draw_set_transform_matrix(Transform2D.IDENTITY)
