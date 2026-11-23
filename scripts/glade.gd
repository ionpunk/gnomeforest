extends Control

const CREAM := Color("#efdfb7")
const MUTED := Color("#b2bb9e")
const GOLD := Color("#d6ae70")
const GLADE_CAMERA := preload("res://scripts/glade_camera.gd")
const MINIMAP := preload("res://scripts/glade_minimap.gd")
const REGION_AMBIENCE := preload("res://scripts/region_ambience.gd")
const WEATHER_CYCLE := preload("res://scripts/weather_cycle.gd")
const CREDENTIAL_STORE := preload("res://scripts/credential_store.gd")
const DEFAULT_INTERVALS := [30, 15, 120]
const BROOK_STREAM: AudioStream = preload("res://audio/brook.ogg")

var world := GladeWorld.new()
var camera := GLADE_CAMERA.new()
var map_surface: Control
var minimap: GladeMinimap
var show_on_map_button: Button
var follow_button: Button
var stop_follow_button: Button
var info_button: Button
var pause_button: Button
var observation_button: Button
var dev_tools_button: Button
var brain_source_indicator: Label
var dev_tools_panel: PanelContainer
var dev_weather_option: OptionButton
var dev_sun_angle_slider: HSlider
var dev_sun_angle_label: Label
var observation_hud_colors: Dictionary[Control, Color] = {}
var is_paused := false
var moving_visitor_acorn := false
var info_panel: PanelContainer
var center_button: Button
var fullscreen_button: Button
var journal_button: Button
var journal_panel: PanelContainer
var journal_tabs: TabContainer
var scrapbook_scroll: ScrollContainer
var scrapbook_list: VBoxContainer
var scrapbook_empty: Label
var scrapbook_entry_buttons: Array[Button] = []
var scrapbook_focus_buttons: Array[Button] = []
var scrapbook_region_filter: OptionButton
var scrapbook_category_filter: OptionButton
var scrapbook_reset_filters: Button
var scrapbook_filter_refreshing := false
var suppress_sighting_record := false
var portrait_panel: PanelContainer
var portrait_row: HBoxContainer
var portrait_buttons: Array[Button] = []
var portrait_empty: Label
var resident_panel: PanelContainer
var resident_name: Label
var resident_portrait: TextureRect
var resident_attributes: Dictionary[String, Label] = {}
var resident_tabs: TabContainer
var schedule_scroll: ScrollContainer
var schedule_hint: Label
var schedule_caveat: Label
var close_resident_button: Button
var inventory_item: Label
var hunger_label: Label
var hunger_bar: ProgressBar
var mood: Label
var resource_counts: Label
var resource_crop: Label
var brain := GladeBrain.new()
var settings_file := GladeJournal.new()
var credential_store := CREDENTIAL_STORE.new()
var credential_lookup_done := false
var remember_cloud_key := false
var credential_feedback := ""
var thought_timer := Timer.new()
var selected := 0
var thought_requests := {}
var brain_status := "Unavailable"
var last_render := ""
var last_scrapbook_render := ""
var thought_scroll: ScrollContainer
var thought_content: VBoxContainer
var thought: Label
var thought_history_label: Label
var memory_text: Label
var conversation_topic_hint: Label
var conversation_topic_list: VBoxContainer
var conversation_topic_buttons: Array[Button] = []
var activity: Label
var clock: Label
var weather_forecast: Label
var status: Label
var visits: Label
var recent: Label
var log_list: VBoxContainer
var log_scroll: ScrollContainer
var note_history_button: Button
var keepsake_button: Button
var move_acorn_button: Button
var note_history: AcceptDialog
var note_history_scroll: ScrollContainer
var note_history_list: VBoxContainer
var note_history_stamp := ""
var note_dialog: AcceptDialog
var note_entry: TextEdit
var note_feedback: Label
var settings_dialog: AcceptDialog
var inference_test_http := HTTPRequest.new()
var inference_test_button: Button
var inference_test_in_flight := false
var inference_test_secret := ""
var inference_test_source := ""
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
var brook_ambience_field: CheckBox
var ambience_volume_field: HSlider
var sfx_volume_field: HSlider
var brook_audio: AudioStreamPlayer
var brook_ambience_enabled := false
var ambience_volume := 0.7
var sfx_volume := 0.224
var ambience_profile := ""
var ambience_eq: AudioEffectEQ6
var settings_feedback: Label

func _ready() -> void:
	theme = _theme()
	var stored := settings_file.read("settings")
	brook_ambience_enabled = bool(stored.get("brook_ambience", false))
	ambience_volume = clampf(float(stored.get("ambience_volume", 0.7)), 0.0, 1.0)
	sfx_volume = clampf(float(stored.get("sfx_volume", 0.224)), 0.0, 1.0)
	var config := GladeBrain.DEFAULTS.duplicate()
	for field in config:
		if stored.has(field):
			config[field] = stored[field]
	_build_ui()
	brook_audio = AudioStreamPlayer.new()
	brook_audio.name = "BrookAmbience"
	brook_audio.stream = BROOK_STREAM
	brook_audio.bus = &"Ambience"
	brook_audio.volume_db = -18.0
	add_child(brook_audio)
	_setup_ambience_eq()
	_apply_bus_volume(&"Ambience", ambience_volume)
	_apply_bus_volume(&"SFX", sfx_volume)
	_set_brook_ambience(brook_ambience_enabled)
	add_child(brain)
	brain.finished.connect(_on_thoughts)
	brain.source_changed.connect(_on_brain_source_changed)
	var fallback: Dictionary = config.fallback
	var has_cloud_source := int(config.mode) == 2 or int(fallback.get("mode", 0)) == 2
	var session_key := _load_cloud_key() if has_cloud_source else ""
	brain.configure(config, session_key)
	world.set_inference_available(brain.available)
	brain_status = "Unavailable"
	if not credential_feedback.is_empty():
		brain_status = credential_feedback
	add_child(thought_timer)
	thought_timer.timeout.connect(_request_thoughts)
	_reset_thought_timer()
	world.changed.connect(_refresh)
	world.open_world(settings_file.directory)
	_record_camera_sighting(camera.position)
	_refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and world.is_inside_tree() and not world.cast.is_empty():
		world.persist()

func _process(_delta: float) -> void:
	if is_instance_valid(world.terrain) and is_instance_valid(world.weather_cycle):
		_update_region_ambience()

func _update_region_ambience() -> void:
	var region := world.terrain.region_name_at(camera.global_position)
	var weather: int = world.weather_cycle.weather_type
	var next_profile: String = REGION_AMBIENCE.profile(region, world.minute, weather)
	if next_profile == ambience_profile:
		return
	ambience_profile = next_profile
	brook_audio.volume_linear = 0.126 * REGION_AMBIENCE.gain(region, world.minute, weather)
	var bands: PackedFloat32Array = REGION_AMBIENCE.equalizer_bands(region, world.minute, weather)
	for index in bands.size():
		ambience_eq.set_band_gain_db(index, bands[index])

func _setup_ambience_eq() -> void:
	var bus_index := AudioServer.get_bus_index(&"Ambience")
	if bus_index < 0:
		push_error("Missing audio bus: Ambience")
		return
	for effect_index in AudioServer.get_bus_effect_count(bus_index):
		var existing := AudioServer.get_bus_effect(bus_index, effect_index) as AudioEffectEQ6
		if existing != null and existing.resource_name == "Region and time ambience":
			ambience_eq = existing
			return
	ambience_eq = AudioEffectEQ6.new()
	ambience_eq.resource_name = "Region and time ambience"
	AudioServer.add_bus_effect(bus_index, ambience_eq)

func _handle_map_pointer(event: InputEvent) -> void:
	if world.terrain != null and world.terrain.prop_feedback.handle_pointer(event):
		camera.suppress_pending_click()
	camera.handle_pointer(event)

func _record_camera_sighting(world_point: Vector2) -> void:
	if suppress_sighting_record:
		return
	if world.record_camera_center_sighting(world_point):
		_refresh_scrapbook()

func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(world)
	camera.name = "GladeCamera"
	add_child(camera)
	camera.map_clicked.connect(_pick_map_point)
	camera.visitor_center_changed.connect(_record_camera_sighting)

	var overlay := CanvasLayer.new()
	overlay.name = "GladeOverlay"
	add_child(overlay)
	var hud := Control.new()
	hud.name = "HUD"
	hud.theme = theme
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_surface = Control.new()
	map_surface.name = "MapInput"
	hud.add_child(map_surface)
	map_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_surface.mouse_filter = Control.MOUSE_FILTER_STOP
	map_surface.focus_mode = Control.FOCUS_CLICK
	map_surface.gui_input.connect(_handle_map_pointer)
	minimap = MINIMAP.new()
	minimap.name = "Minimap"
	minimap.world = world
	minimap.camera = camera
	minimap.map_requested.connect(camera.focus_on)
	hud.add_child(minimap)
	minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.offset_left = -248
	minimap.offset_top = -162
	minimap.offset_right = -18
	minimap.offset_bottom = -18

	var follow_status := CenterContainer.new()
	follow_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(follow_status)
	follow_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	follow_status.offset_top = 18
	stop_follow_button = _button("")
	stop_follow_button.hide()
	stop_follow_button.pressed.connect(camera.stop_following)
	follow_status.add_child(stop_follow_button)
	camera.follow_changed.connect(_on_follow_changed)
	camera.observation_changed.connect(_on_observation_changed)

	var left_actions := HBoxContainer.new()
	left_actions.add_theme_constant_override("separation", 8)
	hud.add_child(left_actions)
	left_actions.position = Vector2(18, 18)
	info_button = _button("Glade")
	info_button.toggle_mode = true
	info_button.toggled.connect(_set_info_visible)
	left_actions.add_child(info_button)
	pause_button = _button("Pause")
	pause_button.pressed.connect(_toggle_pause)
	left_actions.add_child(pause_button)
	observation_button = _button("Observe (O)")
	observation_button.pressed.connect(_toggle_observation)
	left_actions.add_child(observation_button)
	dev_tools_button = _button("Dev tools")
	dev_tools_button.toggle_mode = true
	dev_tools_button.toggled.connect(_set_dev_tools_visible)
	left_actions.add_child(dev_tools_button)
	brain_source_indicator = _label("Inference: Unavailable", 14, MUTED)
	brain_source_indicator.name = "BrainSourceStatus"
	brain_source_indicator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brain_source_indicator.tooltip_text = "No inference source has produced a response yet."
	left_actions.add_child(brain_source_indicator)

	var actions := HBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", 8)
	hud.add_child(actions)
	actions.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	actions.offset_left = -200
	actions.offset_right = -18
	actions.offset_top = 18
	journal_button = _button("Journal")
	journal_button.toggle_mode = true
	journal_button.toggled.connect(_set_journal_visible)
	journal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(journal_button)
	var settings := _button("Settings")
	settings.pressed.connect(_open_settings)
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(settings)

	info_panel = PanelContainer.new()
	info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(info_panel)
	info_panel.position = Vector2(18, 64)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 8)
	info_panel.add_child(info)
	info.add_child(_label("Gnome World", 23, CREAM))
	clock = _label("", 16, GOLD)
	info.add_child(clock)
	weather_forecast = _label("", 13, MUTED)
	weather_forecast.name = "WeatherForecast"
	weather_forecast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	weather_forecast.custom_minimum_size.y = 36
	info.add_child(weather_forecast)
	visits = _label("", 14, MUTED)
	info.add_child(visits)
	info.add_child(HSeparator.new())
	info.add_child(_label("Grove stores", 16, CREAM))
	resource_counts = _label("", 14, MUTED)
	info.add_child(resource_counts)
	resource_crop = _label("", 14, MUTED)
	info.add_child(resource_crop)
	info.add_child(HSeparator.new())
	info.add_child(_label("Drag to pan · Scroll to zoom", 14, MUTED))
	info.add_child(_label("Arrow keys or WASD to pan", 14, MUTED))
	center_button = _button("Center on the glade")
	center_button.pressed.connect(camera.center_on_glade)
	info.add_child(center_button)
	fullscreen_button = _button("")
	fullscreen_button.pressed.connect(_toggle_fullscreen)
	info.add_child(fullscreen_button)
	_update_fullscreen_label()
	info_panel.hide()

	_build_resident_ui(hud)

	journal_panel = PanelContainer.new()
	journal_panel.custom_minimum_size.x = 348
	journal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(journal_panel)
	journal_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	journal_panel.offset_left = -382
	journal_panel.offset_right = -18
	journal_panel.offset_top = 64
	journal_panel.offset_bottom = -18
	journal_panel.hide()
	var sidebar := VBoxContainer.new()
	sidebar.add_theme_constant_override("separation", 9)
	journal_panel.add_child(sidebar)
	sidebar.add_child(_label("Glade journal", 22, CREAM))
	journal_tabs = TabContainer.new()
	journal_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal_tabs.get_tab_bar().focus_mode = Control.FOCUS_ALL
	sidebar.add_child(journal_tabs)
	var chronicle := VBoxContainer.new()
	chronicle.name = "Chronicle"
	chronicle.add_theme_constant_override("separation", 9)
	journal_tabs.add_child(chronicle)
	log_scroll = ScrollContainer.new()
	log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	var log_bar := log_scroll.get_v_scroll_bar()
	log_bar.gui_input.connect(_scroll_history.bind(log_bar))
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_scroll.custom_minimum_size.y = 80
	chronicle.add_child(log_scroll)
	log_list = VBoxContainer.new()
	log_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_list.add_theme_constant_override("separation", 9)
	log_scroll.add_child(log_list)

	chronicle.add_child(HSeparator.new())
	recent = _label("The letter post is empty.", 14, MUTED)
	recent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recent.max_lines_visible = 3
	recent.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chronicle.add_child(recent)
	var post_actions := HBoxContainer.new()
	chronicle.add_child(post_actions)
	note_history_button = _button("Note history")
	note_history_button.pressed.connect(_open_note_history)
	note_history_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	post_actions.add_child(note_history_button)
	var note_button := _button("Leave a note")
	note_button.pressed.connect(_open_note)
	note_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	post_actions.add_child(note_button)
	keepsake_button = _button("Leave one acorn")
	keepsake_button.pressed.connect(_leave_visitor_acorn)
	chronicle.add_child(keepsake_button)
	move_acorn_button = _button("Move acorn")
	move_acorn_button.pressed.connect(_toggle_acorn_move_mode)
	chronicle.add_child(move_acorn_button)
	status = _label("", 13, MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 18
	chronicle.add_child(status)
	_build_scrapbook_tab()
	_build_note_dialog()
	_build_note_history()
	_build_settings_dialog()
	_build_dev_tools(hud, left_actions)

func _build_dev_tools(hud: Control, left_actions: HBoxContainer) -> void:
	dev_tools_panel = PanelContainer.new()
	dev_tools_panel.name = "DevToolsPanel"
	dev_tools_panel.size = Vector2(252, 242)
	dev_tools_panel.custom_minimum_size = Vector2(252, 242)
	dev_tools_panel.add_theme_stylebox_override("panel", _box("#26362a", "#465640", 12))
	hud.add_child(dev_tools_panel)
	dev_tools_panel.hide()
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	dev_tools_panel.add_child(content)
	content.add_child(_label("Development tools", 16, GOLD))
	content.add_child(_label("Set current weather", 13, MUTED))
	dev_weather_option = OptionButton.new()
	dev_weather_option.name = "DevWeatherOption"
	dev_weather_option.custom_minimum_size.y = 32
	dev_weather_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dev_weather_option.focus_mode = Control.FOCUS_ALL
	for choice: String in ["Natural weather", "Clear skies", "Soft mist", "Gentle drizzle"]:
		dev_weather_option.add_item(choice)
	dev_weather_option.item_selected.connect(_on_dev_weather_selected)
	content.add_child(dev_weather_option)
	var hint := _label("Manual weather lasts until natural weather is restored.", 12, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)
	content.add_child(_label("Set sun angle for shadow testing", 13, MUTED))
	dev_sun_angle_label = _label("", 13, GOLD)
	content.add_child(dev_sun_angle_label)
	dev_sun_angle_slider = HSlider.new()
	dev_sun_angle_slider.name = "DevSunAngleSlider"
	dev_sun_angle_slider.min_value = -90.0
	dev_sun_angle_slider.max_value = 90.0
	dev_sun_angle_slider.step = 1.0
	dev_sun_angle_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dev_sun_angle_slider.focus_mode = Control.FOCUS_ALL
	dev_sun_angle_slider.tooltip_text = "Set the sun angle in degrees for shadow testing."
	dev_sun_angle_slider.value_changed.connect(_on_dev_sun_angle_changed)
	content.add_child(dev_sun_angle_slider)
	var natural_sun_button := _button("Natural sun")
	natural_sun_button.pressed.connect(_resume_natural_sun_angle)
	content.add_child(natural_sun_button)
	_sync_dev_sun_angle()
	dev_tools_panel.position = left_actions.position + dev_tools_button.position \
		+ Vector2(0, dev_tools_button.size.y + 6)

func _set_dev_tools_visible(is_open: bool) -> void:
	dev_tools_panel.visible = is_open
	dev_tools_button.set_pressed_no_signal(is_open)
	if is_open:
		_set_info_visible(false)
		_set_journal_visible(false)
		_set_resident_visible(false)
		var left_actions := dev_tools_button.get_parent() as HBoxContainer
		dev_tools_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		var panel_position := left_actions.position + dev_tools_button.position \
			+ Vector2(0, dev_tools_button.size.y + 6)
		dev_tools_panel.offset_left = panel_position.x
		dev_tools_panel.offset_top = panel_position.y
		dev_tools_panel.offset_right = panel_position.x + dev_tools_panel.custom_minimum_size.x
		dev_tools_panel.offset_bottom = panel_position.y + dev_tools_panel.custom_minimum_size.y
		dev_weather_option.select(0 if not world.weather_cycle.manual_override else world.weather_cycle.weather_type + 1)
		_sync_dev_sun_angle()
		dev_sun_angle_slider.grab_focus()
	else:
		dev_tools_button.grab_focus()

func _on_dev_weather_selected(index: int) -> void:
	if index == 0:
		world.resume_natural_weather()
	else:
		world.set_manual_weather(index - 1)

func _on_dev_sun_angle_changed(angle_degrees: float) -> void:
	dev_sun_angle_label.text = "Sun angle: %d°" % roundi(angle_degrees)
	world.set_manual_sun_angle(angle_degrees)

func _resume_natural_sun_angle() -> void:
	world.resume_natural_sun_angle()
	_sync_dev_sun_angle()

func _sync_dev_sun_angle() -> void:
	if dev_sun_angle_slider == null:
		return
	var angle := world.manual_sun_angle_degrees if world.manual_sun_angle_active \
		else world.natural_sun_angle_degrees()
	dev_sun_angle_slider.set_value_no_signal(angle)
	dev_sun_angle_label.text = "Sun angle: %d°%s" % [roundi(angle),
		" (manual)" if world.manual_sun_angle_active else " (natural)"]

func _build_resident_ui(hud: Control) -> void:
	portrait_panel = PanelContainer.new()
	portrait_panel.name = "ResidentPortraits"
	hud.add_child(portrait_panel)
	portrait_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	portrait_panel.offset_left = 18
	portrait_panel.offset_right = 498
	portrait_panel.offset_top = -104
	portrait_panel.offset_bottom = -18
	portrait_row = HBoxContainer.new()
	portrait_row.add_theme_constant_override("separation", 6)
	portrait_panel.add_child(portrait_row)
	portrait_empty = _label("Residents are settling in…", 14, MUTED)
	portrait_row.add_child(portrait_empty)

	resident_panel = PanelContainer.new()
	resident_panel.name = "ResidentDetails"
	hud.add_child(resident_panel)
	resident_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	resident_panel.offset_left = -428
	resident_panel.offset_right = -18
	resident_panel.offset_top = 64
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 10)
	resident_panel.add_child(details)
	var title_row := HBoxContainer.new()
	details.add_child(title_row)
	title_row.add_theme_constant_override("separation", 10)
	resident_portrait = TextureRect.new()
	resident_portrait.name = "SelectedResidentPortrait"
	resident_portrait.custom_minimum_size = Vector2(64, 64)
	resident_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	resident_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	resident_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resident_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(resident_portrait)
	resident_name = _label("", 22, CREAM)
	resident_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(resident_name)
	close_resident_button = _button("Close")
	close_resident_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_resident_button.pressed.connect(_close_resident_details)
	title_row.add_child(close_resident_button)

	resident_tabs = TabContainer.new()
	resident_tabs.custom_minimum_size.y = 174
	resident_tabs.add_theme_stylebox_override("panel", _box("#26362a", "#465640", 12))
	var tab_bar := resident_tabs.get_tab_bar()
	tab_bar.focus_mode = Control.FOCUS_ALL
	tab_bar.add_theme_font_size_override("font_size", 13)
	var tab_styles := {
		"unselected": _box("#26352a", "#526248", 10),
		"hovered": _box("#394938", "#a1a976", 10),
		"selected": _box("#536044", "#d6ae70", 10),
		"focus": _box("#00000000", "#f4e8c9", 0),
	}
	tab_styles.unselected.corner_radius_top_left = 8
	tab_styles.unselected.corner_radius_top_right = 8
	tab_styles.unselected.corner_radius_bottom_left = 2
	tab_styles.unselected.corner_radius_bottom_right = 2
	tab_styles.hovered.corner_radius_top_left = 8
	tab_styles.hovered.corner_radius_top_right = 8
	tab_styles.hovered.corner_radius_bottom_left = 2
	tab_styles.hovered.corner_radius_bottom_right = 2
	tab_styles.selected.corner_radius_top_left = 10
	tab_styles.selected.corner_radius_top_right = 10
	tab_styles.selected.corner_radius_bottom_left = 2
	tab_styles.selected.corner_radius_bottom_right = 2
	tab_styles.selected.bg_color = Color("#536044")
	tab_styles.selected.border_color = GOLD
	tab_styles.selected.set_border_width_all(1)
	tab_styles.selected.border_width_bottom = 3
	tab_styles.focus.set_border_width_all(2)
	tab_styles.focus.set_corner_radius_all(6)
	for style: StyleBoxFlat in tab_styles.values():
		style.content_margin_left = 4
		style.content_margin_right = 4
	for control in [resident_tabs, tab_bar]:
		for state: String in tab_styles:
			control.add_theme_stylebox_override("tab_" + state, tab_styles[state])
		control.add_theme_color_override("font_unselected_color", MUTED)
		control.add_theme_color_override("font_hovered_color", CREAM)
		control.add_theme_color_override("font_selected_color", CREAM)
	details.add_child(resident_tabs)

	var stats := VBoxContainer.new()
	stats.name = "Stats"
	stats.add_theme_constant_override("separation", 5)
	resident_tabs.add_child(stats)
	activity = _label("", 15, GOLD)
	activity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_child(activity)
	mood = _label("", 14, MUTED)
	stats.add_child(mood)
	hunger_label = _label("", 14, MUTED)
	stats.add_child(hunger_label)
	hunger_bar = ProgressBar.new()
	hunger_bar.show_percentage = false
	hunger_bar.custom_minimum_size.y = 12
	stats.add_child(hunger_bar)
	var attribute_page := ScrollContainer.new()
	attribute_page.name = "Attributes"
	attribute_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	attribute_page.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	attribute_page.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	attribute_page.get_v_scroll_bar().gui_input.connect(_scroll_history.bind(attribute_page.get_v_scroll_bar()))
	resident_tabs.add_child(attribute_page)
	var attribute_content := VBoxContainer.new()
	attribute_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attribute_content.add_theme_constant_override("separation", 5)
	attribute_page.add_child(attribute_content)
	var attributes := _resident_attribute_grid(attribute_content)
	for label in ["Species", "Nocturnal", "Movement speed", "Abilities"]:
		_add_resident_attribute(attributes, label)
	attribute_content.add_child(HSeparator.new())
	attribute_content.add_child(_label("Personality · 1 low, 5 high", 14, GOLD))
	var personality := _resident_attribute_grid(attribute_content)
	for trait_name in GladeResident.PROFILE_TRAITS:
		_add_resident_attribute(personality, trait_name)

	thought_scroll = ScrollContainer.new()
	thought_scroll.name = "Thoughts"
	thought_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thought_scroll.custom_minimum_size = Vector2(300, 174)
	thought_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	thought_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	var thought_bar := thought_scroll.get_v_scroll_bar()
	thought_bar.gui_input.connect(_scroll_history.bind(thought_bar))
	resident_tabs.add_child(thought_scroll)
	thought_content = VBoxContainer.new()
	thought_content.name = "ThoughtContent"
	thought_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thought_content.custom_minimum_size.x = 300
	thought_content.add_theme_constant_override("separation", 8)
	thought_scroll.add_child(thought_content)
	thought = _label("", 18, CREAM)
	thought.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thought.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thought.custom_minimum_size.x = 280
	thought_content.add_child(thought)
	thought_history_label = _label("No earlier thoughts yet.", 14, MUTED)
	thought_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thought_history_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thought_history_label.custom_minimum_size.x = 280
	thought_content.add_child(thought_history_label)

	var memories := ScrollContainer.new()
	memories.name = "Journal"
	memories.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	resident_tabs.add_child(memories)
	var memory_content := VBoxContainer.new()
	memory_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	memory_content.add_theme_constant_override("separation", 5)
	memories.add_child(memory_content)
	memory_content.add_child(_label("Recent memories", 15, GOLD))
	memory_text = _label("", 14, MUTED)
	memory_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	memory_content.add_child(memory_text)
	memory_content.add_child(HSeparator.new())
	memory_content.add_child(_label("Topics to share at the stump", 15, GOLD))
	conversation_topic_hint = _label("Meet someone at the stump to choose a topic.", 13, MUTED)
	conversation_topic_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	memory_content.add_child(conversation_topic_hint)
	conversation_topic_list = VBoxContainer.new()
	conversation_topic_list.add_theme_constant_override("separation", 4)
	memory_content.add_child(conversation_topic_list)

	var inventory := VBoxContainer.new()
	inventory.name = "Inventory"
	resident_tabs.add_child(inventory)
	inventory_item = _label("Nothing carried.", 15, MUTED)
	inventory.add_child(inventory_item)

	schedule_scroll = ScrollContainer.new()
	schedule_scroll.name = "Schedule"
	schedule_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	schedule_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	resident_tabs.add_child(schedule_scroll)
	var schedule_content := VBoxContainer.new()
	schedule_content.name = "ScheduleContent"
	schedule_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	schedule_content.add_theme_constant_override("separation", 8)
	schedule_scroll.add_child(schedule_content)
	schedule_content.add_child(_label("Typical offline rhythm", 15, GOLD))
	schedule_hint = _label("", 16, CREAM)
	schedule_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	schedule_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	schedule_content.add_child(schedule_hint)
	schedule_caveat = _label("Needs, weather, routes, and suggestions can change this plan.", 13, MUTED)
	schedule_caveat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	schedule_caveat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	schedule_content.add_child(schedule_caveat)

	var map_actions := HBoxContainer.new()
	details.add_child(map_actions)
	show_on_map_button = _button("Show on map")
	show_on_map_button.pressed.connect(_show_selected_on_map)
	show_on_map_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_actions.add_child(show_on_map_button)
	follow_button = _button("Follow")
	follow_button.pressed.connect(_follow_selected)
	follow_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_actions.add_child(follow_button)
	resident_panel.hide()

func _resident_attribute_grid(parent: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 3)
	parent.add_child(grid)
	return grid

func _add_resident_attribute(grid: GridContainer, label: String) -> void:
	var key := _label(label, 14, MUTED)
	key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grid.add_child(key)
	var value := _label("", 14, CREAM)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grid.add_child(value)
	resident_attributes[label] = value

func _set_info_visible(is_open: bool) -> void:
	info_panel.visible = is_open
	info_button.set_pressed_no_signal(is_open)
	if is_open:
		_set_journal_visible(false)
		_set_resident_visible(false)
		center_button.grab_focus()

func _set_journal_visible(is_open: bool) -> void:
	if not is_open:
		moving_visitor_acorn = false
		if is_instance_valid(move_acorn_button):
			move_acorn_button.text = "Move acorn"
	journal_panel.visible = is_open
	journal_button.set_pressed_no_signal(is_open)
	if is_open:
		_set_info_visible(false)
		_set_resident_visible(false)
		journal_tabs.get_tab_bar().grab_focus()

func _build_scrapbook_tab() -> void:
	var scrapbook := VBoxContainer.new()
	scrapbook.name = "Scrapbook"
	scrapbook.add_theme_constant_override("separation", 4)
	journal_tabs.add_child(scrapbook)
	var introduction := _label("Places and moments remembered", 13, MUTED)
	introduction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scrapbook.add_child(introduction)
	var filters := VBoxContainer.new()
	filters.add_theme_constant_override("separation", 3)
	scrapbook.add_child(filters)
	scrapbook_region_filter = OptionButton.new()
	scrapbook_region_filter.name = "ScrapbookRegionFilter"
	scrapbook_region_filter.custom_minimum_size.y = 28
	scrapbook_region_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrapbook_region_filter.add_item("All regions")
	scrapbook_region_filter.set_item_metadata(0, "")
	scrapbook_region_filter.item_selected.connect(_on_scrapbook_filter_selected)
	filters.add_child(scrapbook_region_filter)
	scrapbook_category_filter = OptionButton.new()
	scrapbook_category_filter.name = "ScrapbookCategoryFilter"
	scrapbook_category_filter.custom_minimum_size.y = 28
	scrapbook_category_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for category: String in ["All categories", "Places", "Resident events", "Visitor moments", "World moments"]:
		scrapbook_category_filter.add_item(category)
		scrapbook_category_filter.set_item_metadata(scrapbook_category_filter.item_count - 1, category)
	scrapbook_category_filter.item_selected.connect(_on_scrapbook_filter_selected)
	var category_row := HBoxContainer.new()
	category_row.add_theme_constant_override("separation", 6)
	filters.add_child(category_row)
	scrapbook_reset_filters = _button("Reset")
	scrapbook_reset_filters.custom_minimum_size.y = 28
	scrapbook_reset_filters.tooltip_text = "Reset both Scrapbook filters (Esc)"
	scrapbook_reset_filters.pressed.connect(_reset_scrapbook_filters)
	category_row.add_child(scrapbook_category_filter)
	category_row.add_child(scrapbook_reset_filters)
	scrapbook_scroll = ScrollContainer.new()
	scrapbook_scroll.name = "ScrapbookEntries"
	scrapbook_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scrapbook_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	scrapbook_scroll.get_v_scroll_bar().gui_input.connect(
		_scroll_history.bind(scrapbook_scroll.get_v_scroll_bar()))
	scrapbook_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scrapbook.add_child(scrapbook_scroll)
	var entries := VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entries.add_theme_constant_override("separation", 7)
	scrapbook_scroll.add_child(entries)
	scrapbook_empty = _label("The grove is still keeping its secrets.", 15, MUTED)
	scrapbook_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	entries.add_child(scrapbook_empty)
	scrapbook_list = VBoxContainer.new()
	scrapbook_list.add_theme_constant_override("separation", 7)
	entries.add_child(scrapbook_list)
	_refresh_scrapbook()

func _refresh_scrapbook() -> void:
	if not is_instance_valid(scrapbook_list):
		return
	if is_instance_valid(minimap):
		minimap.sightings = world.region_sightings
	var rows := _history_atlas_rows()
	_populate_scrapbook_regions(rows)
	var selected_region := _selected_scrapbook_region()
	var selected_category := _selected_scrapbook_category()
	var stamp := JSON.stringify([world.region_sightings, world.world_history_ledger.records,
		selected_region, selected_category])
	if stamp == last_scrapbook_render:
		return
	last_scrapbook_render = stamp
	for child in scrapbook_list.get_children():
		scrapbook_list.remove_child(child)
		child.queue_free()
	scrapbook_entry_buttons.clear()
	scrapbook_focus_buttons.clear()
	var visible_rows: Array[Dictionary] = []
	for row: Dictionary in rows:
		if not selected_region.is_empty() and str(row.get("region", "")) != selected_region:
			continue
		if not selected_category.is_empty() and str(row.get("category", "")) != selected_category:
			continue
		visible_rows.append(row)
	scrapbook_empty.visible = visible_rows.is_empty()
	scrapbook_empty.text = "The grove is still keeping its secrets." if rows.is_empty() \
		else "No scrapbook entries match these filters."
	for row: Dictionary in visible_rows:
		var card := Button.new()
		card.name = "ScrapbookEntry_%d" % scrapbook_focus_buttons.size()
		card.focus_mode = Control.FOCUS_ALL
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 76
		card.clip_contents = true
		card.add_theme_stylebox_override("normal", _box("#29382d", "#42513c", 8))
		card.add_theme_stylebox_override("hover", _box("#354638", "#9b9f70", 8))
		card.add_theme_stylebox_override("pressed", _box("#26352a", "#d6ae70", 8))
		card.add_theme_stylebox_override("focus", _box("#00000000", "#f4e8c9", 8))
		card.tooltip_text = "%s · %s · %s" % [str(row.title), str(row.date_label), str(row.source_label)]
		if row.type == "region_sighting":
			var sighting: Dictionary = row.data
			card.pressed.connect(_show_sighting_on_map.bind(sighting.duplicate(true)))
			scrapbook_entry_buttons.append(card)
		scrapbook_focus_buttons.append(card)
		scrapbook_list.add_child(card)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 0)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 10
		content.offset_top = 2
		content.offset_right = -10
		content.offset_bottom = -2
		card.add_child(content)
		var title := _label(str(row.title), 16, CREAM)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(title)
		content.add_child(_label(str(row.date_label), 13, MUTED))
		content.add_child(_label(str(row.source_label), 12, MUTED))
		content.add_child(_label(str(row.detail_label), 11, MUTED))
	for index in scrapbook_focus_buttons.size():
		var button := scrapbook_focus_buttons[index]
		var previous_index := posmod(index - 1, scrapbook_focus_buttons.size())
		var next_index := posmod(index + 1, scrapbook_focus_buttons.size())
		button.focus_neighbor_top = button.get_path_to(scrapbook_focus_buttons[previous_index])
		button.focus_neighbor_bottom = button.get_path_to(scrapbook_focus_buttons[next_index])

func _history_atlas_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for value: Variant in world.region_sightings.values():
		if value is Dictionary:
			var sighting: Dictionary = value
			rows.append({"type": "region_sighting", "day": int(sighting.get("day", 0)),
				"sort_key": "sighting:%s" % str(sighting.get("region", "")),
				"region": str(sighting.get("region", "")), "category": "Places",
				"title": str(sighting.get("region", "")),
				"date_label": "First sighting · Day %d" % (int(sighting.get("day", 0)) + 1),
				"source_label": "Source · Saved camera point",
				"detail_label": "Chronology · First recorded discovery",
				"data": sighting})
	for record: Dictionary in world.world_history_ledger.records:
		var kind := str(record.get("kind", ""))
		var day := int(record.get("day", 0))
		var region := str(record.get("region", ""))
		var title := _history_record_title(kind, record)
		if title.is_empty():
			continue
		var source := _history_record_source(kind, record)
		if not region.is_empty():
			source += " · " + region
		rows.append({"type": "history", "day": day,
			"sort_key": "history:%s" % str(record.get("key", "")),
			"region": region, "category": _history_record_category(kind),
			"title": title, "date_label": "Glade day %d" % (day + 1),
			"source_label": "Source · " + source,
			"detail_label": _history_record_detail(kind, record), "data": record})
	rows.sort_custom(_atlas_row_newest_first)
	return rows

func _history_record_category(kind: String) -> String:
	if kind in ["visitor_note_submission", "visitor_acorn_placed", "visitor_acorn_moved"]:
		return "Visitor moments"
	if kind in ["rain_memory", "shared_path_stage", "shared_path_completion", "resident_milestone",
			"garden_harvest", "stump_meeting", "flower_stewardship_stage"]:
		return "Resident events"
	return "World moments"

func _populate_scrapbook_regions(rows: Array[Dictionary]) -> void:
	if scrapbook_region_filter == null or scrapbook_filter_refreshing:
		return
	var region_names: Array[String] = [""]
	for row: Dictionary in rows:
		var region := str(row.get("region", ""))
		if not region.is_empty() and not region_names.has(region):
			region_names.append(region)
	region_names = region_names.slice(1)
	region_names.sort()
	var current := _selected_scrapbook_region()
	var desired: Array[String] = [""]
	desired.append_array(region_names)
	var existing: Array[String] = []
	for index in scrapbook_region_filter.item_count:
		existing.append(str(scrapbook_region_filter.get_item_metadata(index)))
	if existing == desired:
		return
	scrapbook_filter_refreshing = true
	scrapbook_region_filter.clear()
	for region: String in desired:
		scrapbook_region_filter.add_item("All regions" if region.is_empty() else region)
		scrapbook_region_filter.set_item_metadata(scrapbook_region_filter.item_count - 1, region)
	var selected_index := desired.find(current)
	scrapbook_region_filter.select(maxi(selected_index, 0))
	scrapbook_filter_refreshing = false

func _selected_scrapbook_region() -> String:
	if scrapbook_region_filter == null or scrapbook_region_filter.selected < 0:
		return ""
	return str(scrapbook_region_filter.get_item_metadata(scrapbook_region_filter.selected))

func _selected_scrapbook_category() -> String:
	if scrapbook_category_filter == null or scrapbook_category_filter.selected <= 0:
		return ""
	return str(scrapbook_category_filter.get_item_metadata(scrapbook_category_filter.selected))

func _on_scrapbook_filter_selected(_index: int) -> void:
	if not scrapbook_filter_refreshing:
		last_scrapbook_render = ""
		_refresh_scrapbook()

func _reset_scrapbook_filters() -> void:
	if scrapbook_region_filter == null or scrapbook_category_filter == null:
		return
	scrapbook_filter_refreshing = true
	scrapbook_region_filter.select(0)
	scrapbook_category_filter.select(0)
	scrapbook_filter_refreshing = false
	last_scrapbook_render = ""
	_refresh_scrapbook()

func _scrapbook_filters_active() -> bool:
	return not _selected_scrapbook_region().is_empty() or not _selected_scrapbook_category().is_empty()

func _history_record_title(kind: String, record: Dictionary) -> String:
	match kind:
		"rain_memory": return "Residents remembered gentle rain"
		"shared_path_stage": return "Shared Path Project · stage %d" % int(record.get("value", -1))
		"shared_path_completion": return "Shared Path Project completed"
		"flower_stewardship_stage": return "Flower Opening stewardship · stage %d" % int(record.get("value", -1))
		"resident_milestone": return "A resident reached a milestone"
		"garden_harvest": return "A garden crop was harvested"
		"stump_meeting": return "Residents met at the stump"
		"seasonal_change": return "The season changed"
		"visitor_note_submission": return "A note was left at the letter post"
		"visitor_acorn_placed": return "An acorn was left by the visitor"
		"visitor_acorn_moved": return "The visitor moved the acorn"
	return ""

func _history_record_source(kind: String, record: Dictionary) -> String:
	if kind == "visitor_note_submission":
		return "Visitor · Letter post"
	if kind in ["visitor_acorn_placed", "visitor_acorn_moved"]:
		return "Visitor · Acorn keepsake"
	var labels: PackedStringArray = []
	for resident_id: Variant in record.get("resident_ids", []):
		if not resident_id is String:
			continue
		for actor: GladeResident in world.cast:
			if actor.id == resident_id:
				labels.append(actor.label)
				break
	if not labels.is_empty():
		return ", ".join(labels)
	return "Grove record"

func _history_record_detail(kind: String, record: Dictionary) -> String:
	match kind:
		"shared_path_stage", "shared_path_completion":
			return "Project stage %d · Recorded once for this milestone" % int(record.get("value", -1))
		"flower_stewardship_stage":
			return "Stewardship stage %d · Saved world milestone" % int(record.get("value", -1))
		"visitor_note_submission":
			return "Submission metadata only · Letter text stays private"
		"visitor_acorn_placed":
			return "World-history detail · Placement recorded"
		"visitor_acorn_moved":
			return "World-history detail · Move destination saved"
		"stump_meeting":
			return "Resident meeting recorded"
		"seasonal_change":
			return "Season transition recorded"
		"garden_harvest":
			return "Harvest recorded from the garden"
		"resident_milestone":
			return "Resident milestone recorded"
		"rain_memory":
			return "Weather memory recorded"
	return "Permanent world-history entry"

func _atlas_row_newest_first(first: Dictionary, second: Dictionary) -> bool:
	var first_day := int(first.get("day", 0))
	var second_day := int(second.get("day", 0))
	if first_day != second_day:
		return first_day > second_day
	return str(first.get("sort_key", "")) < str(second.get("sort_key", ""))

func _show_sighting_on_map(sighting: Dictionary) -> void:
	var raw_x: Variant = sighting.get("x", null)
	var raw_y: Variant = sighting.get("y", null)
	if not (raw_x is int or raw_x is float) or not (raw_y is int or raw_y is float):
		return
	var point := Vector2(float(raw_x), float(raw_y))
	var bounds := GladeWorld.GLADE_TERRAIN.WORLD_BOUNDS
	if point.x < bounds.position.x or point.x > bounds.end.x \
		or point.y < bounds.position.y or point.y > bounds.end.y:
		return
	suppress_sighting_record = true
	camera.focus_on(point)
	suppress_sighting_record = false

func _sighting_newest_first(a: Dictionary, b: Dictionary) -> bool:
	var day_a := int(a.get("day", 0))
	var day_b := int(b.get("day", 0))
	if day_a != day_b:
		return day_a > day_b
	return str(a.get("region", "")) < str(b.get("region", ""))

func _set_resident_visible(is_open: bool) -> void:
	resident_panel.visible = is_open
	for index in portrait_buttons.size():
		portrait_buttons[index].set_pressed_no_signal(is_open and index == selected)
	if is_open:
		_set_info_visible(false)
		_set_journal_visible(false)
		resident_tabs.get_tab_bar().grab_focus()

func _close_resident_details() -> void:
	_set_resident_visible(false)
	portrait_buttons[selected].grab_focus()

func _show_selected_on_map() -> void:
	camera.focus_on(world.cast[selected].position)
	_set_resident_visible(false)
	map_surface.grab_focus()

func _follow_selected() -> void:
	camera.follow_resident(world.cast[selected])
	_set_resident_visible(false)
	map_surface.grab_focus()

func _on_follow_changed(resident: GladeResident) -> void:
	if resident != null:
		stop_follow_button.text = "Stop following %s" % resident.label
		stop_follow_button.show()
	else:
		var had_focus := stop_follow_button.has_focus()
		stop_follow_button.hide()
		if had_focus:
			map_surface.grab_focus()

func _input(event: InputEvent) -> void:
	if not camera.observing:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if observation_button.get_global_rect().has_point((event as InputEventMouseButton).position):
			return
		camera.stop_observing()
	elif event is InputEventKey and (event as InputEventKey).pressed \
		and (event as InputEventKey).keycode != KEY_O:
		camera.stop_observing()

func _unhandled_key_input(event: InputEvent) -> void:
	if dev_tools_panel.visible and event.is_action_pressed("ui_cancel"):
		_set_dev_tools_visible(false)
	elif event.is_action_pressed("ui_cancel") and journal_panel.visible \
			and journal_tabs.current_tab == 1 and _scrapbook_filters_active():
		_reset_scrapbook_filters()
		scrapbook_reset_filters.grab_focus()
	elif moving_visitor_acorn and event.is_action_pressed("ui_cancel"):
		moving_visitor_acorn = false
		_refresh()
		status.text = "Acorn move canceled."
	elif event is InputEventKey and event.pressed and not event.echo and _is_resident_shortcut(event.keycode):
		if _text_input_has_focus() or event.keycode - KEY_1 >= world.cast.size():
			return
		var resident_index: int = event.keycode - KEY_1
		camera.focus_on(world.cast[resident_index].position)
		_open_resident(resident_index)
	elif event is InputEventKey and event.keycode == KEY_F11 and event.pressed and not event.echo:
		_toggle_fullscreen()
	elif event is InputEventKey and event.keycode == KEY_P and event.pressed and not event.echo:
		_toggle_pause()
	elif event is InputEventKey and event.keycode == KEY_O and event.pressed and not event.echo:
		if _text_input_has_focus():
			return
		_toggle_observation()
	elif event.is_action_pressed("ui_cancel") and (resident_panel.visible or journal_panel.visible or info_panel.visible):
		if resident_panel.visible:
			_close_resident_details()
		elif journal_panel.visible:
			_set_journal_visible(false)
			journal_button.grab_focus()
		else:
			_set_info_visible(false)
			info_button.grab_focus()
	else:
		return
	get_viewport().set_input_as_handled()

func _is_resident_shortcut(keycode: int) -> bool:
	return keycode >= KEY_1 and keycode <= KEY_3

func _text_input_has_focus() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return note_dialog.visible or settings_dialog.visible \
		or focused is LineEdit or focused is TextEdit or focused is CodeEdit

func _toggle_pause() -> void:
	camera.stop_observing()
	is_paused = not is_paused
	world.process_mode = Node.PROCESS_MODE_DISABLED if is_paused else Node.PROCESS_MODE_INHERIT
	thought_timer.stop()
	pause_button.text = "Resume" if is_paused else "Pause"
	if not is_paused:
		_reset_thought_timer()
	_refresh()

func _toggle_observation() -> void:
	if camera.observing:
		camera.stop_observing()
	else:
		camera.start_observing()

func _on_observation_changed(enabled: bool) -> void:
	if not is_instance_valid(observation_button):
		return
	observation_button.text = "Exit observation (O)" if enabled else "Observe (O)"
	var passive_controls: Array[Control] = [info_panel, minimap, portrait_panel, resident_panel, journal_panel]
	if enabled:
		observation_hud_colors.clear()
		for control: Control in passive_controls:
			if is_instance_valid(control):
				observation_hud_colors[control] = control.modulate
				control.modulate = Color(1.0, 1.0, 1.0, 0.48)
	else:
		for control: Control in observation_hud_colors:
			if is_instance_valid(control):
				control.modulate = observation_hud_colors[control]
		observation_hud_colors.clear()

func _toggle_fullscreen() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	_update_fullscreen_label()

func _update_fullscreen_label() -> void:
	fullscreen_button.text = "Exit fullscreen (F11)" if get_window().mode == Window.MODE_FULLSCREEN else "Fullscreen (F11)"

func _pick_map_point(point: Vector2) -> void:
	if moving_visitor_acorn:
		if world.move_visitor_acorn(point):
			moving_visitor_acorn = false
			_refresh()
			status.text = "Acorn moved to a nearby clear spot."
		else:
			status.text = "Choose a clear spot near the letter post. Drag to pan."
		return
	for i in range(world.cast.size()):
		var resident := world.cast[i]
		if Rect2(resident.position + resident.offset + Vector2(-13, -16), Vector2(26, 30)).has_point(point):
			_open_resident(i)
			return
	if point.distance_to(Vector2(175, 211)) < 12:
		_open_note_history()

func _leave_visitor_acorn() -> void:
	if world.leave_visitor_acorn():
		status.text = "Your acorn is waiting beside the letter post."
	elif world.has_visitor_acorn:
		status.text = "You already left an acorn at the letter post."
	else:
		status.text = "The acorn could not be saved."

func _toggle_acorn_move_mode() -> void:
	if not world.has_visitor_acorn:
		return
	moving_visitor_acorn = not moving_visitor_acorn
	map_surface.grab_focus()
	_refresh()
	if not moving_visitor_acorn:
		status.text = "Acorn move canceled."


func _select(index: int) -> void:
	if selected != index:
		thought_scroll.scroll_vertical = 0
	selected = index
	_refresh()

func _open_resident(index: int) -> void:
	_select(index)
	_set_resident_visible(true)

func _on_portrait_gui_input(event: InputEvent, index: int) -> void:
	if event is not InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or not mouse_event.double_click \
		or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	_select(index)
	_follow_selected()
	portrait_buttons[index].accept_event()

func _refresh_portraits() -> void:
	portrait_empty.visible = world.cast.is_empty()
	if portrait_buttons.size() < world.cast.size():
		for index in range(portrait_buttons.size(), world.cast.size()):
			var button := _button("")
			button.toggle_mode = true
			button.expand_icon = true
			button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.add_theme_constant_override("icon_max_width", 44)
			button.add_theme_constant_override("h_separation", 2)
			button.add_theme_font_size_override("font_size", 14)
			button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.pressed.connect(_open_resident.bind(index))
			button.gui_input.connect(_on_portrait_gui_input.bind(index))
			portrait_row.add_child(button)
			portrait_buttons.append(button)
		portrait_panel.offset_right = portrait_panel.offset_left + maxf(480.0, 112.0 * portrait_buttons.size())
	for index in portrait_buttons.size():
		var button := portrait_buttons[index]
		button.visible = index < world.cast.size()
		if button.visible:
			var resident := world.cast[index]
			button.text = resident.label
			button.icon = resident.portrait_texture()
			button.set_pressed_no_signal(resident_panel.visible and index == selected)

func _refresh_resources() -> void:
	resource_counts.text = "Berries: %d  ·  Clover: %d" % [int(world.foods.berries), int(world.foods.clover)]
	resource_crop.text = "Carrots: %d/%d ready · %d/%d grown" % [world.garden_ready_count(),
		GladeWorld.GARDEN_PLOT_COUNT, world.garden_growth_total(),
		GladeWorld.GARDEN_PLOT_COUNT * GladeWorld.CARROT_TENDINGS]

func _hunger_cue(hunger: float) -> String:
	if hunger >= 65.0:
		return "Very hungry"
	if hunger >= 45.0:
		return "Hungry"
	if hunger >= 25.0:
		return "Peckish"
	return "Satisfied"

func _refresh_sleep_cues() -> void:
	for resident: GladeResident in world.cast:
		var cue := resident.get_node_or_null("SleepCue") as GladeSleepCue
		if cue == null:
			cue = GladeSleepCue.new()
			cue.name = "SleepCue"
			resident.add_child(cue)
		cue.visible = resident.trail.is_empty() and resident.intent in [
			"rest", "den", "marsh_rest", "pond_rest", "sleep", "sleeping"]

func _refresh() -> void:
	_refresh_scrapbook()
	_refresh_portraits()
	_refresh_sleep_cues()
	_refresh_resources()
	if world.cast.is_empty():
		_set_resident_visible(false)
		return
	var resident := world.cast[selected]
	resident_name.text = resident.label
	resident_portrait.texture = resident.portrait_texture()
	resident_attributes["Species"].text = resident.species.capitalize()
	resident_attributes["Nocturnal"].text = "Yes" if bool(resident.get_meta("nocturnal_schedule", false)) else "No"
	resident_attributes["Movement speed"].text = "Up to %.0f px/s" % resident.movement_speed()
	resident_attributes["Abilities"].text = resident.profile_abilities()
	for trait_name in GladeResident.PROFILE_TRAITS:
		resident_attributes[trait_name].text = "%d / 5" % resident.profile_rating(trait_name)
	activity.text = world.activity(resident)
	schedule_hint.text = world.typical_schedule_hint(resident)
	mood.text = "Mood: %s" % resident.mood_cue()
	hunger_label.text = "Hunger: %s" % _hunger_cue(resident.hunger)
	hunger_bar.value = resident.hunger
	var carried_items: Array[String] = []
	if resident.id == "himp" and world.has_pocket_berry:
		carried_items.append("Packed berry   ×1")
	if resident.id == "pip" and world.has_pocket_clover_sprig:
		carried_items.append("Clover sprig   ×1")
	inventory_item.text = "\n".join(carried_items) if not carried_items.is_empty() else "Nothing carried."
	var current_thought := "“%s”" % resident.thought if not resident.thought.is_empty() else "No model thought yet."
	if thought.text != current_thought:
		thought.text = current_thought
		thought_scroll.scroll_vertical = 0
	var older_thoughts: Array[String] = resident.thought_history.slice(1)
	thought_history_label.text = "Recent thoughts\n" + "\n".join(older_thoughts) if not older_thoughts.is_empty() else "No earlier thoughts yet."
	var thought_height := thought.get_combined_minimum_size().y
	thought.custom_minimum_size.y = thought_height
	var history_height := thought_history_label.get_combined_minimum_size().y
	thought_history_label.custom_minimum_size.y = history_height
	thought_history_label.position.y = thought_height + 8
	thought_content.custom_minimum_size.y = thought_height + history_height + 8
	var memories := world.recent_memories(resident)
	memory_text.text = "No memories yet." if memories.is_empty() else "\n".join(memories)
	_refresh_conversation_topics()
	clock.text = "Day %d  ·  %s" % [_glade_day(world.minute), world.clock_text()]
	var forecast := WEATHER_CYCLE.forecast_for_minute(world.minute)
	if world.weather_cycle.manual_override:
		weather_forecast.text = "Current weather: %s (manual).\n%s" % [
			WEATHER_CYCLE.weather_name(world.weather_cycle.weather_type), forecast]
	else:
		weather_forecast.text = forecast
	dev_weather_option.select(0 if not world.weather_cycle.manual_override else world.weather_cycle.weather_type + 1)
	_sync_dev_sun_angle()
	visits.text = "Visit %d  ·  The Wild Deep" % world.visits
	status.text = "Click a clear nearby tile to move the acorn. Drag to pan; Esc cancels." \
		if moving_visitor_acorn else ("Paused · Simulation and new thoughts are stopped" if is_paused \
		else (brain_status if world.save_ok else "The world could not be saved"))
	keepsake_button.text = "Acorn placed" if world.has_visitor_acorn else "Leave one acorn"
	keepsake_button.disabled = world.has_visitor_acorn
	move_acorn_button.visible = world.has_visitor_acorn
	move_acorn_button.text = "Cancel move" if moving_visitor_acorn else "Move acorn"
	if not world.notes.is_empty():
		var latest: Dictionary = world.notes.back()
		recent.text = "%s · %s" % ["Read by Himp" if latest.read else "At the letter post", latest.text]
	var event_stamp := JSON.stringify(world.events)
	if last_render == event_stamp:
		return
	last_render = event_stamp
	if note_history.visible:
		_refresh_note_history()
	for child in log_list.get_children():
		log_list.remove_child(child)
		child.queue_free()
	var previous_day := -1
	for entry: Dictionary in world.events:
		var day := _glade_day(int(entry.minute))
		if day != previous_day:
			log_list.add_child(_label("Day %d" % day, 14, GOLD))
			previous_day = day
		var text := _label("%s  %s" % [world.clock_text(int(entry.minute)), entry.text], 14, MUTED)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		log_list.add_child(text)

func _refresh_conversation_topics() -> void:
	if conversation_topic_list == null:
		return
	for button: Button in conversation_topic_buttons:
		button.queue_free()
	conversation_topic_buttons.clear()
	var available := 0
	var selected_resident: GladeResident = world.cast[selected] if selected >= 0 and selected < world.cast.size() else null
	if selected_resident != null and _at_conversation_stump(selected_resident):
		for topic: Dictionary in world.conversation_topic_candidates():
			var first_id := str(topic.get("resident_id", ""))
			var kind := str(topic.get("kind", ""))
			var companion_id := ""
			if kind == "shared_rain":
				var source_id := str(topic.get("shared_by", ""))
				companion_id = str(topic.get("resident_id", "")) if selected_resident.id == source_id else source_id
			elif kind == "resident_action":
				if selected_resident.id == first_id:
					continue
				companion_id = first_id
			if companion_id.is_empty():
				continue
			var companion := _conversation_resident_at_stump(companion_id)
			if companion == null or not world._conversation_topic_supports_pair(topic, selected_resident.id, companion_id):
				continue
			if _topic_choice_exists(selected_resident.id, companion_id, str(topic.get("topic_id", ""))):
				continue
			var button := _button(_conversation_topic_label(topic, companion))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.pressed.connect(_choose_conversation_topic.bind(selected_resident.id,
				companion_id, str(topic.get("topic_id", "")), companion.label))
			conversation_topic_list.add_child(button)
			conversation_topic_buttons.append(button)
			available += 1
	conversation_topic_hint.text = "Choose a topic to share." if available > 0 \
		else "Meet someone at the stump to choose a topic."

func _at_conversation_stump(actor: GladeResident) -> bool:
	return actor.intent == "social" and actor.trail.is_empty() \
		and actor.spot.distance_to(GladeWorld.LANDMARKS.stump) <= 20.0

func _conversation_resident_at_stump(resident_id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == resident_id and not actor is GladeWorld.POND_FISH and _at_conversation_stump(actor):
			return actor
	return null

func _topic_choice_exists(first_id: String, second_id: String, topic_id: String) -> bool:
	var pair: Array[String] = [first_id, second_id]
	pair.sort()
	var today := int(world.minute / GladeWorld.DAY)
	for choice: Dictionary in world.chosen_conversation_topics:
		if int(choice.get("day", -1)) == today and choice.get("pair", []) == pair \
				and str(choice.get("topic_id", "")) == topic_id:
			return true
	return false

func _conversation_topic_label(topic: Dictionary, companion: GladeResident) -> String:
	if str(topic.get("kind", "")) == "shared_rain":
		return "Talk about rain in %s with %s" % [str(topic.get("region", "the glade")), companion.label]
	var activity_name: String = {
		"forage": "foraging", "graze": "grazing clover", "forage_insects": "catching insects",
		"garden": "tending the garden", "harvest": "harvesting a crop", "den": "making a den",
		"nest": "building a nest",
	}.get(str(topic.get("action", "")), "a recent activity")
	return "Talk about %s" % activity_name

func _choose_conversation_topic(first_id: String, second_id: String, topic_id: String, companion_label: String) -> void:
	if world.select_conversation_topic(first_id, second_id, topic_id):
		conversation_topic_hint.text = "You chose a topic to share with %s." % companion_label
	else:
		_refresh_conversation_topics()
		conversation_topic_hint.text = "That topic is no longer available."

func _scroll_history(event: InputEvent, scrollbar: VScrollBar) -> void:
	if event.is_action_pressed("ui_down", true):
		scrollbar.value += 40
	elif event.is_action_pressed("ui_up", true):
		scrollbar.value -= 40
	else:
		return
	scrollbar.accept_event()

func _glade_day(minute: int) -> int:
	return 1 + floori(float(minute) / GladeWorld.DAY)

func _build_note_history() -> void:
	note_history = AcceptDialog.new()
	note_history.title = "The letter post"
	note_history.ok_button_text = "Close"
	note_history.add_theme_stylebox_override("panel", _box("#202d25", "#3c4c38", 14))
	add_child(note_history)
	var write_button := note_history.add_button("Leave a note", true)
	write_button.pressed.connect(_write_from_history)

	note_history_scroll = ScrollContainer.new()
	note_history_scroll.custom_minimum_size = Vector2(480, 320)
	note_history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var scrollbar := note_history_scroll.get_v_scroll_bar()
	scrollbar.focus_mode = Control.FOCUS_ALL
	scrollbar.gui_input.connect(_scroll_history.bind(scrollbar))
	note_history.add_child(note_history_scroll)
	note_history_list = VBoxContainer.new()
	note_history_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_history_list.add_theme_constant_override("separation", 12)
	note_history_scroll.add_child(note_history_list)

func _open_note_history() -> void:
	_refresh_note_history()
	note_history.popup_centered()
	note_history_scroll.scroll_vertical = 0

func _write_from_history() -> void:
	note_history.hide()
	_open_note()

func _refresh_note_history() -> void:
	var stamp := JSON.stringify(world.notes)
	if stamp == note_history_stamp:
		return
	note_history_stamp = stamp
	for entry in note_history_list.get_children():
		note_history_list.remove_child(entry)
		entry.queue_free()
	if world.notes.is_empty():
		note_history_list.add_child(_label("No notes have been left at the letter post.", 16, MUTED))
		return
	for i in range(world.notes.size() - 1, -1, -1):
		var note: Dictionary = world.notes[i]
		var entry := VBoxContainer.new()
		entry.add_theme_constant_override("separation", 5)
		note_history_list.add_child(entry)
		var read_status := "Read by Himp" if note.read else "Unread"
		entry.add_child(_label("Day %d · %s" % [_glade_day(int(note.minute)), read_status], 14, GOLD))
		var message := _label(note.text, 17, CREAM)
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.add_child(message)
		var reply: String = note.get("reply", "")
		if note.read and not reply.is_empty():
			var response := _label("Himp’s reply\n%s" % reply, 16, CREAM)
			response.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			entry.add_child(response)
		if i > 0:
			entry.add_child(HSeparator.new())

func _build_note_dialog() -> void:
	note_dialog = AcceptDialog.new()
	note_dialog.title = "The letter post"
	note_dialog.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	note_dialog.dialog_hide_on_ok = false
	note_dialog.ok_button_text = "Leave at the post"
	note_dialog.add_cancel_button("Cancel")
	note_dialog.confirmed.connect(_submit_note)
	add_child(note_dialog)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 440
	note_dialog.add_child(body)
	body.add_child(_label("Leave a few words for Himp to find.", 16, CREAM))
	note_entry = TextEdit.new()
	note_entry.custom_minimum_size.y = 100
	note_entry.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	note_entry.placeholder_text = "Dear Himp…"
	note_entry.text_changed.connect(_note_changed)
	body.add_child(note_entry)
	note_feedback = _label("", 14, MUTED)
	body.add_child(note_feedback)

func _open_note() -> void:
	_note_changed()
	note_dialog.popup_centered()
	note_entry.grab_focus()

func _note_changed() -> void:
	var length := note_entry.text.strip_edges().length()
	note_dialog.get_ok_button().disabled = length == 0 or length > 220
	note_feedback.text = "%d / 220 characters" % length

func _submit_note() -> void:
	if world.leave_note(note_entry.text):
		note_entry.clear()
		note_dialog.hide()
	else:
		note_feedback.text = "The note could not be saved. Your draft is still here."

func _build_settings_dialog() -> void:
	settings_dialog = AcceptDialog.new()
	settings_dialog.title = "Settings"
	settings_dialog.dialog_hide_on_ok = false
	settings_dialog.ok_button_text = "Save settings"
	settings_dialog.add_cancel_button("Cancel")
	settings_dialog.confirmed.connect(_submit_settings)
	settings_dialog.canceled.connect(_cancel_inference_test)
	add_child(settings_dialog)
	inference_test_http.timeout = 15.0
	inference_test_http.body_size_limit = 16 * 1024
	inference_test_http.max_redirects = 0
	inference_test_http.request_completed.connect(_on_inference_test_completed)
	add_child(inference_test_http)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 490
	settings_dialog.add_child(body)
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
	share_field = CheckBox.new()
	share_field.text = "Allow the model to see Himp’s latest read note"
	body.add_child(share_field)
	brook_ambience_field = CheckBox.new()
	brook_ambience_field.text = "Brook ambience"
	body.add_child(brook_ambience_field)
	ambience_volume_field = _audio_slider("Ambience volume", body)
	sfx_volume_field = _audio_slider("Sound effects volume", body)
	settings_feedback = _label("", 14, GOLD)
	settings_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	settings_feedback.max_lines_visible = 5
	body.add_child(settings_feedback)

func _setting(body: VBoxContainer, title: String, field: Control) -> void:
	body.add_child(_label(title, 14, MUTED))
	body.add_child(field)

func _load_cloud_key() -> String:
	credential_lookup_done = true
	var session_key := credential_store.load_key()
	remember_cloud_key = not session_key.is_empty()
	if not credential_store.last_error.is_empty():
		credential_feedback = "Could not restore a saved Cloud API key. " + credential_store.last_error
	return session_key

func _open_settings() -> void:
	var values := brain.settings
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
	brook_ambience_field.button_pressed = brook_ambience_enabled
	ambience_volume_field.value = ambience_volume
	sfx_volume_field.value = sfx_volume
	_update_mode_fields()
	_show_credential_feedback()
	settings_dialog.popup_centered(Vector2i(522, 620 if fallback_mode_field.selected == 0 else 720))
	mode_field.grab_focus()
	inference_test_button.disabled = inference_test_in_flight

func _change_mode(mode: int) -> void:
	interval_field.value = DEFAULT_INTERVALS[mode]
	if mode == 1 and not endpoint_field.text.begins_with("http://"):
		endpoint_field.text = GladeBrain.DEFAULTS.url
	if mode == 2 and not endpoint_field.text.begins_with("https://"):
		endpoint_field.text = "https://api.openai.com/v1/chat/completions"
	if mode == 2 and not credential_lookup_done:
		brain.secret = _load_cloud_key()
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
		brain.secret = _load_cloud_key()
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
		"share_note": share_field.button_pressed}
	if not brain.valid_endpoint(values) or (int(fallback.mode) != 0 and not brain.valid_endpoint(fallback)):
		settings_feedback.text = "Use a loopback URL with a port, or HTTPS in Cloud API mode."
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
	world.set_inference_available(false)
	_set_brook_ambience(brook_ambience_enabled)
	_apply_bus_volume(&"Ambience", ambience_volume)
	_apply_bus_volume(&"SFX", sfx_volume)
	brain_status = "Unavailable"
	_reset_thought_timer()
	settings_dialog.hide()
	if (int(values.mode) == 2 or int(fallback.mode) == 2) and not credential_feedback.is_empty():
		brain_status = credential_feedback
	_refresh()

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
	inference_test_source = "Local" if mode == 1 else "Cloud"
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
		inference_test_source = ""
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
		inference_test_source = ""
		inference_test_button.disabled = false

func _on_inference_test_completed(result: int, code: int, _headers: PackedStringArray,
		body: PackedByteArray) -> void:
	if not inference_test_in_flight:
		return
	inference_test_in_flight = false
	inference_test_button.disabled = false
	var response := body.get_string_from_utf8()
	var diagnostic := _format_inference_test_result(result, code, response, inference_test_secret)
	if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300 \
			and diagnostic.begins_with("HTTP %d · Model replied with valid chat JSON" % code):
		_on_brain_source_changed(inference_test_source,
			"Settings test succeeded. The next resident thought request will verify this source.")
	inference_test_secret = ""
	inference_test_source = ""
	if settings_dialog.visible:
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

func _set_brook_ambience(enabled: bool) -> void:
	if not is_instance_valid(brook_audio):
		return
	if enabled:
		if not brook_audio.playing:
			brook_audio.play()
	else:
		brook_audio.stop()

func _audio_slider(title: String, body: VBoxContainer) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setting(body, title, slider)
	return slider

func _apply_bus_volume(bus_name: StringName, value: float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		push_error("Missing audio bus: %s" % bus_name)
		return
	AudioServer.set_bus_mute(bus_index, value <= 0.0)
	if value > 0.0:
		AudioServer.set_bus_volume_linear(bus_index, value)

func _reset_thought_timer() -> void:
	thought_timer.stop()
	if int(brain.settings.mode) != 0:
		var seconds := clampf(float(brain.settings.interval), 5, 3600)
		thought_timer.start(seconds)

func _request_thoughts() -> void:
	if is_paused or brain.in_flight:
		return
	var context := world.perception(bool(brain.settings.share_note))
	if brain.request_thoughts(context):
		thought_requests.clear()
		for entry in context:
			thought_requests[entry.id] = entry
		brain_status = "Residents are thinking…"
		_refresh()

func _on_brain_source_changed(source: String, detail: String) -> void:
	brain_source_indicator.text = "Inference: " + source
	brain_source_indicator.tooltip_text = detail
	brain_source_indicator.add_theme_color_override("font_color", GOLD if source != "Unavailable" else MUTED)

func _on_thoughts(result: Dictionary, outcome: String) -> void:
	var requests := thought_requests
	thought_requests = {}
	world.set_inference_available(brain.available)
	if is_paused:
		return
	brain_status = outcome
	if not result.is_empty() and (requests.is_empty() or world.apply_thoughts(result, {}, requests) == 0):
		brain_status = "No new current thoughts"
	_refresh()

func _label(value: String, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	return label

func _button(title: String) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 37
	return button

func _theme() -> Theme:
	var skin := Theme.new()
	skin.default_font_size = 15
	var panel := _box("#202d25", "#3c4c38", 14)
	skin.set_stylebox("panel", "PanelContainer", panel)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var fill: String = {"normal":"#304033", "hover":"#43533c", "pressed":"#53583c",
			"focus":"#00000000", "disabled":"#253229"}[state]
		var edge := "#d9ac6b" if state in ["pressed", "focus"] else "#56634a"
		var box := _box(fill, edge, 10)
		box.content_margin_top = 6
		box.content_margin_bottom = 6
		for type in ["Button", "OptionButton", "CheckBox"]:
			skin.set_stylebox(state, type, box)
	for type in ["Button", "OptionButton", "CheckBox", "LineEdit", "TextEdit"]:
		skin.set_color("font_color", type, CREAM)
		skin.set_color("font_pressed_color", type, CREAM)
		skin.set_color("font_hover_color", type, CREAM)
	return skin

func _box(fill: String, edge: String, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(fill)
	box.border_color = Color(edge)
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, padding)
	return box
