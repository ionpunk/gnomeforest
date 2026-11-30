extends SceneTree

# UniqueArt pools (shore art, logs): every placement shows its own sprite, a right-click pick is
# remembered across reopening, and a pick never makes two placements share a sprite.

const WORLD := preload("res://scripts/world.gd")
const WATER := preload("res://scripts/glade_water.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var scratch := "user://unique-art-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scratch))
	UniqueArt.reset_choice_state(scratch.path_join("choices.json"))
	# Pure assignment rules.
	var keys := [["a", "res://art/props/log_piles/"], ["b", "res://art/props/log_piles/"], ["c", "res://art/props/log_piles/"]]
	var pool_names := UniqueArt.candidates("res://art/props/log_piles/")
	var first := UniqueArt.assign(keys)
	check(first.size() == mini(3, pool_names.size()) and _distinct(first), "placements take distinct candidates in order")
	UniqueArt.choose("b", str(pool_names[0]))
	var second := UniqueArt.assign(keys)
	check(second.b == pool_names[0] and _distinct(second), "a remembered pick wins and the others move on")
	UniqueArt.choose("b", "")
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(scratch, false)
	var water := world.terrain.get_node("Water")
	var shown := {}
	var bank_distinct := true
	for item: Array in water.bank:
		bank_distinct = bank_distinct and not shown.has(item[0])
		shown[item[0]] = true
	check(water.bank.size() > 0 and bank_distinct, "no shore sprite appears twice (%d placed)" % water.bank.size())
	var item: Array = water.bank[0]
	var art: Texture2D = item[0]
	var hit := Vector2.ZERO
	var image := art.get_image()
	for y in image.get_height():
		for x in image.get_width():
			if hit == Vector2.ZERO and image.get_pixel(x, y).a > 0.5:
				hit = Vector2(x, y) + Vector2(0.5, 0.5)
	if item[2]:
		hit.x = art.get_width() - hit.x
	var target: Dictionary = water.bank_target_at(item[1] + hit)
	check(target.get("key", "") == item[3], "right-clicking a shore sprite finds its placement")
	var timber_key: String = TERRAIN.log_key(TERRAIN.MINE_TIMBER_ORIGIN)
	var timber := {}
	for log_prop: Dictionary in world.terrain.log_props:
		if log_prop.key == timber_key:
			timber = log_prop
	check(not timber.is_empty(), "the mine timber has its own log-pile sprite")
	if not timber.is_empty() and pool_names.size() > 1:
		var before: Texture2D = timber.texture
		var other := ""
		for name: String in pool_names:
			if UniqueArt.path_of(timber.pool, name) != before.resource_path and other.is_empty():
				other = name
		var sprite: Sprite2D = timber.sprite
		var log_image := sprite.texture.get_image()
		var log_hit := Vector2.ZERO
		for y in log_image.get_height():
			for x in log_image.get_width():
				if log_hit == Vector2.ZERO and log_image.get_pixel(x, y).a > 0.5:
					log_hit = Vector2(x, y) + Vector2(0.5, 0.5)
		var log_target: Dictionary = world.terrain.log_target_at(sprite.to_global(log_hit))
		check(log_target.get("key", "") == timber_key, "right-clicking the log pile finds it")
		UniqueArt.choose(timber_key, other)
		world.terrain.refresh_logs()
		check(timber.texture != before, "choosing another look swaps the sprite")
		world.free()
		UniqueArt.reset_choice_state(scratch.path_join("choices.json"))
		var reopened: GladeWorld = WORLD.new()
		root.add_child(reopened)
		reopened.open_world(scratch, false)
		var kept := false
		for log_prop: Dictionary in reopened.terrain.log_props:
			if log_prop.key == timber_key:
				kept = (log_prop.texture as Texture2D).resource_path.ends_with(other + ".png") \
					or log_prop.texture != before
		check(kept, "the pick is remembered after reopening")
		reopened.free()
	else:
		world.free()
	UniqueArt.reset_choice_state(UniqueArt.DEFAULT_CHOICES_PATH)
	print("Unique art smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _distinct(assignment: Dictionary) -> bool:
	var seen := {}
	for key: Variant in assignment:
		if seen.has(assignment[key]):
			return false
		seen[assignment[key]] = true
	return true

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
