extends SceneTree

const PROJECT := preload("res://scripts/shared_path_project.gd")
const WORLD := preload("res://scripts/world.gd")
const DAY := 1440

var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_helper_rules()
	await _check_real_meetings_and_saves()
	print("Shared path project smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _check_helper_rules() -> void:
	var system := PROJECT.new()
	var state: Dictionary = {}
	_check(system.select_pair(["pip", "himp", "pip"]) == ["himp", "pip"],
		"pair selection is canonical and independent of participant order")
	_check(system.observe_meeting(["pip", "himp"], 2, state), "first qualifying meeting starts a pending pair record")
	_check(state.pair == ["himp", "pip"] and state.first_meeting_day == 2
		and state.start_day == -1 and state.last_progress_day == -1 and state.stage == 0,
		"pending project stores the first meeting without advancing its stage")
	_check(not system.observe_meeting(["himp", "pip"], 2, state), "same-day meeting cannot start the project")
	_check(not system.observe_meeting(["himp", "bramble"], 3, state), "a different pair cannot advance the project")
	_check(system.observe_meeting(["pip", "himp"], 3, state), "same pair on a later day starts stage one")
	_check(state.stage == 1 and state.start_day == 3 and state.last_progress_day == 3,
		"project start and progress days are recorded")
	_check(not system.observe_meeting(["himp", "pip"], 3, state), "one real meeting per day advances at most once")
	_check(system.observe_meeting(["himp", "pip"], 4, state)
		and system.observe_meeting(["himp", "pip"], 5, state), "later day meetings advance through stages two and three")
	_check(not system.observe_meeting(["himp", "pip"], 6, state) and state.stage == 3,
		"the bounded project stops at stage three")
	_check(state.completion_day == 5,
		"the real final-stage meeting records its completion day once")
	var restored: Dictionary = system.restore_state(state)
	_check(restored.stage == 3 and restored.pair == ["himp", "pip"]
		and restored.start_day == 3 and restored.last_progress_day == 5
		and restored.completion_day == 5,
		"valid saved project restores its pair, stage, and completion day")
	var old_complete := state.duplicate(true)
	old_complete.erase("completion_day")
	_check(system.restore_state(old_complete).completion_day == -1,
		"legacy completed projects do not invent a completion day")
	_check(system.restore_state({}).is_empty(), "legacy data defaults to no shared path project")
	_check(system.restore_state({"pair": ["pip", "himp"], "stage": 1,
		"first_meeting_day": 2, "start_day": 3, "last_progress_day": 3}).is_empty(),
		"noncanonical or malformed pair data is rejected")
	_check(system.restore_state({"pair": ["himp", "missing"], "stage": 1,
		"first_meeting_day": 2, "start_day": 3, "last_progress_day": 3},
		["himp", "pip", "bramble"]).is_empty(), "save restore rejects unknown resident IDs")

func _check_real_meetings_and_saves() -> void:
	var directory := "user://shared-path-project-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var grum: GladeResident = world._conversation_resident("grum")
	var pip: GladeResident = world._conversation_resident("pip")
	var bramble: GladeResident = world._conversation_resident("bramble")
	for actor in world.cast:
		actor.intent = "forage"
		actor.spot = GladeWorld.LANDMARKS.home
		actor.trail.clear()
		actor.until = 100000
	var starting_hunger: Array[float] = [grum.hunger, pip.hunger, bramble.hunger]
	var starting_spots: Array[Vector2] = [grum.spot, pip.spot, bramble.spot]
	grum.intent = "social"
	pip.intent = "social"
	grum.spot = GladeWorld.LANDMARKS.stump
	pip.spot = GladeWorld.LANDMARKS.stump
	world.minute = 2 * DAY + 600
	world.last_social = world.minute - 46
	world._check_social()
	_check(world.shared_path_project.stage == 0 and world.shared_path_project.pair == ["grum", "pip"],
		"only a confirmed real stump meeting creates the pending project")
	world.minute += 60
	world.last_social = world.minute - 46
	world._check_social()
	_check(world.shared_path_project.stage == 0, "a second same-day meeting does not start progress")
	grum.intent = "forage"
	pip.intent = "forage"
	grum.spot = GladeWorld.LANDMARKS.home
	pip.spot = GladeWorld.LANDMARKS.home
	bramble.intent = "social"
	var moss: GladeResident = world._conversation_resident("moss")
	moss.intent = "social"
	bramble.spot = GladeWorld.LANDMARKS.stump
	moss.spot = GladeWorld.LANDMARKS.stump
	world.minute = 3 * DAY + 600
	world.last_social = world.minute - 46
	world._check_social()
	_check(world.shared_path_project.stage == 0, "an unrelated pair cannot advance the locked project")
	bramble.intent = "forage"
	bramble.spot = GladeWorld.LANDMARKS.home
	moss.intent = "forage"
	moss.spot = GladeWorld.LANDMARKS.home
	grum.intent = "social"
	pip.intent = "social"
	grum.spot = GladeWorld.LANDMARKS.stump
	pip.spot = GladeWorld.LANDMARKS.stump
	world.minute = 4 * DAY + 600
	world.last_social = world.minute - 46
	world._check_social()
	_check(world.shared_path_project.stage == 1 and world.shared_path_project.start_day == 4,
		"the locked pair starts its project only on their later-day real meeting")
	_check(grum.hunger == starting_hunger[0] and pip.hunger == starting_hunger[1]
		and bramble.hunger == starting_hunger[2] and grum.intent == "social"
		and pip.intent == "social" and grum.spot == GladeWorld.LANDMARKS.stump
		and pip.spot == GladeWorld.LANDMARKS.stump and bramble.spot == starting_spots[2],
		"project tracking does not change resident needs, intent, or routing positions")
	_check(world.persist(), "save the active shared path project")
	var saved: Dictionary = world.journal.read("world")
	_check(saved.get("shared_path_project", {}).get("stage", 0) == 1
		and saved.shared_path_project.pair == ["grum", "pip"], "save contains active pair and stage")
	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	_check(reopened.shared_path_project.stage == 1 and reopened.shared_path_project.last_progress_day == 4,
		"save and reopen preserve bounded progress")
	_check(not reopened.shared_path_project_system.observe_meeting(["grum", "pip"], 4,
		reopened.shared_path_project), "reopened same-day meeting cannot duplicate progress")
	reopened.minute = 5 * DAY + 600
	reopened.last_social = reopened.minute - 46
	reopened._conversation_resident("grum").intent = "social"
	reopened._conversation_resident("pip").intent = "social"
	reopened._conversation_resident("grum").spot = GladeWorld.LANDMARKS.stump
	reopened._conversation_resident("pip").spot = GladeWorld.LANDMARKS.stump
	reopened._check_social()
	_check(reopened.shared_path_project.stage == 2 and reopened.shared_path_project.last_progress_day == 5,
		"reopened project advances from a later-day real meeting")
	reopened.minute = 5 * DAY + 700
	reopened.last_social = reopened.minute - 46
	reopened._check_social()
	_check(reopened.shared_path_project.stage == 2, "same-day follow-up meeting cannot advance twice")
	world.journal.write("world", {"minute": world.minute, "visits": world.visits,
		"saved_at": Time.get_unix_time_from_system()})
	var legacy := WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	_check(legacy.shared_path_project.is_empty(), "legacy save without project state restores empty")
	legacy.free()
	reopened.free()
	world.free()
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
