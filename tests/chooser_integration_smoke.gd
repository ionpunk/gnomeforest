extends SceneTree

# The chooser wired into the glade: a stubbed Decider reply picks a resident's action through the
# world's own validation, the thought writer is then asked for the thought only, a refused pick is
# recorded and changes nothing, "continue" keeps an open goal, an unreachable chooser decides
# nothing, and with the chooser off the old one-request path is unchanged.

const GLADE := preload("res://glade.tscn")
const WORLD := preload("res://scripts/world.gd")
const TEST_PACK := """{
  "schema_version": 1, "pack": "test",
  "goals": [
    {"id": "test.chain", "label": "Garden round", "category": "garden", "tags": ["work"],
     "description": "Three passes over the beds.", "who": {"ids": ["marigold"]},
     "steps": [{"action": "core.tend_plot", "repeat": 3}], "cooldown_minutes": 60}
  ]
}"""

var failures := 0
var stub_label := ""  # the option the stubbed chooser picks, matched by the start of its label
var stub_mode := "pick"  # pick | unreachable
var stub_calls: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("chooser-integration-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.set_process(false)
	await process_frame
	check(glade.settings_panel.chooser_enabled_field != null and glade.settings_panel.chooser_url_field != null
		and glade.settings_panel.chooser_sampling_field != null, "Settings offer the chooser, its URL and how it picks")
	check(not glade.chooser_enabled(), "the chooser is off by default")
	_load_test_goals(glade.world)
	var server := TCPServer.new()
	check(server.listen(0, "127.0.0.1") == OK, "the thought-writer fixture binds loopback")
	await _check_chooser_off(glade, server)
	_enable_chooser(glade, server)
	await _check_action_and_thought(glade, server)
	await _check_refused_pick(glade, server)
	await _check_continue(glade, server)
	await _check_unreachable(glade)
	await _check_settings_persist(glade)
	server.stop()
	glade.queue_free()
	await process_frame
	_remove_tree(directory)
	print("Chooser integration smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

# --- Setup --------------------------------------------------------------------------------------

func _load_test_goals(world: GladeWorld) -> void:
	var sources := {"res://resources/goals/test/test.json": TEST_PACK}
	for path: String in ["res://resources/goals/vocabulary.json", "res://resources/goals/core/garden.json"]:
		sources[path] = FileAccess.get_file_as_string(path)
	world.goal_ledger.load_sources(sources,
		{"known_places": WORLD.LANDMARKS.keys(), "known_items": WORLD.INVENTORY_ITEMS.keys()})

func _brain_values(server: TCPServer, chooser_on: bool) -> Dictionary:
	return {"mode": 1, "model": "fixture-model", "thinking_style": 0,
		"url": "http://127.0.0.1:%d/v1/chat/completions" % server.get_local_port(),
		"chooser_enabled": chooser_on, "chooser_url": "http://127.0.0.1:11440", "chooser_sampling": 0}

func _enable_chooser(glade: Control, server: TCPServer) -> void:
	glade.brain.configure(_brain_values(server, true), "")
	glade._configure_chooser()
	glade.chooser_timer.stop()  # the test drives decisions by hand
	glade.chooser.transport = _stub
	glade.world.inference_batch_limit = 1

# Only Marigold waits for a decision; everyone else is busy for a long while.
func _only_marigold_ready(glade: Control) -> GladeResident:
	var marigold: GladeResident = null
	for actor: GladeResident in glade.world.cast:
		actor.trail.clear()
		if actor.id == "marigold":
			marigold = actor
			actor.until = -1
			actor.hunger = 10.0
		else:
			actor.intent = "pond_swim" if actor is GladeWorld.POND_FISH else "den"
			actor.until = glade.world.minute + 100000
	return marigold

# A Decider-style reply: the letter of the option whose label starts with stub_label gets the
# highest logprob, every other letter in the prompt a much lower one.
func _stub(endpoint: String, payload: Dictionary) -> Dictionary:
	stub_calls.append({"endpoint": endpoint, "payload": payload})
	if stub_mode == "unreachable":
		return {"result": HTTPRequest.RESULT_CANT_CONNECT, "code": 0, "body": ""}
	var top: Array = []
	var best := "A"
	var line_pattern := RegEx.new()
	line_pattern.compile("(?m)^([A-Z]{1,2})\\. (.*)$")
	for found: RegExMatch in line_pattern.search_all(str(payload.prompt)):
		var text := found.get_string(2)
		var picked := text.begins_with(stub_label) if stub_label.ends_with(":") \
			else (text == stub_label or text.begins_with(stub_label + " (at:") or text.begins_with(stub_label + " - "))
		if picked:
			best = found.get_string(1)
		top.append({"id": 0, "token": found.get_string(1), "logprob": -0.05 if picked else -6.0})
	return {"result": HTTPRequest.RESULT_SUCCESS, "code": 200,
		"body": JSON.stringify({"content": best, "completion_probabilities": [{"token": best, "logprob": -0.05, "top_logprobs": top}]})}

func _wait_frames(count := 6) -> void:
	for _frame in count:
		await process_frame

# --- Chooser off: the old path ------------------------------------------------------------------

func _check_chooser_off(glade: Control, server: TCPServer) -> void:
	glade.brain.configure(_brain_values(server, false), "")
	glade._configure_chooser()
	glade.chooser.transport = _stub
	glade.world.inference_batch_limit = 1
	glade._thinking_chain = 999
	var marigold := _only_marigold_ready(glade)
	stub_calls.clear()
	check(not glade._request_choice(), "with the chooser off no chooser decision is asked for")
	check(glade._request_thoughts(), "the thought writer is asked as before")
	var request := await _read_request(server)
	var entry := _prompt_entry(request, "marigold")
	var system := str(request.body.get("messages", [{}])[0].get("content", ""))
	check(not entry.is_empty() and not entry.has("chosen_action") and (entry.get("offered_actions", []) as Array).size() > 1
		and not system.contains("chosen_action"), "the request offers every legal action and asks the model to choose")
	var action := str(entry.get("offered_actions", [""])[0])
	_send_reply(request.peer, JSON.stringify({"choices": [{"message": {"content": JSON.stringify(
		{"marigold": {"action": action, "thought": "Old path, my own choice."}})}}]}))
	await _wait_idle(glade)
	check(marigold.intent == action and marigold.thought == "Old path, my own choice.",
		"the old path applies the model's own action and thought")
	check(stub_calls.is_empty(), "the chooser server is never contacted with the chooser off")

# --- A chosen action, then a thought-only request ------------------------------------------------

func _check_action_and_thought(glade: Control, server: TCPServer) -> void:
	var marigold := _only_marigold_ready(glade)
	var offered: Array = glade.world.perception(false, false, {"marigold": true})[0].offered_actions
	var action := ""
	for candidate: String in offered:
		if GladeWorld.ACTIONS.has(candidate) and candidate != marigold.intent:
			action = candidate
			break
	check(not action.is_empty(), "Marigold has a legal action to choose (%s)" % str(offered))
	stub_label = str(GladeWorld.ACTIONS[action][1])
	stub_mode = "pick"
	stub_calls.clear()
	check(glade._request_choice(), "the chooser is asked about the waiting resident")
	check(stub_calls.size() == 1 and str(stub_calls[0].endpoint).ends_with("/completion"), "one /completion request is sent")
	var prompt := str(stub_calls[0].payload.prompt) if not stub_calls.is_empty() else ""
	check(prompt.begins_with("Marigold is a gnome") and prompt.contains("\nOptions:\nA. ") and prompt.ends_with("\nAnswer:\n"),
		"the prompt is the lettered state-first form")
	await _wait_frames()
	var outcome: Dictionary = glade.chooser_outcomes.back() if not glade.chooser_outcomes.is_empty() else {}
	check(bool(outcome.get("applied", false)) and str(outcome.get("action", "")) == action and marigold.intent == action,
		"the chosen %s is applied through the world's validation (%s)" % [action, str(outcome)])
	check(not glade.world.ready_for_decision(marigold) or action in ["den"], "Marigold is busy with it now")
	check((outcome.get("probabilities", {}) as Dictionary).size() >= 2 and outcome.has("latency_ms"),
		"the outcome keeps the calibrated probabilities and the latency")
	check(FileAccess.file_exists(glade.CHOOSER_TRACE_PATH), "the chooser trace is written")
	# The thought writer was asked straight away, for the thought only.
	var request := await _read_request(server)
	var entry := _prompt_entry(request, "marigold")
	var system := str(request.body.get("messages", [{}])[0].get("content", ""))
	check(entry.get("chosen_action", {}).get("id", "") == action and entry.get("offered_actions", []) == [action]
		and (entry.get("goal_ledger", []) as Array).is_empty(), "the thought request names the chosen action and offers nothing else")
	check(system.contains("chosen_action") and system.contains("Do not choose"), "the instruction says the action is already chosen")
	check(not glade.pending_thoughts.has("marigold"), "the waiting decision left the queue when its request started")
	_send_reply(request.peer, JSON.stringify({"choices": [{"message": {"content": JSON.stringify(
		{"marigold": {"action": "something_else", "thought": "Off I go, the chooser was right."}})}}]}))
	await _wait_idle(glade)
	check(marigold.thought == "Off I go, the chooser was right." and marigold.intent == action,
		"the thought is applied and the reply's own action is ignored")
	# A thought for a decision that has since been replaced is not applied.
	var stale := {"marigold": {"id": "x", "chosen_action": {"id": action, "serial": int(glade.world.chooser_serial.get("marigold", 0)) - 1},
		"recent_thoughts": marigold.recent_thoughts()}}
	var stale_outcomes: Array[Dictionary] = []
	glade.world.apply_chosen_thoughts({"marigold": {"thought": "A late thought."}}, stale, stale_outcomes)
	check(marigold.thought != "A late thought." and str(stale_outcomes[0].reason).contains("newer decision"),
		"a late thought for an older decision is dropped")

# --- A refused pick --------------------------------------------------------------------------------

func _check_refused_pick(glade: Control, server: TCPServer) -> void:
	var marigold := _only_marigold_ready(glade)
	var before_intent := marigold.intent
	var offered: Array = glade.world.perception(false, false, {"marigold": true})[0].offered_actions
	stub_label = str(GladeWorld.ACTIONS[str(offered[0])][1])
	check(glade._request_choice(), "the chooser is asked again")
	# The world moves on before the reply lands: the pick is no longer among the offered actions.
	glade.chooser_requests.marigold.offered_actions = []
	await _wait_frames()
	var outcome: Dictionary = glade.chooser_outcomes.back()
	check(not bool(outcome.applied) and str(outcome.result) == "rejected" and str(outcome.source) == "chooser",
		"the refused pick is recorded as a rejection (%s)" % str(outcome))
	check(marigold.intent == before_intent and glade.world.ready_for_decision(marigold) and not glade.pending_thoughts.has("marigold"),
		"nothing is substituted: Marigold still waits and no thought is asked for")
	check(marigold.last_action_result.contains("refused"), "last_action_result says why (%s)" % marigold.last_action_result)
	var trace := FileAccess.get_file_as_string(glade.CHOOSER_TRACE_PATH)
	check(trace.contains("\"rejected\"") and trace.contains("Prompt"), "the trace records the prompt and the rejection")
	var unknown: Dictionary = glade.world.apply_choice("marigold", {"id": "test.no_such_goal", "kind": "goal"}, {})
	check(not bool(unknown.applied) and str(unknown.get("ledger", {}).get("code", "")) == "unknown_goal",
		"an unknown goal id is refused by the goal ledger")
	var not_offered: Dictionary = glade.world.apply_choice("marigold", {"id": "mine_work", "kind": "action"}, {"offered_actions": []})
	check(not bool(not_offered.applied), "an action outside the offered list is refused")
	await _wait_frames()
	check(glade._request_choice(), "the resident is asked again later")
	await _wait_frames()
	await _answer_thought(glade, server, "Asked again, and this time it worked.")

# --- Continue keeps an open goal ----------------------------------------------------------------

func _check_continue(glade: Control, server: TCPServer) -> void:
	var world: GladeWorld = glade.world
	var marigold := _only_marigold_ready(glade)
	# A goal id from the ledger shortlist starts the goal through validate_proposal.
	world.goal_progress.last_done.erase("marigold")
	world.goal_progress.residents.erase("marigold")
	stub_label = "Garden round"
	check(glade._request_choice(), "the chooser is offered the goal shortlist")
	await _wait_frames()
	var picked: Dictionary = glade.chooser_outcomes.back()
	check(bool(picked.applied) and str(picked.kind) == "goal" and str(picked.chosen) == "test.chain"
		and str(world.goal_progress.residents.get("marigold", {}).get("goal", "")) == "test.chain"
		and bool(picked.get("ledger", {}).get("ok", false)),
		"a chosen goal starts its first step (%s)" % str(picked))
	check(glade.brain.in_flight and str(glade.thought_requests.get("marigold", {}).get("chosen_action", {}).get("kind", "")) == "goal",
		"the goal start asks for a thought about the chosen goal")
	await _answer_thought(glade, server, "A round of the beds, then.")
	marigold = _only_marigold_ready(glade)
	world.goal_progress.last_done.erase("marigold")
	world.goal_progress.residents["marigold"] = {"goal": "test.chain", "done": ["core.tend_plot"],
		"started": world.minute - 200, "failures": 0, "commitment": 1.0 / 3.0}
	world.goal_checked_at.erase("marigold")
	check(world.chooser_checkins, "a reachable chooser turns on goal check-ins")
	var handled := world._continue_active_goals()
	check(not handled.has("marigold") and world.goal_checkin_due.has("marigold"),
		"a long-open goal pauses at a step boundary for a check-in")
	var context: Dictionary = world.perception(false, false, {"marigold": true})[0]
	var options := world.chooser_options(marigold, context)
	check(not options.is_empty() and str(options[0].id) == "continue" and str(options[0].label) == "Continue: Garden round, step 2 of 3",
		"Continue comes first, with the step reached")
	stub_label = "Continue:"
	check(glade._request_choice(), "the chooser is asked at the check-in")
	await _wait_frames()
	var outcome: Dictionary = glade.chooser_outcomes.back()
	var state: Dictionary = world.goal_progress.residents.get("marigold", {})
	check(bool(outcome.applied) and str(outcome.kind) == "continue" and (state.get("done", []) as Array).size() == 2,
		"continue runs the next step and keeps the goal (%s)" % str(outcome))
	check(not world.goal_checkin_due.has("marigold") and int(world.goal_checked_at.get("marigold", -1)) == world.minute,
		"the check-in clock restarts")
	check(not glade.pending_thoughts.has("marigold"), "continuing a goal does not ask for a new thought")
	# Right after a check-in the runner continues on its own again.
	_only_marigold_ready(glade)
	check(world._continue_active_goals().has("marigold"), "between check-ins the world runs the steps with no chooser call")
	check(not world.goal_progress.residents.has("marigold"), "the third step finishes the goal")
	# Picking something else at a check-in drops the goal cleanly.
	world.goal_progress.last_done.erase("marigold")
	world.goal_progress.residents["marigold"] = {"goal": "test.chain", "done": ["core.tend_plot"],
		"started": world.minute - 200, "failures": 0, "commitment": 1.0 / 3.0}
	world.goal_checked_at.erase("marigold")
	_only_marigold_ready(glade)
	world._continue_active_goals()
	var offered: Array = world.perception(false, false, {"marigold": true})[0].offered_actions
	stub_label = str(GladeWorld.ACTIONS[str(offered[0])][1])
	check(glade._request_choice(), "the chooser is asked at the second check-in")
	await _wait_frames()
	outcome = glade.chooser_outcomes.back()
	check(bool(outcome.applied) and str(outcome.kind) == "action" and not world.goal_progress.residents.has("marigold")
		and str(world.goal_progress.abandoned.get("marigold", {}).get("reason", "")) == "something else came up",
		"a different pick abandons the open goal with a memory note (%s)" % str(outcome))
	await _answer_thought(glade, server, "Leaving the beds for now.")

# --- An unreachable chooser decides nothing --------------------------------------------------------

func _check_unreachable(glade: Control) -> void:
	var marigold := _only_marigold_ready(glade)
	var before := marigold.intent
	glade.pending_thoughts.clear()
	stub_mode = "unreachable"
	check(glade._request_choice(), "a request is attempted")
	await _wait_frames()
	var outcome: Dictionary = glade.chooser_outcomes.back()
	check(str(outcome.result) == "failed" and not bool(outcome.applied), "the failure is recorded (%s)" % str(outcome))
	check(marigold.intent == before and glade.world.ready_for_decision(marigold) and glade.pending_thoughts.is_empty(),
		"no decision and no thought are invented")
	check(not glade.world.chooser_checkins, "goal check-ins stop, so open goals keep running on their own")
	check(glade.chooser.backing_off() and not glade._request_choice(), "the dead server is left alone for a while")
	check(not glade._request_thoughts(), "with the chooser on, the thought writer does not choose actions itself")
	stub_mode = "pick"

func _check_settings_persist(glade: Control) -> void:
	var panel: GladeSettingsPanel = glade.settings_panel
	panel.open()
	panel.chooser_enabled_field.button_pressed = true
	panel.chooser_url_field.text = "http://example.com:11440"
	panel._submit_settings()
	check(panel.settings_feedback.text.contains("loopback"), "a non-local chooser URL is refused")
	panel.chooser_url_field.text = "http://127.0.0.1:11441"
	panel.chooser_sampling_field.select(0)
	panel._submit_settings()
	var saved: Dictionary = glade.settings_file.read("settings")
	check(bool(saved.get("chooser_enabled", false)) and str(saved.get("chooser_url", "")) == "http://127.0.0.1:11441"
		and int(saved.get("chooser_sampling", -1)) == 0, "the chooser settings are saved (%s)" % str(saved))
	check(glade.chooser.url == "http://127.0.0.1:11441" and glade.chooser.sampling == 0 and glade.chooser_enabled(),
		"saving reconfigures the chooser")
	glade.chooser_timer.stop()

func _answer_thought(glade: Control, server: TCPServer, text: String) -> void:
	var request := await _read_request(server)
	_send_reply(request.peer, JSON.stringify({"choices": [{"message": {"content": JSON.stringify({"marigold": {"thought": text}})}}]}))
	await _wait_idle(glade)
	check(not glade.brain.in_flight, "the follow-up thought request is answered")

# --- Fixture helpers ---------------------------------------------------------------------------

func _prompt_entry(request: Dictionary, resident_id: String) -> Dictionary:
	var messages: Array = request.body.get("messages", []) if request.body is Dictionary else []
	if messages.size() < 2:
		return {}
	var prompt: Variant = JSON.parse_string(str(messages[1].get("content", "")))
	if prompt is Array:
		for resident: Dictionary in prompt:
			if str(resident.get("id", "")) == resident_id:
				return resident
	return {}

func _wait_idle(glade: Control) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not glade.brain.in_flight:
			break
	for _frame in 3:
		await process_frame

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
	if peer == null:
		return
	var bytes := body.to_utf8_buffer()
	var response := "HTTP/1.1 %d Fixture\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n" % [code, bytes.size()]
	peer.put_data(response.to_utf8_buffer())
	peer.put_data(bytes)

func _remove_tree(directory: String) -> void:
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
