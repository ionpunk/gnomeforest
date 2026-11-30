extends SceneTree

# The lightning-bolt button beside Dev tools: it shows the portrait of the resident the chooser decides
# next (or is deciding now), is dim when the chooser is off or nobody waits, opens that resident when
# clicked, and fits the HUD.

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("next-decision-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	glade.world.set_process(false)
	await process_frame
	await process_frame
	var world: GladeWorld = glade.world
	var button: Button = glade.next_decision_button

	check(button != null and button.get_parent() == glade.dev_tools.button.get_parent()
		and button.get_index() == glade.dev_tools.button.get_index() + 1, "the button sits right after Dev tools")
	glade._refresh_next_decision()
	check(button.disabled and not glade.next_decision_portrait.visible and glade.next_decision_state == "none"
		and button.tooltip_text.contains("off"), "with the chooser off the bolt is dim and shows no portrait")

	glade.brain.configure({"mode": 1, "model": "fixture-model", "thinking_style": 0,
		"url": "http://127.0.0.1:1/v1/chat/completions", "chooser_enabled": true,
		"chooser_url": "http://127.0.0.1:11440", "chooser_sampling": 0}, "")
	glade._configure_chooser()
	glade.chooser_timer.stop()
	_only_ready(world, "marigold")
	var cursor_before: int = world._inference_cursor
	glade._refresh_next_decision()
	check(glade.next_decision_state == "next" and glade.next_decision_id == "marigold" and not button.disabled
		and glade.next_decision_portrait.visible, "the next waiting resident is shown")
	var marigold := world._conversation_resident("marigold")
	check(glade.next_decision_portrait.texture == marigold.portrait_texture()
		and glade.next_decision_portrait.size == Vector2(32, 32)
		and glade.next_decision_portrait.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and glade.next_decision_portrait.texture.get_size() == Vector2(32, 32),
		"the portrait is the resident's own 32 px art at native size with nearest filtering")
	check(world._inference_cursor == cursor_before and glade.peek_next_choice().id == "marigold",
		"peeking changes nothing in the queue")
	check(button.tooltip_text.begins_with(marigold.label) and button.tooltip_text.contains("next in about"),
		"the tooltip names the resident and the wait (%s)" % button.tooltip_text)
	var real_pick := world.perception(false, true, {}, 1)
	check(real_pick.size() == 1 and real_pick[0].id == glade.next_decision_id,
		"the peek agrees with the resident the real selection asks")

	# The queue advances.
	_only_ready(world, "hazel")
	glade._refresh_next_decision()
	check(glade.next_decision_id == "hazel" and glade.next_decision_portrait.texture == world._conversation_resident("hazel").portrait_texture(),
		"the button follows the queue to the next resident")

	# A request in flight is marked.
	glade.chooser._current = {"resident": "marigold", "options": [], "prompt": "", "codes": {}}
	glade._refresh_next_decision()
	check(glade.next_decision_state == "deciding" and glade.next_decision_id == "marigold"
		and button.has_theme_stylebox_override("normal") and button.tooltip_text.contains("deciding now"),
		"the resident being decided is outlined and named as deciding now")
	glade.chooser._current = {}
	glade._refresh_next_decision()
	check(not button.has_theme_stylebox_override("normal") and glade.next_decision_id == "hazel", "the outline goes when the decision ends")

	# Clicking opens the resident.
	button.pressed.emit()
	check(glade.resident_panel.visible and glade.world.cast[glade.selected].id == "hazel", "clicking opens the resident's details")

	# Nobody waiting.
	for actor: GladeResident in world.cast:
		actor.trail.clear()
		actor.until = world.minute + 100000
	glade._refresh_next_decision()
	check(button.disabled and not glade.next_decision_portrait.visible and glade.next_decision_id.is_empty(),
		"with nobody waiting the bolt is dim and empty")

	# Observation mode fades it with the other passive controls.
	glade._on_observation_changed(true)
	check(button.modulate.a < 1.0, "observation mode fades the button")
	glade._on_observation_changed(false)
	check(is_equal_approx(button.modulate.a, 1.0), "leaving observation restores it")

	# Layout.
	_only_ready(world, "marigold")
	glade._refresh_next_decision()
	for size in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = size
		await process_frame
		await process_frame
		var rect := button.get_global_rect()
		var inside := Rect2(Vector2.ZERO, Vector2(size)).encloses(rect)
		check(inside and not rect.intersects(glade.dev_tools.button.get_global_rect())
			and not rect.intersects(glade.portrait_toggle.get_global_rect())
			and not rect.intersects(glade.observation_button.get_global_rect()),
			"the button fits the HUD without overlapping its neighbours at %s" % size)
		check(glade.next_decision_portrait.get_global_rect().size == Vector2(32, 32)
			and button.get_global_rect().encloses(glade.next_decision_portrait.get_global_rect()),
			"the portrait stays inside the button at %s" % size)

	glade.queue_free()
	viewport.queue_free()
	await process_frame
	DirAccess.remove_absolute(directory)
	print("Next decision button checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

# Only the named resident waits for a decision.
func _only_ready(world: GladeWorld, resident_id: String) -> void:
	for actor: GladeResident in world.cast:
		actor.trail.clear()
		actor.intent = "pond_swim" if actor is GladeWorld.POND_FISH else "forage"
		actor.until = -1 if actor.id == resident_id else world.minute + 100000
	world.goal_progress.residents.clear()

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
