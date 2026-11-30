extends SceneTree

# The per-resident goal and action history behind the Goals tab: records goal start, steps, completion,
# abandon and replacement, plain action picks, the bound, saving, legacy saves, and the tab's content.

const WORLD := preload("res://scripts/world.gd")
const GLADE := preload("res://glade.tscn")
const HISTORY := preload("res://scripts/goal_history.gd")
const TEST_PACK := """{
  "schema_version": 1, "pack": "test",
  "goals": [
    {"id": "test.chain", "label": "Garden round", "category": "garden", "tags": ["work"],
     "description": "Three passes over the beds.", "who": {"ids": ["marigold"]},
     "steps": [{"action": "core.tend_plot", "repeat": 3}], "cooldown_minutes": 60}
  ]
}"""

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://goal-history-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	_load_test_goals(world)
	var marigold: GladeResident = world._conversation_resident("marigold")
	_idle(marigold, 10.0)

	# --- A goal starts, advances and completes ---------------------------------------------------
	world.apply_thoughts({"marigold": {"thought": "Round.", "goal": "test.chain"}}, {"marigold": ["garden"]})
	var view: Dictionary = world.goal_history.view("marigold", world.goal_ledger)
	check(str(view.current.get("label", "")) == "Garden round" and view.current.status == "open"
		and int(view.current.reached) == 1 and int(view.current.total) == 3,
		"a started goal is the current entry at step 1 of 3 (%s)" % str(view.current))
	var rows: Array = view.current.steps
	check(rows.size() == 1 and rows[0].state == "current" and int(rows[0].count) == 1 and int(rows[0].repeat) == 3,
		"the checklist marks the repeating step current with its count (%s)" % str(rows))
	_idle(marigold, 10.0)
	world._continue_active_goals()
	_idle(marigold, 10.0)
	world._continue_active_goals()
	# The last step was accepted and is still running: the tab keeps the goal open and shows that step current.
	marigold.until = world.minute + 20
	view = world.goal_history.view("marigold", world.goal_ledger, true)
	check(str(view.current.get("label", "")) == "Garden round" and view.current.steps[0].state == "current",
		"a goal whose last step is still running stays the current goal (%s)" % str(view.current))
	marigold.trail.clear()
	marigold.until = world.minute
	world._flush_finished_goals()
	view = world.goal_history.view("marigold", world.goal_ledger)
	check(view.current.is_empty() and view.past.size() == 1 and view.past[0].status == "completed"
		and int(view.past[0].reached) == 3 and rows.size() == 1,
		"finishing the last step moves the goal to history as completed (%s)" % str(view.past))
	check(world.goal_history.view("marigold", world.goal_ledger).past[0].steps[0].state == "done",
		"a completed goal shows every step done")

	# --- An abandon records the reason -----------------------------------------------------------
	world.goal_progress.last_done.marigold.clear()
	_idle(marigold, 10.0)
	world.apply_thoughts({"marigold": {"thought": "Round.", "goal": "test.chain"}}, {"marigold": ["garden"]})
	_idle(marigold, 85.0)
	world._continue_active_goals()
	view = world.goal_history.view("marigold", world.goal_ledger)
	check(view.current.is_empty() and view.past[0].status == "abandoned" and view.past[0].reason == "hunger grew sharp"
		and int(view.past[0].reached) == 1, "a hunger abandon is recorded with its reason and the step reached")

	# --- A plain action pick is a one-line entry, and a pick replaces an open goal ---------------
	world.goal_progress.last_done.marigold.clear()
	_idle(marigold, 10.0)
	world.apply_thoughts({"marigold": {"thought": "Round.", "goal": "test.chain"}}, {"marigold": ["garden"]})
	_idle(marigold, 10.0)
	var request := {"offered_actions": ["garden"]}
	var outcome := world.apply_choice("marigold", {"id": "garden", "kind": "action"}, request)
	check(bool(outcome.applied), "the chooser's plain pick is applied (%s)" % str(outcome))
	view = world.goal_history.view("marigold", world.goal_ledger)
	check(view.past[0].kind == "action" and view.past[0].action == "garden" and view.past[1].status == "replaced",
		"the plain action is newest and the open goal it displaced shows as replaced (%s)" % str(view.past.slice(0, 2)))
	_idle(marigold, 10.0)
	world.apply_thoughts({"marigold": {"thought": "Again.", "action": "garden"}}, {"marigold": ["garden"]})
	check(world.goal_history.view("marigold", world.goal_ledger).past[0].kind == "action",
		"a model pick of a plain action is recorded too")

	# --- The bound -------------------------------------------------------------------------------
	world.goal_history.begin("marigold", "test.chain", "Garden round", world.minute)
	for index in 30:
		world.goal_history.action("marigold", "garden", "Tend the garden", world.minute + index)
	var list: Array = world.goal_history.entries.marigold
	check(list.size() == HISTORY.MAX_ENTRIES, "history keeps at most %d entries (%d)" % [HISTORY.MAX_ENTRIES, list.size()])
	check(not world.goal_history.open_entry("marigold").is_empty(), "the bound never drops the open goal")
	world.goal_history.finish("marigold", "replaced", "test", world.minute)

	# --- Save and reopen -------------------------------------------------------------------------
	world.goal_history.begin("marigold", "test.chain", "Garden round", world.minute, ["core.tend_plot"])
	world.goal_progress.residents["marigold"] = {"goal": "test.chain", "done": ["core.tend_plot"],
		"started": world.minute, "failures": 0, "commitment": 0.33}
	var expected_count: int = (world.goal_history.entries.marigold as Array).size()
	check(world.persist(), "the world saves")
	world.free()
	await process_frame
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	_load_test_goals(reopened)
	var saved: Dictionary = reopened.journal.read("world")
	reopened.goal_history.restore(saved.get("goal_history"))
	reopened.goal_progress = reopened.goal_ledger.restore_progress(saved.get("goal_ledger"))
	reopened.goal_history.reconcile(reopened.goal_progress.residents, reopened.goal_ledger, reopened.minute)
	check((reopened.goal_history.entries.marigold as Array).size() == expected_count
		and not reopened.goal_history.open_entry("marigold").is_empty(), "the history survives a save with its open goal")

	# --- Legacy and bad saves --------------------------------------------------------------------
	var legacy = HISTORY.new()
	legacy.restore(null)
	check(legacy.entries.is_empty(), "a save with no history loads empty")
	legacy.reconcile({"marigold": {"goal": "test.chain", "done": ["core.tend_plot"], "started": 5}}, reopened.goal_ledger, 50)
	check(legacy.open_entry("marigold").get("goal") == "test.chain" and legacy.open_entry("marigold").done.size() == 1,
		"an open goal from a legacy save gets a history entry")
	legacy.restore({"schema": 1, "residents": {"marigold": [{"kind": "goal"}, 5, {"kind": "action", "action": "den",
		"label": "Rest", "started": 3}], "bad": "x"}})
	check((legacy.entries.marigold as Array).size() == 1 and not legacy.entries.has("bad"),
		"malformed history entries are dropped on load")
	legacy.restore({"schema": 99, "residents": {"marigold": []}})
	check(legacy.entries.is_empty(), "a newer history schema is ignored")
	reopened.free()
	await process_frame

	await _check_tab(directory)
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Goal history checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_tab(parent: String) -> void:
	var directory := parent.path_join("tab")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	glade.world._interactive = false
	var index := 0
	for i in glade.world.cast.size():
		if glade.world.cast[i].id == "marigold":
			index = i
	glade.portrait_buttons[index].pressed.emit()
	await process_frame
	var tabs: TabContainer = glade.resident_tabs
	check(tabs.get_tab_title(4) == "Goals", "the Goals tab follows Journal")
	tabs.current_tab = 4
	check(_texts(glade.goals_content).has("No goals or actions chosen yet."), "an empty history shows the empty state")
	var world: GladeWorld = glade.world
	var goal_id := "core.forage_berries"
	check(world.goal_ledger.goals.has(goal_id), "the shipped berry goal exists")
	world.goal_history.begin("marigold", goal_id, "Forage at the berry patch", 100, ["core.pick_berries"])
	world.goal_history.finish("marigold", "abandoned", "Wolfy came near", 140)
	world.goal_history.action("marigold", "forage", "Forage for berries", 150)
	world.goal_history.begin("marigold", "test.missing", "Old mod goal", 160, [])
	world.goal_history.finish("marigold", "completed", "", 170)
	world.goal_history.begin("marigold", goal_id, "Forage at the berry patch", 200, [])
	glade._refresh()
	await process_frame
	var text := "\n".join(_texts(glade.goals_content))
	check(text.contains("Current goal") and text.contains("Forage at the berry patch") and text.contains("[>]"),
		"the current goal shows with its current step marked")
	check(text.find("Current goal") < text.find("Earlier") and text.contains("Abandoned: Wolfy came near")
		and text.contains("Action: forage for berries") and text.contains("Completed"),
		"earlier goals show how they ended, with plain actions as one-liners")
	check(text.find("Action: forage") < text.find("Abandoned: Wolfy"), "history is newest first")
	check(text.contains("[x]"), "a done step is ticked")
	var safe_area := Rect2(Vector2(18, 18), Vector2(viewport.size) - Vector2(36, 36)).grow(1)
	check(safe_area.encloses(glade.resident_panel.get_global_rect()), "the Goals tab fits at 1200x760")
	check(glade.goals_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "the Goals tab only scrolls vertically")
	world.goal_history.finish("marigold", "completed", "", 210)
	glade._refresh()
	check(_texts(glade.goals_content).has("No goal right now."), "the tab refreshes live when the goal ends")
	glade.free()
	viewport.free()

func _texts(node: Node) -> Array[String]:
	var found: Array[String] = []
	for child in node.get_children():
		if child is Label:
			found.append((child as Label).text)
		found.append_array(_texts(child))
	return found

func _load_test_goals(world: GladeWorld) -> void:
	var sources := {"res://resources/goals/test/test.json": TEST_PACK}
	for path: String in ["res://resources/goals/vocabulary.json", "res://resources/goals/core/garden.json"]:
		sources[path] = FileAccess.get_file_as_string(path)
	world.goal_ledger.load_sources(sources,
		{"known_places": WORLD.LANDMARKS.keys(), "known_items": WORLD.INVENTORY_ITEMS.keys()})

func _idle(actor: GladeResident, hunger: float) -> void:
	actor.trail.clear()
	actor.until = -1
	actor.hunger = hunger

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
