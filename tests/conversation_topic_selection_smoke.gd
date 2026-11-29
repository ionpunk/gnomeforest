extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const DAY := 1440
const RAIN_TOPIC := "rain:hazel:9:Brook"
const BRAMBLE_RAIN_TOPIC := "rain:bramble:10:Fern Marsh"
const ACTION_TOPIC := "action:pip:10:forage"
const PRIVATE_NOTE := "secret note text must never enter a chosen topic record"

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _run_selection_checks()
	print("Conversation topic selection smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _run_selection_checks() -> void:
	var directory := "user://conversation-topic-selection-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	world.minute = 10 * DAY + 60
	for actor: GladeResident in world.cast:
		if actor.id == "ripple":
			continue
		actor.spot = WORLD.LANDMARKS.stump
		actor.position = WORLD.LANDMARKS.stump
		actor.intent = "social"
		actor.trail.clear()
	world.weather_memory_facts = {
		"pip": [{"kind": "shared", "day": 9, "region": "Brook", "speaker_id": "hazel",
			"source_witness_id": "hazel", "speaker_label": "Hazel",
			"fact": "the source text is factual memory only"}]
	}
	var pip_memories: Array = world.weather_memory_facts["pip"]
	var bramble_memory := {"kind": "shared", "day": 10, "region": "Fern Marsh",
		"speaker_id": "bramble", "source_witness_id": "bramble", "speaker_label": "Bramble",
		"fact": "second witnessed fact"}
	pip_memories.append(bramble_memory)
	world.resident_trace_ledger.traces = [{"action": "forage", "resident_id": "pip",
		"location": [240.0, 176.0], "minute": 10 * DAY + 20}]
	world.notes = [{"text": PRIVATE_NOTE, "minute": 10 * DAY, "read": false}]
	var events_before: Array = world.events.duplicate(true)
	var notes_before: Array = world.notes.duplicate(true)
	var bonds_before := _bond_snapshot(world)
	var candidates := world.conversation_topic_candidates()
	check(_has_topic(candidates, RAIN_TOPIC) and _has_topic(candidates, BRAMBLE_RAIN_TOPIC)
		and _has_topic(candidates, ACTION_TOPIC),
		"world exposes current resolver candidates without copying source prose")
	pip_memories.pop_back()
	check(not world.select_conversation_topic("bramble", "pip", BRAMBLE_RAIN_TOPIC),
		"selection revalidation rejects a rain topic after its shared evidence is removed")
	pip_memories.append(bramble_memory)
	var first_revision: int = world.journal.revision
	check(world.select_conversation_topic("hazel", "pip", RAIN_TOPIC),
		"a current shared-rain topic can be chosen by its witnessed pair at a real stump meeting")
	check(world.chosen_conversation_topics.size() == 1
		and world.chosen_conversation_topics[0].pair == ["hazel", "pip"]
		and world.chosen_conversation_topics[0].day == 10
		and world.chosen_conversation_topics[0].topic_day == 9
		and world.chosen_conversation_topics[0].kind == "shared_rain",
		"the saved choice stores canonical pair, choice day, source day, and topic kind")
	check(not JSON.stringify(world.chosen_conversation_topics).contains(PRIVATE_NOTE)
		and not world.chosen_conversation_topics[0].has("text")
		and not world.chosen_conversation_topics[0].has("fact"),
		"chosen topic records contain no visitor note or copied prose")
	check(world.events == events_before and world.notes == notes_before
		and _bond_snapshot(world) == bonds_before,
		"topic choice does not create an event, alter notes, or change resident bonds")
	var revision_after_choice: int = world.journal.revision
	check(revision_after_choice > first_revision,
		"a successful topic choice persists through the world save schema")
	check(not world.select_conversation_topic("pip", "hazel", RAIN_TOPIC)
		and world.chosen_conversation_topics.size() == 1
		and world.journal.revision == revision_after_choice,
		"same pair/day/topic selection is deduplicated without another save")
	check(not world.select_conversation_topic("hazel", "hazel", RAIN_TOPIC)
		and not world.select_conversation_topic("hazel", "unknown", RAIN_TOPIC)
		and not world.select_conversation_topic("hazel", "ripple", RAIN_TOPIC),
		"same-resident, unknown, and nonresident pairs are rejected")
	check(not world.select_conversation_topic("pip", "moss", "action:pip:10:invalid"),
		"a forged or unavailable topic ID is rejected")
	var moss: GladeResident = _resident(world, "moss")
	moss.spot = WORLD.LANDMARKS.marsh
	moss.position = moss.spot
	check(not world.select_conversation_topic("pip", "moss", ACTION_TOPIC),
		"a pair outside a real co-present stump meeting cannot select a topic")
	moss.spot = WORLD.LANDMARKS.stump
	moss.position = moss.spot
	check(world.select_conversation_topic("pip", "moss", ACTION_TOPIC),
		"a current action topic can be chosen by a present pair containing its resident")
	check(not world.select_conversation_topic("moss", "pip", ACTION_TOPIC),
		"the same action topic cannot be selected twice by the same pair and day")
	check(world.select_conversation_topic("hazel", "pip", ACTION_TOPIC),
		"a different pair can choose the same topic on the same day")
	world.minute += DAY
	check(world.select_conversation_topic("moss", "pip", ACTION_TOPIC),
		"the same pair can choose the still-eligible topic on a different day")
	var minute_before_stale_check: int = world.minute
	world.minute += (world.conversation_topic_resolver.MAX_AGE_DAYS + 1) * DAY
	check(not world.select_conversation_topic("pip", "owl", ACTION_TOPIC),
		"selection revalidation rejects a topic that aged out of the resolver window")
	world.minute = minute_before_stale_check
	var saved_choices: Array[Dictionary] = world.chosen_conversation_topics.duplicate(true)
	check(world.persist(), "topic choices and fixture state save before reopening")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	reopened.set_process(false)
	check(reopened.chosen_conversation_topics == saved_choices,
		"chosen topic records survive save/reopen")
	check(not reopened.select_conversation_topic("moss", "pip", ACTION_TOPIC),
		"reopen preserves the current-day pair/topic deduplication key")
	var legacy_save: Dictionary = reopened.journal.read("world")
	legacy_save.erase("chosen_conversation_topics")
	check(reopened.journal.write("world", legacy_save), "legacy fixture omits topic-choice state")
	reopened.free()
	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	legacy.set_process(false)
	check(legacy.chosen_conversation_topics.is_empty(),
		"older saves without topic-choice state restore safely to an empty history")
	check(not legacy.conversation_topic_candidates().is_empty(),
		"legacy restoration leaves resolver topics available for future choices")
	legacy.free()
	await process_frame
	var absolute_directory := ProjectSettings.globalize_path(directory)
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file))
	DirAccess.remove_absolute(absolute_directory)

func _resident(world: GladeWorld, resident_id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == resident_id:
			return actor
	return null

func _bond_snapshot(world: GladeWorld) -> Dictionary:
	var snapshot: Dictionary = {}
	for actor: GladeResident in world.cast:
		if actor.id != "ripple":
			snapshot[actor.id] = actor.relationships.duplicate(true)
	return snapshot

func _has_topic(topics: Array[Dictionary], topic_id: String) -> bool:
	for topic: Dictionary in topics:
		if str(topic.get("topic_id", "")) == topic_id:
			return true
	return false

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
