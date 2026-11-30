extends SceneTree

# Field mice on the hunters' patrol grounds (Kevin 2026-11-30): code-drawn ambience that scurries;
# Scratchy, Wolfy and Rowan may choose to catch one when hungry; the stock regrows and is saved.

const WORLD := preload("res://scripts/world.gd")
const MICE := preload("res://scripts/field_mice.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://field-mice-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var mice: Node2D = world.field_mice
	check(mice != null and mice.mice.size() == 9, "nine mice live on the three hunting grounds")
	var start: Vector2 = mice.mice[0].spot
	for i in 120:
		mice._process(1.0 / 30.0)
	var moved := false
	for mouse: Variant in mice.mice:
		moved = moved or mouse.spot.distance_to(mouse.anchor) > 0.5
	check(moved, "the mice scurry about")
	var rowan: GladeResident = world._conversation_resident("rowan")
	var pip: GladeResident = world._conversation_resident("pip")
	rowan.hunger = 10.0
	check(not world._can_do(rowan, "catch_mouse"), "a fed fox leaves the mice alone")
	rowan.hunger = 70.0
	check(world._can_do(rowan, "catch_mouse") and not world._can_do(pip, "catch_mouse"),
		"a hungry fox may hunt; the rabbit may not")
	check(not world._route_for_action(rowan, "catch_mouse").is_empty(), "the fox can reach its hunting ground")
	rowan.spot = WORLD.LANDMARKS.thicket_path
	rowan.intent = "catch_mouse"
	world._arrive(rowan)
	check(int(world.prey_stock.mouse_thicket_path) == 2 and rowan.hunger < 70.0
		and mice.present_in("thicket_path") == 2, "a catch eases hunger and one mouse disappears")
	for i in 2:
		rowan.intent = "catch_mouse"
		world._arrive(rowan)
	rowan.hunger = 70.0
	check(not world._can_do(rowan, "catch_mouse"), "with every mouse caught there is nothing to hunt")
	var scratchy: GladeResident = world._conversation_resident("scratchy")
	scratchy.hunger = 70.0
	check(world._can_do(scratchy, "catch_mouse"), "the cat's own ground still has mice")
	world.minute += WORLD.PREY_REGROW_MINUTES + 1
	world._regrow_prey()
	check(int(world.prey_stock.mouse_thicket_path) == 1 and mice.present_in("thicket_path") == 1,
		"a mouse returns after a while")
	check(world.persist(), "save")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.field_mice.present_in("thicket_path") == int(reopened.prey_stock.mouse_thicket_path),
		"mouse numbers survive a reopen")
	reopened.free()
	print("Field mice smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
