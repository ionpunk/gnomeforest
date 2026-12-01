class_name NeedsTraits
extends RefCounted

# Needs and Big Five traits as data. Every number below is a PROPOSAL for Kevin to tune in play
# (see docs/knowledge/needs-and-traits.md). Needs run 0-100 and a higher value is more urgent,
# the same direction as hunger. Needs only inform the model and the world's validation: nothing
# here chooses an action.

const NEEDS: Array[String] = ["hunger", "thirst", "fatigue", "wanderlust", "social"]
# Needs stored on the resident. Hunger keeps its legacy field; wanderlust is derived from the
# existing wanderlust_progress / WANDERLUST_THRESHOLD, so its species multiplier and rain rate
# stay the single source of truth.
const STORED_NEEDS: Array[String] = ["thirst", "fatigue", "social"]

# Per game minute (one world tick). A day is 1440 minutes.
const DEFAULT_RATES := {
	"hunger": 0.56,          # the pre-existing rate: 100 in about 3 hours
	"thirst": 0.05,          # 100 in about a day and a half
	"fatigue_active": 0.11,  # while inside the species' active window: 100 in about 15 hours
	"fatigue_rest": 0.03,    # outside it
	"social": 0.04,          # 100 in about 40 hours
}
# Species overrides: only the keys that differ from DEFAULT_RATES.
const SPECIES_RATES := {
	"rabbit": {"social": 0.06, "thirst": 0.05},
	"hedgehog": {"social": 0.03, "fatigue_active": 0.09},
	"frog": {"thirst": 0.02, "social": 0.03},
	"fish": {"thirst": 0.0, "social": 0.02},
	"owl": {"social": 0.03, "fatigue_active": 0.10},
	"cat": {"social": 0.03},
	"wolf": {"social": 0.05, "fatigue_active": 0.10},
	"fox": {"social": 0.05},
}
# Minutes of the day when a resident is awake and accruing fatigue quickly, [from, to), wrapping
# past midnight. The owl, wolf and fox use the nocturnal window through their schedule flag.
const ACTIVE_WINDOWS := {"diurnal": [360, 1260], "nocturnal": [1080, 360]}
# Fatigue recovered per minute while a resident is settled in one of these activities.
const REST_INTENTS: Array[String] = ["rest", "den", "marsh_rest", "pond_rest", "sleep", "sleeping"]
const REST_RECOVERY_PER_MINUTE := 0.35
# Need reductions from existing world events.
const SOCIAL_VISIT_RELIEF := 45.0
const EAT_RELIEF := 58.0  # the existing hunger reduction for a meal, kept in one place
# Thirst has no relieving world action yet (no drink action exists), so it only rises.

const START_VALUES := {"thirst": 15.0, "fatigue": 15.0, "social": 20.0}

# Wording for the model context and the panel. Below 25 a need is not mentioned.
const NEED_WORDS := {"hunger": "hungry", "thirst": "thirsty", "fatigue": "tired",
	"wanderlust": "restless", "social": "lonely"}

const BIG_FIVE: Array[String] = ["Openness", "Conscientiousness", "Extraversion", "Agreeableness",
	"Neuroticism"]

# PROPOSAL: Big Five (and Chattiness) for the ten Lanternfold villagers in docs/characters.md.
# Integers 1-5, 3 neutral. Data only: they are not residents yet.
const VILLAGER_TRAITS := {
	"grum": {"Chattiness": 2, "Openness": 2, "Conscientiousness": 5, "Extraversion": 2, "Agreeableness": 4, "Neuroticism": 3},
	"alder": {"Chattiness": 4, "Openness": 4, "Conscientiousness": 5, "Extraversion": 3, "Agreeableness": 4, "Neuroticism": 4},
	"tobias": {"Chattiness": 5, "Openness": 4, "Conscientiousness": 2, "Extraversion": 4, "Agreeableness": 5, "Neuroticism": 2},
	"marigold": {"Chattiness": 5, "Openness": 4, "Conscientiousness": 4, "Extraversion": 4, "Agreeableness": 5, "Neuroticism": 2},
	"wren": {"Chattiness": 4, "Openness": 3, "Conscientiousness": 5, "Extraversion": 4, "Agreeableness": 2, "Neuroticism": 4},
	"hazel": {"Chattiness": 5, "Openness": 5, "Conscientiousness": 3, "Extraversion": 4, "Agreeableness": 4, "Neuroticism": 2},
	"pebble": {"Chattiness": 4, "Openness": 5, "Conscientiousness": 3, "Extraversion": 3, "Agreeableness": 4, "Neuroticism": 4},
	"fen": {"Chattiness": 5, "Openness": 5, "Conscientiousness": 1, "Extraversion": 5, "Agreeableness": 3, "Neuroticism": 3},
	"posy": {"Chattiness": 4, "Openness": 3, "Conscientiousness": 5, "Extraversion": 4, "Agreeableness": 4, "Neuroticism": 3},
	"juni": {"Chattiness": 1, "Openness": 4, "Conscientiousness": 3, "Extraversion": 1, "Agreeableness": 4, "Neuroticism": 5},
}

# Moodlets: themed pressures shown as equal bars beside the needs and offered to the model as
# context. Same 0-100 scale, higher more urgent (damp = wetter, warmth = colder). They are kept
# apart from NEEDS so the goal ledger vocabulary is unchanged. All numbers are PROPOSALS to tune.
const MOODLETS: Array[String] = ["damp", "warmth", "unease", "homesickness", "boredom", "contentment",
	"curiosity"]
# Contentment and curiosity are the positive moodlets: a higher value means more content or more
# curious, and both fade.
const MOODLET_START := {"damp": 0.0, "warmth": 10.0, "unease": 0.0, "homesickness": 0.0,
	"boredom": 10.0, "contentment": 30.0, "curiosity": 10.0}
const MOODLET_WORDS := {"damp": "damp", "warmth": "cold", "unease": "uneasy",
	"homesickness": "homesick", "boredom": "bored", "contentment": "content", "curiosity": "curious"}
const HOMESICK_DISTANCE := 350.0   # pixels from home before homesickness grows
const HOME_NEAR_DISTANCE := 80.0
const MENACE_DISTANCE := 260.0     # pixels within which Wolfy unsettles non-friends
const UNEASE_MENACE_RATE := 0.8
const UNEASE_NIGHT_AWAY_RATE := 0.1
const UNEASE_CALM_RATE := 0.3
const HOMESICK_RATE := 0.05
const HOMESICK_HOME_RELIEF := 0.6
const BORED_RATE := 0.05           # per minute standing still without resting
const BORED_MOVING_RELIEF := 0.25
const CONTENT_FADE := 0.03
const CONTENT_EAT_GAIN := 25.0
const CONTENT_VISIT_GAIN := 20.0
const CONTENT_TEND_GAIN := 15.0    # tending a garden, sowing, sorting seed or mending the path
# Curiosity: something new close by (a thing not seen in this part of the forest before) raises it;
# it fades slowly and faster while walking, which is when a resident goes and looks.
const CURIOUS_NEW_GAIN := 12.0
const CURIOUS_MAX_NEW_PER_LOOK := 3
const CURIOUS_FADE := 0.04
const CURIOUS_MOVING_RELIEF := 0.15
const CURIOUS_AREA_PIXELS := 256.0 # "this part of the forest": 16 by 16 tiles
const CURIOUS_MEMORY := 80         # things remembered as seen, oldest forgotten first
const DAMP_RAIN_RATE := 1.5        # per minute caught in rain outdoors
const DAMP_DRY_RATE := 0.4         # per minute drying outdoors without rain
const DAMP_SHELTER_DRY_RATE := 1.0 # per minute drying while settled in a rest spot
const COLD_NIGHT_RATE := 0.15      # per minute outdoors at night
const COLD_RAIN_RATE := 0.1        # extra per minute while rained on
const WARM_RATE := 0.3             # per minute recovered by day
const WARM_SHELTER_RATE := 0.6     # per minute recovered while settled in a rest spot
# Extra cold per minute outdoors by season (negative warms). Winter nights bite and winter days
# barely warm; summer nights are mild. Fires would warm too, but the forest has none yet.
const SEASON_COLD := {"Spring": 0.0, "Summer": -0.1, "Autumn": 0.05, "Winter": 0.2}

# One minute for the moodlets. `sheltered` means settled in a rest spot (den, nest, rest).
# `season` is a GladeCalendar season name; "" leaves the seasonal term out.
static func advance_moodlets(needs: Dictionary, minute_of_day: int, raining: bool, sheltered: bool,
		season := "") -> void:
	var damp := float(needs.get("damp", 0.0))
	var cold := float(needs.get("warmth", MOODLET_START["warmth"]))
	var night := in_active_window(minute_of_day, true)
	if raining and not sheltered:
		damp += DAMP_RAIN_RATE
		cold += COLD_RAIN_RATE
	else:
		damp -= DAMP_SHELTER_DRY_RATE if sheltered else DAMP_DRY_RATE
	if sheltered:
		cold -= WARM_SHELTER_RATE
	elif night:
		cold += COLD_NIGHT_RATE
	else:
		cold -= WARM_RATE
	if not sheltered:
		cold += float(SEASON_COLD.get(season, 0.0))
	needs["damp"] = clampf(damp, 0.0, 100.0)
	needs["warmth"] = clampf(cold, 0.0, 100.0)

# One minute for the place-and-company moodlets. `home_distance` is pixels from the resident's
# home; `near_menace` is true when a non-friend is close to Wolfy; `moving` means on a trail.
static func advance_felt(needs: Dictionary, home_distance: float, minute_of_day: int, near_menace: bool,
		moving: bool, resting: bool, lantern := false) -> void:
	var unease := float(needs.get("unease", 0.0))
	if near_menace:
		unease += UNEASE_MENACE_RATE
	elif in_active_window(minute_of_day, true) and home_distance > HOMESICK_DISTANCE and not lantern:
		unease += UNEASE_NIGHT_AWAY_RATE
	else:
		unease -= UNEASE_CALM_RATE
	var homesick := float(needs.get("homesickness", 0.0))
	if home_distance > HOMESICK_DISTANCE:
		homesick += HOMESICK_RATE
	elif home_distance < HOME_NEAR_DISTANCE:
		homesick -= HOMESICK_HOME_RELIEF
	else:
		homesick -= HOMESICK_RATE
	var bored := float(needs.get("boredom", 0.0))
	if moving:
		bored -= BORED_MOVING_RELIEF
	elif not resting:
		bored += BORED_RATE
	needs["unease"] = clampf(unease, 0.0, 100.0)
	needs["homesickness"] = clampf(homesick, 0.0, 100.0)
	needs["boredom"] = clampf(bored, 0.0, 100.0)
	needs["contentment"] = clampf(float(needs.get("contentment", 0.0)) - CONTENT_FADE, 0.0, 100.0)
	var curious := float(needs.get("curiosity", MOODLET_START["curiosity"]))
	curious -= CURIOUS_MOVING_RELIEF if moving else CURIOUS_FADE
	needs["curiosity"] = clampf(curious, 0.0, 100.0)

# A look around: `things` are short names of what is close by ("ripe carrot", "recent sign"), `area`
# the part of the forest the resident stands in. Things not yet in `seen` for that area raise
# curiosity and are remembered. With `quiet` (the first look after a start) they are only remembered.
# Returns how many new things raised curiosity.
static func notice_things(needs: Dictionary, seen: Array, things: Array, area: Vector2i,
		quiet := false) -> int:
	var noticed := 0
	for thing: Variant in things:
		var key := "%s@%d,%d" % [str(thing), area.x, area.y]
		if seen.has(key):
			continue
		seen.append(key)
		noticed += 1
	while seen.size() > CURIOUS_MEMORY:
		seen.pop_front()
	if quiet:
		return 0
	if noticed > 0:
		var gain := CURIOUS_NEW_GAIN * mini(noticed, CURIOUS_MAX_NEW_PER_LOOK)
		needs["curiosity"] = clampf(float(needs.get("curiosity", 0.0)) + gain, 0.0, 100.0)
	return noticed

static func add_contentment(needs: Dictionary, amount: float) -> void:
	needs["contentment"] = clampf(float(needs.get("contentment", 0.0)) + amount, 0.0, 100.0)

static func moodlet_phrase(moodlet: String, value: float) -> String:
	var word: String = MOODLET_WORDS.get(moodlet, moodlet)
	if value >= 65.0:
		return "very %s" % word
	if value >= 45.0:
		return word
	if value >= 25.0:
		return "a bit %s" % word
	return ""

static func rate(species: String, key: String) -> float:
	var overrides: Dictionary = SPECIES_RATES.get(species, {})
	return float(overrides.get(key, DEFAULT_RATES[key]))

static func in_active_window(minute_of_day: int, nocturnal: bool) -> bool:
	var window: Array = ACTIVE_WINDOWS["nocturnal" if nocturnal else "diurnal"]
	var from_minute: int = window[0]
	var to_minute: int = window[1]
	if from_minute < to_minute:
		return minute_of_day >= from_minute and minute_of_day < to_minute
	return minute_of_day >= from_minute or minute_of_day < to_minute

# One minute of decay for the stored needs of a resident (hunger and wanderlust are advanced by
# the world, which owns their existing rules).
static func advance_stored(needs: Dictionary, species: String, nocturnal: bool, minute_of_day: int,
		resting: bool) -> void:
	needs["thirst"] = minf(100.0, float(needs["thirst"]) + rate(species, "thirst"))
	needs["social"] = minf(100.0, float(needs["social"]) + rate(species, "social"))
	var fatigue := float(needs["fatigue"])
	if resting:
		fatigue -= REST_RECOVERY_PER_MINUTE
	elif in_active_window(minute_of_day, nocturnal):
		fatigue += rate(species, "fatigue_active")
	else:
		fatigue += rate(species, "fatigue_rest")
	needs["fatigue"] = clampf(fatigue, 0.0, 100.0)

static func default_stored() -> Dictionary:
	var values := START_VALUES.duplicate()
	values.merge(MOODLET_START)
	return values

# Restores saved stored needs; absent or malformed entries take the defaults.
static func restore_stored(raw: Variant) -> Dictionary:
	var needs := default_stored()
	if raw is Dictionary:
		for key: String in STORED_NEEDS:
			var value: Variant = (raw as Dictionary).get(key)
			if (value is float or value is int) and not is_nan(float(value)) and not is_inf(float(value)):
				needs[key] = clampf(float(value), 0.0, 100.0)
		for key: String in MOODLETS:
			var value: Variant = (raw as Dictionary).get(key)
			if (value is float or value is int) and not is_nan(float(value)) and not is_inf(float(value)):
				needs[key] = clampf(float(value), 0.0, 100.0)
	return needs

static func level_phrase(need: String, value: float) -> String:
	var word: String = NEED_WORDS.get(need, need)
	if value >= 65.0:
		return "very %s" % word
	if value >= 45.0:
		return word
	if value >= 25.0:
		return "a bit %s" % word
	return ""

# "hungry, a bit tired", or "comfortable" when nothing is pressing.
static func summary(values: Dictionary) -> String:
	var parts := PackedStringArray()
	for need: String in NEEDS:
		var phrase := level_phrase(need, float(values.get(need, 0.0)))
		if not phrase.is_empty():
			parts.append(phrase)
	return ", ".join(parts) if not parts.is_empty() else "comfortable"

# "openness 4/5, conscientiousness 5/5, ..." in the Big Five order, lowercase.
static func traits_line(ratings: Dictionary) -> String:
	var parts := PackedStringArray()
	for trait_name: String in BIG_FIVE:
		parts.append("%s %d/5" % [trait_name.to_lower(), int(ratings.get(trait_name, 3))])
	return ", ".join(parts)
