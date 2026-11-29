extends SceneTree

# Feeds canned replies (no live model) and checks the per-resident freshness outcome, the resident
# panel line, the portrait tooltip and the trace line.

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	await process_frame
	var server := TCPServer.new()
	server.listen(0, "127.0.0.1")
	var directory := ProjectSettings.globalize_path("user://thought-freshness-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	var world: GladeWorld = glade.world
	world.set_process(false)
	world.minute = 500
	var brain: GladeBrain = glade.brain
	brain.configure({"mode": 1, "url": "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port(),
		"model": "fixture", "share_note": false}, "")
	brain.http.timeout = 5.0
	check(world.cast.size() >= 5, "five residents are available")
	var fresh_actor: GladeResident = world.cast[0]
	var repeat_actor: GladeResident = world.cast[1]
	var partial_actor: GladeResident = world.cast[2]
	var invalid_actor: GladeResident = world.cast[3]
	var kept_actor: GladeResident = world.cast[4]
	world._set_thought(fresh_actor, "The moss is soft today.")
	world._set_thought(repeat_actor, "The brook sounds cheerful.")
	world._set_thought(partial_actor, "The carrots need tending.")
	world._set_thought(invalid_actor, "The clover is thick.")

	# One cycle with every outcome: fresh, repeated, partial and an invalid reply.
	_request(glade, world, 4)
	glade._on_thoughts({
		fresh_actor.id: {"thought": "A beetle crossed the path."},
		repeat_actor.id: {"thought": "The brook sounds cheerful."},
		partial_actor.id: {"thought": "The carrots need tending. The sprouts look strong."},
		invalid_actor.id: {"thought": 5},
	}, "Model connected")
	check(_state(glade, fresh_actor) == "fresh", "a new thought is marked fresh")
	check(_state(glade, repeat_actor) == "repeated", "a valid repeat is marked repeated")
	check(_state(glade, partial_actor) == "partial", "a partly new thought is marked partial")
	check(_state(glade, invalid_actor) == "failed", "an invalid entry is marked failed")
	check(fresh_actor.thought == "A beetle crossed the path." and repeat_actor.thought == "The brook sounds cheerful."
		and invalid_actor.thought == "The clover is thick.",
		"outcome tracking does not change which thoughts are applied")

	# The UI shows the state in the resident panel and the portrait tooltip.
	glade.selected = 1
	glade._refresh()
	check(glade.thought_freshness_label.visible and glade.thought_freshness_label.text.contains("repeated"),
		"the thought panel explains a repeated reply")
	check(glade.portrait_buttons[1].tooltip_text.contains("repeated"), "the portrait tooltip explains a repeat")
	check(glade.portrait_buttons[0].tooltip_text.contains("new thought"), "the fresh portrait tooltip says so")
	check(glade.portrait_buttons[0].get_theme_color("font_color") == glade.GOLD
		and glade.portrait_buttons[1].get_theme_color("font_color") != glade.GOLD,
		"only fresh portraits get the gold marker")
	glade.selected = 0
	glade._refresh()
	check(glade.thought_freshness_label.text.contains("new thought"), "the thought panel marks a fresh thought")
	glade.selected = 3
	glade._refresh()
	check(glade.thought_freshness_label.text.contains("no usable reply"), "the thought panel marks a failed entry")

	# The inference trace carries the freshness tag.
	var trace_outcomes: Array[Dictionary] = [{"resident": "himp", "applied": true, "result": "applied",
		"reason": "ok", "freshness": "fresh"}]
	brain.report_resident_update(trace_outcomes)
	check(FileAccess.get_file_as_string(brain.trace_path).contains("[fresh]"), "the trace line shows the outcome")

	# A repeat whose retry fails keeps the first answer and shows as partial.
	world._set_thought(kept_actor, "The mushrooms are damp.")
	var kept_context := world.perception(false).filter(
		func(entry: Dictionary) -> bool: return entry.id == kept_actor.id)
	check(brain.request_thoughts(kept_context), "the repeat request starts")
	await _answer(server, {kept_actor.id: {"action": "garden", "thought": "The mushrooms are damp."}})
	await _answer(server, {"error": true})
	var reply: Array = await brain.finished
	check(brain.kept_first_answer == [kept_actor.id] and reply[1] == "Model connected",
		"a failed retry records that the first answer was kept")
	glade.thought_requests = {kept_actor.id: kept_context[0]}
	glade._on_thoughts(reply[0], reply[1])
	check(_state(glade, kept_actor) == "partial"
		and glade.thought_freshness[kept_actor.id].detail.contains("first answer"),
		"a kept first answer is marked partial")

	# A request error marks every requested resident failed and keeps the reason.
	_request(glade, world, 2)
	glade._on_thoughts({}, "Model unavailable: Request timed out after 60 seconds")
	check(_state(glade, fresh_actor) == "failed" and _state(glade, repeat_actor) == "failed"
		and glade.thought_freshness[fresh_actor.id].detail.contains("timed out"),
		"a failed request marks the requested residents failed")
	glade.selected = 0
	glade._refresh()
	check(glade.thought_freshness_label.text.contains("timed out"), "the panel shows the failure reason")

	glade.queue_free()
	print("Thought freshness smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _request(glade, world: GladeWorld, count: int) -> void:
	glade.thought_requests = {}
	var context := world.perception(false)
	for index in count:
		glade.thought_requests[context[index].id] = context[index]

func _state(glade, actor: GladeResident) -> String:
	return str(glade.thought_freshness.get(actor.id, {}).get("state", ""))

func _answer(server: TCPServer, entries: Dictionary) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	var peer := server.take_connection()
	if peer == null:
		failures += 1
		push_error("FAIL request did not reach the fixture")
		return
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

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
