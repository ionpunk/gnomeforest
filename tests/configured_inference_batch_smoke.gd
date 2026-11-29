extends SceneTree

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("gnome18-inference-batch")
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.inference_batch_limit = 99  # this test is about one request carrying the whole cast
	glade.world.set_process(false)
	await process_frame
	await _check_configured_batch(glade)
	_check_transport_diagnostics(glade.brain)
	glade.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	var trace := ProjectSettings.globalize_path(GladeBrain.TRACE_PATH)
	if FileAccess.file_exists(trace):
		DirAccess.remove_absolute(trace)
	var trace_directory := trace.get_base_dir()
	if DirAccess.dir_exists_absolute(trace_directory):
		DirAccess.remove_absolute(trace_directory)
	print("Configured inference batch smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check_configured_batch(glade: Control) -> void:
	var server := TCPServer.new()
	check(server.listen(0, "127.0.0.1") == OK, "configured inference fixture binds loopback")
	if not server.is_listening():
		return
	var endpoint := "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port()
	var model := "exact-player-selected-model"
	glade.brain.configure({"mode": 1, "url": endpoint, "model": model}, "")
	glade.world.minute = 19 * 60
	var expected_ids: Array[String] = []
	for actor: GladeResident in glade.world.cast:
		expected_ids.append(actor.id)
	glade._request_thoughts()
	var request := await _read_request(server)
	var request_body: Dictionary = request.body
	var messages: Array = request_body.get("messages", [])
	var prompt: Variant = JSON.parse_string(str(messages[1].get("content", "")))
	var prompt_ids: Array[String] = []
	if prompt is Array:
		for resident: Dictionary in prompt:
			prompt_ids.append(str(resident.get("id", "")))
	check(request.endpoint == endpoint and request_body.get("model") == model,
		"request uses the exact configured endpoint and model")
	check(prompt_ids == expected_ids and prompt_ids.size() == glade.world.cast.size(),
		"one request batches every resident into a keyed context")
	check(messages[0].content.contains(", ".join(expected_ids)),
		"the model is asked to include every resident ID in its reply")
	var replies := {}
	for resident_id: String in expected_ids:
		replies[resident_id] = {"thought": "I notice the quiet grove around %s." % resident_id}
		if GladeWorld.HABITAT_RESIDENTS.has(resident_id):
			replies[resident_id]["action"] = "survey_habitat"
	var content := JSON.stringify(replies)
	var response := JSON.stringify({"choices": [{"message": {"content": content}}]})
	_send_reply(request.peer, response)
	await glade.brain.finished
	var all_applied: bool = glade.world.cast.all(func(actor: GladeResident) -> bool:
		return actor.thought == str(replies[actor.id].thought))
	check(glade.brain.available and all_applied,
		"one batched response applies a usable thought for every resident")
	for actor: GladeResident in glade.world.cast:
		if GladeWorld.HABITAT_RESIDENTS.has(actor.id):
			check(actor.intent == "survey_habitat" and not actor.trail.is_empty(),
				"%s starts its own patrol from the configured model's reply" % actor.label)
	check(not server.is_connection_available(), "the resident batch sends exactly one request")
	server.stop()

func _check_transport_diagnostics(brain: GladeBrain) -> void:
	var cloud_endpoint := "https://api.deepseek.com/v1/chat/completions"
	var cloud_model := "deepseek-chat"
	brain.configure({"mode": 2, "url": cloud_endpoint, "model": cloud_model}, "")
	check(brain.valid_endpoint(brain.settings) and brain.settings.url == cloud_endpoint
		and brain.settings.model == cloud_model,
		"Cloud accepts and preserves the configured HTTPS endpoint and exact model")
	brain.http.timeout = 60.0
	check(brain._transport_failure_reason(HTTPRequest.RESULT_TIMEOUT).contains("60 seconds"),
		"timeout reports the configured request bound")
	check(brain._transport_failure_reason(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR).contains("certificate"),
		"TLS and certificate failures have a useful diagnosis")
	var result := _complete_failure(brain, HTTPRequest.RESULT_TIMEOUT, 0, "")
	check(result[1].contains("60 seconds") and brain.active_source == "Unavailable",
		"request timeout leaves inference Unavailable with its configured duration")
	result = _complete_failure(brain, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, 0, "")
	check(result[1].contains("certificate") and brain.active_source == "Unavailable",
		"certificate failure leaves inference Unavailable with a useful status")
	result = _complete_failure(brain, HTTPRequest.RESULT_SUCCESS, 401, "provider detail")
	check(result[1].contains("HTTP 401") and brain.active_source == "Unavailable",
		"provider rejection reports its HTTP status as Unavailable")
	result = _complete_failure(brain, HTTPRequest.RESULT_SUCCESS, 200, "not-json")
	check(result[1].contains("Malformed chat response JSON")
		and brain.active_source == "Unavailable",
		"malformed provider JSON reports an actionable Unavailable status")
	var malformed_content := JSON.stringify({"choices": [{"message": {"content": "not-json"}}]})
	result = _complete_failure(brain, HTTPRequest.RESULT_SUCCESS, 200, malformed_content)
	check(result[1].contains("Malformed thought JSON") and brain.active_source == "Unavailable",
		"malformed resident output reports an actionable Unavailable status")

func _complete_failure(brain: GladeBrain, transport_result: int, code: int, body: String) -> Array:
	brain._sources = [brain.settings.duplicate()]
	brain._source_index = 0
	brain.in_flight = true
	brain.trace_status = "Pending"
	var outcome: Array = []
	var capture := func(result: Dictionary, status: String) -> void: outcome.assign([result, status])
	brain.finished.connect(capture)
	brain._complete(transport_result, code, PackedStringArray(), body.to_utf8_buffer())
	brain.finished.disconnect(capture)
	return outcome

func _read_request(server: TCPServer) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 5000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not server.is_connection_available():
		check(false, "configured endpoint receives a request")
		return {"peer": null, "body": {}, "endpoint": ""}
	var peer := server.take_connection()
	var raw := ""
	while Time.get_ticks_msec() < deadline:
		if peer.get_available_bytes() > 0:
			raw += peer.get_data(peer.get_available_bytes())[1].get_string_from_utf8()
		var separator := raw.find("\r\n\r\n")
		if separator >= 0:
			var content_length := 0
			var request_headers := raw.substr(0, separator).split("\r\n")
			var host := ""
			var path := str(request_headers[0]).get_slice(" ", 1)
			for header in request_headers:
				if header.to_lower().begins_with("host:"):
					host = header.get_slice(":", 1).strip_edges()
				if header.to_lower().begins_with("content-length:"):
					content_length = header.get_slice(":", 1).strip_edges().to_int()
			var payload := raw.substr(separator + 4)
			if payload.to_utf8_buffer().size() >= content_length:
				if not host.contains(":"):
					host += ":%d" % server.get_local_port()
				return {"peer": peer, "body": JSON.parse_string(payload),
					"endpoint": "http://%s%s" % [host, path]}
		await process_frame
	check(false, "configured endpoint receives the complete batch")
	return {"peer": peer, "body": {}, "endpoint": ""}

func _send_reply(peer: StreamPeerTCP, body: String) -> void:
	var bytes := body.to_utf8_buffer()
	var response := "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n" % bytes.size()
	peer.put_data(response.to_utf8_buffer())
	peer.put_data(bytes)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
