extends SceneTree

const CALENDAR := preload("res://scripts/world_calendar.gd")
const WORLD := preload("res://scripts/world.gd")
const JOURNAL := preload("res://scripts/journal.gd")
const DAY := 1440
const SEASON_DAYS := 28
const YEAR_DAYS := 112

var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_boundaries()
	await _check_world_and_legacy_minutes()
	print("World calendar smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _check_boundaries() -> void:
	_check(CALENDAR.season_for_minute(0) == "Spring" and CALENDAR.day_in_season_for_minute(0) == 1,
		"minute zero is Spring day one")
	_check(CALENDAR.season_for_minute(27 * DAY) == "Spring"
		and CALENDAR.day_in_season_for_minute(27 * DAY) == 28, "each season has 28 days")
	_check(CALENDAR.season_for_minute(28 * DAY) == "Summer"
		and CALENDAR.day_in_season_for_minute(28 * DAY) == 1, "Summer begins after Spring day 28")
	_check(CALENDAR.season_for_minute(56 * DAY) == "Autumn"
		and CALENDAR.day_in_season_for_minute(56 * DAY) == 1, "Autumn begins on day 57")
	_check(CALENDAR.season_for_minute(84 * DAY) == "Winter"
		and CALENDAR.day_in_season_for_minute(84 * DAY) == 1, "Winter begins on day 85")
	_check(CALENDAR.season_for_minute(YEAR_DAYS * DAY) == "Spring"
		and CALENDAR.day_in_season_for_minute(YEAR_DAYS * DAY) == 1
		and CALENDAR.year_for_minute(YEAR_DAYS * DAY) == 2, "112-day rollover begins year two")
	var large_minute := (YEAR_DAYS * 1000000 + 111) * DAY + 1439
	_check(CALENDAR.season_for_minute(large_minute) == "Winter"
		and CALENDAR.day_in_season_for_minute(large_minute) == 28
		and CALENDAR.year_for_minute(large_minute) == 1000001,
		"large minute values retain exact season and year rollover")
	_check(CALENDAR.season_for_minute(-DAY) == "Spring"
		and CALENDAR.day_in_season_for_minute(-DAY) == 1, "negative invalid minutes fall back to the calendar start")

func _check_world_and_legacy_minutes() -> void:
	var directory := "user://world-calendar-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = WORLD.START
	var resident: GladeResident = world.cast[0]
	var saved_hunger := resident.hunger
	var saved_spot := resident.spot
	var saved_intent := resident.intent
	var saved_foods: Dictionary = world.foods.duplicate(true)
	_check(world.current_season() == "Spring" and world.current_day_in_season() == 1,
		"legacy start minute derives Spring day one")
	world.minute = 28 * DAY + 23
	_check(world.current_season() == "Summer" and world.current_day_in_season() == 1,
		"world API derives season and day from current saved minute")
	_check(resident.hunger == saved_hunger and resident.spot == saved_spot
		and resident.intent == saved_intent and world.foods == saved_foods,
		"calendar queries do not change resident or world state")
	_check(world.persist(), "persist a world using the minute-only calendar")
	var save: Dictionary = world.journal.read("world")
	_check(not save.has("season") and not save.has("day_in_season"),
		"save does not duplicate calendar values")
	var journal := JOURNAL.new()
	journal.directory = directory
	_check(journal.write("world", {"minute": 56 * DAY, "visits": 1,
		"saved_at": Time.get_unix_time_from_system()}), "write a legacy-shaped save with only world minute")
	var legacy := WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	_check(legacy.current_season() == "Autumn" and legacy.current_day_in_season() == 1,
		"legacy saved minute derives the same seasonal date")
	legacy.free()
	world.free()
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
