extends SceneTree

const GLADE := preload("res://glade.tscn")
const TEST_KEY := "gnome141-test-secret"
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("gnome141-inference-test")
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.set_process(false)
	await process_frame
	glade.brain.configure({"mode": 2, "url": "https://example.test/v1/chat/completions",
		"model": "cloud-test", "fallback": {"mode": 1,
		"url": "http://127.0.0.1:11434/v1/chat/completions", "model": "local-test"}}, "")
	glade.get_window().size = Vector2i(1200, 760)
	glade.settings_panel.open()
	await process_frame
	check(glade.settings_panel.dialog.size.y <= 760, "Settings with fallback fits a 1200×760 window")
	glade.settings_panel.dialog.hide()
	glade.get_window().size = Vector2i(1600, 900)
	glade.settings_panel.open()
	await process_frame
	check(glade.settings_panel.dialog.size.y <= 900, "Settings remains within a 1600×900 window")
	glade.settings_panel.mode_field.select(1)
	glade.settings_panel.fallback_mode_field.select(0)
	glade.settings_panel._update_mode_fields()
	check(not glade.settings_panel.key_label.visible and not glade.settings_panel.key_field.visible
		and not glade.settings_panel.remember_key_field.visible,
		"Local settings hide Cloud credentials and Credential Manager controls")
	glade.settings_panel.mode_field.select(2)
	glade.settings_panel._update_mode_fields()
	check(glade.settings_panel.key_label.visible and glade.settings_panel.key_field.visible
		and glade.settings_panel.remember_key_field.visible,
		"Cloud settings expose optional session key and remember control")
	glade.settings_panel.open()
	check(await _check_request(glade, 200, _valid_response(), "Model replied with valid chat JSON"),
		"test button sends entered endpoint and model without entering the resident inference loop")
	check(_check_success_indicator(glade),
		"successful Settings tests remain separate from the resident inference indicator")
	check(await _check_request(glade, 503, "{\"error\":\"Authorization: Bearer " + TEST_KEY + " rejected\"}",
		"Provider rejected the request"), "non-2xx details display without leaking the key or header")
	check(await _check_request(glade, 200, "not json", "Malformed chat completions response"),
		"malformed provider response is distinguished")
	check(glade.settings_panel._format_inference_test_result(HTTPRequest.RESULT_TIMEOUT, 0, "", "")
		.contains("Timed out"), "timeout outcome is distinguished")
	check(glade.settings_panel._format_inference_test_result(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, 0, "", "")
		.contains("TLS handshake failed"), "TLS outcome is distinguished")
	check(glade.settings_panel._format_inference_test_result(HTTPRequest.RESULT_CANT_RESOLVE, 0, "", "")
		.contains("Could not resolve"), "host resolution outcome is distinguished")
	var cloud_request: Dictionary = glade.settings_panel._inference_test_request(2, "exact-cloud-model", TEST_KEY)
	check(cloud_request.headers.has("Authorization: Bearer " + TEST_KEY)
		and cloud_request.body.contains("\"model\":\"exact-cloud-model\"")
		and cloud_request.body.contains("\"max_completion_tokens\":256")
		and not cloud_request.body.contains("\"temperature\"")
		and not cloud_request.body.contains(TEST_KEY),
		"Cloud test omits temperature, allows a short reasoning reply, and sends the key only in Authorization")
	var redacted: String = glade.settings_panel._format_inference_test_result(HTTPRequest.RESULT_SUCCESS, 503,
		"Authorization: Bearer " + TEST_KEY, TEST_KEY)
	check(not redacted.contains(TEST_KEY) and not redacted.contains("Authorization: Bearer"),
		"diagnostics redact echoed API keys and authorization headers")
	var long_body := "x".repeat(1500)
	var bounded: String = glade.settings_panel._format_inference_test_result(
		HTTPRequest.RESULT_SUCCESS, 503, long_body, TEST_KEY)
	check(bounded.length() < 700 and bounded.ends_with("…"), "diagnostic response content is bounded")
	glade.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	print("Inference Settings test smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _check_request(glade: Control, code: int, response: String, expected: String,
		mode: int = 1) -> bool:
	var server := TCPServer.new()
	if server.listen(0, "127.0.0.1") != OK:
		return false
	glade.settings_panel.mode_field.select(mode)
	glade.settings_panel.fallback_mode_field.select(0)
	glade.settings_panel._update_mode_fields()
	glade.settings_panel.endpoint_field.text = "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port()
	glade.settings_panel.model_field.text = "exact-model-id"
	glade.settings_panel.key_field.text = TEST_KEY
	var saved_settings_before := JSON.stringify(glade.settings_file.read("settings"))
	var saved_world_before := JSON.stringify(glade.settings_file.read("world"))
	var brain_settings_before := JSON.stringify(glade.brain.settings)
	var brain_source_before: String = glade.brain.active_source
	var brain_available_before: bool = glade.brain.available
	var world_inference_available_before: bool = glade.world.inference_available
	var source_before: String = glade.brain_source_indicator.text
	var source_tooltip_before: String = glade.brain_source_indicator.tooltip_text
	var thoughts_before: Array = glade.world.cast.map(func(actor: GladeResident) -> String: return actor.thought)
	glade.settings_panel._test_inference_settings()
	var peer := await _wait_for_connection(server)
	if peer == null:
		server.stop()
		return false
	var request := await _read_request(peer)
	var body_start := request.find("\r\n\r\n")
	var request_body := request.substr(body_start + 4) if body_start >= 0 else ""
	var valid_request: bool = request.contains("POST /v1/chat/completions ") \
		and (request.to_lower().contains("authorization: bearer " + TEST_KEY.to_lower()) if mode == 2 \
			else not request.to_lower().contains("authorization:")) \
		and glade.settings_panel.inference_test_http.timeout == (15.0 if mode == 2 else 60.0) \
		and request_body.contains("\"model\":\"exact-model-id\"") \
		and request_body.contains("\"max_completion_tokens\":256") \
		and not request_body.contains("\"max_tokens\"") \
		and (request_body.contains("\"temperature\":0.7") if mode == 1 \
			else not request_body.contains("\"temperature\"")) \
		and request_body.contains("\"stream\":false") \
		and request_body.contains("\"response_format\":{\"type\":\"json_object\"}")
	var settings_unchanged: bool = JSON.stringify(glade.settings_file.read("settings")) == saved_settings_before \
		and JSON.stringify(glade.settings_file.read("world")) == saved_world_before \
		and JSON.stringify(glade.brain.settings) == brain_settings_before \
		and glade.brain.active_source == brain_source_before \
		and glade.brain.available == brain_available_before \
		and glade.world.inference_available == world_inference_available_before \
		and glade.world.cast.map(func(actor: GladeResident) -> String: return actor.thought) == thoughts_before \
		and not glade.brain.in_flight
	var response_bytes := response.to_utf8_buffer()
	var raw := "HTTP/1.1 %d Fixture\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n%s" \
		% [code, response_bytes.size(), response]
	peer.put_data(raw.to_utf8_buffer())
	var deadline := Time.get_ticks_msec() + 5000
	while glade.settings_panel.inference_test_in_flight and Time.get_ticks_msec() < deadline:
		await process_frame
	var diagnosis: String = glade.settings_panel.settings_feedback.text
	var safe_diagnosis := not diagnosis.contains(TEST_KEY) and not diagnosis.contains("Authorization: Bearer")
	var source_status_correct: bool = glade.brain_source_indicator.text == source_before \
		and glade.brain_source_indicator.tooltip_text == source_tooltip_before
	peer.disconnect_from_host()
	server.stop()
	return valid_request and settings_unchanged and source_status_correct \
		and not glade.settings_panel.inference_test_in_flight \
		and diagnosis.contains(expected) and safe_diagnosis

func _valid_response() -> String:
	var content := JSON.stringify({"test": {"thought": "A little test thought.", "action": ""}})
	return JSON.stringify({"choices": [{"message": {"content": content}}]})

func _check_success_indicator(glade: Control) -> bool:
	var indicator_before: String = glade.brain_source_indicator.text
	var tooltip_before: String = glade.brain_source_indicator.tooltip_text
	glade.settings_panel.inference_test_in_flight = true
	glade.settings_panel._on_inference_test_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(),
		_valid_response().to_utf8_buffer())
	return glade.brain_source_indicator.text == indicator_before \
		and glade.brain_source_indicator.tooltip_text == tooltip_before \
		and glade.settings_panel._format_inference_test_result(HTTPRequest.RESULT_SUCCESS, 200,
			_valid_response(), "").contains("Model replied with valid chat JSON")

func _wait_for_connection(server: TCPServer) -> StreamPeerTCP:
	var deadline := Time.get_ticks_msec() + 5000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	return server.take_connection() if server.is_connection_available() else null

func _read_request(peer: StreamPeerTCP) -> String:
	var request := ""
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		var available := peer.get_available_bytes()
		if available > 0:
			var packet := peer.get_data(available)
			if packet[0] != OK:
				return request
			request += (packet[1] as PackedByteArray).get_string_from_utf8()
			var header_end := request.find("\r\n\r\n")
			if header_end >= 0:
				var content_length := 0
				for header in request.substr(0, header_end).split("\r\n"):
					if header.to_lower().begins_with("content-length:"):
						content_length = header.get_slice(":", 1).strip_edges().to_int()
						break
				if request.to_utf8_buffer().size() >= header_end + 4 + content_length:
					return request
		await process_frame
	return request

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
