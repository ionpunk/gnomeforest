extends SceneTree

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("gnome18-request-concurrency")
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.set_process(false)
	await process_frame
	check(int(GladeBrain.DEFAULTS.request_concurrency) == 1, "requests at once defaults to 1")
	check(glade.settings_panel.request_concurrency_field != null, "settings offer requests at once")
	await _check_default_is_one_at_a_time(glade)
	await _check_three_at_once(glade)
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
	print("Request concurrency smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _start_server() -> TCPServer:
	var server := TCPServer.new()
	check(server.listen(0, "127.0.0.1") == OK, "fixture binds loopback")
	return server

func _configure(glade: Control, server: TCPServer, extra: Dictionary) -> void:
	var values := {"mode": 1, "model": "fixture-model", "thinking_style": 0,
		"url": "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port()}
	values.merge(extra, true)
	glade.brain.configure(values, "")
	glade.world.inference_batch_limit = 1
	glade.world.minute = 19 * 60
	glade._thinking_chain = 999  # this test is about the requests started by hand, not the chain
	glade._worker_requests.clear()

func _reply_json(resident_id: String, text: String) -> String:
	return JSON.stringify({"choices": [{"message": {"content": JSON.stringify({resident_id: {"thought": text}})}}]})

func _check_default_is_one_at_a_time(glade: Control) -> void:
	var server := _start_server()
	_configure(glade, server, {})
	check(glade.brain.effective_concurrency() == 1, "the default allows one request in flight")
	check(glade._request_thoughts(), "the first request starts")
	check(not glade._request_thoughts(), "a second request does not start while the first is in flight")
	var request := await _read_request(server)
	for _frame in 20:
		await process_frame
	check(not server.is_connection_available(), "strictly one request reaches the server")
	check(glade.brain.workers.is_empty(), "no helper brains exist at the default")
	var ids := _prompt_ids(request)
	check(ids.size() == 1, "the request carries one resident")
	_send_reply(request.peer, _reply_json(ids[0], "A single quiet thought about the default."))
	await _wait_idle(glade)
	var actor := _actor(glade, ids[0])
	check(actor != null and actor.thought == "A single quiet thought about the default.",
		"the reply is applied to the resident that was asked")
	server.stop()

func _check_three_at_once(glade: Control) -> void:
	var server := _start_server()
	_configure(glade, server, {"request_concurrency": 3})
	check(glade.brain.effective_concurrency() == 3, "concurrency 3 allows three requests")
	check(glade._request_thoughts() and glade._request_thoughts() and glade._request_thoughts(),
		"three requests start without waiting for a reply")
	check(not glade._request_thoughts(), "a fourth request waits for a free slot")
	var requests: Array[Dictionary] = []
	for _index in 3:
		requests.append(await _read_request(server))
	var ids: Array[String] = []
	for request in requests:
		ids.append_array(_prompt_ids(request))
	var distinct := {}
	for resident_id in ids:
		distinct[resident_id] = true
	check(ids.size() == 3 and distinct.size() == 3, "three different residents are in flight at once (%s)" % ", ".join(ids))
	check(glade.brain.in_flight and glade.brain.workers.size() == 2
		and glade.brain.workers.all(func(worker: GladeBrain) -> bool: return worker.in_flight),
		"the main brain and two helpers are all in flight")
	check(glade._in_flight_ids().size() == 3, "glade tracks the context of every request")
	var before := _actor(glade, ids[1]).thought
	# Replies arrive out of order, and the middle request fails.
	_send_reply(requests[2].peer, _reply_json(ids[2], "The third thought stays with the third resident."))
	for _frame in 10:
		await process_frame
	_send_reply(requests[1].peer, "{\"error\":\"overloaded\"}", 500)
	for _frame in 10:
		await process_frame
	_send_reply(requests[0].peer, _reply_json(ids[0], "The first thought stays with the first resident."))
	await _wait_idle(glade)
	check(_actor(glade, ids[0]).thought == "The first thought stays with the first resident.",
		"the first reply reaches its own resident")
	check(_actor(glade, ids[2]).thought == "The third thought stays with the third resident.",
		"the third reply reaches its own resident")
	check(_actor(glade, ids[1]).thought == before, "the failed request changes nothing for its resident")
	check(not glade.brain.in_flight and glade.brain.workers.all(func(worker: GladeBrain) -> bool: return not worker.in_flight),
		"every slot is free again afterwards")
	check(str(glade.thought_freshness.get(ids[1], {}).get("state", "")) == "failed",
		"the failed resident is recorded as failed")
	check(str(glade.thought_freshness.get(ids[0], {}).get("state", "")) != "failed"
		and str(glade.thought_freshness.get(ids[2], {}).get("state", "")) != "failed",
		"the other residents are not recorded as failed")
	check(glade._request_thoughts(), "a new request starts once slots are free")
	server.stop()

func _actor(glade: Control, resident_id: String) -> GladeResident:
	for actor: GladeResident in glade.world.cast:
		if actor.id == resident_id:
			return actor
	return null

func _wait_idle(glade: Control) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var busy: bool = glade.brain.in_flight or glade.brain.workers.any(func(worker: GladeBrain) -> bool: return worker.in_flight)
		if not busy:
			break
	for _frame in 3:
		await process_frame

func _prompt_ids(request: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	var messages: Array = request.body.get("messages", [])
	if messages.size() < 2:
		return ids
	var prompt: Variant = JSON.parse_string(str(messages[1].get("content", "")))
	if prompt is Array:
		for resident: Dictionary in prompt:
			ids.append(str(resident.get("id", "")))
	return ids

func _read_request(server: TCPServer) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 5000
	while not server.is_connection_available() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not server.is_connection_available():
		check(false, "the fixture receives a request")
		return {"peer": null, "body": {}}
	var peer := server.take_connection()
	var raw := ""
	while Time.get_ticks_msec() < deadline:
		if peer.get_available_bytes() > 0:
			raw += peer.get_data(peer.get_available_bytes())[1].get_string_from_utf8()
		var separator := raw.find("\r\n\r\n")
		if separator >= 0:
			var content_length := 0
			for header in raw.substr(0, separator).split("\r\n"):
				if header.to_lower().begins_with("content-length:"):
					content_length = header.get_slice(":", 1).strip_edges().to_int()
			var payload := raw.substr(separator + 4)
			if payload.to_utf8_buffer().size() >= content_length:
				return {"peer": peer, "body": JSON.parse_string(payload)}
		await process_frame
	check(false, "the fixture receives the complete request")
	return {"peer": peer, "body": {}}

func _send_reply(peer: StreamPeerTCP, body: String, code := 200) -> void:
	var bytes := body.to_utf8_buffer()
	var response := "HTTP/1.1 %d Fixture\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n" % [code, bytes.size()]
	peer.put_data(response.to_utf8_buffer())
	peer.put_data(bytes)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
