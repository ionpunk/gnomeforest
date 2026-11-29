extends SceneTree

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	await process_frame
	_check_density_words()
	_check_unknown_kinds_appear()
	_check_close_by()
	_check_limits_and_stability()
	await _check_world_integration()
	print("Situational awareness smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _grid(kind: StringName, count: int, origin := Vector2.ZERO) -> Array:
	var sightings: Array = []
	for index in count:
		sightings.append({"kind": kind, "pos": origin + Vector2(32.0 * (index % 5), 32.0 * (index / 5))})
	return sightings

func _check_density_words() -> void:
	check(SituationalAwareness.density_word(&"trees", 0) == "none", "no trees reads none")
	check(SituationalAwareness.density_word(&"trees", 2) == "sparse", "a few trees read sparse")
	check(SituationalAwareness.density_word(&"trees", 20) == "dense", "many trees read dense")
	check(SituationalAwareness.density_word(&"rocks", 1) == "few", "one rock reads few")
	check(SituationalAwareness.density_word(&"rocks", 30) == "many", "many rocks read many")
	var summary := SituationalAwareness.summarize(_grid(&"trees", 20) + _grid(&"rocks", 2), Vector2(64, 64))
	check(summary.density.get("trees") == "dense" and summary.density.get("rocks") == "few",
		"the summary pairs each kind with its word")
	check(not summary.density.has("flowers"), "kinds that are absent are left out")

func _check_unknown_kinds_appear() -> void:
	# A brand-new kind with no table entry must still show up, named after its id.
	var summary := SituationalAwareness.summarize(_grid(&"glow_moths", 5), Vector2(64, 64))
	check(summary.density.get("glow moths") == "some",
		"a kind with no tuning still appears with the default words")
	var hidden := SituationalAwareness.summarize(_grid(&"secret", 5), Vector2(64, 64),
		{&"secret": {"hidden": true}})
	check(hidden.density.is_empty(), "a hidden kind is never reported")

func _check_close_by() -> void:
	var from := Vector2(320, 320)
	var sightings := [
		{"kind": &"tall_grass", "pos": from + Vector2(0, -32), "name": "tall grass patch"},
		{"kind": &"water", "pos": from + Vector2(64, 0), "name": "pond water"},
		{"kind": &"tall_grass", "pos": from + Vector2(500, 0), "name": "tall grass patch"},
	]
	var summary := SituationalAwareness.summarize(sightings, from)
	var close: Array = summary.get("close_by", [])
	check(close.size() == 2 and close[0].what == "tall grass patch" and close[0].where == "north, adjacent",
		"the nearest notable thing is listed first with a compass word")
	check(close[1].where == "east, close", "a farther thing within three tiles is 'close'")
	check(SituationalAwareness.where(Vector2(0, 40)) == "south, adjacent", "positive y is south")
	check(SituationalAwareness.where(Vector2(-60, -60)) == "north-west, close", "diagonals use compass words")
	var far := SituationalAwareness.summarize([{"kind": &"water", "pos": from + Vector2(600, 0)}], from)
	check(not far.has("close_by"), "nothing beyond three tiles is listed as close by")
	check(SituationalAwareness.facts(summary).size() >= 3,
		"facts turn a summary into short sentences for the prompt")

func _check_limits_and_stability() -> void:
	var sightings: Array = []
	for index in 40:
		sightings.append({"kind": StringName("kind_%02d" % index), "pos": Vector2(32, 32)})
	var summary := SituationalAwareness.summarize(sightings, Vector2(32, 32))
	check(summary.density.size() == SituationalAwareness.MAX_DENSITY_KINDS,
		"the density list is capped however many kinds exist")
	var notable: Array = []
	for index in 20:
		notable.append({"kind": &"tall_grass", "pos": Vector2(32.0 * index, 0), "name": "patch %d" % index})
	var close: Array = SituationalAwareness.summarize(notable, Vector2(0, 0)).get("close_by", [])
	check(close.size() <= SituationalAwareness.MAX_CLOSE, "the close-by list is capped")
	check(JSON.stringify(SituationalAwareness.summarize(sightings, Vector2(32, 32)))
		== JSON.stringify(summary), "the same input always gives the same summary")
	check(SituationalAwareness.summarize([], Vector2.ZERO).density.is_empty(), "no sightings gives an empty summary")

func _check_world_integration() -> void:
	var directory := ProjectSettings.globalize_path("user://awareness-smoke-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	var world: GladeWorld = glade.world
	world.set_process(false)
	var context: Array = world.perception(false)
	var every_summary := context.all(func(entry: Dictionary) -> bool: return entry.has("surroundings"))
	check(every_summary, "every resident's context carries a surroundings summary")
	var sizes := context.map(func(entry: Dictionary) -> int: return JSON.stringify(entry.surroundings).length())
	check(sizes.max() < 700, "the summary stays compact for every resident (largest %d characters)" % sizes.max())
	var forested := context.filter(func(entry: Dictionary) -> bool:
		return entry.surroundings.density.has("trees"))
	check(not forested.is_empty(), "residents in the forest are told about trees")
	# Registering a new source is all it takes to teach residents about a new kind of thing.
	var himp: GladeResident = world.cast[0]
	world.register_awareness_source(&"test_fish", func() -> Array[Dictionary]:
		var found: Array[Dictionary] = []
		for index in 6:
			found.append({"kind": &"test_fish", "pos": himp.spot + Vector2(32.0 * index, 0)})
		return found)
	var with_fish: Dictionary = world.perception(false)[0].surroundings
	check(with_fish.density.get("test fish") == "some", "a newly registered source appears without other changes")
	var brain_prompt: Array[Dictionary] = glade.brain._prompt_context(world.perception(false), 2)
	check(brain_prompt[0].world_context.has("surroundings") and GladeBrain.SYSTEM.contains("surroundings"),
		"the model prompt includes and explains the surroundings summary")
	glade.queue_free()
	await process_frame

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
