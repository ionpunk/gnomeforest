extends SceneTree

# Sleepers write no thoughts but still get soft chooser check-ins: every SLEEP_CHECKIN_MINUTES, and at
# once for a threat, a note, rain or morning. "Keep sleeping" changes nothing; any other legal pick wakes them.

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("sleep-checkin-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.set_process(false)
	await process_frame
	var world: GladeWorld = glade.world
	var marigold := _sleep(world)
	var wolfy: GladeResident = world._conversation_resident("wolfy")
	wolfy.spot = Vector2(5000, 5000)

	check(world.is_sleeping(marigold) and not world.is_sleeping(wolfy),
		"a resting resident that is not travelling is sleeping")
	marigold.trail = [Vector2(1, 1)]
	check(not world.is_sleeping(marigold), "a resident walking to bed is not sleeping yet")
	marigold.trail.clear()
	check(world.is_sleep_action("den") and not world.is_sleep_action("forage"), "den counts as a sleep action, foraging does not")

	world.chooser_checkins = false
	world._update_sleep_checkins()
	check(world.sleep_checkin_due.is_empty(), "with the chooser off there are no sleep check-ins")
	world.chooser_checkins = true
	world._update_sleep_checkins()
	check(world.sleep_checkin_due.is_empty(), "a sleeper that just lay down is not due")
	world.minute += GladeWorld.SLEEP_CHECKIN_MINUTES - 1
	world._update_sleep_checkins()
	check(not world.sleep_checkin_due.has("marigold"), "not due before the interval")
	world.minute += 1
	world._update_sleep_checkins()
	check(str(world.sleep_checkin_due.get("marigold", "")) == "a while has passed", "due after the interval (%s)" % str(world.sleep_checkin_due))

	# The chooser sees Keep sleeping first, then the legal actions; the batch includes the sleeper.
	check(world._inference_batch_ids(1).has("marigold"), "a sleeper at a check-in joins the decision queue")
	var entry: Dictionary = world.perception(false, false, {"marigold": true})[0]
	var options := world.chooser_options(marigold, entry)
	check(options[0].kind == "continue" and options[0].label == "Keep sleeping" and options.size() > 1,
		"Keep sleeping is offered first beside the legal actions (%s)" % str(options.slice(0, 2)))
	var until_before := marigold.until
	var kept := world.apply_choice("marigold", {"id": options[0].id, "kind": "continue"}, entry)
	check(bool(kept.applied) and marigold.intent == "den" and marigold.until == until_before
		and not world.sleep_checkin_due.has("marigold"), "keeping sleep changes nothing and clears the check-in")
	world._update_sleep_checkins()
	check(world.sleep_checkin_due.is_empty(), "the next check-in waits a full interval")

	# Threats are immediate, once per threat.
	wolfy.spot = marigold.spot + Vector2(10, 0)
	world._update_sleep_checkins()
	check(str(world.sleep_checkin_due.get("marigold", "")) == "Wolfy came near", "Wolfy near triggers an immediate check-in")
	world.apply_choice("marigold", {"id": options[0].id, "kind": "continue"}, entry)
	world._update_sleep_checkins()
	check(world.sleep_checkin_due.is_empty(), "the same threat does not ask again at once")
	wolfy.spot = Vector2(5000, 5000)
	world._update_sleep_checkins()
	wolfy.spot = marigold.spot + Vector2(10, 0)
	world._update_sleep_checkins()
	check(world.sleep_checkin_due.has("marigold"), "a returning threat asks again")
	world.apply_choice("marigold", {"id": options[0].id, "kind": "continue"}, entry)
	wolfy.spot = Vector2(5000, 5000)
	world._update_sleep_checkins()
	marigold.hunger = 80.0
	world._update_sleep_checkins()
	check(str(world.sleep_checkin_due.get("marigold", "")) == "hunger grew sharp", "sharp hunger triggers a check-in")
	world.apply_choice("marigold", {"id": options[0].id, "kind": "continue"}, entry)
	marigold.hunger = 10.0
	world._update_sleep_checkins()
	world.minute += 1
	world.notes.append({"to": "marigold", "read": false, "minute": world.minute, "text": "Come by the stump."})
	world._update_sleep_checkins()
	check(str(world.sleep_checkin_due.get("marigold", "")) == "a note arrived", "a note arriving triggers a check-in")
	world.apply_choice("marigold", {"id": options[0].id, "kind": "continue"}, entry)
	world.notes.clear()
	world._sleep_since.clear()
	world._sleep_checked_at.clear()
	world.minute = GladeWorld.DAY + 5 * 60 + 50
	world._update_sleep_checkins()
	world.minute += 11
	world._update_sleep_checkins()
	check(str(world.sleep_checkin_due.get("marigold", "")) == "morning came", "morning triggers a check-in for a day sleeper")

	# Waking is a normal pick through the usual validation.
	entry = world.perception(false, false, {"marigold": true})[0]
	var wake := ""
	for candidate: String in entry.offered_actions:
		if not world.is_sleep_action(candidate) and GladeWorld.ACTIONS.has(candidate):
			wake = candidate
			break
	check(not wake.is_empty(), "a legal waking action exists (%s)" % str(entry.offered_actions))
	var woke := world.apply_choice("marigold", {"id": wake, "kind": "action"}, entry)
	check(bool(woke.applied) and marigold.intent == wake and not world.is_sleeping(marigold)
		and not world.sleep_checkin_due.has("marigold"), "a normal pick wakes the sleeper (%s)" % str(woke))
	var refused := _sleep(world)
	world.sleep_checkin_due["marigold"] = "a while has passed"
	var bad := world.apply_choice("marigold", {"id": "not_offered", "kind": "action"}, entry)
	check(not bool(bad.applied) and world.is_sleeping(refused), "a refused pick leaves the sleeper asleep")

	# No thought for a sleeper.
	glade.brain.settings["mode"] = 1
	glade.pending_thoughts["marigold"] = {"id": "den", "label": "Rest", "kind": "action", "serial": 1}
	check(glade._chosen_thought_context().is_empty() and not glade.pending_thoughts.has("marigold"),
		"no thought request is built for a sleeper and its pending thought is dropped")
	check(marigold.thought_bubble == null or not marigold.thought_bubble.visible, "the thought bubble stays hidden")

	glade.queue_free()
	await process_frame
	DirAccess.remove_absolute(directory)
	print("Sleep check-in checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

# Only Marigold is asleep in her den; everyone else is busy for a long while.
func _sleep(world: GladeWorld) -> GladeResident:
	var marigold: GladeResident = null
	for actor: GladeResident in world.cast:
		actor.trail.clear()
		actor.until = world.minute + 100000
		actor.intent = "pond_swim" if actor is GladeWorld.POND_FISH else "forage"
		if actor.id == "marigold":
			marigold = actor
			actor.intent = "den"
			actor.hunger = 10.0
	return marigold

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
