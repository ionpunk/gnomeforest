extends SceneTree

const DAY := 1440
const PRIVATE_NOTE := "private visitor note must stay hidden"

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://conversation-topic-ui-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var scene: PackedScene = load("res://glade.tscn") as PackedScene
	var glade: Node = scene.instantiate()
	(glade.get("settings_file") as GladeJournal).directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	var world: GladeWorld = glade.get("world") as GladeWorld
	world.set_process(false)
	world.minute = 10 * DAY + 60
	for actor: GladeResident in world.cast:
		if actor is GladeWorld.POND_FISH:
			continue
		actor.spot = GladeWorld.LANDMARKS.stump
		actor.position = actor.spot
		actor.intent = "social"
		actor.trail.clear()
	world.resident_trace_ledger.traces = [{"action": "forage", "resident_id": "pip",
		"location": [240.0, 176.0], "minute": 10 * DAY + 20}]
	world.notes = [{"text": PRIVATE_NOTE, "minute": 10 * DAY, "read": false}]
	glade.call("_open_resident", 13)
	(glade.get("resident_tabs") as TabContainer).current_tab = 2
	var chosen_before: Array[Dictionary] = world.chosen_conversation_topics.duplicate(true)
	var revision_before: int = world.journal.revision
	glade.call("_refresh")
	glade.call("_refresh")
	var buttons: Array = glade.get("conversation_topic_buttons")
	check(buttons.size() > 0, "eligible companion topics appear in the resident Journal tab")
	check(world.chosen_conversation_topics == chosen_before and world.journal.revision == revision_before,
		"refreshing topics does not record a choice or write a save")
	var visible_text := ""
	for button: Button in buttons:
		visible_text += button.text
	check(not visible_text.contains(PRIVATE_NOTE), "topic labels do not expose private visitor note text")
	if not buttons.is_empty():
		(buttons[0] as Button).pressed.emit()
	check(world.chosen_conversation_topics.size() == 1
		and world.chosen_conversation_topics[0].topic_id == "action:pip:10:forage",
		"choosing a displayed topic calls world revalidation and saves its factual key")
	check(str((glade.get("conversation_topic_hint") as Label).text).contains("Fluffy"),
		"the Journal confirms the selected companion without writing invented dialogue")
	var refreshed_buttons: Array = glade.get("conversation_topic_buttons")
	check(refreshed_buttons.is_empty(),
		"the selected topic disappears from the refreshed choices for that pair/day")
	check(not JSON.stringify(world.chosen_conversation_topics).contains(PRIVATE_NOTE),
		"saved UI choice contains no private note contents")
	var reopened: Node = scene.instantiate()
	(reopened.get("settings_file") as GladeJournal).directory = directory
	glade.queue_free()
	await process_frame
	root.add_child(reopened)
	await process_frame
	await process_frame
	var reopened_world: GladeWorld = reopened.get("world") as GladeWorld
	reopened_world.set_process(false)
	reopened.call("_open_resident", 13)
	var reopened_buttons: Array = reopened.get("conversation_topic_buttons")
	var duplicate_visible := false
	for button: Button in reopened_buttons:
		if str(button.text).contains("foraging"):
			duplicate_visible = true
	check(not duplicate_visible and reopened_world.chosen_conversation_topics.size() == 1,
		"save/reopen keeps the selected pair/topic deduped from the Journal choices")
	reopened.queue_free()
	await process_frame
	print("Conversation topic UI smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
