extends SceneTree

# Soak: every resident who is ready picks a random offered action (a stand-in for the model, test
# only) for three game days, starting with a stocked world (letters at the post, a mended punt, a
# hand lantern for Tobias, remedies on Marigold's shelf). Catches runtime errors in the action,
# routing and arrival paths; checks that most of the overnight actions were actually taken.

const WORLD := preload("res://scripts/world.gd")
const DAYS := 3
const WATCHED := ["drink", "collect_post", "deliver_post", "play_playground", "tell_story", "hear_story",
	"light_lane_lantern", "pole_the_punt", "bake_bread", "share_bread", "eat_commons_bread", "bring_remedy",
	"visit_window", "stitch_quilt", "dry_remedy", "write_down_story", "sort_samples"]

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://village-soak-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	seed(12345)
	world.notes = [
		{"text": "For Wren.", "minute": 0, "read": false, "to": "wren"},
		{"text": "For Grum.", "minute": 0, "read": false, "to": "grum"},
	]
	world.villager_crafts["punt_planks"] = 8
	world.villager_crafts["remedies"] = 3
	world.try_add_inventory_item("tobias", WORLD.HAND_LANTERN)
	var started := {}
	var offered := {}
	var taken := {}
	var start_minute: int = world.minute
	while world.minute < start_minute + DAYS * 1440:
		if world.minute % 3 == 0:
			var contexts := world.perception(false, true)
			var batch := {}
			var requests := {}
			for context: Dictionary in contexts:
				var options: Array = context.get("offered_actions", [])
				for option: Variant in options:
					offered[str(option)] = int(offered.get(str(option), 0)) + 1
				if options.is_empty():
					continue
				var pick := str(options[randi() % options.size()])
				batch[context.id] = {"thought": "Soak test pick.", "action": pick}
				requests[context.id] = context
			if not batch.is_empty():
				world.apply_thoughts(batch, {}, requests)
				for id: String in batch:
					for actor in world.cast:
						if actor.id == id and actor.intent == batch[id].action:
							started[actor.intent] = int(started.get(actor.intent, 0)) + 1
		world.advance()
		for event: Dictionary in world.events.slice(0, 2):
			var text := str(event.text)
			for key: String in ["drank", "collected", "delivered a letter", "played", "began telling", "heard Hazel",
					"lit the jar-lantern post", "poled the old punt", "baked", "left", "ate a loaf", "remedy",
					"window", "nosed around"]:
				if text.contains(key):
					taken[key] = true
	var started_watched := 0
	for action: String in WATCHED:
		if started.has(action):
			started_watched += 1
	print("soak: started ", started.keys().size(), " kinds of action; watched started: ", started_watched, " of ", WATCHED.size())
	print("soak: watched started: ", WATCHED.filter(func(a: String) -> bool: return started.has(a)))
	print("soak: events seen: ", taken.keys())
	for action: String in WATCHED:
		print("soak offered ", action, ": ", offered.get(action, 0))
	check(started_watched >= WATCHED.size() / 2, "most overnight actions were started (%d of %d)" % [started_watched, WATCHED.size()])
	check(taken.size() >= 5, "several overnight outcomes happened (%s)" % str(taken.keys()))
	check(world.persist(), "the soaked world saves")
	world.free()
	print("village_soak_smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
