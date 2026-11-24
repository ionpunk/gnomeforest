class_name GladeRegionAmbience
extends RefCounted

const WEATHER_CLEAR := 0
const WEATHER_MIST := 1
const WEATHER_DRIZZLE := 2

static func profile(region: String, world_minute: int, weather_type: int) -> String:
	var minute_of_day := posmod(world_minute, 1440)
	var day_part := "night" if minute_of_day < 360 or minute_of_day >= 1260 else \
		"dawn" if minute_of_day < 480 else "day" if minute_of_day < 1080 else "dusk"
	var place := region.to_lower().replace(" ", "_")
	var weather := "rain" if weather_type == WEATHER_DRIZZLE else \
		"mist" if weather_type == WEATHER_MIST else "clear"
	return "%s_%s_%s" % [place, day_part, weather]

static func gain(region: String, world_minute: int, weather_type: int) -> float:
	var level := 1.0 if region in ["Glade", "Pond"] else 0.34
	var minute_of_day := posmod(world_minute, 1440)
	if minute_of_day < 360 or minute_of_day >= 1260:
		level *= 0.62
	elif minute_of_day < 480 or minute_of_day >= 1080:
		level *= 0.82
	if weather_type == WEATHER_MIST:
		level *= 0.76
	elif weather_type == WEATHER_DRIZZLE:
		level *= 0.58
	return level

static func equalizer_bands(region: String, world_minute: int, weather_type: int) -> PackedFloat32Array:
	var bands := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	match region:
		"Pond":
			bands[4] = 2.0
			bands[5] = 1.0
		"Glade", "Flower opening", "Birch grove":
			bands[3] = 1.0
			bands[4] = 1.5
		"Fern marsh", "Mushroom Hollow", "Berry Thicket", "Fernlight Grove":
			bands[1] = 1.5
			bands[2] = 1.0
		"Rocky Ridge", "Moonlit Clearing", "Deep forest":
			bands[1] = 1.0
			bands[3] = -1.0
	if posmod(world_minute, 1440) < 360 or posmod(world_minute, 1440) >= 1260:
		bands[4] -= 1.5
		bands[5] -= 2.0
	elif posmod(world_minute, 1440) >= 1080:
		bands[3] += 0.75
		bands[4] -= 0.75
	if weather_type == WEATHER_MIST:
		bands[5] -= 2.0
	elif weather_type == WEATHER_DRIZZLE:
		bands[4] -= 2.0
		bands[5] -= 4.0
	return bands
