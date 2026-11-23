extends SceneTree

const TOPICS := preload("res://scripts/conversation_topics.gd")
const DAY := 1440

var checks := 0
var failed := 0

func _initialize() -> void:
	var resolver: ConversationTopics = TOPICS.new()
	var known: Array[String] = ["himp", "pip", "bramble", "moss"]
	var memories := {
		"himp": [
			{"kind": "witnessed", "day": 9, "region": "Brook", "source_witness_id": "himp",
				"fact": "private firsthand prose is not emitted"},
			{"kind": "shared", "day": 9, "region": "Brook", "speaker_id": "himp",
				"source_witness_id": "himp", "speaker_label": "Himp", "fact": "note text is ignored"}
		],
		"pip": [
			{"kind": "shared", "day": 9, "region": "Brook", "speaker_id": "himp",
				"source_witness_id": "himp", "speaker_label": "Himp", "fact": "same shared fact"},
			{"kind": "shared", "day": 11, "region": "Wild Deep", "speaker_id": "himp",
				"source_witness_id": "himp", "speaker_label": "Himp", "fact": "future"},
			{"kind": "shared", "day": 8, "region": "Brook", "speaker_id": "unknown",
				"source_witness_id": "unknown", "speaker_label": "Unknown", "fact": "bad source"},
			{"kind": "shared", "day": 9, "region": "Brook", "speaker_id": "himp",
				"source_witness_id": "moss", "speaker_label": "Himp", "fact": "forged source"},
			{"kind": "shared", "day": 2, "region": "Brook", "speaker_id": "himp",
				"source_witness_id": "himp", "speaker_label": "Himp", "fact": "expired"}
		]
	}
	var events: Array[Dictionary] = [
		{"action": "forage", "resident_id": "pip", "location": [80, 96], "minute": 10 * DAY + 20},
		{"action": "forage", "resident_id": "pip", "location": [80, 96], "minute": 10 * DAY + 25},
		{"action": "garden", "resident_id": "himp", "location": [112, 80], "minute": 9 * DAY + 30},
		{"minute": 10 * DAY + 40, "text": "Himp read your private note."},
		{"action": "forage", "resident_id": "stranger", "location": [80, 96], "minute": 10 * DAY + 20},
		{"action": "fly", "resident_id": "pip", "location": [80, 96], "minute": 10 * DAY + 20},
		{"action": "forage", "resident_id": "pip", "location": [INF, 96], "minute": 10 * DAY + 20},
		{"action": "forage", "resident_id": "pip", "location": [80, 96], "minute": 11 * DAY + 5},
		{"action": "forage", "resident_id": "pip", "location": [80, 96], "minute": 2 * DAY + 10}
	]
	var topics: Array[Dictionary] = resolver.resolve(memories, events, known, 10)
	check(topics.size() == 3, "only recent, validated structured facts become topics")
	check(_count_kind(topics, "shared_rain") == 1,
		"shared rain memory is included once while firsthand/private prose stays out")
	check(_count_kind(topics, "resident_action") == 2,
		"recent witnessed resident actions are included and duplicate day/action rows collapse")
	check(not _contains_text_key(topics), "topic candidates contain no copied prose or private note text")
	check(_has_topic(topics, "rain:himp:9:Brook"), "weather topic exposes stable structured identity")
	check(_has_topic(topics, "action:pip:10:forage") and _has_topic(topics, "action:himp:9:garden"),
		"action topics carry resident, day, and action fields")
	check(topics[0].day == 10 and topics[1].day == 9 and topics[2].day == 9,
		"candidates sort by newest day then stable topic id")
	check(topics == resolver.resolve(memories, events, known, 10),
		"candidate ordering is deterministic for identical shared state")
	check(resolver.resolve(memories, events, known, -1).is_empty(),
		"negative current day produces no eligible topics")
	var capped_events: Array[Dictionary] = []
	for index in 20:
		var resident_id: String = known[index / 5]
		var day := 10 - index % 5
		capped_events.append({"action": "forage", "resident_id": resident_id,
			"location": [float(index), 96.0], "minute": (day * DAY) + index})
	var capped: Array[Dictionary] = resolver.resolve({}, capped_events, known, 10)
	check(capped.size() == TOPICS.MAX_CANDIDATES, "topic output has a fixed upper bound")
	print("Conversation topics smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _count_kind(topics: Array[Dictionary], kind: String) -> int:
	var count := 0
	for topic: Dictionary in topics:
		if topic.get("kind") == kind:
			count += 1
	return count

func _has_topic(topics: Array[Dictionary], topic_id: String) -> bool:
	for topic: Dictionary in topics:
		if topic.get("topic_id") == topic_id:
			return true
	return false

func _contains_text_key(topics: Array[Dictionary]) -> bool:
	for topic: Dictionary in topics:
		if topic.has("text") or topic.has("fact") or topic.has("note"):
			return true
	return false

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
