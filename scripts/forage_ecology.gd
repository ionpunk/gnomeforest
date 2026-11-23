class_name ForageEcology
extends RefCounted

const CALENDAR := preload("res://scripts/world_calendar.gd")
const BASE_INTERVAL := 42.0
const PATCHES := {
	"berries": {"capacity": 4},
	"clover": {"capacity": 4}
}
const REGROWTH_MINUTES := {
	"berries": {"Spring": 40.0, "Summer": 44.0, "Autumn": 42.0, "Winter": 48.0},
	"clover": {"Spring": 38.0, "Summer": 42.0, "Autumn": 45.0, "Winter": 48.0}
}

var recovery_progress: Dictionary[String, float] = {}
var last_update_minute: Dictionary[String, int] = {}

func reset(at_minute: int = 0) -> Dictionary:
	recovery_progress.clear()
	last_update_minute.clear()
	for patch_id: String in PATCHES:
		recovery_progress[patch_id] = 0.0
		last_update_minute[patch_id] = at_minute
	return default_stocks()

func default_stocks() -> Dictionary:
	var stocks: Dictionary = {}
	for patch_id: String in PATCHES:
		stocks[patch_id] = int(PATCHES[patch_id].capacity)
	return stocks

static func regrowth_minutes(patch_id: String, world_minute: int) -> float:
	var seasonal_rules: Dictionary = REGROWTH_MINUTES.get(patch_id, {})
	if seasonal_rules.is_empty():
		return BASE_INTERVAL
	return float(seasonal_rules.get(CALENDAR.season_for_minute(world_minute), BASE_INTERVAL))

func advance_to(minute: int, stocks: Dictionary) -> bool:
	var changed := false
	for patch_id: String in PATCHES:
		var cursor := int(last_update_minute.get(patch_id, minute))
		if minute <= cursor:
			continue
		var progress := clampf(float(recovery_progress.get(patch_id, 0.0)), 0.0, 0.999999)
		var previous_stock: int = int(stocks.get(patch_id, PATCHES[patch_id].capacity))
		while cursor < minute:
			var season_end := _next_season_boundary(cursor)
			var segment_end := mini(minute, season_end)
			progress += float(segment_end - cursor) / regrowth_minutes(patch_id, cursor)
			var regrowth_ticks := floori(progress)
			if regrowth_ticks > 0:
				stocks[patch_id] = mini(int(PATCHES[patch_id].capacity),
					int(stocks.get(patch_id, PATCHES[patch_id].capacity)) + regrowth_ticks)
				progress -= float(regrowth_ticks)
			cursor = segment_end
		last_update_minute[patch_id] = minute
		recovery_progress[patch_id] = progress
		changed = changed or int(stocks.get(patch_id, PATCHES[patch_id].capacity)) != previous_stock
	return changed

func available(patch_id: String, minute: int, stocks: Dictionary) -> int:
	advance_to(minute, stocks)
	return int(stocks.get(patch_id, 0))

func consume(patch_id: String, minute: int, stocks: Dictionary) -> bool:
	if not PATCHES.has(patch_id) or available(patch_id, minute, stocks) <= 0:
		return false
	stocks[patch_id] = int(stocks[patch_id]) - 1
	return true

func capture_state(stocks: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for patch_id: String in PATCHES:
		result[patch_id] = {
			"stock": clampi(int(stocks.get(patch_id, PATCHES[patch_id].capacity)), 0, int(PATCHES[patch_id].capacity)),
			"recovery_progress": clampf(float(recovery_progress.get(patch_id, 0.0)), 0.0, 0.999999),
			"last_update_minute": int(last_update_minute.get(patch_id, 0))
		}
	return result

func restore_state(saved_patches: Variant, legacy_stocks: Dictionary, minute: int, stocks: Dictionary) -> void:
	recovery_progress.clear()
	last_update_minute.clear()
	var saved: Dictionary = saved_patches if saved_patches is Dictionary else {}
	for patch_id: String in PATCHES:
		var rules: Dictionary = PATCHES[patch_id]
		if saved.get(patch_id) is Dictionary:
			var patch: Dictionary = saved[patch_id]
			stocks[patch_id] = clampi(int(patch.get("stock", rules.capacity)), 0, int(rules.capacity))
			if patch.has("recovery_progress") and patch.has("last_update_minute"):
				var saved_update := int(patch.get("last_update_minute", minute))
				var valid_progress := patch.get("recovery_progress") is int or patch.get("recovery_progress") is float
				if saved_update <= minute and saved_update >= 0 and valid_progress:
					recovery_progress[patch_id] = clampf(float(patch.recovery_progress), 0.0, 0.999999)
					last_update_minute[patch_id] = saved_update
				else:
					recovery_progress[patch_id] = 0.0
					last_update_minute[patch_id] = minute
			else:
				# Older patch saves used fixed 42-minute ticks; carry their remaining fraction forward.
				var last_tick := int(patch.get("last_regrowth_minute", minute))
				var elapsed := maxi(0, minute - last_tick)
				recovery_progress[patch_id] = fposmod(float(elapsed), BASE_INTERVAL) / BASE_INTERVAL
				last_update_minute[patch_id] = minute
		else:
			stocks[patch_id] = clampi(int(legacy_stocks.get(patch_id, rules.capacity)), 0, int(rules.capacity))
			# Preserve the old absolute 42-minute cadence when migrating food counters.
			recovery_progress[patch_id] = float(posmod(minute, int(BASE_INTERVAL))) / BASE_INTERVAL
			last_update_minute[patch_id] = minute
	advance_to(minute, stocks)

func _next_season_boundary(world_minute: int) -> int:
	var world_day := floori(float(maxi(world_minute, 0)) / CALENDAR.DAY_MINUTES)
	var day_of_year := posmod(world_day, CALENDAR.DAYS_PER_YEAR)
	var days_to_boundary := CALENDAR.DAYS_PER_SEASON - posmod(day_of_year, CALENDAR.DAYS_PER_SEASON)
	return (world_day + days_to_boundary) * CALENDAR.DAY_MINUTES
