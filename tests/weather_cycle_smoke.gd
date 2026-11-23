extends SceneTree

var passed := 0
var failed := 0

func _initialize() -> void:
	var weather := GladeWeatherCycle.new()
	check(GladeWeatherCycle.weather_for_day(0) == GladeWeatherCycle.WeatherType.CLEAR,
		"weather schedule begins with a clear day")
	check(GladeWeatherCycle.weather_for_day(2) == GladeWeatherCycle.WeatherType.MIST,
		"weather schedule includes mist")
	check(GladeWeatherCycle.weather_for_day(4) == GladeWeatherCycle.WeatherType.DRIZZLE,
		"weather schedule includes drizzle")
	check(GladeWeatherCycle.weather_for_day(4) == GladeWeatherCycle.weather_for_day(11),
		"weather repeats deterministically after one week")
	weather.set_world_minute(4 * 1440)
	check(is_zero_approx(weather.intensity), "weather fades in at the start of its scheduled day")
	weather.set_world_minute(4 * 1440 + 15)
	check(is_equal_approx(weather.intensity, 0.5), "weather fades in over thirty glade minutes")
	weather.set_world_minute(4 * 1440 + 60)
	check(is_equal_approx(weather.intensity, 1.0) and weather.visible,
		"drizzle reaches full visual intensity after its transition")
	weather.set_world_minute(4 * 1440 + 60)
	check(is_equal_approx(weather.intensity, 1.0), "reapplying the same saved minute keeps weather stable")
	weather.set_world_minute(4 * 1440 + 1430)
	check(is_equal_approx(weather.intensity, 1.0 / 3.0), "weather fades out before glade midnight")
	weather.set_world_minute(5 * 1440 + 60)
	check(weather.weather_type == GladeWeatherCycle.WeatherType.MIST and weather.visible,
		"the next day's saved minute selects its scheduled mist")
	weather.set_world_minute(7 * 1440 + 60)
	check(weather.weather_type == GladeWeatherCycle.WeatherType.CLEAR and not weather.visible,
		"clear days leave the weather overlay hidden")
	weather.free()
	print("Weather smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
