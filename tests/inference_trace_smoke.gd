extends SceneTree

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := "user://gnome102-inference-trace-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	glade.brain.finished.disconnect(glade._on_thoughts)
	glade.brain.source_changed.disconnect(glade._on_brain_source_changed)
	var tools: GladeDevTools = glade.dev_tools
	tools.sync_inference(61.2, true, false, "Unavailable", "")
	check(tools.inference_schedule_label.text.ends_with("01:02"),
		"Dev Tools shows the remaining time to the next inference loop")
	tools.sync_inference(30.0, true, true, "Unavailable", "")
	check(tools.inference_schedule_label.text == "Next inference loop: paused",
		"paused inference schedule is explicit")
	tools.sync_inference(0.0, false, false, "Unavailable", "")
	check(tools.inference_schedule_label.text == "Next inference loop: unavailable"
		and tools.inference_trace_label.text == "Trace: unavailable"
		and tools.inference_trace_button.disabled,
		"unavailable inference has no trace link")
	var server := TCPServer.new()
	if server.listen(0, "127.0.0.1") != OK:
		check(false, "synthetic trace fixture binds a loopback port")
		glade.queue_free()
		quit(1)
		return
	var secret := "SyntheticSecret-102"
	glade.brain.configure({"mode": 1,
		"url": "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port(),
		"model": "synthetic-test"}, secret)
	var prompt: Array[Dictionary] = [{
		"id": "synthetic-resident",
		"name": "Synthetic Resident",
		"species": "gnome",
		"character": {"voice": "Plain and observant.", "personality": {},
			"usual_activities": "Watches the forest."},
		"recent_events": ["TRACE_PROMPT_102"],
		"recent_thoughts": ["SyntheticPrivateThought-102"],
		"visitor_note": "TRACE_PRIVATE_NOTE_102"
	}]
	check(glade.brain.request_thoughts(prompt), "synthetic inference request starts")
	tools.sync_inference(30.0, true, false, glade.brain.trace_status, glade.brain.trace_path)
	check(tools.inference_schedule_label.text == "Inference loop: running"
		and tools.inference_trace_label.text == "Trace: pending"
		and tools.inference_trace_button.disabled,
		"pending loops do not link a stale or incomplete trace")
	var request_body := await _read_request(server)
	var response_content := JSON.stringify({"synthetic-resident": {
		"thought": "TRACE_RESPONSE_102 SyntheticPrivateThought-102 TRACE_PRIVATE_NOTE_102 SyntheticSecret-102 Authorization: Bearer unlisted-token-102",
		"action": ""}})
	var success_reply := JSON.stringify({"choices": [{"message": {"content": response_content}}]})
	_send_reply(request_body["peer"], 200, success_reply)
	var completed: Array = await glade.brain.finished
	check(completed[1] == "Model connected" and glade.brain.trace_path.is_empty(),
		"a parsed response waits for resident validation before marking the trace complete")
	var outcomes: Array[Dictionary] = [{"resident": "synthetic-resident", "applied": true,
		"result": "applied", "reason": "Current thought and history updated; bubble visible"}]
	glade.brain.report_resident_update(outcomes)
	check(glade.brain.available and glade.brain.trace_status == "Ready",
		"a validated resident update completes and traces the request")
	var trace := _read_file(glade.brain.trace_path)
	check(request_body["body"].contains("TRACE_PROMPT_102")
		and request_body["body"].contains("SyntheticPrivateThought-102")
		and request_body["body"].contains("TRACE_PRIVATE_NOTE_102")
		and trace.contains("TRACE_PROMPT_102") and trace.contains("TRACE_RESPONSE_102")
		and trace.contains("Resident update") and trace.contains("synthetic-resident: applied")
		and trace.contains("Status: Ready") and not trace.contains(secret)
		and not trace.contains("SyntheticPrivateThought-102")
		and not trace.contains("TRACE_PRIVATE_NOTE_102")
		and not trace.contains("unlisted-token-102") and trace.contains("Bearer [REDACTED]"),
		"trace matches the transmitted synthetic prompt and response without credentials")
	tools.sync_inference(30.0, true, false, glade.brain.trace_status, glade.brain.trace_path)
	check(not tools.inference_trace_button.disabled
		and tools.inference_trace_label.text == "Trace: ready",
		"Dev Tools links an existing completed trace")
	var failed_prompt: Array[Dictionary] = [{
		"id": "synthetic-resident",
		"name": "Synthetic Resident",
		"species": "gnome",
		"character": {"voice": "Plain and observant.", "personality": {},
			"usual_activities": "Watches the forest."},
		"recent_events": ["TRACE_FAIL_PROMPT_102"]
	}]
	check(glade.brain.request_thoughts(failed_prompt), "second synthetic request starts")
	var failed_request := await _read_request(server)
	_send_reply(failed_request.peer, 503, "Synthetic fixture failure")
	completed = await glade.brain.finished
	check(str(completed[1]).begins_with("Model unavailable")
		and glade.brain.trace_status == "Failed", "failed synthetic response is recorded")
	trace = _read_file(glade.brain.trace_path)
	check(failed_request.body.contains("TRACE_FAIL_PROMPT_102")
		and trace.contains("TRACE_FAIL_PROMPT_102") and trace.contains("Synthetic fixture failure")
		and trace.contains("Status: Failed") and not trace.contains(secret),
		"failed trace preserves its prompt and response while redacting credentials")
	tools.sync_inference(30.0, true, false, glade.brain.trace_status, glade.brain.trace_path)
	check(not tools.inference_trace_button.disabled
		and tools.inference_trace_label.text == "Trace: failed (details saved)",
		"failed traces remain readable from Dev Tools")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(glade.brain.trace_path))
	tools.sync_inference(30.0, true, false, "Ready", glade.brain.trace_path)
	check(tools.inference_trace_button.disabled
		and tools.inference_trace_label.text == "Trace: unavailable",
		"a missing trace clears the open link safely")
	check(glade.brain.request_thoughts(failed_prompt), "malformed-response fixture starts")
	var malformed_request := await _read_request(server)
	_send_reply(malformed_request.peer, 200, "not-json")
	completed = await glade.brain.finished
	trace = _read_file(glade.brain.trace_path)
	check(str(completed[1]).contains("Malformed chat response JSON at line")
		and trace.contains("Malformed chat response JSON at line") and trace.contains("Status: Failed"),
		"malformed provider JSON leaves a useful, privacy-filtered trace")
	server.stop()
	glade.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directory).path_join(file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	print("Inference trace smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _read_request(server: TCPServer) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 5000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not server.is_connection_available():
		check(false, "synthetic request reaches the mock endpoint")
		return {"peer": null, "body": ""}
	var peer := server.take_connection()
	var raw := ""
	while Time.get_ticks_msec() < deadline:
		var available := peer.get_available_bytes()
		if available > 0:
			raw += peer.get_data(available)[1].get_string_from_utf8()
		var separator := raw.find("\r\n\r\n")
		if separator >= 0:
			var content_length := 0
			for header in raw.substr(0, separator).split("\r\n"):
				if header.to_lower().begins_with("content-length:"):
					content_length = int(header.get_slice(":", 1).strip_edges())
			if raw.substr(separator + 4).to_utf8_buffer().size() >= content_length:
				return {"peer": peer, "body": raw.substr(separator + 4)}
		await process_frame
	check(false, "mock endpoint receives the complete request body")
	return {"peer": peer, "body": raw}

func _send_reply(peer: StreamPeerTCP, code: int, body: String) -> void:
	var reason := "OK" if code == 200 else "Service Unavailable"
	var bytes := body.to_utf8_buffer()
	peer.put_data(("HTTP/1.1 %d %s\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n" % [code, reason, bytes.size()]).to_utf8_buffer())
	if not bytes.is_empty():
		peer.put_data(bytes)

func _read_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var content := file.get_as_text()
	file.close()
	return content

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
