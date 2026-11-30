extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const WILDLIFE := preload("res://scripts/ambient_wildlife.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var finished := _check_insects()
	if not finished:
		failed += 1
	print("Ambient insect smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_insects() -> bool:
	var world := WORLD.new()
	root.add_child(world)
	world.open_world("user://ambient-insects-%d" % Time.get_ticks_usec(), false)
	var wildlife := world.ambient_wildlife
	check(wildlife == world.get_node_or_null("AmbientWildlife"), "normal world setup adds the ambient wildlife layer")
	check(world.cast.size() == 10 + VillagerCast.ids().size() and world.cast[3].id == "ripple" and world.cast[4].id == "owl"
		and wildlife.get_child_count() == 0,
		"pond fish and owl are residents while insects add no collision nodes")
	check(wildlife.insects.size() > 18, "the expanded forest has more than twice the original nine insects")
	var terrain := world.terrain
	var perches_by_region: Dictionary[String, int] = {}
	for ambient_insect in wildlife.insects:
		var region: String = terrain.region_name_at(ambient_insect.spot)
		perches_by_region[region] = perches_by_region.get(region, 0) + 1
	for region in ["Mushroom Hollow", "Berry Thicket", "Rocky Ridge", "Moonlit Clearing"]:
		check(perches_by_region.get(region, 0) >= 2, "%s has multiple insects at rest" % region)
	var insect := wildlife.insects[0]
	var first_perch := insect.spot
	var residents: Array[GladeResident] = []
	wildlife.step(0.25, residents)
	check(insect.spot != first_perch and insect.flight_progress == 1.0, "undisturbed insects wander near their perch")
	var resident := world._conversation_resident("hazel")
	residents.append(resident)
	resident.position = insect.spot + Vector2(WILDLIFE.FLEE_RADIUS + 10.0, 0)
	wildlife.step(0.05, residents)
	check(insect.flight_progress == 1.0, "a resident outside the approach radius does not trigger flight")
	resident.position = insect.spot + Vector2(-5, 0)
	var approach := resident.position
	var flight_origin := insect.spot
	wildlife.step(0.05, residents)
	var landing := insect.perches[insect.perch_index]
	check(insect.flight_progress == 0.0 and landing != first_perch, "a nearby resident triggers flight to a different perch")
	check(landing.distance_to(approach) > flight_origin.distance_to(approach), "the landing spot takes the insect away from the resident")
	wildlife.step(0.1, residents)
	check(insect.flight_progress > 0.0 and insect.flight_progress < 1.0 and insect.spot != flight_origin,
		"the insect visibly travels between perches")
	wildlife.step(2.0, residents)
	check(insect.flight_progress == 1.0 and insect.spot == landing and insect.settle_remaining > 0.0,
		"the insect lands and settles at the new perch")
	wildlife.step(WILDLIFE.SETTLE_TIME + 0.01, residents)
	wildlife.step(0.1, residents)
	check(insect.spot.distance_to(landing) <= WILDLIFE.WANDER_RADIUS * 1.5 and insect.spot != landing,
		"the insect resumes wandering near its new perch")
	world.free()
	return true

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
