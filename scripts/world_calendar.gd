class_name GladeCalendar
extends RefCounted

const DAY_MINUTES := 1440
const DAYS_PER_SEASON := 28
const SEASONS_PER_YEAR := 4
const DAYS_PER_YEAR := DAYS_PER_SEASON * SEASONS_PER_YEAR
const SEASON_NAMES: Array[String] = ["Spring", "Summer", "Autumn", "Winter"]

static func season_for_minute(world_minute: int) -> String:
	var world_day := floori(float(maxi(world_minute, 0)) / DAY_MINUTES)
	var day_of_year := posmod(world_day, DAYS_PER_YEAR)
	return SEASON_NAMES[floori(float(day_of_year) / DAYS_PER_SEASON)]

static func day_in_season_for_minute(world_minute: int) -> int:
	var world_day := floori(float(maxi(world_minute, 0)) / DAY_MINUTES)
	var day_of_year := posmod(world_day, DAYS_PER_YEAR)
	return posmod(day_of_year, DAYS_PER_SEASON) + 1

static func year_for_minute(world_minute: int) -> int:
	return floori(float(maxi(world_minute, 0)) / (DAY_MINUTES * DAYS_PER_YEAR)) + 1
