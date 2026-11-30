extends SceneTree

# Checks the extra context facts in a resident's surroundings: sky changes, neighbours' activity,
# recent signs of other residents, and ripe food or crops. Each must appear when true, stay out
# when not, and keep the summary within the size budget. Canned world state only, no model.

const GLADE := preload("res://glade.tscn")
const WEATHER_CYCLE := preload("res://scripts/weather_cycle.gd")
const SUMMARY_BUDGET := 1000  # Characters of JSON per resident, with every list full.

var failures := 0

func _initialize() -> void:
	await process_frame
	_check_sections_unit()
	await _check_world()
	print("Context facts smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check_sections_unit() -> void:
	var from := Vector2(320, 320)
	var sightings := [
		{"kind": &"neighbours", "pos": from, "id": "me", "name": "Me", "state": "resting"},
		{"kind": &"neighbours", "pos": from + Vector2(160, 0), "id": "a", "name": "Aster", "state": "foraging"},
		{"kind": &"neighbours", "pos": from + Vector2(-96, 0), "id": "b", "name": "Birch", "state": "waiting"},
		{"kind": &"neighbours", "pos": from + Vector2(0, 400), "id": "c", "name": "Far", "state": "napping"},
		{"kind": &"neighbours", "pos": from + Vector2(0, 32), "id": "d", "name": "Dill", "state": "humming"},
		{"kind": &"neighbours", "pos": from + Vector2(32, 32), "id": "e", "name": "Elm", "state": "humming"},
		{"kind": &"tall_grass", "pos": from + Vector2(0, -32), "name": "tall grass patch"},
	]
	var summary := SituationalAwareness.summarize(sightings, from, SituationalAwareness.KINDS, "me")
	var names: Array = summary.get("neighbours", []).map(func(entry: Dictionary) -> String: return entry.what)
	check(names.size() == 3, "neighbours are capped at three (%s)" % str(names))
	check(not names.any(func(what: String) -> bool: return what.begins_with("Me")),
		"the resident itself is never its own neighbour")
	check(names[0].begins_with("Dill") and "(humming)" in names[0], "the nearest neighbour leads with what it is doing")
	check(not names.any(func(what: String) -> bool: return what.begins_with("Far")),
		"a neighbour beyond eight tiles is not listed")
	check(summary.close_by.size() == 1 and summary.close_by[0].what == "tall grass patch",
		"neighbours do not crowd the close_by list")
	check(SituationalAwareness.where(Vector2(200, 0)) == "east, farther off", "far neighbours read farther off")
	var none := SituationalAwareness.summarize([sightings[0]], from, SituationalAwareness.KINDS, "me")
	check(not none.has("neighbours") and SituationalAwareness.is_blank(none), "no neighbours leaves the key out")
	check(not SituationalAwareness.is_blank({"radius_tiles": 8, "density": {}, "sky_change": "x"}),
		"a sky change alone keeps the summary")
	var facts := SituationalAwareness.facts({"neighbours": [{"what": "Aster (foraging)", "where": "east, close"}],
		"recent_signs": [{"what": "Pip foraged berries (10 minutes ago)", "where": "west, close"}],
		"sky_change": "gentle drizzle began just now"})
	check(facts.size() == 3, "new facts feed the per-thought focus hints")

func _check_world() -> void:
	var directory := ProjectSettings.globalize_path("user://context-facts-smoke-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	var world: GladeWorld = glade.world
	world.set_process(false)
	var hazel: GladeResident = _resident(world, "hazel")
	var pip: GladeResident = _resident(world, "pip")
	var bramble: GladeResident = _resident(world, "bramble")
	check(hazel != null and pip != null and bramble != null, "the residents this test looks up exist in the world")
	if hazel == null or pip == null or bramble == null:
		return
	check(not _surroundings(world, "hazel").is_empty(), "the perception lists Hazel with surroundings")
	var glade_center := Vector2(hazel.spot)
	var garden_key: String = world._garden_key(hazel)
	check(not garden_key.is_empty(), "Hazel has a homestead garden")
	var lifecycle: GardenLifecycle = world.homestead_gardens.lifecycle(garden_key)
	var garden_name := str(world.THOUGHT_LANDMARK_NAMES["%s_garden" % garden_key])

	# Baseline: nothing special is true, so none of the new keys appear.
	world.foods.berries = 0
	world.foods.clover = 0
	world.resident_trace_ledger.traces.clear()
	var clear := _surroundings(world, "hazel")
	check(not clear.has("sky_change"), "no sky change is reported before the weather has changed")
	check(not clear.has("recent_signs"), "no recent signs when nobody left any")
	check(not _close_names(clear).any(func(what: String) -> bool: return "ripe" in what or "ready" in what),
		"no ripe food or crops listed when none exist")
	var typical_before := JSON.stringify(clear).length()

	# Sky change.
	world._observe_weather_change()  # Records the current weather as the starting point.
	check(not _surroundings(world, "hazel").has("sky_change"), "the first observation is not a change")
	var natural: int = world.weather_cycle.weather_type
	var target: int = WEATHER_CYCLE.WeatherType.DRIZZLE if natural != WEATHER_CYCLE.WeatherType.DRIZZLE \
		else WEATHER_CYCLE.WeatherType.CLEAR
	world.set_manual_weather(target)
	var sky: String = str(_surroundings(world, "hazel").get("sky_change", ""))
	var expected_phrase := "gentle drizzle began" if target == WEATHER_CYCLE.WeatherType.DRIZZLE else "the sky cleared"
	check(sky == expected_phrase + " just now", "a fresh weather change reads just now (%s)" % sky)
	world.minute += 40
	sky = str(_surroundings(world, "hazel").get("sky_change", ""))
	check(sky == expected_phrase + " a little while ago", "an older change reads a little while ago (%s)" % sky)
	world.minute += 200
	check(not _surroundings(world, "hazel").has("sky_change"), "an old weather change is no longer mentioned")
	world.minute -= 240

	# Weather change survives a save round trip and tolerates old or damaged saves.
	world._restore_weather_change(world.weather_seen, world.weather_changed.duplicate())
	check(world._sky_change_text() == expected_phrase + " just now", "the sky change restores from a save")
	world._restore_weather_change(null, null)
	check(world._sky_change_text().is_empty() and world.weather_seen == -1, "an older save without it restores cleanly")
	world._restore_weather_change("x", {"from": 9, "to": "no", "minute": -4})
	check(world._sky_change_text().is_empty(), "damaged weather data is ignored")
	world._restore_weather_change(target, {"from": natural, "to": target, "minute": world.minute + 50})
	check(world._sky_change_text().is_empty(), "a change dated after now is ignored")

	# Neighbours.
	pip.spot = hazel.spot + Vector2(64, 0)
	bramble.spot = hazel.spot + Vector2(900, 0)
	var neighbours: Array = _surroundings(world, "hazel").get("neighbours", [])
	var pip_line: String = ""
	for entry: Dictionary in neighbours:
		if str(entry.what).begins_with(pip.label):
			pip_line = str(entry.what)
	var doing: String = world.activity(pip)
	check(pip_line == "%s (%s)" % [pip.label, doing.left(1).to_lower() + doing.substr(1)],
		"a nearby neighbour is listed with what they are doing (%s)" % pip_line)
	check(not str(neighbours).contains(hazel.label), "a resident never sees themselves as a neighbour")
	check(not str(neighbours).contains(bramble.label), "a distant resident is not listed")
	check(not str(_surroundings(world, "pip").get("neighbours", [])).contains(pip.label),
		"the other resident also leaves themselves out")

	# Recent signs of others.
	world.resident_trace_ledger.record("forage", "pip", hazel.spot + Vector2(40, 0), world.minute - 20)
	world.resident_trace_ledger.record("graze", "bramble", hazel.spot + Vector2(-40, 0), world.minute - 400)
	world.resident_trace_ledger.record("forage", "hazel", hazel.spot, world.minute - 5)
	var signs: Array = _surroundings(world, "hazel").get("recent_signs", [])
	check(signs.size() == 1 and signs[0].what == "%s foraged berries (20 minutes ago)" % pip.label,
		"another resident's recent trace is listed with its age (%s)" % str(signs))
	check(not str(_surroundings(world, "pip").get("recent_signs", [])).contains(pip.label),
		"a resident's own traces are not offered back as signs")
	world.resident_trace_ledger.traces.clear()
	check(not _surroundings(world, "hazel").has("recent_signs"), "signs disappear with no traces")

	# Ripe food and crops.
	var berry_spot: Vector2 = world.LANDMARKS.berries
	hazel.spot = berry_spot
	world.foods.berries = 3
	check("berry patch (3 ripe)" in _close_names(_surroundings(world, "hazel")),
		"a stocked berry patch nearby reads ripe (%s)" % str(_close_names(_surroundings(world, "hazel"))))
	world.foods.berries = 0
	check(not _close_names(_surroundings(world, "hazel")).any(func(what: String) -> bool: return what.begins_with("berry patch")),
		"an empty berry patch is not listed")
	hazel.spot = world.homestead_gardens.tend_spot(garden_key)
	var ripe_beds: Array = lifecycle.bed_ids.duplicate()
	check(not ripe_beds.is_empty(), "Hazel's garden has beds")
	for bed_id: String in ripe_beds:
		lifecycle.beds[bed_id] = {"state": "ripe", "growth_stage": 3, "crop_id": "carrot"}
	check("%s (%d carrot ripe)" % [garden_name, ripe_beds.size()] in _close_names(_surroundings(world, "hazel")),
		"ripe homestead garden crops are listed with a count (%s)" % str(_close_names(_surroundings(world, "hazel"))))
	for bed_id: String in ripe_beds:
		lifecycle.beds[bed_id] = {"state": "empty", "growth_stage": 0, "crop_id": ""}
	check(not _close_names(_surroundings(world, "hazel")).any(func(what: String) -> bool: return what.begins_with(garden_name)),
		"an unripe homestead garden is not listed")

	# Budget: every list full at once, for every resident.
	hazel.spot = glade_center
	for peer in world.cast:
		peer.spot = glade_center + Vector2(randf_range(-100, 100), randf_range(-100, 100))
	world.set_manual_weather(natural)
	for resident_id: String in ["pip", "bramble", "hazel", "moss", "owl", "scratchy"]:
		world.resident_trace_ledger.record("forage_insects", resident_id, glade_center + Vector2(20, 20), world.minute - 55)
	world.foods.berries = 4
	world.foods.clover = 4
	for bed_id: String in lifecycle.bed_ids.duplicate():
		lifecycle.beds[bed_id] = {"state": "ripe", "growth_stage": 3, "crop_id": "carrot"}
	var largest := 0
	for entry: Dictionary in world.perception(false):
		largest = maxi(largest, JSON.stringify(entry.surroundings).length())
	print("INFO typical summary %d -> %d characters; crowded worst case %d (budget %d)" % [
		typical_before, JSON.stringify(_surroundings(world, "hazel")).length(), largest, SUMMARY_BUDGET])
	check(largest < SUMMARY_BUDGET, "the summary stays within budget with every list full (%d characters)" % largest)
	var prompt: Array[Dictionary] = glade.brain._prompt_context(world.perception(false), 2)
	check(prompt[0].world_context.has("surroundings") and GladeBrain.SYSTEM.contains("neighbours"),
		"the prompt carries and explains the new facts")
	glade.queue_free()
	await process_frame

func _resident(world: GladeWorld, id: String) -> GladeResident:
	for actor in world.cast:
		if actor.id == id:
			return actor
	return null

func _surroundings(world: GladeWorld, id: String) -> Dictionary:
	for entry: Dictionary in world.perception(false):
		if entry.id == id:
			return entry.surroundings
	return {}

func _close_names(summary: Dictionary) -> Array:
	return summary.get("close_by", []).map(func(entry: Dictionary) -> String: return str(entry.what))

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
