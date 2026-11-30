extends SceneTree

const GLADE := preload("res://glade.tscn")
const VILLAGE := preload("res://scripts/glade_village.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		print("FAIL: " + message)

func _run() -> void:
	var directory := "user://village-chooser-%d" % Time.get_ticks_usec()
	var candidates := directory + "/candidates/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(candidates + "house_ashbark"))
	# Two candidates: the first is the pick (red), the second the alternative (blue).
	for entry in [["01", Color.RED], ["02", Color.BLUE]]:
		var image := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		image.fill(entry[1])
		image.save_png(ProjectSettings.globalize_path(candidates + "house_ashbark/%s.png" % entry[0]))
	VILLAGE.candidate_dir = candidates
	VILLAGE.reset_choice_state(directory + "/choices.json")
	VILLAGE._candidate_index = {"house_ashbark": {"pick": "01", "candidates": ["01", "02"]}}

	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	var village: GladeVillage = glade.world.terrain.village

	var ashbark: GladeVillage.VillageProp
	for prop in village.props:
		if prop.sprite_id == "house_ashbark":
			ashbark = prop
	_check(ashbark != null and ashbark.texture != null, "house_ashbark has art")
	_check(VILLAGE.chosen_candidate("house_ashbark") == "", "no choice means the default pick")

	# Right-click on the sprite opens a menu with both looks and the pick checked.
	var inside := ashbark.global_position + Vector2(0, -40)
	_check(village.prop_at(inside) == ashbark, "a point on the sprite finds the prop")
	_check(village.prop_at(ashbark.global_position + Vector2(400, 0)) == null, "empty ground finds no prop")
	_check(village.open_chooser(inside, Vector2i(100, 100)), "right-click opens the chooser")
	_check(village.chooser.item_count == 5, "chooser lists a header, two looks and Rework art")
	_check(village.chooser.is_item_checked(1) and not village.chooser.is_item_checked(2), "the default look is checked")
	village.chooser.hide()

	# Choosing the second look swaps the texture, persists, and survives a reload.
	village.choose_candidate("house_ashbark", "02")
	_check(VILLAGE.chosen_candidate("house_ashbark") == "02", "the choice is stored")
	_check(ashbark.texture.get_image().get_pixel(10, 10).is_equal_approx(Color.BLUE), "the sprite shows the chosen look")
	VILLAGE.reset_choice_state(directory + "/choices.json")
	_check(VILLAGE.chosen_candidate("house_ashbark") == "02", "the choice persists on disk")

	# Choosing the default clears the stored choice.
	village.choose_candidate("house_ashbark", "01")
	_check(VILLAGE.chosen_candidate("house_ashbark") == "", "choosing the pick clears the override")
	_check(not ashbark.texture.get_image().get_pixel(10, 10).is_equal_approx(Color.BLUE), "the sprite returns to the default pick art")

	# Sprites with one candidate or none do not open a menu.
	var placeholder: GladeVillage.VillageProp
	for prop in village.props:
		if prop.texture == null:
			placeholder = prop
			break
	_check(placeholder == null or not village.open_chooser(placeholder.global_position + Vector2(0, -8), Vector2i(0, 0)),
		"placeholders have no chooser")

	print("Village chooser smoke: %d checks, %d failed" % [checks, failed])
	glade.free()
	quit(1 if failed > 0 else 0)
