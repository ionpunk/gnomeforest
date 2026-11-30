extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_check_pure_rules()
	var directory := "user://needs-traits-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	_check_decay(world)
	_check_relief(world)
	_check_context(world)
	_check_curiosity_world(world)
	_check_persistence(world, directory)
	await _check_legacy_and_panel(directory)
	print("Needs and traits smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _actor(world: GladeWorld, id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == id:
			return actor
	check(false, "resident %s exists in the world" % id)
	return null

func _check_pure_rules() -> void:
	check(NeedsTraits.NEEDS == ["hunger", "thirst", "fatigue", "wanderlust", "social"],
		"the five approved needs are named")
	check(NeedsTraits.in_active_window(720, false) and not NeedsTraits.in_active_window(100, false)
		and NeedsTraits.in_active_window(100, true) and NeedsTraits.in_active_window(1200, true)
		and not NeedsTraits.in_active_window(720, true), "diurnal and nocturnal active windows wrap midnight")
	check(NeedsTraits.rate("rabbit", "social") > NeedsTraits.rate("hedgehog", "social")
		and is_equal_approx(NeedsTraits.rate("unknown", "thirst"), NeedsTraits.DEFAULT_RATES.thirst),
		"decay rates are per species with a default")
	check(NeedsTraits.summary({"hunger": 50.0, "fatigue": 30.0}) == "hungry, a bit tired"
		and NeedsTraits.summary({"hunger": 10.0}) == "comfortable"
		and NeedsTraits.summary({"social": 80.0}) == "very lonely", "needs read as short phrases")
	check(NeedsTraits.traits_line({"Openness": 4, "Neuroticism": 3}).begins_with("openness 4/5")
		and NeedsTraits.traits_line({"Neuroticism": 3}).ends_with("neuroticism 3/5"),
		"traits read like neuroticism 3/5")
	var restored := NeedsTraits.restore_stored({"thirst": 40, "fatigue": "bad", "social": 500.0})
	check(is_equal_approx(restored.thirst, 40.0) and is_equal_approx(restored.fatigue,
		NeedsTraits.START_VALUES.fatigue) and is_equal_approx(restored.social, 100.0),
		"malformed or out-of-range saved needs fall back or clamp")
	var villagers_ok := NeedsTraits.VILLAGER_TRAITS.size() == 10
	for ratings: Dictionary in NeedsTraits.VILLAGER_TRAITS.values():
		for trait_name: String in GladeResident.PROFILE_TRAITS:
			villagers_ok = villagers_ok and int(ratings.get(trait_name, 0)) >= 1 and int(ratings[trait_name]) <= 5
	check(villagers_ok, "the ten villager trait proposals are complete integers 1-5")

func _check_decay(world: GladeWorld) -> void:
	var hazel := _actor(world, "hazel")
	var owl := _actor(world, "owl")
	hazel.trail.clear()
	owl.trail.clear()
	hazel.intent = "garden"
	owl.intent = "forage"
	hazel.until = 0
	owl.until = 0
	for actor: GladeResident in [hazel, owl]:
		actor.needs = {"thirst": 10.0, "fatigue": 10.0, "social": 10.0}
	world.minute = 720  # noon: diurnal residents are in their active window, the owl is not
	var before := hazel.needs.duplicate()
	for i in 60:
		world.minute += 1
		world.advance()
	var hazel_gain: float = hazel.needs.fatigue - before.fatigue
	var owl_gain: float = owl.needs.fatigue - before.fatigue
	check(hazel.needs.thirst > before.thirst and hazel.needs.social > before.social and hazel_gain > 3.0,
		"thirst, social need and fatigue rise with game time")
	check(owl_gain < hazel_gain * 0.5, "the owl tires slowly at noon, on its nocturnal cycle")
	world.minute = 1200
	var owl_before: float = owl.needs.fatigue
	var hazel_before: float = hazel.needs.fatigue
	for i in 60:
		world.minute += 1
		world.advance()
	check(owl.needs.fatigue - owl_before > hazel.needs.fatigue - hazel_before,
		"after dusk the owl tires faster than the diurnal gnome")
	for i in 3000:
		world.minute += 1
		world.advance()
	check(hazel.needs.thirst <= 100.0 and hazel.needs.fatigue <= 100.0 and hazel.hunger <= 100.0,
		"needs clamp at 100")
	hazel.wanderlust_progress = WORLD.WANDERLUST_THRESHOLD * 0.5
	var values := world.need_values(hazel)
	check(is_equal_approx(float(values.wanderlust), 50.0) and values.keys().size() == 5,
		"the wanderlust need reads the existing trip clock instead of a second counter")

func _check_relief(world: GladeWorld) -> void:
	var bramble := _actor(world, "bramble")
	bramble.trail.clear()
	bramble.intent = "den"
	bramble.until = world.minute + 50
	bramble.needs.fatigue = 60.0
	bramble.hunger = 0.0
	world.advance()
	check(bramble.needs.fatigue < 60.0, "resting lowers fatigue")
	var hazel := _actor(world, "hazel")
	var pip := _actor(world, "pip")
	for actor: GladeResident in [hazel, pip]:
		actor.trail.clear()
		actor.intent = "social"
		actor.until = world.minute + 30
		actor.spot = WORLD.LANDMARKS.stump
		actor.needs.social = 70.0
	world.last_social = world.minute - 100
	world._check_social()
	check(hazel.needs.social < 30.0 and pip.needs.social < 30.0, "a shared visit at the stump eases social need")

func _check_context(world: GladeWorld) -> void:
	var hazel := _actor(world, "hazel")
	hazel.hunger = 50.0
	hazel.needs = {"thirst": 10.0, "fatigue": 30.0, "social": 10.0}
	hazel.wanderlust_progress = 0.0
	var context := {}
	for entry: Dictionary in world.perception(false):
		if entry.id == "hazel":
			context = entry
	check(context.needs.summary == "hungry, a bit tired" and int(context.needs.fatigue) == 30
		and int(context.needs.hunger) == 50 and context.needs.has("hunger_level"),
		"the model context lists needs compactly and keeps the hunger fields")
	check(str(context.character.traits).contains("neuroticism 2/5")
		and str(context.character.traits).contains("openness 5/5"), "the model context has a traits line")
	var ledger_needs := world.need_values(hazel)
	var vocabulary_ok := true
	for need: String in ledger_needs:
		vocabulary_ok = vocabulary_ok and need in ["hunger", "thirst", "fatigue", "wanderlust", "social"]
	for trait_name: String in world.trait_ratings(hazel):
		vocabulary_ok = vocabulary_ok and trait_name in GladeResident.PROFILE_TRAITS
	check(vocabulary_ok and ledger_needs.size() == 5 and world.trait_ratings(hazel).size() == 6,
		"needs and traits come in the names and 0-100 / 1-5 shapes the goal ledger filter reads")

func _check_persistence(world: GladeWorld, directory: String) -> void:
	var hazel := _actor(world, "hazel")
	hazel.needs = {"thirst": 41.0, "fatigue": 52.0, "social": 63.0}
	check(world.persist(), "the world saves with the new needs")
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var restored := _actor(reopened, "hazel")
	check(restored.seen_things == hazel.seen_things and not restored.seen_things.is_empty(),
		"things a resident has seen are saved for curiosity")
	check(restored.needs.thirst >= 41.0 and restored.needs.fatigue >= 0.0 and restored.needs.social >= 63.0,
		"saved needs come back after reopening (plus any offline catch-up)")
	reopened.free()
	world.free()

func _check_legacy_and_panel(directory: String) -> void:
	var journal := GladeJournal.new()
	journal.directory = directory
	var data := journal.read("world")
	data.saved_at = Time.get_unix_time_from_system() + 3600.0
	for state: Dictionary in data.actors.values():
		state.erase("needs")
	check(journal.write("world", data), "prepare a legacy save without needs")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	glade.world._interactive = false
	await process_frame
	var hazel := _actor(glade.world, "hazel")
	check(hazel.needs.thirst >= 0.0 and hazel.needs.thirst <= 100.0 and hazel.needs.has("fatigue")
		and hazel.needs.has("social"), "a legacy save loads with default needs")
	glade._open_resident(glade.world.cast.find(hazel))
	glade.resident_tabs.current_tab = 0
	hazel.hunger = 30.0
	hazel.needs = {"thirst": 20.0, "fatigue": 80.0, "social": 40.0}
	glade._refresh()
	await process_frame
	await process_frame
	check(glade.need_bars.size() == 12 and is_equal_approx(glade.need_bars.fatigue.value, 80.0)
		and glade.need_bars.fatigue.is_visible_in_tree(), "the Stats tab shows a bar per need")
	var bar_sizes := {}
	for need: String in glade.need_bars:
		bar_sizes[glade.need_bars[need].size] = true
	check(bar_sizes.size() == 1, "every need bar is the same size")
	check(glade.traits_label.is_visible_in_tree() and glade.traits_label.text.contains("neuroticism 2/5"),
		"the Stats tab shows the traits line")
	var panel: Rect2 = glade.resident_panel.get_global_rect()
	check(Rect2(Vector2(17, 17), Vector2(1200, 760) - Vector2(34, 34)).encloses(panel),
		"the resident panel still fits the window")
	viewport.free()
	_check_moodlets()

func _check_curiosity_world(world: GladeWorld) -> void:
	var hazel := _actor(world, "hazel")
	hazel.seen_things.clear()
	hazel.has_looked_around = false
	world.look_around_for_new_things()
	var remembered := hazel.seen_things.size()
	hazel.needs["curiosity"] = 0.0
	world.look_around_for_new_things()
	check(is_equal_approx(float(hazel.needs.curiosity), 0.0), "looking at the same place twice adds no curiosity")
	var spot := hazel.spot
	world._awareness_sightings()  # registers the default sources first
	world.register_awareness_source(&"test_marker", func() -> Array[Dictionary]:
		return [{"kind": &"food", "pos": spot + Vector2(8, 0), "name": "strange glowing cap"}])
	var noticed: Dictionary = world.look_around_for_new_things()
	world.awareness_sources.erase(&"test_marker")
	check(int(noticed.get("hazel", 0)) == 1 and float(hazel.needs.curiosity) > 10.0,
		"a new thing close by raises curiosity in the world (%d remembered first)" % remembered)
	check(hazel.seen_things.size() > remembered, "the new thing is remembered as seen")

func _check_moodlets() -> void:
	var wet := NeedsTraits.default_stored()
	for i in 30:
		NeedsTraits.advance_moodlets(wet, 720, true, false)
	check(float(wet.damp) > 40.0, "rain outdoors makes a resident damp")
	var dried := wet.duplicate()
	for i in 50:
		NeedsTraits.advance_moodlets(dried, 720, false, true)
	check(float(dried.damp) < 1.0, "a rest spot dries a resident quickly")
	var night := NeedsTraits.default_stored()
	for i in 240:
		NeedsTraits.advance_moodlets(night, 60, false, false)
	check(float(night.warmth) > 40.0, "a night outdoors leaves a resident cold")
	for i in 120:
		NeedsTraits.advance_moodlets(night, 60, false, true)
	check(float(night.warmth) < 5.0, "sheltering warms a resident again")
	var away := NeedsTraits.default_stored()
	for i in 300:
		NeedsTraits.advance_felt(away, 600.0, 60, true, false, false)
	check(float(away.unease) > 90.0 and float(away.homesickness) > 10.0 and float(away.boredom) > 20.0,
		"a menace nearby, distance from home and standing still raise unease, homesickness and boredom")
	for i in 400:
		NeedsTraits.advance_felt(away, 10.0, 720, false, true, false)
	check(float(away.unease) < 1.0 and float(away.homesickness) < 1.0 and float(away.boredom) < 5.0,
		"home, calm and moving about ease them again")
	var glad := NeedsTraits.default_stored()
	NeedsTraits.add_contentment(glad, NeedsTraits.CONTENT_EAT_GAIN)
	check(float(glad.contentment) > 50.0, "a meal or a shared visit adds contentment")
	check(NeedsTraits.NEEDS.size() == 5 and not NeedsTraits.NEEDS.has("damp"),
		"moodlets stay outside the goal ledger need vocabulary")
	var winter := NeedsTraits.default_stored()
	var summer := NeedsTraits.default_stored()
	for i in 240:
		NeedsTraits.advance_moodlets(winter, 60, false, false, "Winter")
		NeedsTraits.advance_moodlets(summer, 60, false, false, "Summer")
	check(float(winter.warmth) > float(summer.warmth) + 30.0, "a winter night is much colder than a summer night")
	var curious := NeedsTraits.default_stored()
	var seen: Array = []
	check(NeedsTraits.notice_things(curious, seen, ["ripe carrot", "recent sign"], Vector2i(1, 1), true) == 0
		and is_equal_approx(float(curious.curiosity), NeedsTraits.MOODLET_START.curiosity) and seen.size() == 2,
		"the first look after a start only remembers what is there")
	check(NeedsTraits.notice_things(curious, seen, ["ripe carrot", "mushroom ring"], Vector2i(1, 1)) == 1
		and float(curious.curiosity) > NeedsTraits.MOODLET_START.curiosity + 10.0,
		"something new close by makes a resident curious; things already seen do not")
	check(NeedsTraits.notice_things(curious, seen, ["ripe carrot"], Vector2i(5, 1)) == 1,
		"the same kind of thing in another part of the forest is new again")
	var before_walk := float(curious.curiosity)
	for i in 60:
		NeedsTraits.advance_felt(curious, 10.0, 720, false, true, false)
	check(float(curious.curiosity) < before_walk - 5.0, "curiosity fades, faster while walking")
	check(NeedsTraits.MOODLETS.has("curiosity") and NeedsTraits.moodlet_phrase("curiosity", 50.0) == "curious",
		"curiosity is a moodlet that reads as curious")
	check(NeedsTraits.restore_stored({"damp": 33.0, "warmth": 200.0}).warmth == 100.0
		and NeedsTraits.restore_stored({}).has("damp"), "moodlets restore, clamp and default")

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
