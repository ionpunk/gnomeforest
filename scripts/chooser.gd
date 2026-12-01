class_name GladeChooser
extends Node
## The fast "System 1" chooser: Decider 2B served by llama-server picks one option from a list the
## world already filtered. It reads one token's log-probabilities over lettered options (the
## benchmark's llama_logprob_decider readout, tools/decision_bench/run_bench.py), calibrates them with
## Decider's temperature and returns the pick. It never writes thoughts and never invents options:
## the world validates whatever it returns. See docs/knowledge/system1-chooser.md.

signal decided(resident_id: String, result: Dictionary)

const DEFAULT_URL := "http://127.0.0.1:11440"
const TEMPERATURE := 2.465  # Decider's calibration temperature (divide logprobs by T before the softmax).
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const QUESTION := "What should this resident do next?"
# Identical to SYSTEM_SHORT in run_bench.py so in-game picks match what was benchmarked.
const SYSTEM_SHORT := "You choose the next activity for a resident of a cozy forest grove. Pick the single best option for the resident's character, needs, time and weather."
const RETRY_AFTER_FAILURE_MS := 15000  # After a failed request the server is not asked again for this long.

var http := HTTPRequest.new()
var url := DEFAULT_URL
var sampling := 1  # 0 argmax, 1 sample from the calibrated probabilities
var rng := RandomNumberGenerator.new()
# Optional test transport: func(endpoint: String, payload: Dictionary) -> {"result": int, "code": int, "body": String}.
# When set, no network is used; the reply is handled on the next idle frame like a real one.
var transport := Callable()
var available := false  # true after a successful reply, false after any transport or parse failure
var last_error := ""
var last_trace := {}  # {resident, prompt, response, result} of the latest request, for the trace file
var _queue: Array[Dictionary] = []
var _current := {}
var _started_ms := 0
var _failed_at_ms := -RETRY_AFTER_FAILURE_MS

func _ready() -> void:
	add_child(http)
	http.timeout = 5.0  # A decision takes about 0.2 s; a dead server should not hold the queue long.
	http.body_size_limit = 256 * 1024
	http.max_redirects = 0
	http.request_completed.connect(_on_http_completed)
	rng.randomize()

func configure(base_url: String, sampling_mode: int) -> void:
	cancel()
	url = base_url.strip_edges().rstrip("/")
	sampling = clampi(sampling_mode, 0, 1)
	available = false
	last_error = ""
	_failed_at_ms = -RETRY_AFTER_FAILURE_MS

func cancel() -> void:
	http.cancel_request()
	_queue.clear()
	_current = {}

static func valid_url(value: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^http://(127[.]0[.]0[.]1|localhost|[[]::1[]]):[0-9]{1,5}/?$")
	return pattern.search(value.strip_edges()) != null

func busy() -> bool:
	return not _current.is_empty()

# The resident being decided now, or "".
func current_id() -> String:
	return str(_current.get("resident", ""))

# Resident ids queued or in flight.
func pending_ids() -> Dictionary:
	var ids := {}
	for job in _queue:
		ids[job.resident] = true
	if not _current.is_empty():
		ids[_current.resident] = true
	return ids

# Whether a failed request is recent enough that the server should be left alone for now.
func backing_off() -> bool:
	return not available and Time.get_ticks_msec() - _failed_at_ms < RETRY_AFTER_FAILURE_MS

# Queues one decision. options: [{id, label, kind: action|goal|continue, target?, detail?}].
# Returns false when the resident is already queued, the list is too short or the URL is not local.
func request(resident_id: String, state: String, options: Array, question := QUESTION) -> bool:
	if pending_ids().has(resident_id) or options.size() < 1 or not valid_url(url):
		return false
	var built := build_prompt(state, question, options)
	_queue.append({"resident": resident_id, "options": options.duplicate(true), "prompt": built.prompt,
		"codes": built.codes})
	_start_next()
	return true

static func option_codes(count: int) -> Array[String]:
	# A..Z, then AA, AB, ... (same as run_bench.option_codes).
	var codes: Array[String] = []
	for index in mini(count, 26):
		codes.append(LETTERS[index])
	var first := 0
	while codes.size() < count and first < 26:
		for second in 26:
			if codes.size() >= count:
				break
			codes.append(LETTERS[first] + LETTERS[second])
		first += 1
	return codes

static func option_line(option: Dictionary, code: String) -> String:
	var text := str(option.get("label", option.get("id", "")))
	if not str(option.get("target", "")).is_empty():
		text += " (at: %s)" % str(option.target)
	if not str(option.get("detail", "")).is_empty():
		text += " - %s" % str(option.detail)
	return "%s. %s" % [code, text]

# The benchmark's state_first layout with no chat template: state, question, lettered options, instruction.
static func build_prompt(state: String, question: String, options: Array) -> Dictionary:
	var codes := option_codes(options.size())
	var lines := PackedStringArray()
	for index in options.size():
		lines.append(option_line(options[index], codes[index]))
	var instruction := SYSTEM_SHORT + " Answer with the letter code of the best option only."
	var prompt := "%s\n\n%s\nOptions:\n%s\n\n%s\nAnswer:\n" % [state, question, "\n".join(lines), instruction]
	return {"prompt": prompt, "codes": codes}

# Plain-language state for the chooser, built from one perception() entry the way the benchmark's
# capture_prompts.gd _state_text does, so in-game prompts match what was benchmarked. The stable
# character lines come first (Decider 2B's recurrent layers cannot reuse a cached prefix anyway).
static func state_paragraph(context: Dictionary, active_goal := "", has_goals := false) -> String:
	var character: Dictionary = context.get("character", {})
	var species := str(context.get("species", ""))
	var lines := PackedStringArray()
	lines.append("%s is %s %s living in a quiet forest grove. %s" % [str(context.get("name", "")),
		"an" if species.left(1) in ["a", "e", "i", "o", "u"] else "a", species, str(character.get("voice", ""))])
	var personality: Dictionary = character.get("personality", {})
	if not personality.is_empty():
		var parts := PackedStringArray()
		for trait_name: String in personality:
			parts.append("%s %d/5" % [trait_name, int(personality[trait_name])])
		lines.append("Personality (1 low, 5 high): " + ", ".join(parts) + ".")
	lines.append("Usual activities: %s." % str(character.get("usual_activities", "")))
	var needs: Dictionary = context.get("needs", {})
	lines.append("It is %s (%s), day %d, with %s." % [str(context.get("time", "")),
		str(context.get("time_period", "")), int(context.get("day", 1)), str(context.get("weather", ""))])
	lines.append("Hunger is %d out of 100 (%s)." % [int(needs.get("hunger", 0)), str(needs.get("hunger_level", ""))])
	lines.append("Mood: %s. Currently: %s." % [str(context.get("mood", "")), str(context.get("activity", ""))])
	var location: Dictionary = context.get("location", {})
	if not str(location.get("place", "")).is_empty():
		lines.append("Location: %s." % str(location.place))
	var nearby: Dictionary = context.get("nearby", {})
	if not nearby.get("places", []).is_empty():
		lines.append("Nearby places: %s." % ", ".join(PackedStringArray(nearby.places)))
	if not nearby.get("residents", []).is_empty():
		lines.append("Nearby residents: %s." % ", ".join(PackedStringArray(nearby.residents)))
	var items: Array = context.get("inventory", {}).get("items", [])
	if not items.is_empty():
		var held := PackedStringArray()
		for item: Variant in items:
			if item is Dictionary:
				held.append("%d %s" % [int(item.get("quantity", 1)), str(item.get("name", ""))])
		lines.append("Carrying: %s." % ", ".join(held))
	if not str(context.get("last_action_result", "")).is_empty():
		lines.append("Last result: %s" % str(context.last_action_result))
	for event: Variant in context.get("recent_events", []):
		lines.append("Recent event: %s" % str(event))
	for relationship: Variant in context.get("relationships", []):
		if relationship is Dictionary:
			lines.append("Knows %s (familiarity %d)." % [str(relationship.get("resident", "")), int(relationship.get("familiarity", 0))])
	if context.has("mailbox"):
		lines.append("Letter post: %d unread note(s)." % int(context.mailbox.get("unread_count", 0)))
	if context.has("craft"):
		lines.append("Own craft: %s, %s." % [str(context.craft.get("name", "")), str(context.craft.get("progress", ""))])
	if context.has("wants_met"):
		lines.append("Wishes already come true: %s." % ", ".join(PackedStringArray(context.wants_met)))
	if context.has("post_round"):
		lines.append("Post round: %d letter(s) waiting at the post, %d in the bag." % [
			int(context.post_round.get("waiting_at_post", 0)), int(context.post_round.get("in_bag", 0))])
	if context.has("true_stories"):
		lines.append("True stories heard: %d of %d; not yet: %s." % [int(context.true_stories.get("heard", 0)),
			int(context.true_stories.get("of", 0)), str(context.true_stories.get("not_yet_heard", ""))])
	if not context.get("visitor_disturbance", {}).is_empty():
		lines.append("A nearby tree just rustled after a visitor touched it.")
	if not active_goal.is_empty():
		lines.append("Working on: %s." % active_goal)
	if has_goals:
		lines.append("Goals are multi-step intentions; pick the one that best fits now.")
	return "\n".join(lines)

static func build_payload(prompt: String, code_count: int) -> Dictionary:
	return {"prompt": prompt, "n_predict": 1, "n_probs": maxi(64, code_count + 16), "temperature": 0.0,
		"cache_prompt": true, "stream": false, "return_tokens": false}

# Token text (stripped) -> best logprob, tolerant of the llama-server response shapes run_bench.py reads.
static func parse_logprobs(response: Dictionary) -> Dictionary:
	var found := {}
	var entries: Variant = response.get("completion_probabilities", [])
	if entries is Array:
		for entry: Variant in entries:
			if not entry is Dictionary:
				continue
			for key: String in ["top_logprobs", "top_probs", "probs"]:
				var items: Variant = entry.get(key)
				if not items is Array:
					continue
				for item: Variant in items:
					if not item is Dictionary:
						continue
					if item.has("logprob"):
						_add_logprob(found, str(item.get("token", "")), float(item.logprob))
					elif item.has("prob"):
						var prob := float(item.prob)
						_add_logprob(found, str(item.get("token", item.get("tok_str", ""))), log(prob) if prob > 0.0 else -1e30)
			if entry.has("token") and entry.has("logprob"):
				_add_logprob(found, str(entry.token), float(entry.logprob))
	var choices: Variant = response.get("choices", [])
	if choices is Array:
		for choice: Variant in choices:
			if not choice is Dictionary or not choice.get("logprobs") is Dictionary:
				continue
			var content: Variant = choice.logprobs.get("content")
			if content is Array and not content.is_empty() and content[0] is Dictionary:
				for item: Variant in content[0].get("top_logprobs", []):
					if item is Dictionary and item.has("logprob"):
						_add_logprob(found, str(item.get("token", "")), float(item.logprob))
	return found

static func _add_logprob(found: Dictionary, token: String, value: float) -> void:
	var key := token.strip_edges()
	if not key.is_empty() and (not found.has(key) or value > float(found[key])):
		found[key] = value

# Calibrated probabilities over the option letters only. Returns {ok, error, probabilities: {id: p},
# ordered: [p per option], covered}.
static func parse_response(payload: Variant, option_ids: Array, temperature := TEMPERATURE) -> Dictionary:
	var result := {"ok": false, "error": "", "probabilities": {}, "ordered": [], "covered": 0}
	var data: Variant = payload
	if payload is String:
		var parser := JSON.new()
		data = parser.data if parser.parse(payload) == OK else null
	if not data is Dictionary:
		result.error = "the chooser reply is not a JSON object"
		return result
	if option_ids.is_empty():
		result.error = "no options to score"
		return result
	var logprobs := parse_logprobs(data)
	var codes := option_codes(option_ids.size())
	var scores: Array[float] = []
	var covered := 0
	for code in codes:
		if logprobs.has(code):
			covered += 1
			scores.append(float(logprobs[code]) / temperature)
		else:
			scores.append(-1e9 / temperature)
	result.covered = covered
	if covered == 0:
		result.error = "no option code found in the returned token logprobs"
		return result
	var top: float = scores.max()
	var total := 0.0
	var exps: Array[float] = []
	for score in scores:
		var value := exp(score - top)
		exps.append(value)
		total += value
	for index in option_ids.size():
		var p := exps[index] / total
		result.ordered.append(p)
		result.probabilities[str(option_ids[index])] = p
	result.ok = true
	return result

# Multiplies each probability by its option's "weight" (default 1; the world's continue hysteresis)
# and renormalises. Returns the new ordered list; an all-zero result keeps the input.
static func weigh(ordered: Array, options: Array) -> Array:
	if ordered.size() != options.size():
		return ordered
	var weighted: Array = []
	var total := 0.0
	for index in ordered.size():
		var weight := maxf(0.0, float((options[index] as Dictionary).get("weight", 1.0)))
		var value := float(ordered[index]) * weight
		weighted.append(value)
		total += value
	if total <= 0.0:
		return ordered
	for index in weighted.size():
		weighted[index] = float(weighted[index]) / total
	return weighted

# Argmax, or one draw from the calibrated probabilities when sampling is on.
func pick(ordered: Array, option_ids: Array) -> String:
	if ordered.is_empty() or ordered.size() != option_ids.size():
		return ""
	var best := 0
	for index in ordered.size():
		if float(ordered[index]) > float(ordered[best]):
			best = index
	if sampling == 0:
		return str(option_ids[best])
	var roll := rng.randf()
	for index in ordered.size():
		roll -= float(ordered[index])
		if roll <= 0.0:
			return str(option_ids[index])
	return str(option_ids[best])

func _start_next() -> void:
	if not _current.is_empty() or _queue.is_empty():
		return
	_current = _queue.pop_front()
	_started_ms = Time.get_ticks_msec()
	var payload := build_payload(_current.prompt, (_current.codes as Array).size())
	var endpoint := url + "/completion"
	if transport.is_valid():
		var reply: Variant = transport.call(endpoint, payload)
		if not reply is Dictionary:
			reply = {"result": HTTPRequest.RESULT_CANT_CONNECT, "code": 0, "body": ""}
		_finish.call_deferred(int(reply.get("result", 0)), int(reply.get("code", 0)), str(reply.get("body", "")))
		return
	var error := http.request(endpoint, PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		_finish.call_deferred(HTTPRequest.RESULT_CANT_CONNECT, 0, "")

func _on_http_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_finish(result, code, body.get_string_from_utf8())

func _finish(result: int, code: int, body: String) -> void:
	if _current.is_empty():
		return
	var job := _current
	_current = {}
	var ids: Array = []
	for option: Dictionary in job.options:
		ids.append(str(option.id))
	var outcome := {"ok": false, "chosen_id": "", "probabilities": {}, "latency_ms": Time.get_ticks_msec() - _started_ms,
		"error": "", "options": job.options}
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
		if code > 0:
			outcome.error = "chooser returned HTTP %d" % code
		elif result == HTTPRequest.RESULT_TIMEOUT:
			outcome.error = "the chooser server did not answer within %d seconds" % roundi(http.timeout)
		else:
			outcome.error = "could not reach the chooser server (transport %d)" % result
	else:
		var parsed := parse_response(body, ids)
		if not bool(parsed.ok):
			outcome.error = str(parsed.error)
		else:
			outcome.ok = true
			var weighted := weigh(parsed.ordered, job.options)
			outcome.probabilities = {}
			for index in ids.size():
				outcome.probabilities[str(ids[index])] = float(weighted[index])
			if weighted != parsed.ordered:
				outcome["model_probabilities"] = parsed.probabilities
			outcome.chosen_id = pick(weighted, ids)
			var chosen_index := ids.find(outcome.chosen_id)
			outcome["kind"] = str(job.options[chosen_index].get("kind", "action")) if chosen_index >= 0 else ""
	available = bool(outcome.ok)
	last_error = str(outcome.error)
	if not available:
		_failed_at_ms = Time.get_ticks_msec()
		# The server is down or confused: drop the rest of the queue, residents are re-asked later.
		_queue.clear()
	last_trace = {"resident": job.resident, "prompt": job.prompt, "response": body.left(4000), "result": outcome}
	decided.emit(str(job.resident), outcome)
	_start_next()
