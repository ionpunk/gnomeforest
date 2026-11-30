extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const OWL := preload("res://scripts/owl_resident.gd")
const OWL_ART := preload("res://art/owl.png")
const GLADE := preload("res://glade.tscn")
const NEST_TEST_OVERRIDE := Vector2(-400, 144)

var failed := 0
var checks := 0

func _initialize() -> void:
	await process_frame
	await _check_identity_profile_and_path()
	_check_save_and_legacy_default()
	await _check_profile_selection()
	print("Owl resident smoke: %d checks, %d failed" % [checks, failed])
	quit(1 if failed > 0 else 0)

func _check_identity_profile_and_path() -> void:
	var world := _open_world("owl-identity")
	var owl := world.get_node("Sable") as OWL
	check(world.cast.size() == 10 + VillagerCast.ids().size() and world.cast[3].id == "ripple" and world.cast[4] == owl,
		"Sable joins the cast after all existing residents without changing their order")
	check(owl.id == "owl" and owl.label == "Sable" and owl.species == "owl"
		and owl.nest == WORLD.OWL_NEST and owl.spot == WORLD.OWL_START,
		"Sable has a distinct identity, species, reachable starting point, and deep forest nest")
	check(owl.profile_rating("Chattiness") == 2 and owl.profile_rating("Openness") == 4
		and owl.profile_rating("Conscientiousness") == 4 and owl.profile_rating("Extraversion") == 2
		and owl.profile_rating("Agreeableness") == 4 and owl.profile_rating("Neuroticism") == 2
		and owl.profile_abilities().contains("deep forest trail"),
		"Sable has an authored six-trait profile and nest ability")
	var start_cell: Vector2i = world._cell(owl.spot)
	var nest_cell: Vector2i = world._cell(owl.nest)
	check(not world.map_grid.is_point_solid(start_cell) and not world.map_grid.is_point_solid(nest_cell)
		and world.map_grid.get_point_path(start_cell, nest_cell).size() > 1,
		"the owl can path from its western trail start to the deep forest nest")
	check(bool(owl.get_meta("nocturnal_schedule", false))
		and owl.intent.is_empty() and owl.trail.is_empty(),
		"Sable is wired for nocturnal scheduling and begins without a selected routine")
	var sheet := OWL_ART.get_image()
	check(OWL_ART.get_size() == Vector2(96, 128) and sheet.get_format() == Image.FORMAT_RGBA8,
		"the original owl sprite is a transparent 96 × 128 four-direction sheet")
	var poses_are_grounded := true
	var poses_are_distinct := true
	var directions := ["down", "left", "right", "up"]
	for row in 4:
		var poses: Array[PackedByteArray] = []
		for column in 3:
			var frame := sheet.get_region(Rect2i(column * 32, row * 32, 32, 32))
			var bounds := frame.get_used_rect()
			poses_are_grounded = poses_are_grounded and bounds.end.y == 30
			poses_are_grounded = poses_are_grounded and absi(bounds.get_center().x - 16) <= 2
			if frame.get_data() not in poses:
				poses.append(frame.get_data())
		poses_are_distinct = poses_are_distinct and poses.size() == 3
		var idle := owl.sprite_frames.get_frame_texture("idle_" + directions[row], 0) as AtlasTexture
		poses_are_grounded = poses_are_grounded and idle.atlas == OWL_ART
		poses_are_grounded = poses_are_grounded and idle.region == Rect2(32, row * 32, 32, 32)
	check(poses_are_grounded and poses_are_distinct,
		"all directions keep three distinct centered, grounded poses on the standard frame grid")
	world.free()

func _check_save_and_legacy_default() -> void:
	var directory := "user://owl-save-%d" % Time.get_ticks_usec()
	var world := _open_world_at(directory)
	var owl := world.get_node("Sable") as OWL
	owl.nest = NEST_TEST_OVERRIDE
	check(world.persist(), "save the owl and its selected reachable nest point")
	var journal := GladeJournal.new()
	journal.directory = directory
	var saved := journal.read("world")
	check(saved.actors.owl.nest == [NEST_TEST_OVERRIDE.x, NEST_TEST_OVERRIDE.y]
		and journal.write("world", saved), "world save stores Sable's nest coordinates separately")
	world.free()
	var reopened := _open_world_at(directory)
	var restored := reopened.get_node("Sable") as OWL
	check(restored.nest == NEST_TEST_OVERRIDE and restored.spot == WORLD.OWL_START,
		"reopening restores the saved nest independently from Sable's current position")
	reopened.free()
	saved = journal.read("world")
	saved.actors.owl.erase("nest")
	check(journal.write("world", saved), "prepare a legacy owl record without nest data")
	var legacy_actor := _open_world_at(directory)
	check((legacy_actor.get_node("Sable") as OWL).nest == WORLD.OWL_NEST,
		"legacy owl records default safely to the authored reachable nest")
	legacy_actor.free()
	saved = journal.read("world")
	saved.actors.erase("owl")
	check(journal.write("world", saved), "prepare an older save with no owl actor")
	var legacy_cast := _open_world_at(directory)
	var default_owl := legacy_cast.get_node("Sable") as OWL
	check(default_owl.nest == WORLD.OWL_NEST and default_owl.spot == WORLD.OWL_START,
		"pre-owl saves add Sable at the default reachable nest and start")
	legacy_cast.free()
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)

func _check_profile_selection() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = "user://owl-profile-%d" % Time.get_ticks_usec()
	viewport.add_child(glade)
	glade.world._interactive = false
	await process_frame
	var owl := glade.world.get_node("Sable") as OWL
	var index: int = glade.world.cast.find(owl)
	glade.portrait_buttons[index].pressed.emit()
	await process_frame
	check(index == 4 and glade.selected == index and glade.resident_panel.visible
		and glade.resident_portrait.texture == owl.portrait_texture()
		and glade.resident_attributes["Species"].text == "Owl"
		and glade.resident_attributes["Abilities"].text.contains("deep forest trail"),
		"choosing Sable opens the matching portrait and authored owl profile")
	viewport.free()

func _open_world(label: String) -> Node:
	return _open_world_at("user://owl-%s-%d" % [label, Time.get_ticks_usec()])

func _open_world_at(directory: String) -> Node:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	return world

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
