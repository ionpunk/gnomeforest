extends SceneTree

# Winter stalls ordinary crops (Kevin 2026-11-30): nobody sows and carrots and turnips stop growing,
# except Marigold's winter kale, which only she can sow and anyone may then tend.

const WORLD := preload("res://scripts/world.gd")
const CALENDAR := preload("res://scripts/world_calendar.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	check(GardenLifecycle.crop_for_season("Winter", "grum") == ""
		and GardenLifecycle.crop_for_season("Winter", "marigold") == "winter_kale"
		and GardenLifecycle.crop_for_season("Autumn") == "turnip"
		and GardenLifecycle.crop_for_season("Spring", "marigold") == "carrot",
		"only Marigold has a crop to sow in winter")
	var lifecycle := GardenLifecycle.new(2)
	lifecycle.beds["bed_0"] = {"state": "growing", "growth_stage": 1, "crop_id": "carrot"}
	check(lifecycle.next_bed_to_tend_in_season(0, "Winter", "posy") == -1
		and lifecycle.next_bed_to_tend_in_season(0, "Winter", "marigold") == 1
		and lifecycle.next_bed_to_tend_in_season(0, "Spring", "posy") == 0,
		"winter stalls the carrot bed; Marigold may still start kale in the empty one")
	var directory := "user://winter-garden-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = CALENDAR.DAYS_PER_SEASON * 3 * WORLD.DAY + 10 * 60
	check(world.current_season() == "Winter", "the test clock is in winter")
	var grum: GladeResident = world._conversation_resident("grum")
	var marigold: GladeResident = world._conversation_resident("marigold")
	var posy: GladeResident = world._conversation_resident("posy")
	for actor in [grum, marigold, posy]:
		actor.hunger = 10.0
	check(not world._can_do(grum, "garden"), "an empty garden cannot be tended in winter")
	check(world._can_do(marigold, "garden"), "Marigold can sow her winter crop")
	marigold.spot = world.homestead_gardens.tend_spot("burrowes")
	marigold.intent = "garden"
	world._arrive(marigold)
	var kale_beds := 0
	for bed: Dictionary in world.homestead_gardens.lifecycle("burrowes").beds.values():
		if bed.get("crop_id", "") == "winter_kale" and int(bed.growth_stage) > 0:
			kale_beds += 1
	check(kale_beds == 1, "tending in winter sows winter kale in Marigold's garden")
	check(world._can_do(posy, "garden"), "Posy may tend the kale her mother sowed")
	world.terrain.update_homestead_gardens(world.homestead_gardens)
	var kale_shown := 0
	for sprite: Sprite2D in world.terrain.kale_sprites.values():
		if sprite.visible and sprite.texture != null and sprite.texture.get_size() == Vector2(16, 16):
			kale_shown += 1
	check(kale_shown == 1, "the new kale shows as its own 16 x 16 seedling, not a turnip cue")
	# Kevin 2026-11-30: ripe kale alternates two looks by bed and breaks into four small kales.
	var kale_life: GardenLifecycle = world.homestead_gardens.lifecycle("burrowes")
	for bed_id in kale_life.bed_ids:
		kale_life.beds[bed_id] = {"state": "growing", "growth_stage": 3, "crop_id": "winter_kale"}
	world.terrain.update_homestead_gardens(world.homestead_gardens)
	var ripe_looks := {}
	for sprite: Sprite2D in world.terrain.kale_sprites.values():
		if sprite.visible:
			ripe_looks[sprite.texture.resource_path] = true
	check(ripe_looks.size() == 2, "ripe kale beds alternate the two full-grown looks")
	check(world._can_do(posy, "harvest"), "Posy may harvest a ripe kale")
	posy.spot = world.homestead_gardens.tend_spot("burrowes")
	posy.intent = "harvest"
	world._arrive(posy)
	check(world.inventory_count("posy", "winter_kale") == 4, "a harvested kale breaks into four small kales in Posy's pack")
	check(WORLD.INVENTORY_ITEMS["winter_kale"].max_stack == 9, "small kales stack to nine")
	posy.hunger = 60.0
	posy.until = 0
	posy.intent = ""
	check(world._can_do(posy, "eat_winter_kale"), "hungry, she may eat one")
	posy.spot = WORLD.LANDMARKS[VillagerCast.home("posy")]
	posy.position = posy.spot
	world._choose(posy, "eat_winter_kale")
	check(world.inventory_count("posy", "winter_kale") == 3 and posy.hunger < 60.0, "eating one leaves three and eases hunger")
	var context: Dictionary = world._goal_context(marigold)
	var verdict: Dictionary = world.goal_ledger.validate_proposal(context, {"goal": "marigold.grow_through_winter"})
	check(bool(verdict.ok), "Marigold's winter goal is open in winter (%s)" % str(verdict.get("reason", "")))
	world.minute = 10 * 60
	context = world._goal_context(marigold)
	verdict = world.goal_ledger.validate_proposal(context, {"goal": "marigold.grow_through_winter"})
	check(not bool(verdict.ok), "and closed in spring")
	world.free()
	print("Winter garden smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
