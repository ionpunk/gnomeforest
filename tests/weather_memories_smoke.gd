extends SceneTree

const WEATHER_MEMORIES := preload("res://scripts/weather_memories.gd")
const WORLD := preload("res://scripts/world.gd")
const JOURNAL := preload("res://scripts/journal.gd")
const DAY := 1440

var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_check_memory_rules()
	await _check_world_memory()
	print("Weather memory smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _check_memory_rules() -> void:
	var helper := WEATHER_MEMORIES.new()
	var facts: Dictionary = {}
	var residents: Array[Dictionary] = [
		{"id": "active", "intent": "brook", "outdoors": true},
		{"id": "walker", "intent": "western_walk", "outdoors": true},
		{"id": "resting", "intent": "den", "outdoors": true},
		{"id": "sheltering", "intent": "marsh_rest", "outdoors": true},
		{"id": "inside", "intent": "brook", "outdoors": false},
	]
	helper.observe_minute(3 * DAY + 200, residents, facts)
	_check(facts.is_empty(), "clear weather creates no rain memory")
	helper.observe_minute(4 * DAY + 200, residents, facts)
	_check(facts.has("active") and facts["active"].size() == 1
		and facts.has("walker") and facts["walker"].size() == 1,
		"outdoors residents and walkers remember their first encounter during drizzle")
	_check(not facts.has("resting") and not facts.has("sheltering") and not facts.has("inside"),
		"resting, sheltering, and indoors residents do not remember rain")
	var fact_text := str(facts["active"][0].get("fact", ""))
	_check(fact_text.contains("gentle rain") and fact_text.contains("Wild Deep") and fact_text.contains("day 5"),
		"the saved rain memory is factual and carries its region and glade day")
	helper.observe_minute(4 * DAY + 900, residents, facts)
	_check(facts["active"].size() == 1, "repeated outdoor encounters add no second fact that day")
	residents.append({"id": "late", "intent": "garden", "outdoors": true})
	helper.observe_minute(4 * DAY + 901, residents, facts)
	_check(facts.has("late"), "a resident who arrives later remembers rain on their first outdoor encounter")
	_check(helper.share_firsthand("active", "Active", "resting", facts),
		"a firsthand rain memory can be shared with a companion")
	var shared: Dictionary = facts["resting"][0]
	_check(shared.kind == "shared" and shared.speaker_id == "active"
		and shared.speaker_label == "Active" and shared.source_witness_id == "active"
		and shared.day == 4 and shared.region == "Wild Deep",
		"secondhand facts preserve speaker, witness, day, and region provenance")
	_check(not helper.share_firsthand("resting", "Resting", "inside", facts),
		"secondhand facts cannot be relayed as firsthand")
	_check(not helper.share_firsthand("active", "Active", "resting", facts),
		"a recipient hears the same firsthand fact only once")
	residents[2].intent = "brook"
	residents[2].outdoors = true
	helper.observe_minute(4 * DAY + 902, residents, facts)
	_check(facts["resting"].size() == 2 and facts["resting"][0].kind == "witnessed",
		"a secondhand fact does not replace a resident's own firsthand encounter")
	var next_drizzle: Array[Dictionary] = [{"id": "active", "intent": "brook", "outdoors": true}]
	helper.observe_minute(11 * DAY + 40, next_drizzle, facts)
	_check(facts["active"].size() == 2, "a different drizzle day can create one new firsthand fact")
	var restored: Dictionary = helper.restore_state(facts)
	helper.observe_minute(11 * DAY + 60, next_drizzle, restored)
	_check(restored["active"].size() == 2, "restored facts prevent duplicate records in the same drizzle day")
	_check(restored["resting"].size() == 2 and restored["resting"][1].kind == "shared",
		"save restore retains secondhand provenance and kind")
	_check(helper.restore_state({}).is_empty(), "legacy state without weather memories defaults empty")

func _check_world_memory() -> void:
	var directory := "user://weather-memory-%d" % Time.get_ticks_usec()
	_check(DirAccess.make_dir_absolute(directory) == OK, "create an isolated weather-memory save")
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 4 * DAY + 600
	world.notes = [{"text": "A private note", "read": true}]
	world.has_visitor_acorn = true
	for actor in world.cast:
		actor.trail.clear()
		actor.until = world.minute + 30
	var himp: GladeResident = world._conversation_resident("hazel")
	himp.intent = "rest"
	himp.spot = GladeWorld.LANDMARKS.berries
	var pip: GladeResident = world._conversation_resident("pip")
	pip.intent = "den"
	pip.spot = GladeWorld.LANDMARKS.clover
	var bramble: GladeResident = world._conversation_resident("bramble")
	bramble.intent = "brook"
	bramble.spot = GladeWorld.LANDMARKS.brook
	var moss: GladeResident = world._conversation_resident("moss")
	moss.intent = "marsh_rest"
	moss.spot = GladeWorld.LANDMARKS.marsh
	world.advance()
	_check(world.weather_memory_system.recent_for("bramble", world.weather_memory_facts).size() == 1,
		"world advancement records the outdoors witness")
	_check(not world.weather_memory_facts.has("hazel") and not world.weather_memory_facts.has("pip")
		and not world.weather_memory_facts.has("moss"), "world advancement excludes resting residents")
	var bramble_memory: String = world.weather_memory_system.recent_for("bramble", world.weather_memory_facts)[0]
	_check(bramble_memory.contains("in Glade"), "world memory resolves the witness's organic map region")
	_check(world.recent_memories(bramble).has(bramble_memory), "the resident Journal receives the saved rain fact")
	var bramble_context: Dictionary = _context(world, "bramble")
	_check(bramble_context.get("recent_events", []).has(bramble_memory),
		"later thought context receives the saved rain fact")
	_check(not bramble_context.has("visitor_note"), "weather memories do not expose private notes")
	world.minute = 5 * DAY + 600
	himp.intent = "social"
	himp.spot = GladeWorld.LANDMARKS.stump
	himp.until = world.minute + 30
	bramble.intent = "social"
	bramble.spot = GladeWorld.LANDMARKS.brook
	bramble.until = world.minute + 30
	world.last_social = world.minute - 46
	world._check_social()
	_check(not world.weather_memory_facts.has("hazel"), "a resident outside a meeting cannot receive the memory")
	bramble.spot = GladeWorld.LANDMARKS.stump
	himp.hunger = 72.0
	bramble.hunger = 10.0
	world.last_social = world.minute - 46
	world._check_social()
	var shared_records: Array = world.weather_memory_facts.get("hazel", [])
	_check(shared_records.size() == 1 and shared_records[0].kind == "shared"
		and shared_records[0].speaker_id == "bramble" and shared_records[0].source_witness_id == "bramble"
		and shared_records[0].day == 4 and shared_records[0].region == "Glade",
		"a qualifying stump meeting shares only the companion's firsthand fact with provenance")
	_check(himp.hunger == 72.0 and bramble.hunger == 10.0
		and himp.last_companion_id == bramble.id and himp.thought.is_empty(),
		"weather sharing preserves hunger and records the companion without writing a thought")
	var himp_context: Dictionary = _context(world, "hazel")
	_check(himp_context.get("recent_events", []).has(shared_records[0].fact)
		and not himp_context.has("visitor_note"),
		"the recipient can recall the shared fact without receiving a private note")
	world.last_social = world.minute - 46
	world._check_social()
	_check(world.weather_memory_facts["hazel"].size() == 1,
		"repeat stump meetings do not duplicate the same shared fact")
	_check(world.persist(), "persist witnessed weather memory")
	var journal := JOURNAL.new()
	journal.directory = directory
	var saved: Dictionary = journal.read("world")
	saved.saved_at = Time.get_unix_time_from_system() - WORLD.STEP * 2.0
	saved.last_social = int(saved.minute) - 46
	_check(journal.write("world", saved), "age the saved weather memory for catch-up")
	world.free()
	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var reopened_bramble: GladeResident = reopened._conversation_resident("bramble")
	_check(reopened.recent_memories(reopened_bramble).count(bramble_memory) == 1,
		"catch-up and reopening preserve one witnessed fact without duplicates")
	var reopened_himp_memories: Array = reopened.weather_memory_facts.get("hazel", [])
	var reopened_shared: Dictionary = reopened_himp_memories[0] if not reopened_himp_memories.is_empty() else {}
	_check(reopened_himp_memories.size() == 1 and reopened_shared.get("kind") == "shared"
		and reopened_shared.get("speaker_id") == "bramble" and reopened_shared.get("speaker_label") == "Bramble"
		and reopened_shared.get("source_witness_id") == "bramble" and reopened_shared.get("day") == 4
		and reopened_shared.get("region") == "Glade",
		"catch-up and reopening preserve one secondhand fact with full provenance")
	reopened.advance()
	_check(reopened.recent_memories(reopened_bramble).count(bramble_memory) == 1,
		"later outdoor minutes do not duplicate the same-day memory")
	var legacy_saved: Dictionary = reopened.journal.read("world")
	legacy_saved.erase("weather_memories")
	legacy_saved.saved_at = Time.get_unix_time_from_system() + 1.0
	_check(reopened.journal.write("world", legacy_saved), "prepare a legacy save without weather facts")
	reopened.free()
	var legacy := WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	_check(legacy.weather_memory_facts.is_empty(), "legacy world saves restore with no rain memories")
	legacy.free()
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _context(world: GladeWorld, actor_id: String) -> Dictionary:
	for entry: Dictionary in world.perception(false):
		if entry.id == actor_id:
			return entry
	return {}

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
