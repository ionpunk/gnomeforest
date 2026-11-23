extends Node2D

const FLEE_RADIUS := 26.0
const FLIGHT_SPEED := 76.0
const SETTLE_TIME := 0.65
const WANDER_RADIUS := 4.0

# Perches sit along paths and clearings so visitors can see the reaction during normal routes.
const PERCH_GROUPS := [
	[Vector2(160, 143), Vector2(204, 151), Vector2(194, 198)],
	[Vector2(112, 206), Vector2(65, 220), Vector2(145, 234)],
	[Vector2(257, 197), Vector2(308, 218), Vector2(269, 245)],
	[Vector2(-65, 221), Vector2(-105, 247), Vector2(-152, 230)],
	[Vector2(-330, 149), Vector2(-367, 174), Vector2(-391, 136)],
	[Vector2(299, 23), Vector2(336, -17), Vector2(378, -65)],
	[Vector2(222, 329), Vector2(269, 370), Vector2(311, 420)],
	[Vector2(548, 372), Vector2(582, 400), Vector2(609, 439)],
	[Vector2(655, 169), Vector2(626, 209), Vector2(687, 213)],
	# Mushroom Hollow and the western trail into Berry Thicket.
	[Vector2(-432, -210), Vector2(-381, -216), Vector2(-411, -253)],
	[Vector2(-345, -150), Vector2(-398, -123), Vector2(-337, -207)],
	[Vector2(-420, 469), Vector2(-354, 476), Vector2(-415, 532)],
	[Vector2(-352, 526), Vector2(-282, 500), Vector2(-336, 559)],
	# Birch Grove, the east trail, and the far pond bank.
	[Vector2(359, -91), Vector2(315, -32), Vector2(393, -66)],
	[Vector2(497, 204), Vector2(452, 184), Vector2(554, 216)],
	[Vector2(876, 177), Vector2(920, 143), Vector2(835, 190)],
	# Rocky Ridge and the southern trail into Moonlit Clearing.
	[Vector2(881, -182), Vector2(931, -203), Vector2(884, -123)],
	[Vector2(1074, -240), Vector2(1022, -194), Vector2(1040, -224)],
	[Vector2(752, 537), Vector2(797, 584), Vector2(838, 533)],
	[Vector2(908, 626), Vector2(866, 604), Vector2(943, 677)],
	[Vector2(943, 753), Vector2(909, 703), Vector2(980, 777)],
]

const WING_COLORS := [Color("#efd79d"), Color("#c8d8a1"), Color("#e5b68f")]
const BODY_COLOR := Color("#42342c")

class Insect:
	var perches: Array[Vector2] = []
	var perch_index := 0
	var spot: Vector2
	var flight_origin: Vector2
	var flight_progress := 1.0
	var settle_remaining := 0.0
	var phase: float
	var wing_color: Color

var insects: Array[Insect] = []
var _elapsed := 0.0

func _ready() -> void:
	z_index = 0
	for index in PERCH_GROUPS.size():
		var insect := Insect.new()
		insect.perches.assign(PERCH_GROUPS[index])
		insect.spot = insect.perches[0]
		insect.phase = float(index) * 2.1
		insect.wing_color = WING_COLORS[index % WING_COLORS.size()]
		insects.append(insect)

func step(delta: float, residents: Array[GladeResident]) -> void:
	_elapsed += delta
	for insect in insects:
		if insect.flight_progress < 1.0:
			var landing := insect.perches[insect.perch_index]
			var distance := insect.flight_origin.distance_to(landing)
			insect.flight_progress = minf(1.0, insect.flight_progress + delta * FLIGHT_SPEED / distance)
			insect.spot = insect.flight_origin.lerp(landing, insect.flight_progress)
			if insect.flight_progress >= 1.0:
				insect.settle_remaining = SETTLE_TIME
			continue
		if insect.settle_remaining > 0.0:
			insect.settle_remaining = maxf(0.0, insect.settle_remaining - delta)
			continue
		var threat := _nearest_resident(insect.spot, residents)
		if threat != null:
			_begin_flight(insect, threat.position)
			continue
		insect.phase += delta * 1.55
		var offset := Vector2(cos(insect.phase), sin(insect.phase * 2.0)) * WANDER_RADIUS
		insect.spot = insect.perches[insect.perch_index] + offset
	queue_redraw()

func _nearest_resident(spot: Vector2, residents: Array[GladeResident]) -> GladeResident:
	var best: GladeResident
	var best_distance := FLEE_RADIUS * FLEE_RADIUS
	for resident in residents:
		var distance := spot.distance_squared_to(resident.position)
		if distance < best_distance:
			best = resident
			best_distance = distance
	return best

func _begin_flight(insect: Insect, threat: Vector2) -> void:
	var destination := insect.perch_index
	var best_distance := -1.0
	for index in insect.perches.size():
		if index == insect.perch_index:
			continue
		var distance := threat.distance_squared_to(insect.perches[index])
		if distance > best_distance:
			destination = index
			best_distance = distance
	insect.perch_index = destination
	insect.flight_origin = insect.spot
	insect.flight_progress = 0.0

func _draw() -> void:
	for insect in insects:
		var lift := sin(insect.flight_progress * PI) * 11.0 if insect.flight_progress < 1.0 else 0.0
		var spot := (insect.spot - Vector2(0, lift)).round()
		var wing_span := 2.0 if int(_elapsed * 13.0 + insect.phase) % 2 == 0 else 1.0
		draw_rect(Rect2(spot + Vector2(-wing_span, -1), Vector2(wing_span * 2.0 + 1.0, 1)), insect.wing_color)
		draw_rect(Rect2(spot + Vector2(0, -1), Vector2(1, 3)), BODY_COLOR)
