extends Control

const CREAM := Color("#efdfb7")
const MUTED := Color("#b2bb9e")
const GOLD := Color("#d6ae70")
const GLADE_CAMERA := preload("res://scripts/glade_camera.gd")
const MINIMAP := preload("res://scripts/glade_minimap.gd")
const DEV_TOOLS := preload("res://scripts/glade_dev_tools.gd")
const SETTINGS_PANEL := preload("res://scripts/glade_settings_panel.gd")
const REGION_AMBIENCE := preload("res://scripts/region_ambience.gd")
const WEATHER_CYCLE := preload("res://scripts/weather_cycle.gd")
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
var dev_tools: GladeDevTools
var brain_source_indicator: Label
var observation_hud_colors: Dictionary[Control, Color] = {}
var is_paused := false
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
var portrait_row: HFlowContainer
var portrait_buttons: Array[Button] = []
var portrait_empty: Label
var portrait_toggle: Button
var portrait_scroll: ScrollContainer
var resident_panel: PanelContainer
var resident_name: Label
var resident_portrait: TextureRect
var resident_attributes: Dictionary[String, Label] = {}
var resident_tabs: TabContainer
var close_resident_button: Button
var inventory_slots: Array[PanelContainer] = []
var cast_carousel: CastCarousel
var hunger_label: Label
var hunger_bar: ProgressBar
var need_bars: Dictionary[String, ProgressBar] = {}
var traits_label: Label
var mood: Label
var resource_counts: Label
var brain := GladeBrain.new()
var settings_file := GladeJournal.new()
var settings_panel: GladeSettingsPanel = SETTINGS_PANEL.new()
var thought_timer := Timer.new()
# System 1 chooser (scripts/chooser.gd): picks actions and goals; brain then writes only the thought.
var chooser := GladeChooser.new()
var chooser_timer := Timer.new()
var chooser_requests := {}  # resident id -> the perception() entry its chooser options came from
var pending_thoughts := {}  # resident id -> {id, label, kind, serial}: decisions waiting for a thought
var chooser_outcomes: Array[Dictionary] = []  # newest last, at most CHOOSER_OUTCOME_LIMIT
const CHOOSER_OUTCOME_LIMIT := 40
const CHOOSER_TRACE_PATH := "user://inference-traces/chooser-latest.txt"
var selected := 0
var thought_requests := {}
var brain_status := "Unavailable"
var last_render := ""
var last_scrapbook_render := ""
var thought_scroll: ScrollContainer
var goals_scroll: ScrollContainer
var goals_content: VBoxContainer  # Goals tab rows, rebuilt when the resident's goal view changes.
var goals_stamp := ""
var environment_scroll: ScrollContainer
var environment_content: VBoxContainer  # Environment tab: the values the thought writer and the chooser receive.
var environment_stamp := ""
var _environment_refreshed_ms := 0
var thought_content: VBoxContainer
var thought: Label
var thought_history_label: Label
var thought_freshness_label: Label
# Resident id -> {"state": fresh|repeated|partial|failed, "detail": String} from the latest cycle.
var thought_freshness := {}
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
var note_history: AcceptDialog
var note_history_scroll: ScrollContainer
var note_history_list: VBoxContainer
var note_history_stamp := ""
var note_dialog: AcceptDialog
var note_recipient: OptionButton
var note_recipient_label: Label
var note_entry: TextEdit
var note_feedback: Label
var brook_audio: AudioStreamPlayer
var brook_ambience_enabled := false
var ambience_volume := 0.7
var sfx_volume := 0.224
var ambience_profile := ""
var ambience_eq: AudioEffectEQ6
var tree_art: GladeTreeArt
var rework_menu: PopupMenu
var unique_art_chooser: UniqueArtChooser
var quirks_heading: Label
var quirks_label: Label
# What the open "Rework art" menu is about: {asset_id, kind, label}.
var rework_target := {}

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
	settings_panel.setup(self, brain, settings_file, stored)
	settings_panel.applied.connect(_on_settings_applied)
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
	brain.worker_finished.connect(_on_worker_thoughts)
	brain.source_changed.connect(_on_brain_source_changed)
	var fallback: Dictionary = config.fallback
	var has_cloud_source := int(config.mode) == 2 or int(fallback.get("mode", 0)) == 2
	var session_key := settings_panel.load_cloud_key() if has_cloud_source else ""
	brain.configure(config, session_key)
	world.set_inference_available(brain.available)
	_apply_thinking_style()
	add_child(chooser)
	chooser.decided.connect(_on_chooser_decided)
	add_child(chooser_timer)
	chooser_timer.timeout.connect(_on_chooser_tick)
	_configure_chooser()
	brain_status = "Unavailable"
	if not settings_panel.credential_feedback.is_empty():
		brain_status = settings_panel.credential_feedback
	add_child(thought_timer)
	thought_timer.timeout.connect(_on_thought_timer)
	_reset_thought_timer()
	world.changed.connect(_refresh)
	world.open_world(settings_file.directory)
	_setup_tree_art()
	_record_camera_sighting(camera.position)
	_refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and world.is_inside_tree() and not world.cast.is_empty():
		world.persist()

const BOLT_POINTS := [Vector2(10, 0), Vector2(1, 14), Vector2(8, 14), Vector2(5, 25),
	Vector2(17, 9), Vector2(10, 9), Vector2(14, 0)]
var next_decision_button: Button
var next_decision_bolt: Control
var next_decision_portrait: TextureRect
var next_decision_id := ""
var next_decision_state := "none"  # none, next or deciding
var _next_decision_tip := ""

# A lightning bolt (drawn in code) and, beside it, the portrait of the resident the chooser decides next.
func _build_next_decision_button(left_actions: HBoxContainer) -> void:
	next_decision_button = _button("")
	next_decision_button.name = "NextDecisionButton"
	next_decision_button.custom_minimum_size = Vector2(70, 37)
	next_decision_button.focus_mode = Control.FOCUS_ALL
	next_decision_button.pressed.connect(_open_next_decision_resident)
	next_decision_bolt = Control.new()
	next_decision_bolt.name = "Bolt"
	next_decision_bolt.position = Vector2(8, 6)
	next_decision_bolt.size = Vector2(18, 25)
	next_decision_bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	next_decision_bolt.draw.connect(_draw_next_decision_bolt)
	next_decision_button.add_child(next_decision_bolt)
	next_decision_portrait = TextureRect.new()
	next_decision_portrait.name = "Portrait"
	next_decision_portrait.position = Vector2(32, 2)
	next_decision_portrait.size = Vector2(32, 32)
	next_decision_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	next_decision_portrait.stretch_mode = TextureRect.STRETCH_KEEP
	next_decision_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	next_decision_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	next_decision_portrait.visible = false
	next_decision_button.add_child(next_decision_portrait)
	left_actions.add_child(next_decision_button)
	next_decision_button.disabled = true
	next_decision_button.tooltip_text = "Next decision: nothing is waiting."

func _draw_next_decision_bolt() -> void:
	var lit := next_decision_state != "none"
	next_decision_bolt.draw_colored_polygon(PackedVector2Array(BOLT_POINTS), GOLD if lit else Color(MUTED, 0.35))

# Who the chooser decides now or next, as {"id", "state": none|next|deciding}. Reads the same selection
# the next chooser tick makes (world.peek_next_decision) and changes nothing.
func peek_next_choice() -> Dictionary:
	if is_paused or not chooser_enabled():
		return {"id": "", "state": "none"}
	if chooser.busy():
		return {"id": chooser.current_id(), "state": "deciding"}
	var excluded := _in_flight_ids()
	excluded.merge(chooser.pending_ids())
	var actor := world.peek_next_decision(excluded)
	return {"id": "", "state": "none"} if actor == null else {"id": actor.id, "state": "next"}

func _refresh_next_decision() -> void:
	if next_decision_button == null:
		return
	var peek := peek_next_choice()
	var actor: GladeResident = null
	for member: GladeResident in world.cast:
		if member.id == str(peek.id):
			actor = member
	var state := str(peek.state) if actor != null else "none"
	var seconds := ceili(chooser_timer.time_left) if is_instance_valid(chooser_timer) and not chooser_timer.is_stopped() else 0
	var tip := "Next decision: nothing is waiting."
	if not chooser_enabled():
		tip = "Next decision: the chooser is off."
	elif actor != null:
		tip = "%s · %s\n%s" % [actor.label, "deciding now" if state == "deciding" else "next in about %d s" % seconds,
			chooser_status if not chooser_status.is_empty() else "Chooser ready"]
	if state != next_decision_state or str(peek.id) != next_decision_id or tip != _next_decision_tip:
		next_decision_state = state
		next_decision_id = str(peek.id) if actor != null else ""
		_next_decision_tip = tip
		next_decision_button.tooltip_text = tip
		next_decision_button.disabled = actor == null
		next_decision_portrait.visible = actor != null
		next_decision_portrait.texture = actor.portrait_texture() if actor != null else null
		next_decision_bolt.queue_redraw()
		if state == "deciding":
			next_decision_button.add_theme_stylebox_override("normal", _box("#3a4a38", "#d6ae70", 10))
		else:
			next_decision_button.remove_theme_stylebox_override("normal")

func _open_next_decision_resident() -> void:
	for index in world.cast.size():
		if world.cast[index].id == next_decision_id:
			_open_resident(index)
			return

# The Environment tab's data: the resident's real perception() entry, as the thought writer's prompt
# builds it from that entry (GladeBrain._prompt_context, in the current prompt form) and as the chooser
# receives it (chooser_options and GladeChooser.state_paragraph). Nothing is copied or re-derived.
# Returns {"writer": Array[String], "chooser": Array[String]} of "key: value" lines, credentials removed.
func environment_lines(resident: GladeResident) -> Dictionary:
	var entry: Dictionary = world.perception(bool(brain.settings.get("share_note", false)), false, {resident.id: true})[0]
	var entries: Array[Dictionary] = [entry]
	var prompt: Dictionary = brain._prompt_context(entries, maxi(1, int(brain.settings.get("mode", 1))))[0]
	var writer: Array[String] = []
	_flatten_environment("", prompt, writer)
	var options := world.chooser_options(resident, entry)
	var chooser: Array[String] = []
	var active_goal := ""
	var has_goals := false
	for option: Dictionary in options:
		has_goals = has_goals or option.kind == "goal"
		if option.kind == "continue" and not bool(option.get("sleep", false)):
			active_goal = str(option.label).trim_prefix("Continue: ")
	var state_lines := GladeChooser.state_paragraph(entry, active_goal, has_goals).split("\n")
	for index in state_lines.size():
		if not state_lines[index].strip_edges().is_empty():
			chooser.append("state %d: %s" % [index + 1, state_lines[index]])
	for index in options.size():
		var option: Dictionary = options[index]
		chooser.append("option %d: %s (%s) %s" % [index + 1, option.id, option.kind, option.label])
	for list: Array[String] in [writer, chooser]:
		for index in list.size():
			list[index] = brain.redact_credentials(list[index])
	return {"writer": writer, "chooser": chooser}

func _flatten_environment(prefix: String, value: Variant, lines: Array[String]) -> void:
	if value is Dictionary:
		for key: Variant in (value as Dictionary):
			_flatten_environment("%s.%s" % [prefix, key] if not prefix.is_empty() else str(key), value[key], lines)
	elif value is Array and not (value as Array).is_empty() and (value as Array)[0] is Dictionary:
		for index in (value as Array).size():
			_flatten_environment("%s[%d]" % [prefix, index], value[index], lines)
	elif value is Array:
		lines.append("%s: %s" % [prefix, ", ".join((value as Array).map(func(item: Variant) -> String: return str(item)))])
	else:
		lines.append("%s: %s" % [prefix, str(value)])

func _refresh_environment_tab(force := false) -> void:
	if environment_content == null or not resident_panel.visible or world.cast.is_empty() \
			or resident_tabs.get_current_tab_control() != environment_scroll:
		return
	var now := Time.get_ticks_msec()
	if not force and now - _environment_refreshed_ms < 500:
		return
	_environment_refreshed_ms = now
	var resident := world.cast[selected]
	var lines := environment_lines(resident)
	var stamp := "%s|%s" % [resident.id, JSON.stringify(lines)]
	if stamp == environment_stamp:
		return
	environment_stamp = stamp
	for child in environment_content.get_children():
		environment_content.remove_child(child)
		child.queue_free()
	for group: Array in [["Thought writer receives", lines.writer], ["Chooser receives", lines.chooser]]:
		var header := _label(group[0], 11, GOLD)
		environment_content.add_child(header)
		for line: String in group[1]:
			var row := _label(line, 9, MUTED)
			row.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.custom_minimum_size.x = 280
			environment_content.add_child(row)

func _process(_delta: float) -> void:
	_refresh_next_decision()
	_refresh_environment_tab()
	if is_instance_valid(dev_tools) and dev_tools.panel != null and dev_tools.panel.visible:
		dev_tools.sync_rework_ledger()
	if is_instance_valid(dev_tools) and is_instance_valid(thought_timer):
		var scheduled := int(brain.settings.get("mode", 0)) != 0 and not thought_timer.is_stopped()
		dev_tools.sync_inference(thought_timer.time_left, scheduled, is_paused,
			brain.trace_status, brain.trace_path)
		dev_tools.sync_models(brain_status, int(brain.settings.get("mode", 0)) != 0,
			chooser_status, chooser_enabled())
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

func _setup_tree_art() -> void:
	tree_art = GladeTreeArt.new()
	add_child(tree_art)
	tree_art.setup(world)

func _handle_map_pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT \
			and resident_index_at(world.get_global_mouse_position()) >= 0:
		if open_rework_menu(world.get_global_mouse_position(), Vector2i(get_viewport().get_mouse_position())):
			camera.suppress_pending_click()
			return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed 			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT 			and world.terrain != null and world.terrain.village != null:
		var screen_point := Vector2i(get_viewport().get_mouse_position())
		if world.terrain.village.open_chooser(world.get_global_mouse_position(), screen_point):
			camera.suppress_pending_click()
			return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed 			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT 			and open_unique_art_chooser(world.get_global_mouse_position(), Vector2i(get_viewport().get_mouse_position())):
		camera.suppress_pending_click()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed 			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT and tree_art != null:
		if tree_art.open_chooser(world.get_global_mouse_position(), Vector2i(get_viewport().get_mouse_position())):
			camera.suppress_pending_click()
			return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		if open_rework_menu(world.get_global_mouse_position(), Vector2i(get_viewport().get_mouse_position())):
			camera.suppress_pending_click()
			return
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

	var revision_label := _label(BuildRevision.label_text(), 11, MUTED)
	revision_label.name = "BuildRevision"
	revision_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	revision_label.modulate.a = 0.7
	hud.add_child(revision_label)
	revision_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	revision_label.offset_left = 20
	revision_label.offset_top = -17
	revision_label.offset_bottom = -2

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
	dev_tools = DEV_TOOLS.new()
	dev_tools.toggle_requested.connect(_set_dev_tools_visible)
	dev_tools.build_button(left_actions)
	_build_next_decision_button(left_actions)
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
	actions.offset_left = -280
	actions.offset_right = -18
	actions.offset_top = 18
	journal_button = _button("Journal")
	journal_button.toggle_mode = true
	journal_button.toggled.connect(_set_journal_visible)
	journal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(journal_button)
	var settings := _button("Settings")
	settings.pressed.connect(settings_panel.open)
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(settings)
	var about_button := _button("About")
	about_button.name = "AboutCharactersButton"
	about_button.tooltip_text = "About the characters"
	about_button.pressed.connect(_open_cast_carousel)
	about_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(about_button)

	info_panel = PanelContainer.new()
	info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(info_panel)
	info_panel.position = Vector2(18, 64)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 8)
	info_panel.add_child(info)
	info.add_child(_label("GnomeForest", 23, CREAM))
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
	status = _label("", 13, MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 18
	chronicle.add_child(status)
	_build_scrapbook_tab()
	_build_note_dialog()
	_build_note_history()
	settings_panel.build()
	_build_dev_tools(hud, left_actions)

func _build_dev_tools(hud: Control, left_actions: HBoxContainer) -> void:
	dev_tools.build_panel(world, hud, left_actions)

func _set_dev_tools_visible(is_open: bool) -> void:
	if is_open:
		_set_info_visible(false)
		_set_journal_visible(false)
		_set_resident_visible(false)
	dev_tools.set_open(is_open)

func _build_resident_ui(hud: Control) -> void:
	portrait_toggle = _button("Residents ▲")
	portrait_toggle.name = "ResidentRosterToggle"
	portrait_toggle.toggle_mode = true
	portrait_toggle.tooltip_text = "Open the list of residents"
	hud.add_child(portrait_toggle)
	portrait_toggle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	portrait_toggle.offset_left = 18
	portrait_toggle.offset_right = 218
	portrait_toggle.offset_top = -62
	portrait_toggle.offset_bottom = -18
	portrait_toggle.toggled.connect(_set_roster_open)
	# The roster drops up from the toggle and scrolls when the cast outgrows it.
	portrait_panel = PanelContainer.new()
	portrait_panel.name = "ResidentPortraits"
	portrait_panel.visible = false
	hud.add_child(portrait_panel)
	portrait_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	portrait_panel.offset_left = 18
	portrait_panel.offset_right = 398
	portrait_panel.offset_top = -408
	portrait_panel.offset_bottom = -66
	portrait_scroll = ScrollContainer.new()
	portrait_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	portrait_panel.add_child(portrait_scroll)
	portrait_row = HFlowContainer.new()
	portrait_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait_row.add_theme_constant_override("h_separation", 6)
	portrait_row.add_theme_constant_override("v_separation", 6)
	portrait_scroll.add_child(portrait_row)
	portrait_empty = _label("Residents are settling in…", 14, MUTED)
	portrait_row.add_child(portrait_empty)

	resident_panel = PanelContainer.new()
	resident_panel.name = "ResidentDetails"
	hud.add_child(resident_panel)
	resident_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	resident_panel.offset_left = -500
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
	resident_portrait.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	resident_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resident_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(resident_portrait)
	resident_name = _label("", 22, CREAM)
	resident_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(resident_name)
	# Inventory slots beside the name (GladeWorld.INVENTORY_SLOT_LIMIT): small squares, item and quantity, details in the tooltip.
	for slot_index in GladeWorld.INVENTORY_SLOT_LIMIT:
		var slot := PanelContainer.new()
		slot.name = "InventorySlot%d" % (slot_index + 1)
		slot.custom_minimum_size = Vector2(32, 32)
		slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.add_theme_stylebox_override("panel", _box("#26362a", "#526248", 1))
		# The item's own 16 x 16 sprite at 1:1, centred (pixel art is never enlarged); the label
		# below falls back to the name when an item has no art yet, and shows the count.
		var slot_icon := TextureRect.new()
		slot_icon.name = "Icon"
		slot_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		slot_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		slot_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(slot_icon)
		var slot_label := _label("", 9, CREAM)
		slot_label.add_theme_constant_override("line_spacing", 0)
		slot_label.name = "Label"
		slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot_label.clip_text = true
		slot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(slot_label)
		title_row.add_child(slot)
		inventory_slots.append(slot)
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
	# Every need gets the same row: name on the left, an equal bar on the right.
	var need_grid := GridContainer.new()
	need_grid.name = "Needs"
	need_grid.columns = 2
	need_grid.add_theme_constant_override("h_separation", 8)
	need_grid.add_theme_constant_override("v_separation", 3)
	stats.add_child(need_grid)
	for need: String in NeedsTraits.NEEDS + NeedsTraits.MOODLETS:
		var need_label := _label(need.capitalize(), 12, MUTED)
		need_label.custom_minimum_size.x = 76
		need_grid.add_child(need_label)
		var need_bar := ProgressBar.new()
		need_bar.name = "%sBar" % need.capitalize()
		need_bar.show_percentage = false
		need_bar.custom_minimum_size = Vector2(40, 10)
		need_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		need_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		need_grid.add_child(need_bar)
		need_bars[need] = need_bar
		if need == "hunger":
			hunger_label = need_label
			hunger_bar = need_bar
	traits_label = _label("", 12, MUTED)
	traits_label.name = "TraitsLine"
	traits_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_child(traits_label)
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
	for label in ["Species", "Nocturnal", "Movement speed", "Wanderlust", "Abilities"]:
		_add_resident_attribute(attributes, label)
	attribute_content.add_child(HSeparator.new())
	attribute_content.add_child(_label("Personality · 1 low, 5 high", 14, GOLD))
	var personality := _resident_attribute_grid(attribute_content)
	for trait_name in GladeResident.PROFILE_TRAITS:
		_add_resident_attribute(personality, trait_name)
	quirks_heading = _label("Quirks", 14, GOLD)
	attribute_content.add_child(quirks_heading)
	quirks_label = _label("", 13, CREAM)
	quirks_label.name = "Quirks"
	quirks_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quirks_label.custom_minimum_size.x = 280
	attribute_content.add_child(quirks_label)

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
	thought_freshness_label = _label("", 13, MUTED)
	thought_freshness_label.name = "ThoughtFreshness"
	thought_freshness_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thought_freshness_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thought_freshness_label.custom_minimum_size.x = 280
	thought_content.add_child(thought_freshness_label)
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

	goals_scroll = ScrollContainer.new()
	goals_scroll.name = "Goals"
	goals_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	goals_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	goals_scroll.get_v_scroll_bar().gui_input.connect(_scroll_history.bind(goals_scroll.get_v_scroll_bar()))
	resident_tabs.add_child(goals_scroll)
	goals_content = VBoxContainer.new()
	goals_content.name = "GoalsContent"
	goals_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goals_content.custom_minimum_size.x = 300
	goals_content.add_theme_constant_override("separation", 3)
	goals_scroll.add_child(goals_content)

	environment_scroll = ScrollContainer.new()
	environment_scroll.name = "Environment"
	environment_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	environment_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	environment_scroll.get_v_scroll_bar().gui_input.connect(_scroll_history.bind(environment_scroll.get_v_scroll_bar()))
	resident_tabs.add_child(environment_scroll)
	environment_content = VBoxContainer.new()
	environment_content.name = "EnvironmentContent"
	environment_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	environment_content.custom_minimum_size.x = 300
	environment_content.add_theme_constant_override("separation", 1)
	environment_scroll.add_child(environment_content)
	resident_tabs.tab_changed.connect(func(_tab: int) -> void: _refresh_environment_tab(true))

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
	if kind in ["visitor_note_submission"]:
		return "Visitor moments"
	if kind in ["rain_memory", "shared_path_stage", "shared_path_completion", "resident_milestone",
			"garden_harvest", "garden_seed_sorting", "mine_work", "stump_meeting",
			"flower_stewardship_stage"]:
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
		"garden_seed_sorting":
			var crop_id := str(record.get("subject_id", ""))
			var bed_number := int(record.get("value", -1))
			if crop_id in GardenLifecycle.CROP_IDS and bed_number in [1, 2, 3]:
				return "%s seeds sorted for garden bed %d" % [GardenLifecycle.crop_name(crop_id).capitalize(), bed_number]
			return "Garden seeds sorted"
		"mine_work": return "Ridge stone quarried at the mine"
		"stump_meeting": return "Residents met at the stump"
		"seasonal_change": return "The season changed"
		"visitor_note_submission": return "A note was left at the letter post"
	return ""

func _history_record_source(kind: String, record: Dictionary) -> String:
	if kind == "visitor_note_submission":
		return "Visitor · Letter post"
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
		"stump_meeting":
			return "Resident meeting recorded"
		"seasonal_change":
			return "Season transition recorded"
		"garden_harvest":
			return "Harvest recorded from the garden"
		"garden_seed_sorting":
			var crop_id := str(record.get("subject_id", ""))
			var bed_number := int(record.get("value", -1))
			if crop_id in GardenLifecycle.CROP_IDS and bed_number in [1, 2, 3]:
				return "%s seed packet · Bed %d is ready for tending" % [
					GardenLifecycle.crop_name(crop_id).capitalize(), bed_number]
			return "Garden seed sorting recorded"
		"mine_work":
			return "Ridge stone · Quarried at the Rocky Ridge mine"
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
	portrait_toggle.grab_focus()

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
	if dev_tools.is_open() and event.is_action_pressed("ui_cancel"):
		_set_dev_tools_visible(false)
	elif event.is_action_pressed("ui_cancel") and journal_panel.visible \
			and journal_tabs.current_tab == 1 and _scrapbook_filters_active():
		_reset_scrapbook_filters()
		scrapbook_reset_filters.grab_focus()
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
	return note_dialog.visible or settings_panel.dialog.visible \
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
	var passive_controls: Array[Control] = [info_panel, minimap, portrait_toggle, portrait_panel, resident_panel, journal_panel, next_decision_button]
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

# Index in the cast of the resident under a world point (the left-click hit rectangle), or -1.
func resident_index_at(point: Vector2) -> int:
	for i in range(world.cast.size()):
		var resident := world.cast[i]
		if Rect2(resident.position + resident.offset + Vector2(-13, -16), Vector2(26, 30)).has_point(point):
			return i
	return -1

# Names the asset under a world point for the rework ledger, or {} for bare ground. A resident wins
# over scenery; then a village prop (any prop, with or without art), a mushroom, then a landmark tile.
# Trees are named by GladeTreeArt's own chooser.
func rework_target_at(point: Vector2) -> Dictionary:
	var resident_index := resident_index_at(point)
	if resident_index >= 0:
		var resident := world.cast[resident_index]
		return {"asset_id": resident.id, "kind": "resident", "label": resident.label}
	if world.terrain == null:
		return {}
	if world.terrain.village != null:
		var village_prop := world.terrain.village.any_prop_at(point)
		if village_prop != null:
			return {"asset_id": village_prop.sprite_id, "kind": "village",
				"label": village_prop.sprite_id.replace("_", " ")}
	if tree_art != null:
		var tree := tree_art.prop_at(point)
		if not tree.is_empty():
			var tree_kind := tree_art.kind_of(tree)
			return {"asset_id": tree_kind, "kind": "tree", "label": tree_kind}
	var feedback: GladePropFeedback = world.terrain.prop_feedback
	if feedback != null:
		var nearest := {}
		var nearest_distance := GladePropFeedback.CLICK_RADIUS
		for prop in feedback.props:
			var distance := (prop.pivot as Node2D).global_position.distance_to(point)
			if prop.kind != &"tree" and distance <= nearest_distance:
				nearest = prop
				nearest_distance = distance
		if not nearest.is_empty():
			var region := ((nearest.sprite as Sprite2D).texture as AtlasTexture).region
			var prop_id := "%s_%d_%d" % [nearest.kind, int(region.position.x) / 32, int(region.position.y) / 32]
			return {"asset_id": prop_id, "kind": "prop", "label": str(nearest.kind)}
	var landmarks := world.terrain.get_node_or_null("Landmarks") as TileMapLayer
	if landmarks != null:
		var cell := landmarks.local_to_map(landmarks.to_local(point))
		if landmarks.get_cell_source_id(cell) >= 0:
			var atlas := landmarks.get_cell_atlas_coords(cell)
			return {"asset_id": "landmark_%d_%d" % [atlas.x, atlas.y], "kind": "landmark",
				"label": "landmark tile %d,%d" % [atlas.x, atlas.y]}
	return {}

# Right-click menu for an asset with no alternate-art chooser: its name and "Rework art".
# Returns true when a menu opened.
# Shore art and logs: one look per placement, never repeated (UniqueArt). Returns true when opened.
# A carried hand lantern: switching its look changes every carrier's (one artwork per item).
func _carried_lantern_target_at(world_point: Vector2) -> Dictionary:
	for actor in world.cast:
		if actor is GladeResident and actor.is_carrying_lantern() 				and actor.carried_lantern.is_pixel_opaque(actor.carried_lantern.to_local(world_point)):
			return {"key": UniqueArt.item_key("hand_lantern"), "pool": UniqueArt.item_pool("hand_lantern"),
				"label": "Hand lantern", "asset_id": UniqueArt.item_key("hand_lantern"),
				"on_change": _refresh_carried_lanterns}
	return {}

func _refresh_carried_lanterns() -> void:
	for actor in world.cast:
		if actor is GladeResident:
			actor.refresh_carried_lantern_art()

func open_unique_art_chooser(world_point: Vector2, screen_point: Vector2i) -> bool:
	if world.terrain == null:
		return false
	var target := {}
	var siblings: Array = []  # [key, pool] of every placement sharing the target's pool
	var water := world.terrain.get_node_or_null("Water")
	if water != null:
		target = water.bank_target_at(world_point)
		if not target.is_empty():
			for item: Array in water.bank:
				siblings.append([item[3], item[4]])
	if target.is_empty():
		target = _carried_lantern_target_at(world_point)
		if not target.is_empty():
			siblings.append([target.key, target.pool])
	if target.is_empty() and world.terrain.commons_props != null:
		target = world.terrain.commons_props.target_at(world_point)
		if not target.is_empty():
			siblings.append_array(world.terrain.commons_props.placements())
	if target.is_empty():
		target = world.terrain.rootfall_target_at(world_point)
		if not target.is_empty():
			siblings.append([target.key, target.pool])
	if target.is_empty():
		target = world.terrain.log_target_at(world_point)
		for log_prop: Dictionary in world.terrain.log_props:
			siblings.append([log_prop.key, log_prop.pool])
	if target.is_empty():
		return false
	var assigned := UniqueArt.assign(siblings)
	var used_elsewhere := {}
	for entry: Array in siblings:
		if str(entry[0]) != str(target.key) and str(entry[1]) == str(target.pool) and assigned.has(entry[0]):
			used_elsewhere[assigned[entry[0]]] = true
	if unique_art_chooser == null:
		unique_art_chooser = UniqueArtChooser.new()
		add_child(unique_art_chooser)
	unique_art_chooser.open(target, screen_point, used_elsewhere)
	return true

func open_rework_menu(world_point: Vector2, screen_point: Vector2i) -> bool:
	if camera.observing:
		return false
	var target := rework_target_at(world_point)
	if target.is_empty():
		return false
	if target.kind == "village":
		return world.terrain.village.open_rework_menu(world_point, screen_point)
	rework_target = target
	if rework_menu == null:
		rework_menu = PopupMenu.new()
		rework_menu.name = "ReworkArtMenu"
		rework_menu.id_pressed.connect(_on_rework_menu_id)
		add_child(rework_menu)
	rework_menu.clear()
	rework_menu.add_item(str(target.label), -1)
	rework_menu.set_item_disabled(0, true)
	ReworkArtLedger.append_menu_items(rework_menu, str(target.asset_id))
	rework_menu.popup(Rect2i(screen_point, Vector2i.ZERO))
	return true

func _on_rework_menu_id(id: int) -> void:
	ReworkArtLedger.handle_menu_id(id, str(rework_target.get("asset_id", "")),
		str(rework_target.get("kind", "prop")), str(rework_target.get("label", "")))
	_refresh_rework_ledger()

func _refresh_rework_ledger() -> void:
	if is_instance_valid(dev_tools):
		dev_tools.sync_rework_ledger()

func _pick_map_point(point: Vector2) -> void:
	var resident_index := resident_index_at(point)
	if resident_index >= 0:
		_open_resident(resident_index)
		return
	if point.distance_to(Vector2(175, 211)) < 12:
		_open_note_history()

func _select(index: int) -> void:
	if selected != index:
		thought_scroll.scroll_vertical = 0
	selected = index
	_refresh()

func _open_resident(index: int) -> void:
	_set_roster_open(false)
	_select(index)
	_set_resident_visible(true)

func _set_roster_open(is_open: bool) -> void:
	portrait_panel.visible = is_open
	portrait_toggle.set_pressed_no_signal(is_open)
	portrait_toggle.text = "Residents ▼" if is_open else "Residents ▲"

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
			button.add_theme_constant_override("icon_max_width", 32)
			button.add_theme_constant_override("h_separation", 2)
			button.add_theme_font_size_override("font_size", 14)
			button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			button.custom_minimum_size = Vector2(176, 36)
			button.pressed.connect(_open_resident.bind(index))
			button.gui_input.connect(_on_portrait_gui_input.bind(index))
			portrait_row.add_child(button)
			portrait_buttons.append(button)
	for index in portrait_buttons.size():
		var button := portrait_buttons[index]
		button.visible = index < world.cast.size()
		if button.visible:
			var resident := world.cast[index]
			button.text = resident.label
			button.icon = resident.portrait_texture()
			button.set_pressed_no_signal(resident_panel.visible and index == selected)
			var freshness: Dictionary = thought_freshness.get(resident.id, {})
			button.tooltip_text = _freshness_text(freshness)
			button.add_theme_color_override("font_color",
				GOLD if freshness.get("state", "") == "fresh" else CREAM)

func _refresh_resources() -> void:
	resource_counts.text = "Berries: %d  ·  Clover: %d" % [int(world.foods.berries), int(world.foods.clover)]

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
	resident_attributes["Wanderlust"].text = "%.1f×" % world.wanderlust_multiplier(resident)
	resident_attributes["Abilities"].text = resident.profile_abilities()
	for trait_name in GladeResident.PROFILE_TRAITS:
		resident_attributes[trait_name].text = "%d / 5" % resident.profile_rating(trait_name)
	activity.text = world.activity(resident)
	mood.text = "Mood: %s" % resident.mood_cue()
	var need_values := world.need_values(resident)
	for moodlet: String in NeedsTraits.MOODLETS:
		need_values[moodlet] = float(resident.needs.get(moodlet, NeedsTraits.MOODLET_START[moodlet]))
	for need: String in need_bars:
		need_bars[need].value = float(need_values[need])
		var phrase := _hunger_cue(resident.hunger) if need == "hunger" 			else NeedsTraits.moodlet_phrase(need, float(need_values[need])) if need in NeedsTraits.MOODLETS 			else NeedsTraits.level_phrase(need, float(need_values[need])) if float(need_values[need]) >= 25.0 			else "comfortable"
		need_bars[need].tooltip_text = "%s: %s" % [need.capitalize(), phrase]
	traits_label.text = resident.traits_line()
	if quirks_label != null:
		var quirks := VillagerCast.quirks(resident.id)
		quirks_heading.visible = not quirks.is_empty()
		quirks_label.visible = not quirks.is_empty()
		quirks_label.text = "
".join(quirks.map(func(q: Variant) -> String: return "· " + str(q)))
	var slot_entries := world.inventory_slot_entries(resident.id)
	for slot_index in inventory_slots.size():
		var slot := inventory_slots[slot_index]
		var slot_label := slot.get_node("Label") as Label
		var slot_icon := slot.get_node("Icon") as TextureRect
		if slot_index < slot_entries.size():
			var entry: Dictionary = slot_entries[slot_index]
			var icon := UniqueArt.item_texture(str(entry.get("id", "")))
			slot_icon.texture = icon
			if icon != null:
				slot_label.text = "×%d" % int(entry.count) if int(entry.count) > 1 else ""
				slot_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			else:
				slot_label.text = "%s\n×%d" % [str(entry.name).substr(0, 3), int(entry.count)]
				slot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			slot.tooltip_text = "%s   ×%d / %d\nUse: %s" % [entry.name, entry.count, entry.max, entry.use]
		else:
			slot_label.text = ""
			slot_icon.texture = null
			slot.tooltip_text = "Empty slot"
	var current_thought := "“%s”" % resident.thought if not resident.thought.is_empty() else "No model thought yet."
	if thought.text != current_thought:
		thought.text = current_thought
		thought_scroll.scroll_vertical = 0
	var older_thoughts: Array[String] = resident.thought_history.slice(1)
	thought_history_label.text = "Recent thoughts\n" + "\n".join(older_thoughts) if not older_thoughts.is_empty() else "No earlier thoughts yet."
	var freshness_text := _freshness_text(thought_freshness.get(resident.id, {}))
	thought_freshness_label.text = freshness_text
	thought_freshness_label.visible = not freshness_text.is_empty()
	var freshness_height := thought_freshness_label.get_combined_minimum_size().y + 8 \
		if thought_freshness_label.visible else 0.0
	var thought_height := thought.get_combined_minimum_size().y
	thought.custom_minimum_size.y = thought_height
	var history_height := thought_history_label.get_combined_minimum_size().y
	thought_history_label.custom_minimum_size.y = history_height
	thought_history_label.position.y = thought_height + freshness_height + 8
	thought_content.custom_minimum_size.y = thought_height + freshness_height + history_height + 8
	var memories := world.recent_memories(resident)
	memory_text.text = "No memories yet." if memories.is_empty() else "\n".join(memories)
	_refresh_conversation_topics()
	_refresh_goals_tab(resident)
	_refresh_environment_tab()
	clock.text = "Day %d  ·  %s" % [_glade_day(world.minute), world.clock_text()]
	var forecast := WEATHER_CYCLE.forecast_for_minute(world.minute)
	if world.weather_cycle.manual_override:
		weather_forecast.text = "Current weather: %s (manual).\n%s" % [
			WEATHER_CYCLE.weather_name(world.weather_cycle.weather_type), forecast]
	else:
		weather_forecast.text = forecast
	dev_tools.sync_weather()
	dev_tools.sync_sun_angle()
	visits.text = "Visit %d  ·  The Wild Deep" % world.visits
	status.text = "Paused · Simulation and new thoughts are stopped" if is_paused \
		else ((brain_status + (" · " + chooser_status if chooser_enabled() and not chooser_status.is_empty() else ""))
			if world.save_ok else "The world could not be saved")
	if not world.notes.is_empty():
		var latest: Dictionary = world.notes.back()
		recent.text = "%s · %s" % ["Read by %s" % _note_reader_name(latest) if latest.read else "At the letter post", latest.text]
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

func _goal_time(minute: int) -> String:
	return "Day %d · %s" % [_glade_day(minute), world.clock_text(minute)]

func _goal_row(value: String, pixels: int, color: Color, indent := 0) -> Label:
	var row := _label(value, pixels, color)
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.custom_minimum_size.x = 280 - indent
	if indent > 0:
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", indent)
		margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		margin.add_child(row)
		goals_content.add_child(margin)
	else:
		goals_content.add_child(row)
	return row

func _goal_steps(steps: Array, indent: int, big: bool) -> void:
	for step: Dictionary in steps:
		var mark := "[x]" if step.state == "done" else "[>]" if step.state == "current" else "[ ]"
		var text := "%s %s" % [mark, step.label]
		if int(step.repeat) > 1:
			text += " (%d of %d)" % [int(step.count), int(step.repeat)]
		if bool(step.optional):
			text += " · optional"
		if step.state == "current":
			text += " · now"
		_goal_row(text, 14 if big else 12, GOLD if step.state == "current" else CREAM if step.state == "done" else MUTED, indent)

# The outcome line of a finished goal: how it ended, when, and the step it reached.
func _goal_outcome(entry: Dictionary) -> String:
	var ended := "%s · %d of %d steps done" % [_goal_time(int(entry.ended)), int(entry.reached), int(entry.total)]
	match str(entry.status):
		"completed":
			return "Completed · %s" % _goal_time(int(entry.ended))
		"replaced":
			return "Replaced by another pick · %s" % ended
		_:
			var reason := str(entry.reason)
			return "Abandoned: %s · %s" % [reason if not reason.is_empty() else "set aside", ended]

# Goals tab: the open goal as a checklist, then earlier goals and plain action picks, newest first.
func _refresh_goals_tab(resident: GladeResident) -> void:
	var view: Dictionary = world.goal_history.view(resident.id, world.goal_ledger, not world.ready_for_decision(resident))
	var stamp := "%s|%s" % [resident.id, JSON.stringify(view)]
	if stamp == goals_stamp:
		return
	goals_stamp = stamp
	for child in goals_content.get_children():
		goals_content.remove_child(child)
		child.queue_free()
	var current: Dictionary = view.current
	var past: Array = view.past
	if current.is_empty() and past.is_empty():
		_goal_row("No goals or actions chosen yet.", 14, MUTED)
		return
	_goal_row("Current goal", 15, GOLD)
	if current.is_empty():
		_goal_row("No goal right now.", 14, MUTED)
	else:
		_goal_row(str(current.label), 15, CREAM)
		_goal_row("Started %s · step %d of %d" % [_goal_time(int(current.started)),
			mini(int(current.reached) + 1, int(current.total)), int(current.total)], 12, MUTED)
		_goal_steps(current.steps, 0, true)
	if past.is_empty():
		return
	goals_content.add_child(HSeparator.new())
	_goal_row("Earlier", 15, GOLD)
	for entry: Dictionary in past:
		if str(entry.kind) == "action":
			_goal_row("%s  Action: %s" % [_goal_time(int(entry.started)), str(entry.label).to_lower()], 13, MUTED)
			continue
		_goal_row("%s  %s" % [_goal_time(int(entry.started)), entry.label], 14, CREAM)
		_goal_row(_goal_outcome(entry), 12, GOLD, 12)
		_goal_steps(entry.steps, 12, false)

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

func _open_cast_carousel() -> void:
	if cast_carousel == null:
		cast_carousel = CastCarousel.new()
		cast_carousel.add_theme_stylebox_override("panel", _box("#202d25", "#3c4c38", 14))
		add_child(cast_carousel)
		cast_carousel.setup(world, func(resident_index: int) -> Texture2D:
			return portrait_buttons[resident_index].icon if resident_index < portrait_buttons.size() else null)
	cast_carousel.open_carousel(world.cast[selected].id if resident_panel.visible and selected < world.cast.size() else "")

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
		var read_status := "Read by %s" % _note_reader_name(note) if note.read else "Unread"
		entry.add_child(_label("Day %d · %s" % [_glade_day(int(note.minute)), read_status], 14, GOLD))
		var message := _label(note.text, 17, CREAM)
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.add_child(message)
		var reply: String = note.get("reply", "")
		if note.read and not reply.is_empty():
			var response := _label("%s’s reply\n%s" % [_note_reader_name(note), reply], 16, CREAM)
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
	note_recipient_label = _label("Leave a few words for someone to find.", 16, CREAM)
	body.add_child(note_recipient_label)
	note_recipient = OptionButton.new()
	note_recipient.name = "NoteRecipient"
	note_recipient.item_selected.connect(_note_recipient_changed)
	body.add_child(note_recipient)
	note_entry = TextEdit.new()
	note_entry.custom_minimum_size.y = 100
	note_entry.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	note_entry.placeholder_text = "Dear neighbour…"
	note_entry.text_changed.connect(_note_changed)
	body.add_child(note_entry)
	note_feedback = _label("", 14, MUTED)
	body.add_child(note_feedback)

func _fill_note_recipients() -> void:
	var previous := _selected_note_recipient()
	note_recipient.clear()
	for resident in world.note_recipients():
		note_recipient.add_item(resident.label)
		note_recipient.set_item_metadata(note_recipient.item_count - 1, resident.id)
	for item_index in note_recipient.item_count:
		if str(note_recipient.get_item_metadata(item_index)) == previous:
			note_recipient.select(item_index)
	_note_recipient_changed(note_recipient.selected)

# Notes without a recipient (older saves) belong to the post-keeper.
func _note_reader_name(note: Dictionary) -> String:
	var reader := world._conversation_resident(str(note.get("to", GladeWorld.POST_KEEPER)))
	return reader.label if reader != null else world._conversation_resident(GladeWorld.POST_KEEPER).label

func _selected_note_recipient() -> String:
	if note_recipient == null or note_recipient.selected < 0 or note_recipient.item_count == 0:
		return GladeWorld.POST_KEEPER
	return str(note_recipient.get_item_metadata(note_recipient.selected))

func _note_recipient_changed(_index: int) -> void:
	var recipient_name := note_recipient.get_item_text(note_recipient.selected) if note_recipient.selected >= 0 else world._conversation_resident(GladeWorld.POST_KEEPER).label
	note_recipient_label.text = "Leave a few words for %s to find." % recipient_name
	note_entry.placeholder_text = "Dear %s…" % recipient_name

func _open_note() -> void:
	_fill_note_recipients()
	_note_changed()
	note_dialog.popup_centered()
	note_entry.grab_focus()

func _note_changed() -> void:
	var length := note_entry.text.strip_edges().length()
	note_dialog.get_ok_button().disabled = length == 0 or length > 220
	note_feedback.text = "%d / 220 characters" % length

func _submit_note() -> void:
	if world.leave_note(note_entry.text, _selected_note_recipient()):
		note_entry.clear()
		note_dialog.hide()
	else:
		note_feedback.text = "The note could not be saved. Your draft is still here."

func _set_brook_ambience(enabled: bool) -> void:
	if not is_instance_valid(brook_audio):
		return
	if enabled:
		if not brook_audio.playing:
			brook_audio.play()
	else:
		brook_audio.stop()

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

func _on_settings_applied(audio_settings: Dictionary, cloud_enabled: bool,
		credential_feedback: String) -> void:
	brook_ambience_enabled = bool(audio_settings.brook_ambience)
	ambience_volume = float(audio_settings.ambience_volume)
	sfx_volume = float(audio_settings.sfx_volume)
	world.set_inference_available(false)
	_worker_requests.clear()
	_apply_thinking_style()
	_set_brook_ambience(brook_ambience_enabled)
	_apply_bus_volume(&"Ambience", ambience_volume)
	_apply_bus_volume(&"SFX", sfx_volume)
	brain_status = "Unavailable"
	_reset_thought_timer()
	_configure_chooser()
	if cloud_enabled and not credential_feedback.is_empty():
		brain_status = credential_feedback
	_refresh()

# Sequential style asks for one resident at a time and moves straight on to the next, at most once
# per resident each timer tick. Parallel style puts a batch of residents in one request.
var _thinking_chain := 0

func _on_thought_timer() -> void:
	_thinking_chain = 0
	_request_thoughts()
	# With several requests at once, fill the other slots straight away; each still counts toward the chain.
	for _slot in brain.effective_concurrency() - 1:
		if _thinking_chain >= world.cast.size() - 1 or not _request_thoughts():
			break
		_thinking_chain += 1

func _thinking_sequential() -> bool:
	return int(brain.settings.get("thinking_style", 0)) == 0

func _apply_thinking_style() -> void:
	world.inference_batch_limit = 1 if _thinking_sequential() else GladeWorld.MAX_INFERENCE_BATCH

# Per-request resident context for the helper brains, keyed by the helper that carries the request.
var _worker_requests := {}

func _in_flight_ids() -> Dictionary:
	var ids := {}
	if brain.in_flight:
		for resident_id: String in thought_requests:
			ids[resident_id] = true
	for worker: Variant in _worker_requests:
		if is_instance_valid(worker) and worker.in_flight:
			for resident_id: String in _worker_requests[worker]:
				ids[resident_id] = true
	return ids

# Starts one request on the main brain, or on an idle helper when several are allowed at once.
func _request_thoughts() -> bool:
	if is_paused:
		return false
	var carrier := brain
	if brain.in_flight:
		carrier = brain.idle_worker()
		if carrier == null:
			return false
	var context: Array[Dictionary] = []
	if chooser_enabled():
		# The chooser decides; this request only writes thoughts for decisions it already made.
		context = _chosen_thought_context()
	else:
		world.inference_excluded = _in_flight_ids()
		context = world.perception(bool(brain.settings.share_note), true)
		world.inference_excluded = {}
	if context.is_empty():
		return false
	if not carrier.request_thoughts(context):
		return false
	for entry in context:
		pending_thoughts.erase(entry.id)
	var requests := {}
	for entry in context:
		requests[entry.id] = entry
	if carrier == brain:
		thought_requests = requests
	else:
		_worker_requests[carrier] = requests
	brain_status = "Residents are thinking…"
	_refresh()
	return true

# --- System 1 chooser --------------------------------------------------------------------------
var chooser_status := ""

func chooser_enabled() -> bool:
	return bool(brain.settings.get("chooser_enabled", false)) \
		and GladeChooser.valid_url(str(brain.settings.get("chooser_url", "")))

func _configure_chooser() -> void:
	chooser.configure(str(brain.settings.get("chooser_url", GladeChooser.DEFAULT_URL)),
		int(brain.settings.get("chooser_sampling", 1)))
	chooser_requests.clear()
	pending_thoughts.clear()
	world.chooser_checkins = false
	world.goal_checkin_minutes = clampi(int(brain.settings.get("chooser_checkin_minutes", 120)), 0, 1440)
	world.goal_checkin_on_weather = bool(brain.settings.get("chooser_checkin_weather", true))
	chooser_status = "Chooser waiting for its server" if chooser_enabled() else ""
	chooser_timer.stop()
	if chooser_enabled():
		chooser_timer.start(clampf(float(brain.settings.get("chooser_interval", 3.0)), 0.5, 60.0))

func _on_chooser_tick() -> void:
	_request_choice()

# Asks the chooser about the next waiting resident (one per tick). Residents with a thought request
# in flight, or already queued, are skipped; residents mid-goal are continued by the world instead.
func _request_choice() -> bool:
	if is_paused or not chooser_enabled() or chooser.busy() or chooser.backing_off():
		return false
	var excluded := _in_flight_ids()
	excluded.merge(chooser.pending_ids())
	world.inference_excluded = excluded
	var context := world.perception(false, true, {}, 1)
	world.inference_excluded = {}
	if context.is_empty():
		return false
	var entry: Dictionary = context[0]
	var actor: GladeResident = null
	for member: GladeResident in world.cast:
		if member.id == str(entry.id):
			actor = member
	if actor == null:
		return false
	var options := world.chooser_options(actor, entry)
	if options.is_empty():
		return false
	var active_goal := ""
	var has_goals := false
	for option: Dictionary in options:
		if option.kind == "continue" and not bool(option.get("sleep", false)):
			active_goal = str(option.label).trim_prefix("Continue: ")
		has_goals = has_goals or option.kind == "goal"
	if not chooser.request(actor.id, GladeChooser.state_paragraph(entry, active_goal, has_goals), options):
		return false
	chooser_requests[actor.id] = entry
	return true

const COMPANION_QUESTION := "Who should this resident sit with at the meeting stump?"
var companion_requests := {}  # resident id -> true while a companion pick is pending

func _on_chooser_decided(resident_id: String, result: Dictionary) -> void:
	if companion_requests.has(resident_id):
		companion_requests.erase(resident_id)
		if bool(result.get("ok", false)):
			world.apply_companion_choice(resident_id, str(result.chosen_id))
		return
	var request: Dictionary = chooser_requests.get(resident_id, {})
	chooser_requests.erase(resident_id)
	for queued: String in chooser_requests.keys():
		if not chooser.pending_ids().has(queued):
			chooser_requests.erase(queued)  # dropped from the chooser's queue after a failure
	world.chooser_checkins = chooser_enabled() and chooser.available
	var outcome := {}
	if not bool(result.get("ok", false)):
		# No decision this time; nothing is substituted. The resident is asked again later.
		outcome = {"resident": resident_id, "applied": false, "result": "failed", "source": "chooser",
			"reason": str(result.get("error", "the chooser gave no answer"))}
		chooser_status = "Chooser unavailable: " + str(outcome.reason)
	elif is_paused or request.is_empty():
		outcome = {"resident": resident_id, "applied": false, "result": "rejected", "source": "chooser",
			"chosen": str(result.chosen_id), "reason": "World was paused before application"}
	else:
		outcome = world.apply_choice(resident_id, {"id": result.chosen_id, "kind": result.get("kind", "action")}, request)
		# A pick that sends the resident to sleep gets no thought: sleepers write none.
		if bool(outcome.applied) and str(outcome.kind) != "continue" \
				and not world.is_sleep_action(str(outcome.get("action", ""))):
			var label := str(result.chosen_id)
			for option: Dictionary in result.get("options", []):
				if str(option.id) == str(result.chosen_id):
					label = str(option.get("label", label))
			pending_thoughts[resident_id] = {"id": str(result.chosen_id), "label": label,
				"kind": str(outcome.kind), "serial": int(outcome.get("serial", 0))}
		chooser_status = "Chooser %s (%d ms)" % ["ready" if bool(outcome.applied) else "pick refused", int(result.latency_ms)]
	outcome["latency_ms"] = int(result.get("latency_ms", 0))
	outcome["probabilities"] = result.get("probabilities", {})
	if result.has("model_probabilities"):
		outcome["model_probabilities"] = result.model_probabilities  # before the continue weight
	if bool(outcome.get("applied", false)) and str(outcome.get("action", "")) in ["social", "commons_bench"]:
		_request_companion(resident_id, request)
	chooser_outcomes.append(outcome)
	if chooser_outcomes.size() > CHOOSER_OUTCOME_LIMIT:
		chooser_outcomes.pop_front()
	_write_chooser_trace(outcome)
	if pending_thoughts.has(resident_id):
		_request_thoughts()
	_refresh()

# A second, quick pick after a social choice: who to sit with (only when there is a real choice).
func _request_companion(resident_id: String, request: Dictionary) -> void:
	var actor: GladeResident = null
	for member in world.cast:
		if member.id == resident_id:
			actor = member
	if actor == null:
		return
	var options := world.companion_options(actor)
	if options.size() < 2:
		return
	if chooser.request(resident_id, GladeChooser.state_paragraph(request), options, COMPANION_QUESTION):
		companion_requests[resident_id] = true

# The chooser's latest prompt, reply and outcome, beside the thought writer's trace.
func _write_chooser_trace(outcome: Dictionary) -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://inference-traces")) != OK:
		return
	var file := FileAccess.open(CHOOSER_TRACE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string("Chooser trace\nCaptured: %s\n\n" % Time.get_datetime_string_from_system())
	file.store_string("Prompt\n======\n%s\n\n" % str(chooser.last_trace.get("prompt", "")))
	file.store_string("Response\n========\n%s\n\n" % str(chooser.last_trace.get("response", "")))
	file.store_string("Outcome\n=======\n%s\n\nRecent outcomes\n===============\n" % JSON.stringify(outcome, "  "))
	for previous: Dictionary in chooser_outcomes:
		file.store_string("%s: %s %s (%s)\n" % [str(previous.get("resident", "")), str(previous.get("result", "")),
			str(previous.get("chosen", "")), str(previous.get("reason", ""))])
	file.close()

# Thought-only context for decisions the chooser made: one entry per waiting decision, marked with
# chosen_action so the brain asks only for the thought.
func _chosen_thought_context() -> Array[Dictionary]:
	var context: Array[Dictionary] = []
	if int(brain.settings.get("mode", 0)) == 0 or pending_thoughts.is_empty():
		return context
	var in_flight := _in_flight_ids()
	var ids := {}
	for resident_id: String in pending_thoughts.keys():
		var sleeper: GladeResident = null
		for member: GladeResident in world.cast:
			if member.id == resident_id:
				sleeper = member
		if sleeper != null and world.is_sleeping(sleeper):
			pending_thoughts.erase(resident_id)  # No thought for a sleeper, and none shown as stale.
			continue
		if not in_flight.has(resident_id):
			ids[resident_id] = true
			if ids.size() >= world.inference_batch_limit:
				break
	if ids.is_empty():
		return context
	context = world.perception(bool(brain.settings.share_note), false, ids)
	for entry: Dictionary in context:
		entry["chosen_action"] = (pending_thoughts[entry.id] as Dictionary).duplicate()
	return context

func _on_brain_source_changed(source: String, detail: String) -> void:
	brain_source_indicator.text = "Inference: " + source
	brain_source_indicator.tooltip_text = detail
	brain_source_indicator.add_theme_color_override("font_color", GOLD if source != "Unavailable" else MUTED)

func _freshness_text(entry: Dictionary) -> String:
	match str(entry.get("state", "")):
		"fresh":
			return "Latest inference cycle: new thought."
		"repeated":
			return "Latest inference cycle: the model repeated an earlier thought, so nothing changed."
		"partial":
			return "Latest inference cycle: only partly new. %s" % str(entry.get("detail", ""))
		"failed":
			return "Latest inference cycle: no usable reply. %s" % str(entry.get("detail", ""))
	return ""

# Records how each resident's thought fared on this cycle, from outcomes the world already computed.
func _record_thought_freshness(requests: Dictionary, outcomes: Array[Dictionary], kept_first: Array[String],
		failure := "") -> void:
	# With several requests at once, each reply only replaces the records of its own residents.
	if brain.effective_concurrency() > 1:
		for resident_id: String in requests:
			thought_freshness.erase(resident_id)
	else:
		thought_freshness.clear()
	for resident_id: String in requests:
		thought_freshness[resident_id] = {"state": "failed", "detail": failure}
	for resident_outcome: Dictionary in outcomes:
		var state := str(resident_outcome.get("freshness", ""))
		var resident_id := str(resident_outcome.get("resident", ""))
		if state.is_empty():
			thought_freshness.erase(resident_id)
			continue
		var detail := str(resident_outcome.get("reason", "")) if state == "failed" else ""
		if state == "repeated" and resident_id in kept_first:
			# The retry for a repeat failed or came back unchanged, so the first answer was kept.
			state = "partial"
			detail = "The retry did not give a new thought, so the first answer was kept."
		elif state == "partial":
			detail = "Part of the wording was new."
		thought_freshness[resident_id] = {"state": state, "detail": detail}

func _on_thoughts(result: Dictionary, outcome: String) -> void:
	var requests := thought_requests
	thought_requests = {}
	_handle_reply(brain, requests, result, outcome)

func _on_worker_thoughts(worker: GladeBrain, result: Dictionary, outcome: String) -> void:
	var requests: Dictionary = _worker_requests.get(worker, {})
	_worker_requests.erase(worker)
	_handle_reply(worker, requests, result, outcome)
	# The trace file holds the latest reply, so the dev tools status follows whichever brain wrote it.
	brain.trace_status = worker.trace_status
	brain.trace_path = worker.trace_path

func _handle_reply(source: GladeBrain, requests: Dictionary, result: Dictionary, outcome: String) -> void:
	if is_paused:
		if outcome != "Model connected":
			world.set_inference_available(false)
			_record_thought_freshness(requests, [], [], outcome)
			return
		var paused_outcomes: Array[Dictionary] = []
		for resident_id: String in requests:
			paused_outcomes.append({"resident": resident_id, "applied": false,
				"result": "rejected", "reason": "World was paused before application"})
		source.report_resident_update(paused_outcomes)
		world.set_inference_available(source.available)
		return
	brain_status = outcome
	var chosen := requests.values().any(func(entry: Variant) -> bool:
		return entry is Dictionary and entry.has("chosen_action"))
	if outcome == "Model connected" and chooser_enabled():
		_request_thoughts.call_deferred()  # Write the next waiting decision's thought, if any.
	elif outcome == "Model connected" and _thinking_sequential() and _thinking_chain < world.cast.size() - 1:
		_thinking_chain += 1
		_request_thoughts.call_deferred()
	var resident_outcomes: Array[Dictionary] = []
	if outcome == "Model connected" and chosen:
		world.apply_chosen_thoughts(result, requests, resident_outcomes)
	elif outcome == "Model connected":
		world.apply_thoughts(result, {}, requests, resident_outcomes)
		_record_thought_freshness(requests, resident_outcomes, source.kept_first_answer)
		for resident_outcome: Dictionary in resident_outcomes:
			if not bool(resident_outcome.get("applied", false)):
				continue
			var resident_id := str(resident_outcome.get("resident", ""))
			var resident_index := world.cast.find_custom(
				func(actor: GladeResident) -> bool: return actor.id == resident_id)
			if resident_index == selected and thought.text == "“%s”" % world.cast[resident_index].thought:
				resident_outcome.reason += "; selected thought panel updated"
			else:
				resident_outcome.reason += "; available in resident thought panel"
		source.report_resident_update(resident_outcomes)
		if resident_outcomes.all(func(item: Dictionary) -> bool: return not bool(item.applied) and not item.has("action")):
			brain_status = "No new current thoughts"
	if outcome != "Model connected":
		_record_thought_freshness(requests, [], [], outcome)
	world.set_inference_available(source.available)
	if outcome == "Model connected" and resident_outcomes.is_empty():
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
