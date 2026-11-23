extends SceneTree

const ECOLOGY := preload("res://scripts/forage_ecology.gd")
const CALENDAR := preload("res://scripts/world_calendar.gd")

var failed := 0

func _initialize() -> void:
	var ecology = ECOLOGY.new()
	var stocks: Dictionary = ecology.reset()
	check(stocks.berries == 4 and stocks.clover == 4, "new forage patches start at their unchanged caps")
	check(ecology.consume("berries", 0, stocks), "a resident can consume a stocked berry patch")
	check(ecology.consume("clover", 0, stocks), "clover remains an independent patch")
	check(ecology.available("berries", 39, stocks) == 3, "spring berries wait for their seasonal interval")
	check(ecology.available("berries", 40, stocks) == 4, "spring berries recover on their seasonal interval")
	check(ecology.available("clover", 40, stocks) == 4, "spring clover retains its distinct recovery interval")
	check(ECOLOGY.regrowth_minutes("berries", 0) == ECOLOGY.regrowth_minutes("berries", 0), "seasonal profile selection is deterministic")
	check(ECOLOGY.regrowth_minutes("berries", 0) != ECOLOGY.regrowth_minutes("berries", CALENDAR.DAYS_PER_SEASON * CALENDAR.DAY_MINUTES), "berry recovery changes by season")
	check(ECOLOGY.regrowth_minutes("clover", 0) != ECOLOGY.regrowth_minutes("clover", CALENDAR.DAYS_PER_SEASON * CALENDAR.DAY_MINUTES), "clover recovery changes by season")
	check(ECOLOGY.regrowth_minutes("berries", 0) <= 48.0 and ECOLOGY.regrowth_minutes("clover", 0) <= 48.0, "seasonal changes remain gentle and bounded")

	var boundary: int = CALENDAR.DAYS_PER_SEASON * CALENDAR.DAY_MINUTES
	var partial = ECOLOGY.new()
	var partial_stocks: Dictionary = partial.reset(boundary - 20)
	partial_stocks.berries = 0
	partial.advance_to(boundary - 10, partial_stocks)
	check(partial_stocks.berries == 0, "partial spring recovery does not grant stock early")
	partial.advance_to(boundary + 21, partial_stocks)
	check(partial_stocks.berries == 0, "spring recovery fraction carries through the season boundary")
	var saved: Dictionary = partial.capture_state(partial_stocks)
	var reopened = ECOLOGY.new()
	var reopened_stocks: Dictionary = {}
	reopened.restore_state(saved, {}, boundary + 21, reopened_stocks)
	check(reopened_stocks.berries == 0, "save and reopen preserves depleted stock")
	check(reopened.available("berries", boundary + 22, reopened_stocks) == 1, "saved seasonal fraction completes at the deterministic boundary")
	check(reopened.available("berries", boundary + 21, reopened_stocks) == 1, "backward clock movement does not remove restored stock")

	var legacy = ECOLOGY.new()
	var legacy_stocks: Dictionary = {}
	legacy.restore_state({"berries": {"stock": 0, "last_regrowth_minute": boundary - 21}}, {}, boundary - 1, legacy_stocks)
	check(legacy_stocks.berries == 0, "legacy patch migration retains depleted stock")
	check(legacy.available("berries", boundary + 21, legacy_stocks) == 0, "legacy partial recovery remains gradual")
	check(legacy.available("berries", boundary + 22, legacy_stocks) == 1, "legacy partial recovery migrates without losing progress")
	var old_counters = ECOLOGY.new()
	var old_stocks: Dictionary = {}
	old_counters.restore_state({}, {"berries": 1, "clover": 0}, 1000, old_stocks)
	check(old_stocks.berries == 1 and old_stocks.clover == 0, "legacy food counters migrate to independent patch stocks")
	check(old_counters.available("berries", 1007, old_stocks) == 1, "legacy cadence does not grant stock early")
	check(old_counters.available("berries", 1008, old_stocks) == 2, "legacy cadence resumes without losing its elapsed fraction")
	old_stocks.berries = 0
	old_counters.advance_to(900, old_stocks)
	check(old_stocks.berries == 0, "a backward clock never grants forage stock")
	var catchup = ECOLOGY.new()
	var catchup_stocks: Dictionary = catchup.reset(0)
	catchup_stocks.berries = 0
	catchup_stocks.clover = 0
	catchup.advance_to(CALENDAR.DAYS_PER_YEAR * CALENDAR.DAY_MINUTES * 5, catchup_stocks)
	check(catchup_stocks.berries == 4 and catchup_stocks.clover == 4, "long seasonal catch-up respects unchanged patch caps")
	print("Forage ecology checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
