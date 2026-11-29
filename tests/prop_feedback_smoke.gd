extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const ACTION_AUDIO := preload("res://scripts/glade_action_audio.gd")

var failed := 0
var emitted: Array[Dictionary] = []

func _initialize() -> void:
	await process_frame
	var directory := "user://prop-feedback-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var feedback: GladePropFeedback = world.terrain.prop_feedback
	feedback.interaction_feedback_requested.connect(_on_feedback_requested)
	var audio: AudioStreamPlayer2D = ACTION_AUDIO.new()
	world.add_child(audio)
	feedback.interaction_feedback_requested.connect(audio.on_prop_interaction)
	await process_frame
	emitted.clear()

	var mushroom_index := _first_prop_index(feedback, &"mushroom")
	var tree_index := _first_prop_index(feedback, &"tree")
	check(mushroom_index >= 0 and tree_index >= 0,
		"the terrain exposes existing mushroom and veteran-tree props to interaction")
	if mushroom_index >= 0:
		var mushroom: Dictionary = feedback.props[mushroom_index]
		var mushroom_position: Vector2 = (mushroom.pivot as Node2D).position
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		feedback.handle_pointer_at(press, mushroom_position)
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		check(feedback.handle_pointer_at(release, mushroom_position),
			"a visitor press and release activates a nearby mushroom")
		check(emitted.size() == 1 and emitted[0].kind == &"mushroom"
			and emitted[0].source == &"visitor" and emitted[0].position.distance_to(mushroom_position) < 0.1,
			"mushroom feedback emits its kind, source, and world position for audio integration")
		check(audio.stream == ACTION_AUDIO._streams[&"mushroom_tap"]
			and audio._last_cue_ms.get(&"mushroom_tap", -1) >= 0,
			"visitor mushroom clicks play the short mushroom cue")
		var before_non_prop := emitted.size()
		check(not feedback.interact_at(Vector2(50000, 50000), &"visitor")
			and emitted.size() == before_non_prop,
			"clicks outside a prop do not emit interaction feedback")
		var mushroom_sprite := mushroom.sprite as Sprite2D
		await process_frame
		check(mushroom_sprite.position.y <= 0.0 and (mushroom.glow as Sprite2D).modulate.a > 0.0,
			"mushroom feedback starts a small bounce and warm glow")
		await create_timer(0.32).timeout

	if tree_index >= 0:
		var tree: Dictionary = feedback.props[tree_index]
		var tree_position: Vector2 = (tree.pivot as Node2D).position
		check(feedback.interact_at(tree_position, &"visitor"), "visitor can successfully shake a nearby tree")
		var first_cue_time: int = audio._last_cue_ms.get(&"tree_shake", -1)
		check(audio.stream != null and first_cue_time >= 0,
			"a successful tree shake plays the short tree cue through the SFX player")
		var before_repeat := emitted.size()
		check(feedback.interact_at(tree_position, &"visitor")
			and emitted.size() == before_repeat
			and audio._last_cue_ms.get(&"tree_shake", -1) == first_cue_time,
			"the prop cooldown prevents repeated tree cues from overlapping")
		var actor: GladeResident = world.cast[0]
		actor.spot = tree_position + Vector2(100, 0)
		feedback.step_contacts([actor])
		await create_timer(0.4).timeout
		actor.spot = tree_position
		var before_contact := emitted.size()
		feedback.step_contacts([actor])
		check(emitted.size() == before_contact + 1 and emitted.back().kind == &"tree"
			and emitted.back().source == &"resident",
			"resident contact shakes a tree and emits the audio hook")
		var tree_pivot := tree.pivot as Node2D
		await create_timer(0.035).timeout
		check(not is_zero_approx(tree_pivot.rotation), "tree contact starts a restrained sway")
		feedback.step_contacts([actor])
		check(emitted.size() == before_contact + 1,
			"standing beside a prop does not retrigger contact feedback every frame")
		actor.spot = tree_position + Vector2(100, 0)
		feedback.step_contacts([actor])
		await create_timer(0.4).timeout
		actor.spot = tree_position
		feedback.step_contacts([actor])
		check(emitted.size() == before_contact + 2,
			"leaving and returning to a prop permits one new contact response")

	world.free()
	print("Prop feedback checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _first_prop_index(feedback: GladePropFeedback, kind: StringName) -> int:
	for index in feedback.props.size():
		if feedback.props[index].kind == kind:
			return index
	return -1

func _on_feedback_requested(kind: StringName, source: StringName, world_position: Vector2) -> void:
	emitted.append({"kind": kind, "source": source, "position": world_position})

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
