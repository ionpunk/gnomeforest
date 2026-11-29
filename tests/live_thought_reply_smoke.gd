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
	world.inference_batch_limit = 99
	world.set_process(false)
	world.minute = 500
	var hazel := world._conversation_resident("hazel")
	hazel.relationships["pip"] = 2
	world._conversation_resident("pip").relationships["hazel"] = 2
	world._set_thought(hazel, "I was already thinking about the garden.")
	world.set_manual_weather(0)
	glade._select(world.cast.find(hazel))  # the resident card follows Hazel
	var brain: GladeBrain = glade.brain
	brain.retry_repeated_thoughts = false  # Covered by thought_retry_smoke.gd.
	brain.configure({"mode": 1, "url": "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port(),
		"model": "fixture", "share_note": false}, "")
	brain.http.timeout = 5.0
	for i in range(10):
		hazel.add_thought("Earlier thought %d. " % i + "I should give that some more thought. ".repeat(6), false)
	var source_context := world.perception(false)
	var history := hazel.recent_thoughts()
	var small_context: Array[Dictionary] = [_entry_for(source_context, "hazel")]
	var local_entry: Dictionary = brain._prompt_context(small_context, 1)[0]
	var local_history: Array = local_entry.world_context.recent_thoughts.items
	var cloud_entry: Dictionary = brain._prompt_context(source_context, 2).filter(func(e: Dictionary) -> bool: return e.id == "hazel")[0]
	check(local_history.size() == 10 and local_history.front().begins_with("Earlier thought 0.")
		and local_history.back().begins_with("Earlier thought 9.") and local_history.back().length() <= 97,
		"a small local batch fits ten chronological history excerpts")
	var large_local_entry: Dictionary = brain._prompt_context(source_context, 1).filter(func(e: Dictionary) -> bool: return e.id == "hazel")[0]
	var large_local_history: Array = large_local_entry.world_context.recent_thoughts.items
	check(large_local_history.size() == 1 and large_local_history[0].begins_with("Earlier thought 9.")
		and large_local_history[0].length() <= 65, "a full local cast uses one short recent thought per resident")
	check(cloud_entry.world_context.recent_thoughts.items == history
		and cloud_entry.world_context.recent_thoughts.order == "oldest_to_newest"
		and cloud_entry.character.name == hazel.label
		and cloud_entry.character.species == hazel.species
		and cloud_entry.character.personality == hazel.profile_personality()
		and cloud_entry.world_context.needs.hunger_level == "satisfied"
		and hazel.recent_thoughts() == history, "cloud context and resident history keep full text")
	check(cloud_entry.offered_goals.has({"activity": "brook", "target": "brook"})
		and GladeBrain.SYSTEM.contains("action ID from offered_actions")
		and cloud_entry.world_context.relationships.has({"id": "pip", "resident": "Fluffy", "familiarity": 2})
		and GladeBrain.SYSTEM.contains("known relationships")
		and GladeBrain.SYSTEM.contains("ID of a resident named in world_context.relationships"),
		"the model prompt explains grounded goal selection from resident context")
	var trace_recent := [
		"The darkest berries are always the sweetest.",
		"The carrots have put on another leaf.",
		"The water has its own slow conversation.",
		"The darkest berries are always the sweetest.",
		"The carrots have put on another leaf.",
		"The clearing smells faintly of rain.",
		"The carrots have put on another leaf. I'll check them again tomorrow.",
		"The clearing smells faintly of rain.",
		"The darkest berries are always the sweetest.",
		"I remember how sweet the berries were last time."
	]
	trace_recent.reverse()
	hazel.restore_thought(trace_recent[0], trace_recent)
	var trace_response := "The carrots have put on another leaf. I'll check them again tomorrow. " \
		+ "The clearing smells faintly of rain. I'll keep tending them carefully."
	var trace_outcome := await _reply(glade, server, {"hazel": {"thought": trace_response}},
		func() -> void: pass)
	var accepted_trace_thought := trace_response  # Partly new wording keeps the whole thought.
	check(trace_outcome and hazel.thought == accepted_trace_thought
		and hazel.thought_history[0] == accepted_trace_thought
		and hazel.thought_history[1] == trace_recent[0],
		"a captured reply with some new wording is kept whole and updates current thought and newest-first history")
	check(glade.thought.text == "“%s”" % accepted_trace_thought
		and glade.thought_history_label.text.contains(trace_recent[0]),
		"the resident UI shows the accepted thought as current and keeps prior text in history")
	var decision := "I want to tend the garden."
	var outcome := await _reply(glade, server, {"hazel": {"thought": decision, "action": "garden"}},
		func() -> void: world.advance())
	check(outcome and hazel.intent == "garden" and not hazel.trail.is_empty() and hazel.thought == decision,
		"a model tick selects a reachable garden interaction")
	var garden_before := _tendings(world)
	outcome = await _reply(glade, server, {"hazel": {"thought": "Switching now.", "action": "brook"}},
		func() -> void: check(not glade.thought_requests.has("hazel"), "traveling residents skip the next batch"))
	check(outcome and hazel.intent == "garden" and hazel.thought == decision, "unsolicited entries cannot interrupt a route")
	for step in 130:
		world.advance()
	check(_tendings(world) == garden_before + 1 and world.ready_for_decision(hazel) and hazel.thought == decision,
		"one approved route delivers exactly one effect and waits without authoring a thought")
	var next := _entry_for(world.perception(false, true), "hazel")
	check(next.last_action_result.contains("tended") and next.recent_thoughts.back() == decision,
		"the next tick sees the actual result and preceding intention")
	var goal_line := "I want to stay by the carrots."
	outcome = await _reply(glade, server, {"hazel": {"thought": goal_line, "goal": {"activity": "garden", "target": "bogus"}}}, func() -> void: pass)
	check(outcome and hazel.thought == goal_line and world.ready_for_decision(hazel) and _tendings(world) == garden_before + 1,
		"an unoffered target leaves Hazel waiting")
	outcome = await _reply(glade, server, {"hazel": {"thought": decision, "action": "garden"}}, func() -> void: pass)
	check(outcome and _tendings(world) == garden_before + 2 and glade.brain.available,
		"a repeated thought can accompany a new validated action at the same location")
	for step in 25:
		world.advance()
	var catch_up_line := "The evening is quiet around my den."
	check(hazel.thought_bubble.visible, "the accepted inference thought is visible before catch-up")
	outcome = await _reply(glade, server, {"hazel": {"thought": catch_up_line}},
		func() -> void: world._catching_up = true)
	check(outcome and hazel.thought == catch_up_line
		and hazel.thought_history.front() == catch_up_line
		and glade.thought.text == "“%s”" % catch_up_line
		and glade.thought_history_label.text.contains(goal_line)
		and not hazel.thought_bubble.visible,
		"accepted raw thought updates history and selected UI without leaving the prior bubble visible during catch-up")
	world._catching_up = false
	outcome = await _reply(glade, server, {"hazel": {"action": "den"}}, func() -> void: pass)
	check(outcome and hazel.intent == "den" and not world.ready_for_decision(hazel)
		and hazel.thought == catch_up_line, "a valid action can arrive without a new thought")
	glade.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(absolute_directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file))
	DirAccess.remove_absolute(absolute_directory)
	return true

func _entry_for(entries: Array, id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry.get("id") == id:
			return entry
	return {}

func _tendings(world: GladeWorld) -> int:
	return int(world.homestead_gardens.gardens["underhill"].tendings)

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
