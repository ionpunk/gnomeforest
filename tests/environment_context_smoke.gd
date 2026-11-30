extends SceneTree

# The thought writer's context carries the open goal and current action (structured and prose forms),
# and the Environment tab lists the real values the thought writer and chooser receive, with no credentials.

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("environment-context-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	glade.world.set_process(false)
	await process_frame
	await process_frame
	var world: GladeWorld = glade.world
	var index := 0
	for i in world.cast.size():
		if world.cast[i].id == "marigold":
			index = i
	var marigold: GladeResident = world.cast[index]
	marigold.trail.clear()
	marigold.intent = "forage"

	# --- The thought request entry --------------------------------------------------------------
	var entry: Dictionary = world.perception(false, false, {"marigold": true})[0]
	check(entry.open_goal.label == "no open goal" and entry.current_action == str(GladeWorld.ACTIONS.forage[1]),
		"with no goal open the entry says so and names the current action (%s / %s)" % [entry.open_goal, entry.current_action])
	world.goal_progress.residents["marigold"] = {"goal": "core.forage_berries", "done": [], "started": world.minute,
		"failures": 0, "commitment": 0.0}
	entry = world.perception(false, false, {"marigold": true})[0]
	var goal: Dictionary = world.goal_ledger.goals["core.forage_berries"]
	check(entry.open_goal.label == goal.label and int(entry.open_goal.step) == 1 and int(entry.open_goal.of) >= 1
		and not str(entry.open_goal.doing).is_empty(), "an open goal gives its label, step n of m and the step (%s)" % entry.open_goal)
	for form in [0, 1]:
		for mode in [1, 2]:
			glade.brain.settings["prompt_form"] = form
			var prompt: Dictionary = glade.brain._prompt_context(_typed(entry), mode)[0]
			var text := JSON.stringify(prompt)
			check(text.to_lower().contains(str(goal.label).to_lower()) and text.contains("step") and text.to_lower().contains(str(entry.current_action).to_lower()),
				"prompt form %d, mode %d carries the open goal and current action" % [form, mode])
			if form == 1:
				check(str(prompt.situation).contains("Open goal: %s, step 1 of" % str(goal.label).to_lower())
					and str(prompt.situation).contains("Current action: "), "the prose names the open goal and action")
	world.goal_progress.residents.clear()
	glade.brain.settings["prompt_form"] = 1
	var idle: Dictionary = glade.brain._prompt_context(_typed(world.perception(false, false, {"marigold": true})[0]), 1)[0]
	check(str(idle.situation).contains("No open goal."), "the prose says when no goal is open")
	glade.brain.settings["prompt_form"] = 0

	# --- The Environment tab --------------------------------------------------------------------
	glade.brain.configure({"mode": 1, "model": "fixture-model", "thinking_style": 0, "share_note": true,
		"url": "http://127.0.0.1:1/v1/chat/completions", "chooser_enabled": true,
		"chooser_url": "http://127.0.0.1:11440", "chooser_sampling": 0}, "sk-test-secret-123")
	glade._configure_chooser()
	glade.chooser_timer.stop()
	marigold.last_action_result = "Heard a whisper of sk-test-secret-123 on the wind."
	glade.portrait_buttons[index].pressed.emit()
	await process_frame
	var tabs: TabContainer = glade.resident_tabs
	check(tabs.get_tab_title(5) == "Environment" and tabs.get_tab_count() == 6, "the Environment tab follows Goals")
	tabs.current_tab = 5
	glade._refresh_environment_tab(true)
	var text := "\n".join(_texts(glade.environment_content))
	check(text.contains("Thought writer receives") and text.contains("Chooser receives"), "values are grouped by who consumes them")
	var offered: Array = world.perception(false, false, {"marigold": true})[0].offered_actions
	check(not offered.is_empty() and text.contains("offered_actions: " + offered[0]) , "the offered action ids appear (%s)" % str(offered.slice(0, 2)))
	check(text.contains("world_context.time: ") and text.contains("world_context.open_goal.label: no open goal")
		and text.contains("world_context.current_action: "), "the context values the thought writer gets are listed")
	check(text.contains("option 1: ") and text.contains("state 1: Marigold is a gnome"), "the chooser's options and state text are listed")
	check(text.contains("[REDACTED]") and not text.contains("sk-test-secret-123"), "credentials never appear")
	for label: Label in _labels(glade.environment_content):
		if label.text.contains(": "):
			check(label.get_theme_font_size("font_size") <= 9, "values use tiny text")
			break
	var safe_area := Rect2(Vector2(18, 18), Vector2(viewport.size) - Vector2(36, 36)).grow(1)
	check(safe_area.encloses(glade.resident_panel.get_global_rect()), "the Environment tab fits at 1200x760")
	world.goal_progress.residents["marigold"] = {"goal": "core.forage_berries", "done": [], "started": world.minute,
		"failures": 0, "commitment": 0.0}
	glade._refresh_environment_tab(true)
	check("\n".join(_texts(glade.environment_content)).contains("world_context.open_goal.label: " + str(goal.label)),
		"the tab follows the live goal")

	glade.queue_free()
	viewport.queue_free()
	await process_frame
	DirAccess.remove_absolute(directory)
	print("Environment context checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _typed(entry: Dictionary) -> Array[Dictionary]:
	var list: Array[Dictionary] = [entry]
	return list

func _labels(node: Node) -> Array[Label]:
	var found: Array[Label] = []
	for child in node.get_children():
		if child is Label:
			found.append(child)
		found.append_array(_labels(child))
	return found

func _texts(node: Node) -> Array[String]:
	var found: Array[String] = []
	for label in _labels(node):
		found.append(label.text)
	return found

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
