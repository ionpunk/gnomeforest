class_name GladeDevTools
extends RefCounted

signal toggle_requested(is_open: bool)

var world: GladeWorld
var button: Button
var panel: PanelContainer
var weather_option: OptionButton
var sun_angle_slider: HSlider
var sun_angle_label: Label
var false_time_button: Button
var inference_schedule_label: Label
var inference_trace_label: Label
var thought_status_label: Label
var chooser_status_label: Label
var inference_trace_button: Button
var rework_ledger_label: Label
var rework_ledger_button: Button

func build_button(left_actions: HBoxContainer) -> void:
	button = Button.new()
	button.text = "Dev tools"
	button.custom_minimum_size.y = 37
	button.toggle_mode = true
	button.toggled.connect(_on_toggle_requested)
	left_actions.add_child(button)

func build_panel(world_state: GladeWorld, hud: Control,
		left_actions: HBoxContainer) -> void:
	world = world_state

	panel = PanelContainer.new()
	panel.name = "DevToolsPanel"
	panel.size = Vector2(252, 460)
	panel.custom_minimum_size = Vector2(252, 460)
	panel.add_theme_stylebox_override("panel", _box("#26362a", "#465640", 12))
	hud.add_child(panel)
	panel.hide()
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	panel.add_child(content)
	content.add_child(_label("Development tools", 16, Color("#d6ae70")))
	content.add_child(_label("Set current weather", 13, Color("#b2bb9e")))
	weather_option = OptionButton.new()
	weather_option.name = "DevWeatherOption"
	weather_option.custom_minimum_size.y = 32
	weather_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weather_option.focus_mode = Control.FOCUS_ALL
	for choice: String in ["Natural weather", "Clear skies", "Soft mist", "Gentle drizzle"]:
		weather_option.add_item(choice)
	weather_option.item_selected.connect(_on_weather_selected)
	content.add_child(weather_option)
	var hint := _label("Manual weather lasts until natural weather is restored.",
		12, Color("#b2bb9e"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)
	thought_status_label = _label("Thought writer: off", 13, Color("#d6ae70"))
	thought_status_label.name = "DevThoughtStatusLabel"
	content.add_child(thought_status_label)
	chooser_status_label = _label("Chooser: off", 13, Color("#d6ae70"))
	chooser_status_label.name = "DevChooserStatusLabel"
	content.add_child(chooser_status_label)
	inference_schedule_label = _label("Next inference loop: unavailable", 13, Color("#d6ae70"))
	content.add_child(inference_schedule_label)
	inference_trace_label = _label("Trace: unavailable", 12, Color("#b2bb9e"))
	content.add_child(inference_trace_label)
	inference_trace_button = _button("Open latest inference trace")
	inference_trace_button.pressed.connect(open_inference_trace)
	content.add_child(inference_trace_button)
	rework_ledger_label = _label("Rework art ledger: 0 requests", 13, Color("#d6ae70"))
	rework_ledger_label.name = "DevReworkLedgerLabel"
	content.add_child(rework_ledger_label)
	rework_ledger_button = _button("Open ledger file")
	rework_ledger_button.name = "DevReworkLedgerButton"
	rework_ledger_button.pressed.connect(open_rework_ledger)
	content.add_child(rework_ledger_button)
	sync_rework_ledger()
	content.add_child(_label("Set sun angle for shadow testing", 13, Color("#b2bb9e")))
	sun_angle_label = _label("", 13, Color("#d6ae70"))
	content.add_child(sun_angle_label)
	sun_angle_slider = HSlider.new()
	sun_angle_slider.name = "DevSunAngleSlider"
	sun_angle_slider.min_value = -90.0
	sun_angle_slider.max_value = 90.0
	sun_angle_slider.step = 1.0
	sun_angle_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sun_angle_slider.focus_mode = Control.FOCUS_ALL
	sun_angle_slider.tooltip_text = "Set the sun angle in degrees for shadow testing."
	sun_angle_slider.value_changed.connect(_on_sun_angle_changed)
	content.add_child(sun_angle_slider)
	var natural_sun_button := _button("Natural sun")
	natural_sun_button.pressed.connect(resume_natural_sun_angle)
	content.add_child(natural_sun_button)
	false_time_button = _button("")
	false_time_button.name = "DevFalseTimeButton"
	false_time_button.tooltip_text = "Light the grove as day or night without changing the world clock."
	false_time_button.pressed.connect(cycle_false_time)
	content.add_child(false_time_button)
	_sync_false_time()
	panel.position = left_actions.position + button.position + Vector2(0, button.size.y + 6)
	sync_sun_angle()
	sync_inference(0.0, false, false, "Unavailable", "")

func set_open(is_open: bool) -> void:
	panel.visible = is_open
	button.set_pressed_no_signal(is_open)
	if is_open:
		var left_actions := button.get_parent() as HBoxContainer
		panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		var panel_position := left_actions.position + button.position + Vector2(0, button.size.y + 6)
		panel.offset_left = panel_position.x
		panel.offset_top = panel_position.y
		panel.offset_right = panel_position.x + panel.custom_minimum_size.x
		panel.offset_bottom = panel_position.y + panel.custom_minimum_size.y
		weather_option.select(0 if not world.weather_cycle.manual_override
			else world.weather_cycle.weather_type + 1)
		sync_sun_angle()
		sun_angle_slider.grab_focus()
	else:
		button.grab_focus()

func is_open() -> bool:
	return panel.visible

func sync_weather() -> void:
	weather_option.select(0 if not world.weather_cycle.manual_override
		else world.weather_cycle.weather_type + 1)

func sync_sun_angle() -> void:
	if sun_angle_slider == null:
		return
	var angle := world.manual_sun_angle_degrees if world.manual_sun_angle_active \
		else world.natural_sun_angle_degrees()
	sun_angle_slider.set_value_no_signal(angle)
	sun_angle_label.text = "Sun angle: %d°%s" % [roundi(angle),
		" (manual)" if world.manual_sun_angle_active else " (natural)"]

# The thought writer (Qwen) and the chooser (Decider) each report their own state.
func sync_models(thought_status: String, thoughts_on: bool, chooser_status: String, chooser_on: bool) -> void:
	thought_status_label.text = "Thought writer: " + (thought_status if thoughts_on else "off")
	chooser_status_label.text = "Chooser: " + (chooser_status if chooser_on and not chooser_status.is_empty() else ("starting" if chooser_on else "off"))

func sync_inference(seconds_left: float, scheduled: bool, paused: bool,
		trace_state: String, latest_trace: String) -> void:
	if paused:
		inference_schedule_label.text = "Next inference loop: paused"
	elif not scheduled:
		inference_schedule_label.text = "Next inference loop: unavailable"
	elif trace_state == "Pending":
		inference_schedule_label.text = "Inference loop: running"
	else:
		var remaining := maxi(0, ceili(seconds_left))
		inference_schedule_label.text = "Next inference loop: %02d:%02d" % [floori(remaining / 60.0), remaining % 60]
	var exists := not latest_trace.is_empty() and FileAccess.file_exists(latest_trace)
	if trace_state == "Ready" and exists:
		inference_trace_label.text = "Trace: ready"
	elif trace_state == "Failed" and exists:
		inference_trace_label.text = "Trace: failed (details saved)"
	elif trace_state == "Pending":
		inference_trace_label.text = "Trace: pending"
	elif trace_state == "Failed":
		inference_trace_label.text = "Trace: failed (file unavailable)"
	else:
		inference_trace_label.text = "Trace: unavailable"
	inference_trace_button.disabled = not exists
	inference_trace_button.tooltip_text = ProjectSettings.globalize_path(latest_trace) if exists else "No readable trace file is available."

func open_inference_trace() -> void:
	if inference_trace_button.disabled:
		return
	var path := inference_trace_button.tooltip_text
	if not FileAccess.file_exists(path):
		inference_trace_button.disabled = true
		inference_trace_label.text = "Trace: unavailable (file missing)"
		return
	OS.shell_open(path)

# Shows how many assets are waiting for new art (the ledger is a record only).
func sync_rework_ledger() -> void:
	if rework_ledger_label == null:
		return
	var total := ReworkArtLedger.count()
	rework_ledger_label.text = "Rework art ledger: %d request%s" % [total, "" if total == 1 else "s"]
	var exists := FileAccess.file_exists(ReworkArtLedger.ledger_path)
	rework_ledger_button.disabled = not exists
	rework_ledger_button.tooltip_text = ProjectSettings.globalize_path(ReworkArtLedger.ledger_path) \
		if exists else "No asset has been marked for rework yet."

func open_rework_ledger() -> void:
	if rework_ledger_button.disabled or not FileAccess.file_exists(ReworkArtLedger.ledger_path):
		return
	OS.shell_open(ProjectSettings.globalize_path(ReworkArtLedger.ledger_path))

func cycle_false_time() -> void:
	world.set_false_time({"": "day", "day": "night", "night": ""}[world.false_time])
	_sync_false_time()

func _sync_false_time() -> void:
	if false_time_button == null:
		return
	false_time_button.text = {"": "Light: natural time", "day": "Light: false day",
		"night": "Light: false night"}[world.false_time]

func _on_toggle_requested(is_open: bool) -> void:
	toggle_requested.emit(is_open)

func _on_weather_selected(index: int) -> void:
	if index == 0:
		world.resume_natural_weather()
	else:
		world.set_manual_weather(index - 1)

func _on_sun_angle_changed(angle_degrees: float) -> void:
	sun_angle_label.text = "Sun angle: %d°" % roundi(angle_degrees)
	world.set_manual_sun_angle(angle_degrees)

func resume_natural_sun_angle() -> void:
	world.resume_natural_sun_angle()
	sync_sun_angle()

func _label(value: String, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	return label

func _button(title: String) -> Button:
	var next_button := Button.new()
	next_button.text = title
	next_button.custom_minimum_size.y = 37
	return next_button

func _box(fill: String, edge: String, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(fill)
	box.border_color = Color(edge)
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, padding)
	return box
