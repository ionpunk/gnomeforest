extends SceneTree

# Standing under the commons rain shelter's roof keeps the rain off: damp does not grow there.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var area := RootfallCommons.shelter_dry_area()
	check(area.size.x > 0.0, "the shelter has a dry area")
	check(WORLD.under_roof(area.get_center()), "its centre is under the roof")
	check(not WORLD.under_roof(area.get_center() + Vector2(0, 200)), "the open terrace is not")
	var needs := {"damp": 10.0, "warmth": 10.0}
	NeedsTraits.advance_moodlets(needs, 600, true and not WORLD.under_roof(area.get_center()), false, "Spring")
	check(float(needs.damp) < 10.0, "under the roof a resident dries in the rain (%.1f)" % float(needs.damp))
	needs = {"damp": 10.0, "warmth": 10.0}
	NeedsTraits.advance_moodlets(needs, 600, true and not WORLD.under_roof(Vector2(-2000, -2000)), false, "Spring")
	check(float(needs.damp) > 10.0, "in the open they get wetter")
	print("shelter_roof_smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
