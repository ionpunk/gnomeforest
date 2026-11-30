extends SceneTree

# The chooser's check-in rules are adjustable, and the dev tools show the thought writer and the
# chooser separately.

const GLADE := preload("res://glade.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("chooser-tuning-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.set_process(false)
	await process_frame
	var panel = glade.settings_panel
	check(panel.chooser_checkin_field != null and panel.chooser_checkin_weather_field != null,
		"Settings offer the goal check-in time and the weather check")
	check(glade.world.goal_checkin_minutes == 120 and glade.world.goal_checkin_on_weather, "defaults are 120 minutes and weather on")
	var values: Dictionary = glade.brain.settings.duplicate(true)
	values["chooser_checkin_minutes"] = 0
	values["chooser_checkin_weather"] = false
	glade.brain.configure(values, "")
	glade._configure_chooser()
	check(glade.world.goal_checkin_minutes == 0 and not glade.world.goal_checkin_on_weather, "the settings reach the world")
	var actor: GladeResident = glade.world.cast[0]
	glade.world.minute += 5000
	glade.world.weather_changed = {"minute": glade.world.minute}
	check(glade.world._goal_checkin_reason(actor, {"started": 0}).is_empty(),
		"with both rules off, no check-in is ever due")
	glade.world.goal_checkin_minutes = 60
	check(glade.world._goal_checkin_reason(actor, {"started": 0}) == "a while has passed", "the minutes setting is used")
	glade.world.goal_checkin_minutes = 0
	glade.world.goal_checkin_on_weather = true
	glade.world.goal_checked_at[actor.id] = glade.world.minute - 1
	glade.world.weather_changed = {"minute": glade.world.minute}
	check(glade.world._goal_checkin_reason(actor, {"started": 0}) == "the weather changed", "the weather rule is used")
	glade.dev_tools.sync_models("Model connected", true, "Chooser ready (250 ms)", true)
	check(glade.dev_tools.thought_status_label.text == "Thought writer: Model connected"
		and glade.dev_tools.chooser_status_label.text == "Chooser: Chooser ready (250 ms)",
		"the dev tools show both statuses")
	glade.dev_tools.sync_models("Unavailable", false, "", false)
	check(glade.dev_tools.thought_status_label.text == "Thought writer: off"
		and glade.dev_tools.chooser_status_label.text == "Chooser: off", "off states read plainly")
	print("Chooser tuning smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL " + message)
