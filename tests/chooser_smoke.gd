extends SceneTree

# GladeChooser on its own: prompt shape, lettering, calibrated softmax, argmax and seeded sampling,
# malformed replies, the request queue and an unreachable server. No model and no real server.

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_prompt_shape()
	_check_lettering()
	_check_softmax()
	_check_malformed()
	_check_picking()
	_check_state_paragraph()
	await _check_queue_and_transport()
	await _check_unreachable()
	print("Chooser smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _options(count: int) -> Array:
	var options: Array = []
	for index in count:
		options.append({"id": "option_%d" % index, "label": "Option %d" % index, "kind": "action"})
	return options

func _check_prompt_shape() -> void:
	var options := [
		{"id": "forage", "label": "Foraging near the berry patch", "target": "berries", "kind": "action"},
		{"id": "core.tend_garden", "label": "Tend the garden", "detail": "Weed and water.", "kind": "goal"},
		{"id": "continue", "label": "Continue: Garden round, step 2 of 3", "kind": "continue"}]
	var built := GladeChooser.build_prompt("Marigold is a gnome.", GladeChooser.QUESTION, options)
	# Same text as run_bench.build_lettered_prompt(layout="state_first", template="none").
	var expected := "Marigold is a gnome.\n\nWhat should this resident do next?\nOptions:\n" \
		+ "A. Foraging near the berry patch (at: berries)\nB. Tend the garden - Weed and water.\n" \
		+ "C. Continue: Garden round, step 2 of 3\n\n" + GladeChooser.SYSTEM_SHORT \
		+ " Answer with the letter code of the best option only.\nAnswer:\n"
	check(built.prompt == expected, "the prompt matches the benchmark's state-first lettered layout")
	check(built.codes == ["A", "B", "C"], "codes follow option order")
	var payload := GladeChooser.build_payload(built.prompt, 3)
	check(int(payload.n_predict) == 1 and float(payload.temperature) == 0.0 and bool(payload.cache_prompt)
		and int(payload.n_probs) >= 64 and not bool(payload.stream), "the payload asks for one token, its logprobs and the prompt cache")
	check(int(GladeChooser.build_payload("x", 70).n_probs) == 86, "n_probs grows with long option lists")

func _check_lettering() -> void:
	var codes := GladeChooser.option_codes(60)
	check(codes.size() == 60 and codes[0] == "A" and codes[25] == "Z", "single letters first")
	check(codes[26] == "AA" and codes[27] == "AB" and codes[52] == "BA", "AA, AB ... past 26 options")
	var distinct := {}
	for code in codes:
		distinct[code] = true
	check(distinct.size() == 60, "every code is distinct")
	var long_prompt: String = GladeChooser.build_prompt("s", "q", _options(28)).prompt
	check(long_prompt.contains("\nAA. Option 26\nAB. Option 27\n"), "options past 26 are lettered AA and AB in the prompt")

func _logprob_reply(pairs: Array) -> Dictionary:
	var top: Array = []
	for pair: Array in pairs:
		top.append({"id": 0, "token": pair[0], "logprob": pair[1]})
	return {"content": str(pairs[0][0]), "completion_probabilities": [{"token": pairs[0][0], "logprob": pairs[0][1], "top_logprobs": top}]}

func _check_softmax() -> void:
	var ids := ["a", "b", "c"]
	var parsed := GladeChooser.parse_response(_logprob_reply([["A", -0.2], [" B", -2.0], ["B", -3.0], ["the", -0.5]]), ids)
	check(bool(parsed.ok) and int(parsed.covered) == 2, "two of three codes are read (B with a leading space)")
	var expected_a := 1.0 / (1.0 + exp(-1.8 / GladeChooser.TEMPERATURE))
	check(absf(float(parsed.probabilities.a) - expected_a) < 1e-6, "A gets the T=2.465 calibrated share (%.4f)" % float(parsed.probabilities.a))
	check(float(parsed.probabilities.c) < 1e-9, "a code missing from the top list gets nothing")
	var total := 0.0
	for p: float in parsed.ordered:
		total += p
	check(absf(total - 1.0) < 1e-6, "probabilities over the option letters sum to one")
	check(not parsed.probabilities.has("the"), "non-option tokens are ignored")
	var older := GladeChooser.parse_response({"completion_probabilities": [{"probs": [
		{"tok_str": "B", "prob": 0.7}, {"tok_str": "A", "prob": 0.3}]}]}, ["a", "b"])
	check(bool(older.ok) and float(older.probabilities.b) > float(older.probabilities.a), "the older probs format is read too")
	var text := GladeChooser.parse_response(JSON.stringify(_logprob_reply([["B", -0.1], ["A", -4.0]])), ["a", "b"])
	check(bool(text.ok) and float(text.probabilities.b) > 0.8, "a JSON string reply parses")

func _check_malformed() -> void:
	check(not bool(GladeChooser.parse_response("not json", ["a"]).ok), "a non-JSON reply is an error")
	check(not bool(GladeChooser.parse_response([1, 2], ["a"]).ok), "a non-object reply is an error")
	var empty := GladeChooser.parse_response({}, ["a", "b"])
	check(not bool(empty.ok) and str(empty.error).contains("no option code"), "a reply without logprobs is an error")
	check(not bool(GladeChooser.parse_response(_logprob_reply([["the", -0.1]]), ["a", "b"]).ok),
		"a reply with no option letter is an error")
	check(not bool(GladeChooser.parse_response(_logprob_reply([["A", -0.1]]), []).ok), "an empty option list is an error")
	check(not bool(GladeChooser.parse_response({"completion_probabilities": ["x", {"top_logprobs": "y"}]}, ["a"]).ok),
		"odd shapes inside the reply do not crash")

func _check_picking() -> void:
	var chooser := GladeChooser.new()
	var ids := ["a", "b", "c"]
	var ordered := [0.2, 0.7, 0.1]
	chooser.sampling = 0
	check(chooser.pick(ordered, ids) == "b", "argmax takes the most likely option")
	chooser.sampling = 1
	chooser.rng.seed = 4242
	var first: Array[String] = []
	for _draw in 20:
		first.append(chooser.pick(ordered, ids))
	chooser.rng.seed = 4242
	var second: Array[String] = []
	for _draw in 20:
		second.append(chooser.pick(ordered, ids))
	check(first == second, "the same seed gives the same draws")
	var counts := {"a": 0, "b": 0, "c": 0}
	chooser.rng.seed = 7
	for _draw in 4000:
		counts[chooser.pick(ordered, ids)] += 1
	check(absf(counts.a / 4000.0 - 0.2) < 0.03 and absf(counts.b / 4000.0 - 0.7) < 0.03
		and absf(counts.c / 4000.0 - 0.1) < 0.03, "sampling follows the calibrated probabilities (%s)" % str(counts))
	check(chooser.pick([], []) == "" and chooser.pick([1.0], ["a", "b"]) == "", "mismatched lists pick nothing")
	check(int(GladeBrain.DEFAULTS.chooser_sampling) == 1 and not bool(GladeBrain.DEFAULTS.chooser_enabled),
		"sampling is the default and the chooser starts off")
	chooser.free()

func _check_state_paragraph() -> void:
	var context := {"name": "Marigold", "species": "gnome", "character": {"voice": "Practical.",
		"personality": {"Openness": 4}, "usual_activities": "gardening"}, "time": "08:00", "time_period": "morning",
		"day": 3, "weather": "Clear", "needs": {"hunger": 40, "hunger_level": "peckish"}, "mood": "calm",
		"activity": "Waiting for the next decision", "relationships": [{"resident": "Alder", "familiarity": 2}]}
	var text := GladeChooser.state_paragraph(context, "Garden round, step 2 of 3", true)
	check(text.begins_with("Marigold is a gnome living in a quiet forest grove. Practical.\nPersonality (1 low, 5 high): Openness 4/5.\nUsual activities: gardening."),
		"the stable character lines come first, so a resident's prompts share a cacheable prefix")
	check(text.contains("Hunger is 40 out of 100 (peckish).") and text.contains("Knows Alder (familiarity 2).")
		and text.contains("Working on: Garden round, step 2 of 3.") and text.ends_with("pick the one that best fits now."),
		"needs, bonds, the open goal and the goal hint are written out")

func _check_queue_and_transport() -> void:
	var chooser := GladeChooser.new()
	root.add_child(chooser)
	chooser.configure("http://127.0.0.1:11440", 0)
	var calls: Array[Dictionary] = []
	chooser.transport = func(endpoint: String, payload: Dictionary) -> Dictionary:
		calls.append({"endpoint": endpoint, "payload": payload})
		return {"result": HTTPRequest.RESULT_SUCCESS, "code": 200,
			"body": JSON.stringify(_logprob_reply([["B", -0.05], ["A", -3.0]]))}
	var results: Array[Dictionary] = []
	chooser.decided.connect(func(resident_id: String, result: Dictionary) -> void:
		result["resident"] = resident_id
		results.append(result))
	check(chooser.request("alder", "Alder state", _options(2)), "a request is queued")
	check(not chooser.request("alder", "again", _options(2)), "the same resident is not queued twice")
	check(chooser.request("hazel", "Hazel state", _options(3)), "a second resident waits in the queue")
	check(calls.size() == 1 and chooser.busy() and chooser.pending_ids().size() == 2,
		"only one request is in flight; the other waits")
	check(str(calls[0].endpoint) == "http://127.0.0.1:11440/completion", "requests go to /completion")
	for _frame in 6:
		await process_frame
	check(results.size() == 2 and calls.size() == 2, "the queue drains one request after another")
	if results.size() == 2:
		check(results[0].resident == "alder" and str(results[0].chosen_id) == "option_1" and bool(results[0].ok)
			and results[0].has("latency_ms") and str(results[0].kind) == "action", "the first reply picks B for Alder")
		check(results[1].resident == "hazel" and (results[1].probabilities as Dictionary).size() == 3,
			"the second reply carries probabilities for every option")
	check(chooser.available and not chooser.busy(), "a good reply marks the chooser available")
	check(not chooser.request("pip", "Pip", []), "an empty option list is not sent")
	chooser.configure("http://192.168.1.4:11440", 0)
	check(not chooser.request("pip", "Pip", _options(2)), "a non-loopback URL is refused")
	check(GladeChooser.valid_url("http://localhost:11440/") and not GladeChooser.valid_url("https://127.0.0.1:11440")
		and not GladeChooser.valid_url("http://127.0.0.1"), "only loopback http with a port is accepted")
	chooser.queue_free()
	await process_frame

func _check_unreachable() -> void:
	var chooser := GladeChooser.new()
	root.add_child(chooser)
	# Port 9 on loopback has no listener: a real connection attempt that fails fast.
	chooser.configure("http://127.0.0.1:9", 1)
	var results: Array[Dictionary] = []
	chooser.decided.connect(func(_resident_id: String, result: Dictionary) -> void: results.append(result))
	check(chooser.request("alder", "Alder", _options(2)), "a request to a dead port starts")
	check(chooser.request("hazel", "Hazel", _options(2)), "a second one waits behind it")
	var deadline := Time.get_ticks_msec() + 12000
	while results.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	for _frame in 4:
		await process_frame
	check(results.size() == 1 and not bool(results[0].ok) and str(results[0].chosen_id).is_empty()
		and not str(results[0].error).is_empty(), "an unreachable server gives a failed result, no pick (%s)" % str(results))
	check(not chooser.available and chooser.backing_off() and chooser.pending_ids().is_empty(),
		"after a failure the queue is dropped and the server is left alone for a while")
	chooser.queue_free()
	await process_frame

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
