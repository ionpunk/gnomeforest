extends SceneTree

# Focused GNOME-4 checks: directional resident casts and scene-wide prop shadows.

const WORLD := preload("res://scripts/world.gd")
const GLADE_TERRAIN := preload("res://scripts/glade_terrain.gd")
const GROUND_RESIDENTS: Array[String] = ["himp", "pip", "bramble", "moss", "owl", "scratchy", "wolfy", "rowan",
	"grum", "alder", "tobias", "marigold", "wren", "hazel", "pebble", "fen", "posy", "juni"]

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
	_check_scene_daylight_casts(world)
	_check_daylight_cast(world)
	_check_lantern(world)
	_check_firefly_shadows(world)
	_check_not_saved(world, directory)

	world.free()
	print("Shadow checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_contact_shadows(world: GladeWorld) -> void:
	var resident_count := 0
	for actor in world.cast:
		if not actor is GladeResident:
			continue
		resident_count += 1
		var resident := actor as GladeResident
		var shadow := resident.get_node_or_null("DirectionalShadow") as Sprite2D
		check(resident.get_node_or_null("GroundShadow") == null,
			"%s has no default ellipse child" % resident.id)
		check(shadow != null, "%s keeps its directional cast child" % resident.id)
		if shadow == null:
			continue
		check(shadow.visible == (resident.id in GROUND_RESIDENTS),
			"%s directional cast visibility matches its habitat" % resident.id)
		check(shadow.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"%s cast stays pixel-crisp at native size" % resident.id)
		check(shadow.show_behind_parent and shadow.texture == resident.sprite_frames.get_frame_texture(
			resident.animation, resident.frame),
			"%s cast uses the active native sprite frame behind the resident" % resident.id)
	check(resident_count >= GROUND_RESIDENTS.size(), "ground residents carry directional casts")

func _check_shadow_grounding(world: GladeWorld) -> void:
	var actor: GladeResident = null
	for candidate in world.cast:
		if candidate.id == "bramble":
			actor = candidate
	if actor == null:
		check(false, "Bramble exists for the grounding check")
		return
	var shadow := actor.get_node("DirectionalShadow") as Sprite2D
	var foot_row := GladeResident.lowest_opaque_row(actor.sprite_frames.get_frame_texture(actor.animation, actor.frame))
	check(is_equal_approx(shadow.position.y, float(foot_row + 1) - 16.0) and foot_row > 0,
		"the resident cast origin sits at the lowest opaque pixel of the current frame")
	var before := shadow.global_position
	actor.position += Vector2(48, -32)
	await process_frame
	check(shadow.global_position == before + Vector2(48, -32),
		"the resident cast follows the resident without drifting")
	check(shadow.texture.get_size() == Vector2(32, 32), "the resident cast uses native 32 px art")

func _check_daylight_cast(world: GladeWorld) -> void:
	var shadow: Sprite2D = world.terrain.daylight_shadow
	check(shadow.texture != null, "a static prop carries an authored daylight silhouette")
	check(shadow.get_index() < world.terrain.get_node("OldGrowth").get_index(),
		"the daylight cast draws under the tree layer")
	if shadow.texture != null:
		var silhouette := shadow.texture.get_image()
		check(silhouette.get_size() == Vector2i(96, 96),
			"the cast uses the native 3 x 3 tree silhouette")
		var original_shadow_color := Color8(25, 36, 28, 115)
		var baked_oval_pixels := 0
		for y in range(silhouette.get_height()):
			for x in silhouette.get_width():
				if silhouette.get_pixel(x, y) == original_shadow_color:
					baked_oval_pixels += 1
		check(baked_oval_pixels == 0,
			"the repeated tree contact-oval pixels are removed from the shared atlas")
		var upper_silhouette_pixels := 0
		for y in range(10, 86):
			for x in silhouette.get_width():
				if silhouette.get_pixel(x, y).a > 0.0:
					upper_silhouette_pixels += 1
		check(upper_silhouette_pixels > 1000,
			"the retained canopy and trunk remain a recognizable cast silhouette")
	var resident_cast_transforms: Dictionary = {}
	for actor: Node in world.cast:
		if actor is GladeResident and actor.id in GROUND_RESIDENTS:
			resident_cast_transforms[actor.id] = actor.directional_shadow.transform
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
			if actor is GladeResident and actor.id in GROUND_RESIDENTS:
				var resident := actor as GladeResident
				check(resident.directional_shadow.transform != resident_cast_transforms[resident.id],
					"%s directional cast follows the sun at %d" % [resident.id, minute])
				resident_cast_transforms[resident.id] = resident.directional_shadow.transform
	check(casts[0].x > 35.0 and absf(casts[1].x) < 0.1 and casts[2].x < -35.0,
		"the cast sweeps opposite the left-to-right sun")
	check(casts[0].y < 0.0 and casts[1].y < 0.0 and casts[2].y < 0.0,
		"the projected cast extends behind the tree, away from the camera")
	check(is_equal_approx(casts[1].y, -25.6), "the projected cast keeps a finite length")
	check(world.terrain.daylight_cast_layer.alpha >= 0.20,
		"the expanded scene casts keep the pilot's tested night fade floor")
	check(world.terrain.daylight_cast_layer.sun_angle_degrees == world.natural_sun_angle_degrees(),
		"the full-scene casts use the same clock-driven sun angle as the pilot")

func _check_scene_daylight_casts(world: GladeWorld) -> void:
	var layer := world.terrain.daylight_cast_layer
	check(layer.get_index() > world.terrain.get_node("Brook").get_index()
		and layer.get_index() < world.terrain.get_node("ForestFloor").get_index(),
		"the batched casts render above ground and water, below scenery")
	var tree_count := 0
	var mushroom_count := 0
	var garden_casts := 0
	var flat_tile_casts := 0
	var terrain_atlas := (GLADE_TERRAIN.TILE_SET.get_source(0) as TileSetAtlasSource).texture
	var sanitized_terrain := (world.terrain.shadowless_tile_set.get_source(0) as TileSetAtlasSource).texture.get_image()
	var sanitized_forest := (world.terrain.shadowless_tile_set.get_source(1) as TileSetAtlasSource).texture
	var mushrooms_share_sanitized_atlas := false
	for prop: Dictionary in world.terrain.prop_feedback.props:
		if prop.kind == &"mushroom":
			var mushroom_sprite := prop.get("sprite") as Sprite2D
			mushrooms_share_sanitized_atlas = mushroom_sprite != null \
				and mushroom_sprite.texture.atlas == sanitized_forest
			break
	check(_count_color(sanitized_terrain, Rect2i(0, 96, 96, 96), Color8(59, 71, 49)) == 0
		and _count_color(sanitized_terrain, Rect2i(96, 96, 96, 64), Color8(61, 68, 45)) == 0,
		"the hut and bench lose only their authored oval palette pixels")
	var legacy_tree_footing_pixels := _count_color(sanitized_terrain,
		Rect2i(384, 96, 64, 64), Color8(95, 107, 98))
	for color: Color in [Color8(105, 101, 102), Color8(104, 101, 101),
			Color8(106, 101, 104), Color8(104, 101, 100), Color8(106, 102, 102)]:
		legacy_tree_footing_pixels += _count_color(sanitized_terrain,
			Rect2i(256, 96, 64, 64), color)
	check(legacy_tree_footing_pixels == 0,
		"legacy tree footing pixels are removed without cropping canopy or roots")
	check(sanitized_forest != GLADE_TERRAIN.FOREST_PROPS_ATLAS and mushrooms_share_sanitized_atlas,
		"forest props and extracted mushrooms share one sanitized atlas texture")
	check(world.terrain._tile_set_without_baked_contact_ellipses() == world.terrain.shadowless_tile_set,
		"sanitized atlas and TileSet copies are cached across repeated use")
	for key: Variant in layer.casts:
		var label := str(key)
		if label.begins_with("tree:"):
			tree_count += 1
		elif label.begins_with("mushroom:"):
			mushroom_count += 1
		elif label.begins_with("garden:"):
			garden_casts += 1
	for cast: Dictionary in layer.casts.values():
		if cast.atlas == terrain_atlas and cast.region.position.y in [256, 288] \
				and cast.region.position.x < 320:
			flat_tile_casts += 1
	check(layer.casts.size() > 100,
		"the whole glade contributes finite casts for above-ground scenery")
	check(tree_count >= 10 and mushroom_count > 0,
		"extracted trees and mushrooms join the forest-wide casts")
	check(layer.casts.has("hut") and layer.casts.has("root-nook"),
		"the hut and shared root nook cast with the forest props")
	check(flat_tile_casts == 0,
		"flat floor and garden-bed atlas tiles do not cast solid rectangular shadows")
	check(layer.get_child_count() == 0,
		"the scenery casts share one CanvasItem instead of adding shadow nodes")
	var original_casts := layer.casts.duplicate(true)
	world._refresh_decor()
	check(layer.casts == original_casts,
		"a repeated world refresh reuses unchanged cast records")
	world.terrain.update_garden_plots([1, 0, 0])
	for value: Variant in layer.casts.keys():
		if str(value).begins_with("garden:"):
			garden_casts += 1
	check(garden_casts > 0, "growing garden crops receive small daylight casts")
	world.terrain.update_garden_plots([0, 0, 0])
	check(not layer.casts.has("garden:0"), "empty garden beds do not retain crop casts")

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

func _count_color(image: Image, area: Rect2i, color: Color) -> int:
	var count := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if image.get_pixel(x, y) == color:
				count += 1
	return count
