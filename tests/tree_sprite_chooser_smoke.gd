extends SceneTree

const GLADE := preload("res://glade.tscn")
const TREE_ART := preload("res://scripts/glade_tree_art.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		print("FAIL: " + message)

func _write_candidate(folder: String, name: String, color: Color, size: Vector2i) -> void:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.save_png(ProjectSettings.globalize_path("%s%s.png" % [folder, name]))

func _opaque_point(sprite: Sprite2D) -> Vector2:
	var image := sprite.texture.get_image()
	var size := image.get_size()
	for y in range(size.y - 1, -1, -1):
		for x in range(size.x):
			if image.get_pixel(x, y).a > 0.5:
				return sprite.to_global(Vector2(x, y) - Vector2(size) * 0.5)
	return sprite.global_position

func _pixel(prop: Dictionary) -> Color:
	return (prop.sprite as Sprite2D).texture.get_image().get_pixel(10, 10)

func _run() -> void:
	var directory := "user://tree-chooser-%d" % Time.get_ticks_usec()
	var candidates := directory + "/candidates/"
	TREE_ART.candidate_dir = candidates
	TREE_ART.reset_choice_state(directory + "/choices.json")

	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	var art: GladeTreeArt = glade.tree_art
	var feedback: GladePropFeedback = glade.world.terrain.prop_feedback
	_check(art != null, "the glade owns a tree art chooser")

	var trees: Array[Dictionary] = []
	for prop in feedback.props:
		if prop.kind == &"tree":
			trees.append(prop)
	_check(trees.size() >= 2, "the grove has trees")
	var subject: Dictionary = trees[0]
	var kind := art.kind_of(subject)
	var other: Dictionary = {}
	for prop in trees:
		if art.kind_of(prop) != kind:
			other = prop
			break
	_check(not other.is_empty(), "there is a tree of another kind")

	var footprints_before: Array = []
	for prop in trees:
		footprints_before.append([(prop.pivot as Node2D).global_position, prop.navigation_footprint])
	var obstacles_before: Array[Rect2] = glade.world.terrain.resident_navigation_obstacles()
	var default_pixel := _pixel(subject)

	# No folder at all: the chooser opens, says there is nothing, and the tree is untouched.
	_check(TREE_ART.candidate_ids(kind).is_empty(), "a missing folder has no candidates")
	var point := _opaque_point(subject.sprite)
	_check(art.open_chooser(point, Vector2i(50, 50)), "right-click on a tree with no folder still opens a menu")
	_check(art.chooser.item_count == 4 and art.chooser.is_item_disabled(1), "the menu reports no candidates and offers Rework art")
	art.chooser.hide()
	_check(TREE_ART.chosen_candidate(kind) == "", "no folder means no choice")
	_check(not art.open_chooser(Vector2(-9000, -9000), Vector2i(0, 0)), "empty ground opens no menu")

	# An existing but empty folder behaves the same.
	var folder := TREE_ART.kind_folder(kind)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	_check(TREE_ART.candidate_ids(kind).is_empty(), "an empty folder has no candidates")

	# Three candidates; one is a different size to prove the footprint stays put.
	_write_candidate(folder, "a_red", Color.RED, Vector2i(96, 96))
	_write_candidate(folder, "b_blue", Color.BLUE, Vector2i(96, 112))
	_write_candidate(folder, "c_green", Color.GREEN, Vector2i(96, 96))
	_check(TREE_ART.candidate_ids(kind) == ["a_red", "b_blue", "c_green"], "candidates are listed in order")
	_check(art.open_chooser(point, Vector2i(50, 50)), "right-click opens the chooser")
	# header, original, three looks, separator, three reject items
	_check(art.chooser.item_count == 11, "the menu lists original, looks, reject items and Rework art")
	_check(art.chooser.is_item_checked(1), "the original art is checked by default")
	art.chooser.hide()

	# Choose, persist and reload.
	art.choose_candidate(kind, "a_red")
	_check(TREE_ART.chosen_candidate(kind) == "a_red", "the choice is stored")
	_check(_pixel(subject).is_equal_approx(Color.RED), "the tree shows the chosen look")
	var same_kind_count := 0
	for prop in trees:
		if art.kind_of(prop) == kind:
			same_kind_count += 1
			_check(_pixel(prop).is_equal_approx(Color.RED), "every tree of the kind changes")
	_check(same_kind_count >= 1, "at least one tree changed")
	_check(_pixel(other).is_equal_approx(default_pixel) or not _pixel(other).is_equal_approx(Color.RED),
		"trees of other kinds are untouched")
	TREE_ART.reset_choice_state(directory + "/choices.json")
	_check(TREE_ART.chosen_candidate(kind) == "a_red", "the choice persists on disk")
	art.apply_all()
	_check(_pixel(subject).is_equal_approx(Color.RED), "a reload applies the saved look")

	# A taller candidate keeps placement and footprints.
	art.choose_candidate(kind, "b_blue")
	_check((subject.sprite as Sprite2D).offset.y == -8.0, "a taller look stays anchored on the trunk base")
	var index := 0
	var unchanged := true
	for prop in trees:
		unchanged = unchanged and [(prop.pivot as Node2D).global_position, prop.navigation_footprint] == footprints_before[index]
		index += 1
	_check(unchanged, "tree positions and footprints are unchanged")
	_check(glade.world.terrain.resident_navigation_obstacles() == obstacles_before, "navigation obstacles are unchanged")

	# Reject an unselected look: the file moves to rejected/, not deleted; the choice stays.
	_check(art.reject_candidate(kind, "c_green"), "an unselected look can be rejected")
	_check(TREE_ART.candidate_ids(kind) == ["a_red", "b_blue"], "the rejected look leaves the list")
	_check(FileAccess.file_exists("%srejected/%s/c_green.png" % [candidates, kind]), "the rejected file is kept")
	_check(TREE_ART.chosen_candidate(kind) == "b_blue", "rejecting another look keeps the choice")
	_check(not art.reject_candidate(kind, "c_green"), "a missing look cannot be rejected twice")

	# Reject the selected look: the kind reverts to the original art.
	_check(art.reject_candidate(kind, "b_blue"), "the selected look can be rejected")
	_check(TREE_ART.chosen_candidate(kind) == "", "rejecting the selected look clears the choice")
	_check(_pixel(subject).is_equal_approx(default_pixel), "the tree returns to the original art")
	_check((subject.sprite as Sprite2D).offset == Vector2.ZERO, "the offset resets with the original art")
	_check(FileAccess.file_exists("%srejected/%s/b_blue.png" % [candidates, kind]), "the selected file is kept too")

	# Rejecting the last candidates leaves a folder with none; a repeat name does not overwrite.
	_write_candidate(folder, "c_green", Color.GREEN, Vector2i(96, 96))
	_check(art.reject_candidate(kind, "c_green"), "a re-added look can be rejected again")
	_check(FileAccess.file_exists("%srejected/%s/c_green_2.png" % [candidates, kind]), "a repeat name is kept beside the first")
	art.request_reject(kind, "a_red")
	_check(art.confirm.visible or art.confirm.dialog_text.contains("a_red"), "rejecting asks for confirmation first")
	art.confirm.hide()
	_check(TREE_ART.candidate_ids(kind) == ["a_red"], "nothing moves until confirmed")
	_check(art.reject_candidate(kind, "a_red") and TREE_ART.candidate_ids(kind).is_empty(), "the last look can be rejected")
	_check(art.open_chooser(point, Vector2i(50, 50)) and art.chooser.item_count == 4, "a folder emptied by rejection reports no candidates")
	art.chooser.hide()

	# A saved choice whose file has vanished falls back quietly.
	TREE_ART.set_chosen_candidate(kind, "gone")
	_check(TREE_ART.chosen_candidate(kind) == "", "a choice with no file reads as the original art")

	print("Tree sprite chooser smoke: %d checks, %d failed" % [checks, failed])
	glade.free()
	quit(1 if failed > 0 else 0)
