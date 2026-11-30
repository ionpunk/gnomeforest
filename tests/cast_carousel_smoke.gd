extends SceneTree

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://cast-carousel-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	var button := glade.find_child("AboutCharactersButton", true, false) as Button
	check(button != null and button.is_visible_in_tree(), "the About button is on the HUD")
	check(viewport.get_visible_rect().encloses(button.get_global_rect()), "the About button fits the window")
	button.pressed.emit()
	await process_frame
	var carousel: CastCarousel = glade.cast_carousel
	check(carousel != null and carousel.visible, "the About button opens the carousel")
	var resident_count: int = glade.world.cast.size()
	check(carousel.entries.size() == resident_count and resident_count >= 8 + 10,
		"the carousel lists every resident, villagers included")
	check(carousel.live_label.text.contains("Doing:") and carousel.live_label.text.contains("Latest thought:")
		and carousel.live_label.text.contains("Needs:"), "a resident entry shows live activity, needs and thought")
	var villager_index := 0
	for i in carousel.entries.size():
		if carousel.entries[i].has("resident") and VillagerCast.has((carousel.entries[i].resident as GladeResident).id):
			villager_index = i
			break
	carousel.show_entry(villager_index)
	check(carousel.name_label.text != "" and carousel.bio_label.text.contains("Wants:")
		and carousel.live_label.text.contains("Doing:"), "a villager entry shows a bio and live info")
	var texture := carousel.art.texture
	check(texture != null and texture.get_width() <= 768 and texture.get_height() <= 1024
		and texture.get_width() <= CastCarousel.ART_BOX.x and texture.get_height() <= CastCarousel.ART_BOX.y,
		"concept art is shown at or below native size, never enlarged")
	var fox_index := -1
	for i in carousel.entries.size():
		if carousel.entries[i].has("resident") and (carousel.entries[i].resident as GladeResident).id == "rowan":
			fox_index = i
	carousel.show_entry(fox_index)
	var fox_art := carousel.art.texture
	check(fox_art != null and fox_art.get_height() > 64 and fox_art.get_height() <= CastCarousel.ART_BOX.y,
		"an animal shows its concept art, scaled down only")
	carousel.show_entry(carousel.entries.size())
	check(carousel.index == 0, "the carousel wraps from the last entry to the first")
	check(carousel.size.x <= 1200 and carousel.size.y <= 760,
		"the carousel fits the 1200 x 760 window (size %s)" % carousel.size)
	glade.queue_free()
	viewport.queue_free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Cast carousel checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
