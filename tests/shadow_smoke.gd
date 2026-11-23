extends SceneTree

# Focused GNOME-4 checks: resident contact shadows and the piloted daylight casts.

const WORLD := preload("res://scripts/world.gd")
const GROUND_RESIDENTS: Array[String] = ["himp", "pip", "bramble", "moss", "owl"]

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://shadow-smoke-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	await process_frame

	_check_contact_shadows(world)
	_check_shadow_grounding(world)
	_check_daylight_cast(world)
	_check_lantern(world)
	_check_firefly_shadows(world)
	_check_not_saved(world, directory)

	world.free()
	print("Shadow checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_contact_shadows(world: GladeWorld) -> void:
	var textures: Array[Texture2D] = []
	for actor in world.cast:
		var shadow: Sprite2D = actor.get_node_or_null("GroundShadow")
		check(shadow != null, "%s keeps a named GroundShadow child" % actor.id)
		if shadow == null:
			continue
		var ground_resident := actor.id in GROUND_RESIDENTS
		check(shadow.visible == ground_resident,
			"%s contact shadow visibility matches its species" % actor.id)
		check(shadow.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"%s contact shadow stays pixel-crisp at the native zoom" % actor.id)
		check(shadow.show_behind_parent and shadow.z_index == 0,
			"%s contact shadow draws beneath the resident art" % actor.id)
		check(shadow.position == GladeResident.SHADOW_OFFSET and is_zero_approx(shadow.rotation),
			"%s contact shadow stays centered and unrotated" % actor.id)
		var size: Vector2 = shadow.texture.get_size()
		check(size == Vector2(26, 11), "%s contact shadow is a small ground patch" % actor.id)
		if ground_resident:
			textures.append(shadow.texture)
	check(textures.size() >= GROUND_RESIDENTS.size(),
		"every ground resident has a contact shadow")
	if not textures.is_empty():
		var image: Image = textures[0].get_image()
		var tint := image.get_pixel(12, 5)
		var core := tint.a
		var middle := image.get_pixel(20, 5).a
		var rim := image.get_pixel(24, 5).a
		check(absf(core - 0.50) < 0.01 and absf(middle - 0.34) < 0.01 and absf(rim - 0.16) < 0.01,
			"the shadow steps down from a readable core to a soft rim")
		check(not is_zero_approx(middle) and middle < core and rim < middle,
			"the contact shadow keeps a soft falloff instead of a hard disc")
		check(is_zero_approx(image.get_pixel(0, 0).a) and is_zero_approx(image.get_pixel(25, 10).a),
			"the contact shadow has transparent corners")
		var tint_luminance := tint.r * 0.2126 + tint.g * 0.7152 + tint.b * 0.0722
		var ground_luminance := 0.40
		var blended := ground_luminance * (1.0 - core) + tint_luminance * core
		var darkening := 1.0 - blended / ground_luminance
		check(darkening > 0.15 and darkening < 0.55,
			"the core reads as ground shadow at native scale without going pitch black")

func _check_shadow_grounding(world: GladeWorld) -> void:
	var actor: GladeResident = null
	for candidate in world.cast:
		if candidate.id == "bramble":
			actor = candidate
	if actor == null:
		check(false, "Bramble exists for the grounding check")
		return
	var shadow := actor.get_node("GroundShadow") as Sprite2D
	# The 32 px frame sits 11 px above the node, so its feet rest near y = +5.
	check(shadow.position.y >= 0.0 and shadow.position.y <= 6.0 and absf(shadow.position.x) <= 1.0,
		"the contact shadow sits under the resident's feet")
	var before := shadow.global_position
	actor.position += Vector2(48, -32)
	await process_frame
	check(shadow.global_position == before + Vector2(48, -32),
		"the contact shadow follows the resident without drifting")
	check(actor.get_rect().position.y < shadow.get_rect().position.y,
		"the resident art starts above the contact shadow")

func _check_daylight_cast(world: GladeWorld) -> void:
	var shadow: Sprite2D = world.terrain.daylight_shadow
	check(shadow.texture != null, "a static prop carries an authored daylight silhouette")
	check(shadow.get_index() < world.terrain.get_node("OldGrowth").get_index(),
		"the daylight cast draws under the tree layer")
	if shadow.texture != null:
		var silhouette := shadow.texture.get_image()
		check(silhouette.get_size() == Vector2i(96, 96),
			"the cast uses the native 3 x 3 tree silhouette")
		var ground_mark_pixels := 0
		for y in range(86, 92):
			for x in silhouette.get_width():
				if silhouette.get_pixel(x, y).a > 0.0:
					ground_mark_pixels += 1
		check(ground_mark_pixels == 0,
			"the broad baked ground mark is removed without losing the upper tree silhouette")
		var upper_silhouette_pixels := 0
		for y in range(10, 86):
			for x in silhouette.get_width():
				if silhouette.get_pixel(x, y).a > 0.0:
					upper_silhouette_pixels += 1
		check(upper_silhouette_pixels > 1000,
			"the retained canopy and trunk remain a recognizable cast silhouette")
	var contact_transforms: Dictionary = {}
	for actor: Node in world.cast:
		if actor is GladeResident:
			var resident := actor as GladeResident
			contact_transforms[resident.id] = resident.ground_shadow.transform
	var casts: Array[Vector2] = []
	for minute: int in [480, 720, 1050, 1320]:
		world.minute = minute
		world._refresh_decor()
		casts.append(shadow.transform * Vector2(0, -80) - shadow.position)
		check(shadow.visible, "tree cast remains visible at %d" % minute)
		var expected_alpha := 0.20 if minute == 1320 else 0.30
		check(absf(shadow.self_modulate.a - expected_alpha) < 0.01,
			"tree cast alpha is %.0f%% at %d" % [expected_alpha * 100.0, minute])
		for actor: Node in world.cast:
			if actor is GladeResident:
				var resident := actor as GladeResident
				check(resident.ground_shadow.transform == contact_transforms[resident.id],
					"%s contact shadow is unchanged as the sun moves at %d"
						% [resident.id, minute])
	check(casts[0].x > 35.0 and absf(casts[1].x) < 0.1 and casts[2].x < -35.0,
		"the cast sweeps opposite the left-to-right sun")
	check(casts[0].y < 0.0 and casts[1].y < 0.0 and casts[2].y < 0.0,
		"the projected cast extends behind the tree, away from the camera")
	check(is_equal_approx(casts[1].y, -25.6), "the projected cast keeps a finite length")

func _check_lantern(world: GladeWorld) -> void:
	var occluder := world.get_node_or_null("HutLanternOccluder") as LightOccluder2D
	check(occluder != null and occluder.occluder.polygon.size() == 4,
		"the hut lantern keeps its local wall occluder")
	check(world.lantern_light.shadow_enabled, "the hut lantern casts local shadows")
	world.minute = 720
	world._refresh_decor()
	check(is_zero_approx(world.lantern_light.energy), "the hut lantern is dark at noon")
	world.minute = 1320
	world._refresh_decor()
	check(is_equal_approx(world.lantern_light.energy, 0.72), "the hut lantern lights after dusk")
	check(world.lantern_light.shadow_item_cull_mask == 1,
		"the hut lantern keeps its separate shadow mask")

func _check_firefly_shadows(world: GladeWorld) -> void:
	var tree_count := 0
	var mushroom_count := 0
	var valid_occluders := true
	for prop: Dictionary in world.terrain.prop_feedback.props:
		if prop.kind not in [&"tree", &"mushroom"]:
			continue
		if prop.kind == &"tree":
			tree_count += 1
		else:
			mushroom_count += 1
		var pivot := prop.pivot as Node2D
		var occluder := pivot.get_node_or_null("FireflyShadowOccluder") as LightOccluder2D
		valid_occluders = valid_occluders and occluder != null
		if occluder != null:
			valid_occluders = valid_occluders and occluder.occluder != null \
				and occluder.occluder.polygon.size() >= 4 \
				and occluder.occluder_light_mask == 2 \
				and not occluder.sdf_collision
	check(tree_count > 0 and mushroom_count > 0 and valid_occluders,
		"extracted trees and mushrooms use cached pixel silhouettes for firefly-only occlusion")
	world.minute = 1320
	world._refresh_decor()
	var active_shadows := 0
	for firefly in world.firefly_lights.fireflies:
		if firefly.light.shadow_enabled:
			active_shadows += 1
			check(firefly.light.shadow_item_cull_mask == 2,
				"firefly shadows use their independent occluder group")
			var nearest_scenery := INF
			for prop: Dictionary in world.terrain.prop_feedback.props:
				if prop.kind not in [&"tree", &"mushroom"]:
					continue
				var prop_pivot := prop.pivot as Node2D
				nearest_scenery = minf(nearest_scenery,
					firefly.light.global_position.distance_to(prop_pivot.global_position))
			check(nearest_scenery <= world.firefly_lights.SHADOW_SCENERY_RADIUS,
				"active firefly shadow stays close to representative scenery")
	check(active_shadows > 0 and active_shadows <= world.firefly_lights.SHADOW_LIGHT_COUNT,
		"the glade keeps a bounded number of nearby firefly shadow lights active at night")

func _check_not_saved(world: GladeWorld, directory: String) -> void:
	world.persist()
	var save_text := ""
	for index in [0, 1]:
		var path := ProjectSettings.globalize_path(directory.path_join("world-%d.json" % index))
		if FileAccess.file_exists(path):
			save_text += FileAccess.get_file_as_string(path)
	check(not save_text.is_empty(), "the world still saves after the shadow pass")
	check(not save_text.to_lower().contains("shadow"),
		"contact and daylight shadows stay derived instead of saved")

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
