extends SceneTree

# Novelty weight (Kevin 2026-11-30): crafts, talks and personal goals weigh up to 3x in the chooser's
# draw when not done for a while, 1x right after; generic options stay 1x. Recollections reach the
# prompt only one window in three, but always show in the journal.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://novelty-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 10 * 60
	var wren: GladeResident = world._conversation_resident("wren")
	wren.hunger = 10.0
	wren.intent = ""
	wren.until = 0
	wren.trail.clear()
	check(is_equal_approx(world.novelty_weight(wren, "stitch_quilt", "action"), WORLD.NOVELTY_MAX)
		and is_equal_approx(world.novelty_weight(wren, "fern", "action"), 1.0)
		and is_equal_approx(world.novelty_weight(wren, "wren.stitch_a_square", "goal"), WORLD.NOVELTY_MAX)
		and is_equal_approx(world.novelty_weight(wren, "core.wander_the_fern", "goal"), 1.0)
		and is_equal_approx(world.novelty_weight(wren, "talk_juni", "action"), WORLD.NOVELTY_MAX),
		"own pursuits start at the full novelty weight, generic options at 1")
	world._mark_done(wren, "stitch_quilt")
	check(is_equal_approx(world.novelty_weight(wren, "stitch_quilt", "action"), 1.0), "right after a craft its weight is 1")
	world.minute += WORLD.NOVELTY_MINUTES / 2
	var half := world.novelty_weight(wren, "stitch_quilt", "action")
	world.minute += WORLD.NOVELTY_MINUTES
	check(half > 1.0 and half < WORLD.NOVELTY_MAX
		and is_equal_approx(world.novelty_weight(wren, "stitch_quilt", "action"), WORLD.NOVELTY_MAX),
		"the weight grows back over twelve game hours")
	var context: Dictionary = {}
	for entry: Dictionary in world.perception(false):
		if entry.id == "wren":
			context = entry
	var options := world.chooser_options(wren, context)
	var quilt_weight := 0.0
	var fern_weight := 0.0
	for option: Dictionary in options:
		if option.id == "stitch_quilt":
			quilt_weight = float(option.get("weight", 1.0))
		if option.id == "fern":
			fern_weight = float(option.get("weight", 1.0))
	check(quilt_weight > 1.0 and is_equal_approx(fern_weight, 1.0), "the chooser's options carry the weights")
	var weighted := GladeChooser.weigh([0.5, 0.5], [{"weight": 3.0}, {"weight": 1.0}])
	check(is_equal_approx(float(weighted[0]), 0.75), "the chooser multiplies them into its probabilities")
	wren.last_item_action = "forage"
	var shown := 0
	for window in 6:
		world.minute = window * WORLD.RECOLLECTION_WINDOW + 5
		if world.recent_memories(wren, true).has(WORLD.ITEM_RECOLLECTIONS.forage):
			shown += 1
		check(world.recent_memories(wren).has(WORLD.ITEM_RECOLLECTIONS.forage), "the journal always shows the recollection")
	check(shown == 2, "the prompt carries the recollection in one window of three (%d of 6)" % shown)
	world.free()
	print("Novelty weight smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
