class_name GladeSettingsPanel
extends RefCounted

signal applied(audio_settings: Dictionary, cloud_enabled: bool, credential_feedback: String)
const MUTED := Color("#b2bb9e")
const GOLD := Color("#d6ae70")
const CREDENTIAL_STORE := preload("res://scripts/credential_store.gd")
const DEFAULT_INTERVALS := [30, 15, 120]

var host: Control
var brain: GladeBrain
var settings_file: GladeJournal
var credential_store := CREDENTIAL_STORE.new()
var credential_lookup_done := false
var remember_cloud_key := false
var credential_feedback := ""
var dialog: AcceptDialog
var inference_test_http := HTTPRequest.new()
var inference_test_button: Button
var inference_test_in_flight := false
var inference_test_secret := ""
var mode_field: OptionButton
var endpoint_field: LineEdit
var model_field: LineEdit
var fallback_mode_field: OptionButton
var fallback_endpoint_field: LineEdit
var fallback_endpoint_label: Label
var fallback_model_field: LineEdit
var fallback_model_label: Label
var key_field: LineEdit
var key_label: Label
var remember_key_field: CheckBox
var interval_field: SpinBox
var share_field: CheckBox
var thinking_style_field: OptionButton
var prompt_form_field: OptionButton
var request_concurrency_field: SpinBox
var chooser_enabled_field: CheckBox
var chooser_url_field: LineEdit
var chooser_sampling_field: OptionButton
var chooser_interval_field: SpinBox
var chooser_checkin_field: SpinBox
var chooser_checkin_weather_field: CheckBox
var brook_ambience_field: CheckBox
var ambience_volume_field: HSlider
var sfx_volume_field: HSlider
var settings_feedback: Label
var brook_ambience_enabled := false
var ambience_volume := 0.7
var sfx_volume := 0.224

func setup(host_node: Control, brain_node: GladeBrain, journal: GladeJournal,
		stored_settings: Dictionary) -> void:
	host = host_node
	brain = brain_node
	settings_file = journal
	brook_ambience_enabled = bool(stored_settings.get("brook_ambience", false))
	ambience_volume = clampf(float(stored_settings.get("ambience_volume", 0.7)), 0.0, 1.0)
	sfx_volume = clampf(float(stored_settings.get("sfx_volume", 0.224)), 0.0, 1.0)

func build() -> void:
	dialog = AcceptDialog.new()
	dialog.title = "Settings"
	dialog.dialog_hide_on_ok = false
	dialog.ok_button_text = "Save settings"
	dialog.add_cancel_button("Cancel")
	dialog.confirmed.connect(_submit_settings)
	dialog.canceled.connect(_cancel_inference_test)
	host.add_child(dialog)
	inference_test_http.timeout = 15.0
	inference_test_http.body_size_limit = 16 * 1024
	inference_test_http.max_redirects = 0
	inference_test_http.request_completed.connect(_on_inference_test_completed)
	host.add_child(inference_test_http)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 490
	body.add_theme_constant_override("separation", 0)
	dialog.add_child(body)
	mode_field = OptionButton.new()
	for name_text in ["Unavailable", "Local model", "Cloud API"]:
		mode_field.add_item(name_text)
	mode_field.item_selected.connect(_change_mode)
	_setting(body, "Preferred inference source", mode_field)
	endpoint_field = LineEdit.new()
	endpoint_field.placeholder_text = "https://…/v1/chat/completions"
	_setting(body, "Chat completions URL", endpoint_field)
	model_field = LineEdit.new()
	_setting(body, "Model", model_field)
	fallback_mode_field = OptionButton.new()
	for name_text in ["No fallback", "Local model", "Cloud API"]:
		fallback_mode_field.add_item(name_text)
	fallback_mode_field.item_selected.connect(_change_fallback_mode)
	_setting(body, "If that source fails, try", fallback_mode_field)
	fallback_endpoint_label = _label("Fallback chat completions URL", 14, MUTED)
	body.add_child(fallback_endpoint_label)
	fallback_endpoint_field = LineEdit.new()
	fallback_endpoint_field.placeholder_text = "Local loopback or Cloud HTTPS URL"
	body.add_child(fallback_endpoint_field)
	fallback_model_label = _label("Fallback model", 14, MUTED)
	body.add_child(fallback_model_label)
	fallback_model_field = LineEdit.new()
	body.add_child(fallback_model_field)
	key_field = LineEdit.new()
	key_field.secret = true
	key_field.placeholder_text = "Optional for endpoints without authentication"
	key_label = _label("Cloud API key", 14, MUTED)
	body.add_child(key_label)
	body.add_child(key_field)
	remember_key_field = CheckBox.new()
	remember_key_field.text = "Remember key in Credential Manager"
	var test_row := HBoxContainer.new()
	test_row.add_child(remember_key_field)
	inference_test_button = Button.new()
	inference_test_button.text = "Test inference"
	inference_test_button.pressed.connect(_test_inference_settings)
	test_row.add_child(inference_test_button)
	body.add_child(test_row)
	interval_field = SpinBox.new()
	interval_field.min_value = 5
	interval_field.max_value = 3600
	interval_field.suffix = "sec"
	_setting(body, "Time between thought batches", interval_field)
	thinking_style_field = OptionButton.new()
	thinking_style_field.name = "ThinkingStyleField"
	for style_text in ["One at a time", "All together"]:
		thinking_style_field.add_item(style_text)
	prompt_form_field = OptionButton.new()
	prompt_form_field.name = "PromptFormField"
	for form_text in ["Structured data", "Written as prose"]:
		prompt_form_field.add_item(form_text)
	thinking_style_field.tooltip_text = "One at a time suits local models; all together suits stronger cloud models."
	prompt_form_field.tooltip_text = "Structured data is exact JSON; written as prose is about a third of the size."
	request_concurrency_field = SpinBox.new()
	request_concurrency_field.name = "RequestConcurrencyField"
	request_concurrency_field.min_value = 1
	request_concurrency_field.max_value = 4
	request_concurrency_field.rounded = true
	request_concurrency_field.tooltip_text = "How many residents are asked at once (one at a time style only). The server must allow it: for Ollama set OLLAMA_NUM_PARALLEL to the same number before starting it."
	var style_row := HBoxContainer.new()
	for style_pair: Array in [["How residents think", thinking_style_field], ["How residents are described", prompt_form_field], ["Requests at once", request_concurrency_field]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_setting(column, style_pair[0], style_pair[1])
		style_row.add_child(column)
	body.add_child(style_row)
	chooser_enabled_field = CheckBox.new()
	chooser_enabled_field.name = "ChooserEnabledField"
	chooser_enabled_field.text = "Picks actions"
	chooser_enabled_field.tooltip_text = "Decider 2B on a local llama-server picks each resident's next action or goal in about 0.2 s; the model above then writes only the thought. Start it with tools/start_chooser.ps1. If it is not running, residents get no chooser decisions."
	chooser_enabled_field.toggled.connect(func(_on: bool) -> void: _update_mode_fields())
	chooser_url_field = LineEdit.new()
	chooser_url_field.name = "ChooserUrlField"
	chooser_url_field.placeholder_text = GladeChooser.DEFAULT_URL
	chooser_url_field.tooltip_text = "The llama-server base URL. Loopback only, with a port."
	chooser_sampling_field = OptionButton.new()
	chooser_sampling_field.name = "ChooserSamplingField"
	for sampling_text in ["Most likely", "Varied"]:
		chooser_sampling_field.add_item(sampling_text)
	chooser_sampling_field.tooltip_text = "Most likely always takes the top option. Varied draws from the chooser's calibrated probabilities, so residents in the same spot do not all do the same thing."
	chooser_interval_field = SpinBox.new()
	chooser_interval_field.name = "ChooserIntervalField"
	chooser_interval_field.min_value = 0.5
	chooser_interval_field.max_value = 60
	chooser_interval_field.step = 0.5
	chooser_interval_field.suffix = "sec"
	chooser_interval_field.tooltip_text = "Real seconds between chooser decisions. Each decision is for one waiting resident; residents in the middle of a goal are not asked."
	chooser_checkin_field = SpinBox.new()
	chooser_checkin_field.name = "ChooserCheckinField"
	chooser_checkin_field.min_value = 0
	chooser_checkin_field.max_value = 1440
	chooser_checkin_field.step = 30
	chooser_checkin_field.suffix = "min"
	chooser_checkin_field.tooltip_text = "Game minutes before a resident in the middle of a goal pauses for a continue-or-change check. 0 never pauses on time."
	chooser_checkin_weather_field = CheckBox.new()
	chooser_checkin_weather_field.name = "ChooserCheckinWeatherField"
	chooser_checkin_weather_field.text = "Weather, nightfall, friends"
	chooser_checkin_weather_field.tooltip_text = "A resident in the middle of a goal also pauses for a check when the weather changes, night falls (dawn for night residents) or a friend comes by."
	var chooser_row := HBoxContainer.new()
	for chooser_pair: Array in [["Fast chooser", chooser_enabled_field], ["Chooser URL", chooser_url_field], ["Chooser picks", chooser_sampling_field], ["Time between choices", chooser_interval_field], ["Goal check-in", chooser_checkin_field], ["On events", chooser_checkin_weather_field]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_setting(column, chooser_pair[0], chooser_pair[1])
		chooser_row.add_child(column)
	body.add_child(chooser_row)
	share_field = CheckBox.new()
	share_field.text = "Model may see the latest letter read"
	share_field.tooltip_text = "Allow the model to see the latest letter a resident has read."
	brook_ambience_field = CheckBox.new()
	brook_ambience_field.text = "Brook ambience"
	# One row for both checkboxes keeps Settings within a 760-pixel-high window.
	var checkbox_row := HBoxContainer.new()
	share_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	checkbox_row.add_child(share_field)
	checkbox_row.add_child(brook_ambience_field)
	body.add_child(checkbox_row)
	ambience_volume_field = _audio_slider("Ambience volume", body)
	sfx_volume_field = _audio_slider("Sound effects volume", body)
	settings_feedback = _label("", 14, GOLD)
	settings_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	settings_feedback.max_lines_visible = 5
	body.add_child(settings_feedback)

func load_cloud_key() -> String:
	credential_lookup_done = true
	var session_key := credential_store.load_key()
	remember_cloud_key = not session_key.is_empty()
	if not credential_store.last_error.is_empty():
		credential_feedback = "Could not restore a saved Cloud API key. " + credential_store.last_error
	return session_key

func open() -> void:
	var values: Dictionary = brain.settings
	mode_field.select(int(values.mode))
	endpoint_field.text = str(values.url)
	model_field.text = str(values.model)
	var fallback: Dictionary = values.get("fallback", GladeBrain.DEFAULTS.fallback)
	fallback_mode_field.select(int(fallback.get("mode", 0)))
	fallback_endpoint_field.text = str(fallback.get("url", ""))
	fallback_model_field.text = str(fallback.get("model", ""))
	key_field.text = brain.secret
	remember_key_field.button_pressed = remember_cloud_key
	interval_field.value = float(values.interval)
	share_field.button_pressed = bool(values.share_note)
	thinking_style_field.select(clampi(int(values.get("thinking_style", 0)), 0, 1))
	prompt_form_field.select(clampi(int(values.get("prompt_form", 0)), 0, 1))
	request_concurrency_field.value = clampi(int(values.get("request_concurrency", 1)), 1, 4)
	chooser_enabled_field.button_pressed = bool(values.get("chooser_enabled", false))
	chooser_url_field.text = str(values.get("chooser_url", GladeChooser.DEFAULT_URL))
	chooser_sampling_field.select(clampi(int(values.get("chooser_sampling", 1)), 0, 1))
	chooser_interval_field.value = clampf(float(values.get("chooser_interval", 3.0)), 0.5, 60.0)
	chooser_checkin_field.value = clampi(int(values.get("chooser_checkin_minutes", 120)), 0, 1440)
	chooser_checkin_weather_field.button_pressed = bool(values.get("chooser_checkin_weather", true))
	brook_ambience_field.button_pressed = brook_ambience_enabled
	ambience_volume_field.value = ambience_volume
	sfx_volume_field.value = sfx_volume
	_update_mode_fields()
	_show_credential_feedback()
	dialog.popup_centered(Vector2i(522, 670 if fallback_mode_field.selected == 0 else 760))
	mode_field.grab_focus()
	inference_test_button.disabled = inference_test_in_flight

func _change_mode(mode: int) -> void:
	interval_field.value = DEFAULT_INTERVALS[mode]
	if mode == 1 and not endpoint_field.text.begins_with("http://"):
		endpoint_field.text = GladeBrain.DEFAULTS.url
	if mode == 2 and not endpoint_field.text.begins_with("https://"):
		endpoint_field.text = "https://api.openai.com/v1/chat/completions"
	if mode == 2 and not credential_lookup_done:
		brain.secret = load_cloud_key()
		key_field.text = brain.secret
		remember_key_field.button_pressed = remember_cloud_key
	_update_mode_fields()
	_show_credential_feedback()

func _change_fallback_mode(mode: int) -> void:
	if mode == 1 and fallback_endpoint_field.text.is_empty():
		fallback_endpoint_field.text = GladeBrain.DEFAULTS.url
	if mode == 2 and fallback_endpoint_field.text.is_empty():
		fallback_endpoint_field.text = "https://api.openai.com/v1/chat/completions"
	if mode == 1 and fallback_model_field.text.is_empty():
		fallback_model_field.text = GladeBrain.LOCAL_STARTER_MODEL
	if (mode == 2 or mode_field.selected == 2) and not credential_lookup_done:
		brain.secret = load_cloud_key()
		key_field.text = brain.secret
		remember_key_field.button_pressed = remember_cloud_key
	_update_mode_fields()
	_show_credential_feedback()

func _show_credential_feedback() -> void:
	settings_feedback.text = credential_feedback
	if credential_feedback.is_empty() and (mode_field.selected == 2 or fallback_mode_field.selected == 2) \
			and not credential_store.is_supported():
		settings_feedback.text = "Cloud API keys last for this session on this platform."

func _update_mode_fields() -> void:
	var enabled := mode_field.selected != 0
	endpoint_field.editable = enabled
	model_field.editable = enabled
	model_field.placeholder_text = "Default · " + GladeBrain.LOCAL_STARTER_MODEL if mode_field.selected == 1 else "Model ID"
	var fallback_enabled := enabled and fallback_mode_field.selected != 0
	fallback_mode_field.disabled = not enabled
	fallback_mode_field.set_item_disabled(1, mode_field.selected == 1)
	fallback_mode_field.set_item_disabled(2, mode_field.selected == 2)
	if mode_field.selected == fallback_mode_field.selected:
		fallback_mode_field.select(0)
		fallback_enabled = false
	fallback_endpoint_label.visible = fallback_enabled
	fallback_endpoint_field.visible = fallback_enabled
	fallback_model_label.visible = fallback_enabled
	fallback_model_field.visible = fallback_enabled
	fallback_endpoint_field.editable = fallback_enabled
	fallback_model_field.editable = fallback_enabled
	fallback_model_field.placeholder_text = "Default · " + GladeBrain.LOCAL_STARTER_MODEL if fallback_mode_field.selected == 1 else "Model ID"
	var cloud_enabled := mode_field.selected == 2 or (fallback_enabled and fallback_mode_field.selected == 2)
	key_label.visible = cloud_enabled
	key_field.visible = cloud_enabled
	key_field.editable = cloud_enabled
	remember_key_field.visible = cloud_enabled
	remember_key_field.disabled = not credential_store.is_supported()
	interval_field.editable = enabled
	share_field.disabled = not enabled
	thinking_style_field.disabled = not enabled
	prompt_form_field.disabled = not enabled
	request_concurrency_field.editable = enabled and thinking_style_field.selected == 0
	# The chooser works without a thought model too: residents then move but do not think aloud.
	var chooser_on := chooser_enabled_field.button_pressed
	chooser_url_field.editable = chooser_on
	chooser_sampling_field.disabled = not chooser_on
	chooser_interval_field.editable = chooser_on
	chooser_checkin_field.editable = chooser_on
	chooser_checkin_weather_field.disabled = not chooser_on

func _submit_settings() -> void:
	if mode_field.selected != 0:
		interval_field.apply()
	var model_id := model_field.text.strip_edges()
	if mode_field.selected == 1 and model_id.is_empty():
		model_id = GladeBrain.LOCAL_STARTER_MODEL
	var fallback := {"mode": fallback_mode_field.selected,
		"url": fallback_endpoint_field.text.strip_edges(),
		"model": fallback_model_field.text.strip_edges()}
	if fallback.mode == 1 and fallback.model.is_empty():
		fallback.model = GladeBrain.LOCAL_STARTER_MODEL
	if mode_field.selected == 0:
		fallback.mode = 0
	var values := {"mode": mode_field.selected, "url": endpoint_field.text.strip_edges(),
		"model": model_id, "fallback": fallback,
		"interval": int(brain.settings.interval) if mode_field.selected == 0 else roundi(interval_field.value),
		"share_note": share_field.button_pressed,
		"thinking_style": thinking_style_field.selected, "prompt_form": prompt_form_field.selected,
		"request_concurrency": roundi(request_concurrency_field.value) if thinking_style_field.selected == 0 else int(brain.settings.get("request_concurrency", 1))}
	chooser_interval_field.apply()
	chooser_checkin_field.apply()
	var chooser_url := chooser_url_field.text.strip_edges().rstrip("/")
	values["chooser_enabled"] = chooser_enabled_field.button_pressed
	values["chooser_url"] = chooser_url if not chooser_url.is_empty() else GladeChooser.DEFAULT_URL
	values["chooser_sampling"] = chooser_sampling_field.selected
	values["chooser_interval"] = clampf(chooser_interval_field.value, 0.5, 60.0)
	values["chooser_checkin_minutes"] = clampi(roundi(chooser_checkin_field.value), 0, 1440)
	values["chooser_checkin_weather"] = chooser_checkin_weather_field.button_pressed
	if not brain.valid_endpoint(values) or (int(fallback.mode) != 0 and not brain.valid_endpoint(fallback)):
		settings_feedback.text = "Use a loopback URL with a port, or HTTPS in Cloud API mode."
		return
	if bool(values.chooser_enabled) and not GladeChooser.valid_url(str(values.chooser_url)):
		settings_feedback.text = "The chooser URL must be a loopback address with a port, such as %s." % GladeChooser.DEFAULT_URL
		return
	if int(values.mode) != 0 and str(values.model).is_empty():
		settings_feedback.text = "Enter the model ID before enabling inference."
		return
	if int(fallback.mode) != 0 and str(fallback.model).is_empty():
		settings_feedback.text = "Enter the fallback model ID."
		return
	_cancel_inference_test()
	var saved_values := values.duplicate()
	brook_ambience_enabled = brook_ambience_field.button_pressed
	ambience_volume = ambience_volume_field.value
	sfx_volume = sfx_volume_field.value
	saved_values["brook_ambience"] = brook_ambience_enabled
	saved_values["ambience_volume"] = ambience_volume
	saved_values["sfx_volume"] = sfx_volume
	if not settings_file.write("settings", saved_values):
		settings_feedback.text = "Settings could not be saved."
		return
	var session_key := key_field.text.strip_edges()
	if int(values.mode) == 2 or int(fallback.mode) == 2:
		credential_feedback = ""
		remember_cloud_key = credential_store.is_supported() and remember_key_field.button_pressed and not session_key.is_empty()
		if remember_cloud_key:
			if not credential_store.store_key(session_key):
				credential_feedback = "Could not remember this Cloud API key. It is available for this session. " + credential_store.last_error
		elif credential_store.is_supported() and not credential_store.clear_key():
			credential_feedback = "Could not remove the saved Cloud API key. It may still be restored next launch. " + credential_store.last_error
	brain.configure(values, session_key)
	var cloud_enabled := int(values.mode) == 2 or int(fallback.mode) == 2
	dialog.hide()
	applied.emit({"brook_ambience": brook_ambience_enabled,
		"ambience_volume": ambience_volume, "sfx_volume": sfx_volume},
		cloud_enabled, credential_feedback)

func _test_inference_settings() -> void:
	var mode := mode_field.selected
	var endpoint := endpoint_field.text.strip_edges()
	var model := model_field.text.strip_edges()
	var values := {"mode": mode, "url": endpoint}
	if mode == 0:
		settings_feedback.text = "Choose Local model or Cloud API before testing."
		return
	if not brain.valid_endpoint(values):
		settings_feedback.text = "Enter a valid loopback or HTTPS chat completions URL."
		return
	if model.is_empty():
		settings_feedback.text = "Enter the exact model ID to test."
		return
	inference_test_secret = key_field.text.strip_edges() if mode == 2 else ""
	inference_test_http.timeout = 60.0 if mode == 1 else 15.0
	var request := _inference_test_request(mode, model, inference_test_secret)
	settings_feedback.text = "Testing %s model…" % ("Local" if mode == 1 else "Cloud")
	inference_test_button.disabled = true
	inference_test_in_flight = true
	var error := inference_test_http.request(endpoint, request.headers, HTTPClient.METHOD_POST,
		request.body)
	if error != OK:
		inference_test_in_flight = false
		inference_test_secret = ""
		inference_test_button.disabled = false
		settings_feedback.text = "Could not start request: %s." % error_string(error)

func _inference_test_request(mode: int, model: String, secret: String) -> Dictionary:
	var headers := PackedStringArray(["Content-Type: application/json"])
	if mode == 2 and not secret.is_empty():
		headers.append("Authorization: Bearer " + secret)
	var request_body := {
		"model": model,
		"messages": [
			{"role": "system", "content": "Return a JSON object with one test entry containing thought and action strings. The action must be empty."},
			{"role": "user", "content": "Return a short diagnostic thought for a fictional test resident."}
		],
		"max_completion_tokens": 256,
		"stream": false
	}
	if mode == 1:
		request_body["temperature"] = 0.7
		request_body["response_format"] = {"type": "json_object"}
	return {"headers": headers, "body": JSON.stringify(request_body)}

func _cancel_inference_test() -> void:
	if inference_test_in_flight:
		inference_test_http.cancel_request()
		inference_test_in_flight = false
		inference_test_secret = ""
		inference_test_button.disabled = false

func _on_inference_test_completed(result: int, code: int, _headers: PackedStringArray,
		body: PackedByteArray) -> void:
	if not inference_test_in_flight:
		return
	inference_test_in_flight = false
	inference_test_button.disabled = false
	var response := body.get_string_from_utf8()
	var diagnostic := _format_inference_test_result(result, code, response, inference_test_secret)
	inference_test_secret = ""
	if dialog.visible:
		settings_feedback.text = diagnostic

func _format_inference_test_result(result: int, code: int, response: String, secret: String) -> String:
	var http_status := "HTTP %d · " % code if code > 0 else "No HTTP response · "
	if result != HTTPRequest.RESULT_SUCCESS:
		var category := "Connection failed"
		match result:
			HTTPRequest.RESULT_TIMEOUT:
				category = "Timed out after 15 seconds"
			HTTPRequest.RESULT_CANT_RESOLVE:
				category = "Could not resolve the host"
			HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR:
				category = "Could not connect to the endpoint"
			HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
				category = "TLS handshake failed"
			HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
				category = "Response exceeded the 16 KB limit"
		return http_status + category + _diagnostic_excerpt(response, secret)
	if code < 200 or code >= 300:
		return http_status + "Provider rejected the request" + _diagnostic_excerpt(response, secret)
	var parser := JSON.new()
	if parser.parse(response) != OK or not parser.data is Dictionary:
		return http_status + "Malformed chat completions response" + _diagnostic_excerpt(response, secret)
	var choices: Variant = parser.data.get("choices")
	if not choices is Array or choices.is_empty() or not choices[0] is Dictionary:
		return http_status + "Malformed chat completions response: no choices" + _diagnostic_excerpt(response, secret)
	var message: Variant = choices[0].get("message")
	if not message is Dictionary or not message.get("content") is String:
		return http_status + "Malformed chat completions response: no message content" + _diagnostic_excerpt(response, secret)
	var content: String = message.content
	parser = JSON.new()
	if parser.parse(content) != OK or not parser.data is Dictionary:
		return http_status + "Malformed model JSON" + _diagnostic_excerpt(content, secret)
	var test_reply: Variant = parser.data.get("test")
	if not test_reply is Dictionary or not test_reply.get("thought") is String \
			or not test_reply.get("action") is String:
		return http_status + "Malformed model JSON: expected test.thought and test.action" \
			+ _diagnostic_excerpt(content, secret)
	return http_status + "Model replied with valid chat JSON" + _diagnostic_excerpt(content, secret)

func _diagnostic_excerpt(value: String, secret: String) -> String:
	var safe := value
	if not secret.is_empty():
		safe = safe.replace(secret, "[redacted]")
	var bearer := RegEx.new()
	bearer.compile("(?i)bearer\\s+[^\\s\\\"',}]+")
	safe = bearer.sub(safe, "Bearer [redacted]", true)
	var authorization := RegEx.new()
	authorization.compile("(?i)authorization\\s*:\\s*[^\\r\\n]+")
	safe = authorization.sub(safe, "Authorization: [redacted]", true)
	if safe.strip_edges().is_empty():
		return ""
	return "\n" + (safe.left(400) + "…" if safe.length() > 400 else safe)

func _setting(body: VBoxContainer, title: String, field: Control) -> void:
	body.add_child(_label(title, 14, MUTED))
	body.add_child(field)

func _audio_slider(title: String, body: VBoxContainer) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setting(body, title, slider)
	return slider

func _label(value: String, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	return label
