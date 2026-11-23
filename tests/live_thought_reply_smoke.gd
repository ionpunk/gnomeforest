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
	var glade := GLADE.instantiate()
	root.add_child(glade)
	var world: GladeWorld = glade.world
	world.set_process(false)
	world.minute = 500
	var himp := world.cast[0] as GladeResident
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
	var local_history: Array = brain._prompt_context(source_context, 1)[0].recent_thoughts
	check(local_history.size() == 10 and local_history.front().begins_with("Earlier thought 0.")
		and local_history.back().begins_with("Earlier thought 9.") and local_history.back().length() <= 97,
		"local prompt fits ten chronological history excerpts")
	check(brain._prompt_context(source_context, 2)[0].recent_thoughts == history
		and himp.recent_thoughts() == history, "cloud context and resident history keep full text")
	var first_line := "The glade feels like a good place to slow down."
	var outcome := await _reply(glade, server, {"himp": {"thought": first_line, "action": "brook"}},
		func() -> void:
			check(glade.thought_requests.himp.activity.begins_with("Walking"), "timer captures the live traveling resident")
			check("brook" in glade.thought_requests.himp.offered_actions, "the pending reply includes an offered action")
			world._process(GladeWorld.STEP * 22 + 0.01)
			check(himp.trail.is_empty() and world.activity(himp) == "Tending the garden", "the resident arrives during inference")
			check(world.leave_note("A new letter"), "an unread letter arrives during inference"))
	check(outcome and himp.thought == first_line, "a grounded reply survives arrival under the same surroundings")
	check(himp.intent == "garden", "the unread letter blocks the newly ineligible action")
	outcome = await _reply(glade, server, {"himp": {"thought": "The skies are clear."}},
		func() -> void: world.set_manual_weather(1))
	check(outcome and himp.thought == first_line and glade.brain_status == "No new current thoughts",
		"a weather change rejects a stale reply and reports that nothing applied")
	glade.queue_free()
	await process_frame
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
