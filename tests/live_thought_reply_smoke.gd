extends SceneTree

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	await process_frame
	var completed: bool = await _check_live_reply()
	if not completed:
		failures += 1
	print("Live thought reply smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check_live_reply() -> bool:
	var server := TCPServer.new()
	if server.listen(0, "127.0.0.1") != OK:
		push_error("Could not start the loopback reply fixture.")
		return false
	var directory := "user://live-thought-reply-%d" % Time.get_ticks_usec()
	var absolute_directory := ProjectSettings.globalize_path(directory)
	DirAccess.make_dir_recursive_absolute(absolute_directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = absolute_directory
	root.add_child(glade)
	var world: GladeWorld = glade.world
	world.set_process(false)
	world.minute = 500
	var himp := world.cast[0] as GladeResident
	himp.relationships["pip"] = 2
	world.cast[1].relationships["himp"] = 2
	world._set_thought(himp, "I was already thinking about the garden.")
	world._choose(himp, "garden")
	world.set_manual_weather(0)
	var brain: GladeBrain = glade.brain
	brain.configure({"mode": 1, "url": "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port(),
		"model": "fixture", "share_note": false}, "")
	brain.http.timeout = 5.0
	for i in range(10):
		himp.add_thought("Earlier thought %d. " % i + "I should give that some more thought. ".repeat(6), false)
	var source_context := world.perception(false)
	var history := himp.recent_thoughts()
	var local_entry: Dictionary = brain._prompt_context(source_context, 1)[0]
	var local_history: Array = local_entry.world_context.recent_thoughts.items
	var cloud_entry: Dictionary = brain._prompt_context(source_context, 2)[0]
	check(local_history.size() == 10 and local_history.front().begins_with("Earlier thought 0.")
		and local_history.back().begins_with("Earlier thought 9.") and local_history.back().length() <= 97,
		"local prompt fits ten chronological history excerpts")
	check(cloud_entry.world_context.recent_thoughts.items == history
		and cloud_entry.world_context.recent_thoughts.order == "oldest_to_newest"
		and cloud_entry.character.name == himp.label
		and cloud_entry.character.species == himp.species
		and cloud_entry.character.personality == himp.profile_personality()
		and cloud_entry.world_context.needs.hunger_level == "satisfied"
		and himp.recent_thoughts() == history, "cloud context and resident history keep full text")
	check(cloud_entry.offered_goals.has({"activity": "brook", "target": "brook"})
		and GladeBrain.SYSTEM.contains("goal copied from offered_goals")
		and cloud_entry.world_context.relationships == [{"resident": "Fluffy", "familiarity": 2}]
		and GladeBrain.SYSTEM.contains("known relationships")
		and GladeBrain.SYSTEM.contains("ID of a resident named in world_context.relationships"),
		"the model prompt explains grounded goal selection from resident context")
	var trace_recent := [
		"The darkest berries are always the sweetest.",
		"The carrots have put on another leaf.",
		"The water has its own slow conversation.",
		"The darkest berries are always the sweetest.",
		"The carrots have put on another leaf.",
		"The hut smells faintly of rain.",
		"The carrots have put on another leaf. I'll check them again tomorrow.",
		"The hut smells faintly of rain.",
		"The darkest berries are always the sweetest.",
		"I remember how sweet the berries were last time."
	]
	trace_recent.reverse()
	himp.restore_thought(trace_recent[0], trace_recent)
	world._choose(himp, "garden")
	var trace_response := "The carrots have put on another leaf. I'll check them again tomorrow. " \
		+ "The hut smells faintly of rain. I'll keep tending them carefully."
	var trace_outcome := await _reply(glade, server, {"himp": {"thought": trace_response}},
		func() -> void: pass)
	var accepted_trace_thought := "I'll keep tending them carefully."
	check(trace_outcome and himp.thought == accepted_trace_thought
		and himp.thought_history[0] == accepted_trace_thought
		and himp.thought_history[1] == trace_recent[0],
		"the captured raw reply drops exact old sentences before updating current thought and newest-first history")
	check(glade.thought.text == "“%s”" % accepted_trace_thought
		and glade.thought_history_label.text.contains(trace_recent[0]),
		"the resident UI shows the accepted sentence as current and keeps prior text in history")
	var first_line := "The glade feels like a good place to slow down."
	var arrival_state := {"thought": ""}
	var outcome := await _reply(glade, server, {"himp": {"thought": first_line, "action": "brook"}},
		func() -> void:
			check(glade.thought_requests.himp.activity.begins_with("Walking"), "timer captures the live traveling resident")
			check("brook" in glade.thought_requests.himp.offered_actions, "the pending reply includes an offered action")
			world._process(GladeWorld.STEP * 22 + 0.01)
			check(himp.trail.is_empty() and world.activity(himp) == "Tending the garden", "the resident arrives during inference")
			arrival_state.thought = himp.thought)
	check(outcome, "the deterministic delayed inference fixture receives its response")
	check(himp.thought == arrival_state.thought and himp.thought != first_line,
		"a slow reply is discarded when the resident's activity and thought history have changed")
	check(glade.brain_status == "No new current thoughts",
		"discarding a stale batch is reported without replacing the last thought")
	check(himp.intent == "garden", "a stale proposal cannot redirect the resident after arrival")
	var current_line := "I can tend this patch a little longer."
	outcome = await _reply(glade, server, {"himp": {"thought": current_line, "action": "brook"}},
		func() -> void: check(world.leave_note("A new letter"), "an unread letter arrives during inference"))
	check(outcome and himp.thought == current_line and himp.intent == "garden",
		"the thought is delivered while the simulation independently rejects an action blocked by a new note")
	var last_delivered := himp.thought
	outcome = await _reply(glade, server, {"himp": {"thought": "The skies are clear."}},
		func() -> void: world.set_manual_weather(1))
	check(outcome and himp.thought == last_delivered and glade.brain_status == "No new current thoughts",
		"a weather change rejects a stale reply and preserves the last delivered thought")
	for note: Dictionary in world.notes:
		note.read = true
	var goal_line := "The brook can slow my thoughts for a while."
	outcome = await _reply(glade, server, {"himp": {"thought": goal_line,
		"goal": {"activity": "brook", "target": "brook"}}}, func() -> void: pass)
	check(outcome and himp.thought == goal_line and himp.intent == "brook"
		and himp.goal_activity == "brook" and himp.goal_target == "brook"
		and not himp.trail.is_empty(),
		"an inference goal with exact activity and target routes after current-state validation")
	var catch_up_line := "The evening is quiet around my den."
	check(himp.thought_bubble.visible, "the accepted inference thought is visible before catch-up")
	outcome = await _reply(glade, server, {"himp": {"thought": catch_up_line}},
		func() -> void: world._catching_up = true)
	check(outcome and himp.thought == catch_up_line
		and himp.thought_history.front() == catch_up_line
		and glade.thought.text == "“%s”" % catch_up_line
		and glade.thought_history_label.text.contains(goal_line)
		and not himp.thought_bubble.visible,
		"accepted raw thought updates history and selected UI without leaving the prior bubble visible during catch-up")
	world._catching_up = false
	glade.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(absolute_directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file))
	DirAccess.remove_absolute(absolute_directory)
	return true

func _reply(glade, server: TCPServer, entries: Dictionary, advance: Callable) -> bool:
	glade.thought_timer.one_shot = true
	glade.thought_timer.start(0.01)
	var deadline := Time.get_ticks_msec() + 3000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	var peer := server.take_connection()
	if peer == null:
		push_error("The timer request did not reach the loopback reply fixture.")
		return false
	advance.call()
	var body := JSON.stringify({"choices": [{"message": {"content": JSON.stringify(entries)}}]})
	var message := "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n%s" % [
		body.to_utf8_buffer().size(), body]
	if peer.put_data(message.to_utf8_buffer()) != OK:
		push_error("Could not write the loopback reply.")
		return false
	var reply: Array = await glade.brain.finished
	return reply[0] == entries and reply[1] == "Model connected"

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
