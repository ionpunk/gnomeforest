extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://letter-goal-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	world.minute = 3 * world.DAY + 9 * 60
	world.inference_batch_limit = 99
	var grum: GladeResident = world._conversation_resident("grum")
	var alder: GladeResident = world._conversation_resident("alder")
	grum.hunger = 20.0
	check(world.leave_note("Grum, could you mine some stone at the ridge today?", "grum"), "a letter is left for Grum")
	# Unread letters offer reading but never show their text.
	var before := _context(world, "grum", true)
	check(not before.has("visitor_note") and before.mailbox.unread_count == 1,
		"an unread letter shows the model only that mail is waiting")
	grum.spot = GladeWorld.LANDMARKS.post
	grum.intent = "read"
	world._arrive(grum)
	# Sharing is opt-in: off keeps the letter private, on shows it to its addressee only.
	check(not _context(world, "grum", false).has("visitor_note"), "with sharing off the read letter stays private")
	var shared := _context(world, "grum", true)
	check(str(shared.get("visitor_note", "")).contains("mine some stone")
		and not _context(world, "alder", true).has("visitor_note"),
		"with sharing on only the addressee sees the letter text")
	# The model may answer with a ledger goal; the ledger validates it against the live world.
	grum.trail.clear()
	grum.until = world.minute
	grum.spot = GladeWorld.LANDMARKS.mine
	var offered: Array = shared.get("goal_ledger", [])
	var goal_ids: Array = offered.map(func(goal: Dictionary) -> String: return str(goal.id))
	check(goal_ids.has("core.mine_stone"), "the ledger offers Grum a mining goal (%s)" % str(goal_ids))
	var outcomes: Array[Dictionary] = []
	world.apply_thoughts({"grum": {"thought": "A letter about the ridge; I will go.", "goal": "core.mine_stone"}},
		{"grum": offered.map(func(goal: Dictionary) -> String: return str(goal.id))}, {}, outcomes)
	var ledger_verdict: Dictionary = {}
	for outcome: Dictionary in outcomes:
		if outcome.get("resident") == "grum":
			ledger_verdict = outcome.get("ledger", {})
	check(not ledger_verdict.is_empty(), "the goal reply went through the ledger validator")
	var invented := {}
	world.apply_thoughts({"grum": {"thought": "I will conjure a feast.", "goal": "core.conjure_feast"}}, {}, {}, [])
	check(not world.goal_ledger.goals.has("core.conjure_feast"), "a goal that is not in the ledger cannot be invented by a letter")
	world.free()
	print("Letter to goal smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _context(world: GladeWorld, id: String, share: bool) -> Dictionary:
	for entry: Dictionary in world.perception(share):
		if entry.id == id:
			return entry
	return {}

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
