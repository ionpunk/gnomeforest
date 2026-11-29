extends SceneTree

const GLADE := preload("res://glade.tscn")
const JOURNAL := preload("res://scripts/journal.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const WORLD := preload("res://scripts/world.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var directory := "user://region-sighting-navigation-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var saved_point := Vector2(300.0, -100.0)
	var edge_point := TERRAIN.WORLD_BOUNDS.position
	var saved_records := {
		"Glade": _record("Glade", 2, Vector2(208.0, 152.0)),
		"Birch grove": _record("Birch grove", 5, saved_point),
		"Edge record": _record("Edge record", 1, edge_point),
	}
	var seed_journal := JOURNAL.new()
	seed_journal.directory = directory
	_check(seed_journal.write("world", {"minute": 5 * WORLD.DAY + 200,
		"visits": 1, "saved_at": Time.get_unix_time_from_system(),
		"region_sightings": saved_records}), "seed a world with saved region points")

	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	glade.world.process_mode = Node.PROCESS_MODE_DISABLED
	var minimap: GladeMinimap = glade.minimap
	var inner: Rect2 = minimap._inner_rect()
	var marker: Vector2 = minimap._sighting_marker_position(saved_records["Birch grove"], inner)
	var expected_marker: Vector2 = minimap._map_point(saved_point, TERRAIN.WORLD_BOUNDS, inner)
	_check(marker.distance_to(expected_marker) < 0.01,
		"saved world point maps to its exact minimap marker position")
	_check(inner.has_point(marker)
		and Rect2(Vector2.ZERO, minimap.size).has_point(marker + Vector2(-4.5, -4.5))
		and Rect2(Vector2.ZERO, minimap.size).has_point(marker + Vector2(4.5, 4.5)),
		"sighting marker center and diamond remain within minimap bounds")
	_check(minimap._sighting_marker_position({"x": 10000.0, "y": 0.0}, inner).x < 0.0,
		"out-of-world sighting points are skipped instead of drawing outside the map")
	_check(minimap.sightings.keys().size() == saved_records.size(),
		"minimap receives the saved sighting ledger")
	_check(glade.scrapbook_entry_buttons.size() == saved_records.size(),
		"each saved scrapbook entry has a selectable control")
	var birch_button: Button
	for button: Button in glade.scrapbook_entry_buttons:
		if button.tooltip_text.begins_with("Birch grove"):
			birch_button = button
	_check(birch_button != null and birch_button.focus_mode == Control.FOCUS_ALL,
		"sighting entries remain keyboard focusable")
	if birch_button != null:
		birch_button.grab_focus()
	_check(viewport.gui_get_focus_owner() == birch_button,
		"keyboard focus can reach a sighting entry")
	var before_camera_zoom: Vector2 = glade.camera.zoom
	var before_minute: int = glade.world.minute
	var before_positions: Array[Vector2] = []
	for resident: GladeResident in glade.world.cast:
		before_positions.append(resident.position)
	var before_keys: Array = glade.world.region_sightings.keys()
	var revision_reader := JOURNAL.new()
	revision_reader.directory = directory
	var before_revision: int = int(revision_reader.read("world").get("revision", -1))
	if birch_button != null:
		birch_button.grab_focus()
		birch_button.pressed.emit()
	await create_timer(0.4).timeout
	_check(glade.camera.position.distance_to(saved_point) < 0.01,
		"selecting a scrapbook entry centers the camera on its saved point")
	_check(glade.camera.zoom == before_camera_zoom,
		"scrapbook navigation preserves current camera zoom")
	_check(glade.camera.position.x >= glade.camera.limit_left + Vector2(viewport.size).x / (2.0 * glade.camera.zoom.x) - 1.0
		and glade.camera.position.x <= glade.camera.limit_right - Vector2(viewport.size).x / (2.0 * glade.camera.zoom.x) + 1.0
		and glade.camera.position.y >= glade.camera.limit_top + Vector2(viewport.size).y / (2.0 * glade.camera.zoom.y) - 1.0
		and glade.camera.position.y <= glade.camera.limit_bottom - Vector2(viewport.size).y / (2.0 * glade.camera.zoom.y) + 1.0,
		"scrapbook camera jump remains within visible world bounds")
	_check(glade.world.minute == before_minute,
		"scrapbook navigation leaves the simulation clock unchanged")
	var positions_unchanged: bool = glade.world.cast.size() == before_positions.size()
	for index in mini(glade.world.cast.size(), before_positions.size()):
		positions_unchanged = positions_unchanged and glade.world.cast[index].position == before_positions[index]
	_check(positions_unchanged, "scrapbook navigation leaves resident positions unchanged")
	_check(glade.world.region_sightings.keys() == before_keys,
		"scrapbook navigation adds no new region sighting")
	_check(int(revision_reader.read("world").get("revision", -1)) == before_revision,
		"scrapbook navigation writes no new world save revision")
	var edge_button: Button
	for button: Button in glade.scrapbook_entry_buttons:
		if button.tooltip_text.begins_with("Edge record"):
			edge_button = button
	if edge_button != null:
		edge_button.pressed.emit()
	await create_timer(0.4).timeout
	var half_view: Vector2 = Vector2(viewport.size) / (glade.camera.zoom * 2.0)
	_check(glade.camera.position.x >= TERRAIN.WORLD_BOUNDS.position.x + half_view.x - 1.0
		and glade.camera.position.y >= TERRAIN.WORLD_BOUNDS.position.y + half_view.y - 1.0,
		"edge sighting jump clamps camera center so the viewport stays inside the forest")
	_check(glade.world.region_sightings.keys() == before_keys
		and int(revision_reader.read("world").get("revision", -1)) == before_revision,
		"edge sighting navigation also leaves saved world history unchanged")

	glade.queue_free()
	await process_frame
	viewport.queue_free()
	await process_frame
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)
	print("Region sighting navigation checks: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _record(region: String, day: int, point: Vector2) -> Dictionary:
	return {"region": region, "day": day, "x": point.x, "y": point.y}

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
