extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var directory := "user://mailbox-suggestion-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var alder: GladeResident = world._conversation_resident("alder")
	world.minute = 22 * 60
	alder.spot = GladeWorld.LANDMARKS.home
	alder.position = alder.spot
	alder.intent = ""
	alder.until = world.minute - 1
	var first_text := "The moss beside the trail was bright."
	var second_text := "I saw the brook catch the evening light."
	check(world.leave_note(first_text), "save the first unread note")
	var first_minute := int(world.notes[0].minute)
	world.minute += GladeWorld.DAY
	check(world.leave_note(second_text), "save a second unread note on a later day")
	var second_minute := int(world.notes[1].minute)

	world.advance()
	check(not world.notes[0].read and not world.notes[1].read and alder.intent == "",
		"the local routine does not read mail for Alder")
	var request: Dictionary = _request_for(world, "alder")
	var mailbox: Dictionary = request.get("mailbox", {})
	check(mailbox.get("unread_count") == 2 and mailbox.get("oldest_unread_day") == 1,
		"Alder's facts include unread count and the oldest message day")
	check(request.get("offered_actions", []).has("read"),
		"the mailbox action is offered while Alder is idle at night")
	check(not JSON.stringify(request).contains(first_text)
		and not JSON.stringify(request).contains(second_text),
		"unread note text stays private in inference context")

	var post_cell := world._cell(GladeWorld.LANDMARKS.post)
	world.map_grid.set_point_solid(post_cell, true)
	var unreachable_context: Dictionary = _request_for(world, "alder")
	check(not unreachable_context.get("offered_actions", []).has("read")
		and not world._can_do(alder, "read"),
		"an unreachable post is not offered as a mailbox action")
	world.apply_thoughts({"alder": {"thought": "A note may be waiting.", "action": "read"}},
		{}, {"alder": request})
	check(alder.intent == "" and world.notes[0].read == false and world.notes[1].read == false,
		"a stale read proposal is rejected when the current route is blocked")
	world.map_grid.set_point_solid(post_cell, false)

	request = _request_for(world, "alder")
	world.apply_thoughts({"alder": {"thought": "I should visit the letter post.", "action": "read"}},
		{}, {"alder": request})
	check(alder.intent == "read" and alder.goal_target == "post"
		and not alder.trail.is_empty() and alder.trail.back() == GladeWorld.LANDMARKS.post,
		"a validated proposal routes Alder to the post using the navigation path")
	check(not world.notes[0].read and not world.notes[1].read,
		"mail remains unread while Alder is travelling")
	for tick in 64:
		world.advance()
		if world.notes[0].read:
			break
	check(world.notes[0].read and not world.notes[1].read,
		"arrival reads only the oldest message once")
	check(world.notes[0].text == first_text and int(world.notes[0].minute) == first_minute
		and str(world.notes[0].get("reply", "")).is_empty()
		and world.notes[1].text == second_text and int(world.notes[1].minute) == second_minute,
		"reading preserves both note records and writes no authored reply")

	check(world.persist(), "persist the read and unread mailbox state")
	var saved: Dictionary = world.journal.read("world")
	check(saved.notes.size() == 2 and saved.notes[0].read and not saved.notes[1].read
		and saved.notes[0].text == first_text and saved.notes[1].text == second_text,
		"the saved note history retains full text and per-message read state")
	world.free()

	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	reopened.set_process(false)
	var reopened_alder: GladeResident = reopened._conversation_resident("alder")
	check(reopened.notes.size() == 2 and reopened.notes[0].read and not reopened.notes[1].read
		and reopened.notes[0].text == first_text and reopened.notes[1].text == second_text
		and str(reopened.notes[0].get("reply", "")).is_empty(),
		"read, unread, and complete note history survive reopening with no authored reply")
	reopened_alder.spot = GladeWorld.LANDMARKS.home
	reopened_alder.position = reopened_alder.spot
	reopened_alder.trail.clear()
	reopened_alder.intent = ""
	reopened_alder.goal_activity = ""
	reopened_alder.goal_target = ""
	reopened_alder.hunger = 24.0
	reopened_alder.until = reopened.minute - 1
	var reopened_request: Dictionary = _request_for(reopened, "alder")
	check(reopened_request.mailbox.unread_count == 1
		and reopened_request.offered_actions.has("read"),
		"reopened unread mail remains actionable")
	reopened.apply_thoughts(
		{"alder": {"thought": "There is one more note to read.", "action": "read"}},
		{}, {"alder": reopened_request})
	for tick in 64:
		reopened.advance()
		if reopened.notes[1].read:
			break
	check(reopened.notes[1].read and str(reopened.notes[1].get("reply", "")).is_empty()
		and reopened.notes[1].text == second_text and int(reopened.notes[1].minute) == second_minute,
		"the next proposal reads the next message without rewriting its history")
	var events_after_read := reopened.events.size()
	reopened.apply_thoughts(
		{"alder": {"thought": "There is one more note to read.", "action": "read"}},
		{}, {"alder": reopened_request})
	check(reopened.events.size() == events_after_read and reopened.notes[1].read,
		"a stale repeat proposal cannot read the same message again")
	check(reopened.persist(), "persist the fully read mailbox")
	reopened.free()

	print("Mailbox suggestion smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _request_for(world: GladeWorld, id: String) -> Dictionary:
	for entry: Dictionary in world.perception(false):
		if entry.get("id") == id:
			return entry
	return {}

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
