extends SceneTree

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	await process_frame
	var server := TCPServer.new()
	server.listen(0, "127.0.0.1")
	var directory := ProjectSettings.globalize_path("user://thought-retry-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	var world: GladeWorld = glade.world
	world.set_process(false)
	var pip := world._conversation_resident("pip") as GladeResident
	var old_line := "The clover is thick today."
	world._set_thought(pip, old_line)
	var brain: GladeBrain = glade.brain
	brain.configure({"mode": 1, "url": "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port(),
		"model": "fixture", "share_note": false}, "")
	brain.http.timeout = 5.0
	var context := world.perception(false)
	context = context.slice(0, 1)
	check(brain.request_thoughts(context), "the first request starts")
	await _answer(server, {"pip": {"action": "forage", "thought": old_line}})
	var retry_body := await _answer(server, {"pip": {"action": "forage", "thought": "The soil smells of rain."}})
	check(retry_body.contains("repeated_last_attempt") and not retry_body.contains(old_line),
		"the retry flags the repeat without handing the model the old thought to copy")
	var reply: Array = await brain.finished
	check(reply[0].pip.thought == "The soil smells of rain." and reply[1] == "Model connected",
		"the retry's fresh thought replaces the repeat")
	# A repeat with only apostrophe differences is still a repeat.
	pip.add_thought("I’ll check the clover.", false)
	check(brain.request_thoughts(world.perception(false).slice(0, 1)), "the second request starts")
	await _answer(server, {"pip": {"action": "forage", "thought": "I'll check the clover."}})
	await _answer(server, {"error": true})
	reply = await brain.finished
	check(reply[1] == "Model connected" and reply[0].pip.thought == "I'll check the clover.",
		"a failed retry keeps the first valid answer")
	glade.queue_free()
	print("Thought retry smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _answer(server: TCPServer, entries: Dictionary) -> String:
	var deadline := Time.get_ticks_msec() + 3000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	var peer := server.take_connection()
	if peer == null:
		failures += 1
		push_error("FAIL request did not reach the fixture")
		return ""
	var request := ""
	for i in 30:
		await process_frame
		var available := peer.get_available_bytes()
		if available > 0:
			request += peer.get_utf8_string(available)
		if request.contains("\r\n\r\n") and request.ends_with("}"):
			break
	var failed := entries.has("error")
	var body := "{}" if failed else JSON.stringify({"choices": [{"message": {"content": JSON.stringify(entries)}}]})
	var status := "500 Internal Server Error" if failed else "200 OK"
	var message := "HTTP/1.1 %s\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n%s" % [
		status, body.to_utf8_buffer().size(), body]
	peer.put_data(message.to_utf8_buffer())
	return request

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
