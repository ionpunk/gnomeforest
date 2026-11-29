extends SceneTree

const GLADE := preload("res://glade.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("gnome117-inference")
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.inference_batch_limit = 99
	glade.world.set_process(false)
	await process_frame
	check(glade.brain_source_indicator.text == "Inference: Unavailable"
		and glade.brain_source_indicator.tooltip_text.contains("No inference source"),
		"new world reports Unavailable before a model responds")
	glade.settings_panel.open()
	check(glade.settings_panel.mode_field.get_item_text(0) == "Unavailable"
		and glade.settings_panel.fallback_mode_field.item_count == 3
		and not glade.settings_panel.fallback_endpoint_field.visible,
		"Settings offers an optional secondary source without exposing credentials")
	glade.settings_panel.dialog.hide()
	check(glade.world.cast.all(func(actor: GladeResident) -> bool: return actor.thought.is_empty()),
		"new residents start without authored placeholder thoughts")
	for _minute in 90:
		glade.world.advance()
	check(glade.world.cast.all(func(actor: GladeResident) -> bool:
		return actor.intent.is_empty() and actor.trail.is_empty() and actor.thought.is_empty()),
		"unavailable inference creates no resident actions or thoughts")
	glade._toggle_observation()
	check(glade.camera.observing, "observation remains available without a model")
	check(glade.world.leave_note("A note while no model is available."),
		"visitor notes remain usable without a model")
	var fallback := await _check_cloud_to_local_fallback(glade)
	check(fallback, "failed Cloud inference falls back to Local and applies a thought visibly")
	var stale_rejected := await _check_stale_thought_rejection(glade)
	check(stale_rejected, "a connected source with no valid resident thought preserves stale state and reports why")
	var failure := await _check_unavailable(glade)
	check(failure, "failure of every configured source reports Unavailable and pauses routines")
	glade.brain.configure({"mode": 1, "url": "http://127.0.0.1:11434/v1/chat/completions",
		"model": "local-test", "fallback": {"mode": 0, "url": "", "model": ""}},
		"do-not-save-this-secret")
	glade.world.set_inference_available(false)
	var settings: Dictionary = glade.brain.settings.duplicate(true)
	check(glade.settings_file.write("settings", settings), "settings remain writable while inference is unavailable")
	check(glade.world.persist(), "world remains saveable while inference is unavailable")
	var settings_json := JSON.stringify(glade.settings_file.read("settings"))
	var world_json := JSON.stringify(glade.settings_file.read("world"))
	check(not settings_json.contains("do-not-save-this-secret") and not world_json.contains("do-not-save-this-secret"),
		"session credentials stay outside settings and world saves")
	var reopened := GLADE.instantiate()
	reopened.settings_file.directory = directory
	root.add_child(reopened)
	reopened.world.set_process(false)
	check(reopened.world.notes.size() == 1 and reopened.brain_source_indicator.text == "Inference: Unavailable",
		"saved visitor content reopens with an Unavailable brain status")
	reopened.queue_free()
	glade.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	print("Inference availability smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check_cloud_to_local_fallback(glade: Control) -> bool:
	var cloud := TCPServer.new()
	var local := TCPServer.new()
	if cloud.listen(0, "127.0.0.1") != OK or local.listen(0, "127.0.0.1") != OK:
		push_error("Could not bind inference fallback fixtures.")
		return false
	var cloud_url := "https://127.0.0.1:%d/v1/chat/completions" % cloud.get_local_port()
	var local_url := "http://127.0.0.1:%d/v1/chat/completions" % local.get_local_port()
	glade._select(glade.world.cast.find(glade.world._conversation_resident("hazel")))
	glade.brain.configure({"mode": 2, "url": cloud_url, "model": "cloud-test",
		"fallback": {"mode": 1, "url": local_url, "model": "local-test"}}, "")
	glade.world.set_inference_available(false)
	glade._request_thoughts()
	var cloud_peer := await _wait_for_connection(cloud)
	if cloud_peer == null:
		cloud.stop()
		local.stop()
		push_error("Cloud fallback fixture did not receive a request.")
		return false
	cloud_peer.disconnect_from_host()
	var local_peer := await _wait_for_connection(local)
	if local_peer == null:
		cloud.stop()
		local.stop()
		push_error("Local fallback fixture did not receive the retry.")
		return false
	var content := JSON.stringify({"hazel": {"thought": "The local stream is quiet.", "action": ""}})
	var body := JSON.stringify({"choices": [{"message": {"content": content}}]})
	var message := "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n%s" % [body.to_utf8_buffer().size(), body]
	local_peer.put_data(message.to_utf8_buffer())
	var result: Array = await glade.brain.finished
	var actor: GladeResident = glade.world._conversation_resident("hazel")
	var ok: bool = result[1] == "Model connected" and glade.brain.available \
		and glade.brain.active_source == "Local" and glade.world.inference_available \
		and glade.brain_source_indicator.text == "Inference: Local" \
		and glade.brain_source_indicator.tooltip_text.contains("1/%d thoughts applied" % glade.world.cast.size()) \
		and glade.brain_source_indicator.tooltip_text.contains("bubble visible") \
		and actor.thought == "The local stream is quiet." \
		and actor.thought_history.front() == actor.thought \
		and actor.thought_bubble.visible and glade.thought.text == "“The local stream is quiet.”"
	cloud.stop()
	local.stop()
	return ok

func _check_stale_thought_rejection(glade: Control) -> bool:
	var server := TCPServer.new()
	if server.listen(0, "127.0.0.1") != OK:
		return false
	var url := "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port()
	glade.brain.configure({"mode": 1, "url": url, "model": "local-test"}, "")
	var actor: GladeResident = glade.world._conversation_resident("hazel")
	var stale := actor.thought
	glade._request_thoughts()
	var peer := await _wait_for_connection(server)
	if peer == null:
		server.stop()
		return false
	var content := JSON.stringify({"hazel": {"thought": "", "action": ""}})
	var body := JSON.stringify({"choices": [{"message": {"content": content}}]})
	var message := "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n%s" % [body.to_utf8_buffer().size(), body]
	peer.put_data(message.to_utf8_buffer())
	await glade.brain.finished
	var trace := FileAccess.get_file_as_string(glade.brain.trace_path)
	var ok: bool = glade.brain.active_source == "Local" and not glade.brain.available \
		and not glade.world.inference_available and actor.thought == stale \
		and glade.brain_source_indicator.tooltip_text.contains("no resident thought was applied") \
		and glade.brain_source_indicator.tooltip_text.contains("Thought was empty") \
		and glade.brain.trace_status == "Failed" and trace.contains("Resident update") \
		and trace.contains("empty or repeated recent sentences")
	server.stop()
	return ok

func _check_unavailable(glade: Control) -> bool:
	var cloud := TCPServer.new()
	var local := TCPServer.new()
	if cloud.listen(0, "127.0.0.1") != OK or local.listen(0, "127.0.0.1") != OK:
		return false
	var cloud_url := "https://127.0.0.1:%d/v1/chat/completions" % cloud.get_local_port()
	var local_url := "http://127.0.0.1:%d/v1/chat/completions" % local.get_local_port()
	glade.brain.configure({"mode": 2, "url": cloud_url, "model": "cloud-test",
		"fallback": {"mode": 1, "url": local_url, "model": "local-test"}}, "")
	glade.world.set_inference_available(false)
	glade._request_thoughts()
	var cloud_peer := await _wait_for_connection(cloud)
	if cloud_peer == null:
		cloud.stop()
		local.stop()
		return false
	cloud_peer.disconnect_from_host()
	var local_peer := await _wait_for_connection(local)
	if local_peer == null:
		cloud.stop()
		local.stop()
		return false
	local_peer.put_data("HTTP/1.1 503 Service Unavailable\r\nConnection: close\r\nContent-Length: 0\r\n\r\n".to_utf8_buffer())
	var result: Array = await glade.brain.finished
	cloud.stop()
	local.stop()
	var unavailable_resident: GladeResident = glade.world._conversation_resident("hazel")
	var last_thought: String = unavailable_resident.thought
	var last_history: Array[String] = unavailable_resident.thought_history.duplicate()
	for _minute in 30:
		glade.world.advance()
	return str(result[1]).begins_with("Model unavailable") and not glade.brain.available \
		and glade.brain.active_source == "Unavailable" and not glade.world.inference_available \
		and glade.brain_source_indicator.text == "Inference: Unavailable" \
		and glade.world.cast.all(func(actor: GladeResident) -> bool:
			return actor.intent.is_empty() and actor.trail.is_empty()) \
		and glade.world._conversation_resident("hazel").thought == last_thought \
		and glade.world._conversation_resident("hazel").thought_history == last_history

func _wait_for_connection(server: TCPServer) -> StreamPeerTCP:
	var deadline := Time.get_ticks_msec() + 5000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	if server.is_connection_available():
		return server.take_connection()
	return null

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
