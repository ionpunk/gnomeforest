extends SceneTree

# Lanternfold art stands up from the ground: textured solid props y-sort with the residents and fade
# while one walks behind them; placeholders and walkable props stay flat on the ground layer.

const GLADE := preload("res://glade.tscn")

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
	var glade := GLADE.instantiate()
	glade.settings_file.directory = "user://village-foreground-%d" % Time.get_ticks_usec()
	root.add_child(glade)
	await process_frame
	await process_frame
	var world: Node2D = glade.world
	var village: GladeVillage = world.terrain.village

	var house: GladeVillage.VillageProp
	for prop in village.props:
		if prop.texture != null and prop.solid and house == null and prop.sprite_id.begins_with("house_"):
			house = prop
		if prop.foreground:
			_check(prop.get_parent() == world, "%s stands in the y-sorted world" % prop.name)
			_check(prop.texture != null and prop.solid, "%s has art and is solid" % prop.name)
		else:
			_check(prop.get_parent() == village, "%s stays on the ground layer" % prop.name)
			_check(prop.texture == null or not prop.solid, "%s is a placeholder or walkable" % prop.name)
	_check(house != null and house.foreground, "a house with art stands in the world")
	_check(world.y_sort_enabled, "the world sorts by y")

	# Find an opaque pixel high on the house and put a resident there, behind its foot line.
	var resident: GladeResident
	for actor in world.cast:
		if VillagerCast.has(actor.id):
			resident = actor
			break
	world.set_process(false)
	world.set_physics_process(false)
	resident.set_process(false)
	resident.set_physics_process(false)
	resident.visible = true
	var spot := Vector2.INF
	var size := Vector2(house.texture.get_size())
	for y in range(int(size.y * 0.3), int(size.y * 0.6), 2):
		for x in range(int(-size.x * 0.25), int(size.x * 0.25), 2):
			var point := house.global_position + Vector2(x, -size.y + y)
			var all_opaque := true
			for sample: Vector2 in GladePropFeedback.RESIDENT_BODY_SAMPLES:
				all_opaque = all_opaque and GladeVillage.opaque_at(house, point + sample)
			if all_opaque:
				spot = point
				break
		if spot != Vector2.INF:
			break
	_check(spot != Vector2.INF, "the house art has a solid patch")
	resident.global_position = spot - resident.offset
	_check(GladeVillage.covers_resident(house, [resident]), "a resident behind the house is covered")
	for i in 30:
		await process_frame
	_check(house.modulate.a < 0.6, "the house fades while it hides a resident (alpha %.2f)" % house.modulate.a)

	# In front of the foot line the house hides nobody and comes back.
	resident.global_position = house.global_position + Vector2(0, 20)
	_check(not GladeVillage.covers_resident(house, [resident]), "a resident in front is not covered")
	for i in 30:
		await process_frame
	_check(house.modulate.a > 0.95, "the house is solid again (alpha %.2f)" % house.modulate.a)

	# Swapping art to nothing puts it back on the ground; art again stands it up.
	var texture := house.texture
	house.texture = null
	village._place_depth(house)
	_check(not house.foreground and house.get_parent() == village, "a placeholder goes back to the ground")
	house.texture = texture
	village._place_depth(house)
	_check(house.foreground and house.get_parent() == world, "art stands it up again")

	print("village_foreground_smoke: %d checks, %d failed" % [checks, failed])
	quit(1 if failed > 0 else 0)
