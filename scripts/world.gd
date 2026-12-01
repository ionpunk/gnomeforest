class_name GladeWorld
extends Node2D

signal changed
signal character_sound_requested(cue: StringName, world_position: Vector2)

const STEP := GladeResident.VISUAL_STEP_SECONDS
const DAY := 1440
const START := 7 * 60 + 20
# The default reaches the threshold in 6.5 days; species scale this to about 5–8 days.
const WANDERLUST_THRESHOLD := 6.5 * DAY
const WANDERLUST_RAIN_RATE := 0.5
const WANDERLUST_MIN_DISTANCE := 20.0 * 32.0
const WANDERLUST_ACTION_MINUTES := 20
const WANDERLUST_EXPLORATION_MINUTES := DAY
const WANDERLUST_SPECIES_MULTIPLIERS := {"wolf": 1.3, "hedgehog": 0.8}
const WANDERLUST_HOME_TARGETS := {
	"pip": "clover", "bramble": "den", "moss": "marsh"
}
# Alder keeps the letter post; notes with no recipient (older saves) are his.
const POST_KEEPER := "alder"
# Alder's post round (2026-12-01): he may collect notes left for other villagers at the letter post
# ("carried") and take each to its addressee's door ("delivered"), where they read it at home.
# A note nobody collects stays readable at the post, as before.
const POST_BAG_LIMIT := 4
# The Underhill playground (2026-12-01): the four children may play there by day. Children playing
# within PLAY_GATHER_RADIUS of each other play together: bonds grow and loneliness eases.
const PLAYGROUND_CHILDREN := ["pebble", "fen", "posy", "juni"]
const PLAY_GATHER_RADIUS := 64.0
const PLAY_HUNGER_LIMIT := 60.0
# Story evenings (2026-12-01): after dusk Hazel may tell a story at the story ring, once a night.
# While she is telling it, other villagers are offered "hear_story"; arriving in time to sit within
# STORY_RADIUS eases loneliness and grows the bond with Hazel.
const STORYTELLER := "hazel"
const STORY_RADIUS := 64.0
const STORY_DARKNESS := 0.35
# Lane jar-lanterns (2026-12-01): the jar-lantern posts on the homestead lanes stay dark unless a
# villager carrying a lit hand lantern walks to one after dusk and lights it; it burns until noon.
const LANE_LANTERN_REACH := 40.0
# Tobias's want, once the punt is mended (2026-12-01): he may pole it across the brook and back,
# once a day by daylight. A villager waiting at the ferry dock rides along.
const PUNT_RIDER_RADIUS := 64.0
# Tobias's other want (2026-12-01): to see the far bank in full flood bloom. In spring, within two
# days of a drizzle, he may watch it from the far-bank lookout by day, once a day.
const BLOOM_SEASON := "Spring"
const BLOOM_RAIN_DAYS := 2
# Juni's want (2026-12-01): for Rowan to come to the window. Rowan may nose around the Cobblestitch
# house in the evening (19 to 23), once a night; Juni sees him if she is at home and awake.
const WINDOW_FOX := "rowan"
const WINDOW_WATCHER := "juni"
const WINDOW_HOME_RADIUS := 96.0
# Fen's want, a frog bigger than his hat (2026-12-01): each frog he measures has a size from the
# world minute and the tally (no randomness), and only a big spring or summer frog at the brook
# beats the hat. Pebble's want, a stone warm in his hand: a stone found on a clear summer
# afternoon has lain in the sun. Each is recorded once and saved in `wants_met`.
const FROG_HAT_SIZE := 92  # a frog's size is 0-99; above this it is bigger than Fen's hat
const WARM_STONE_HOURS := [12, 17]
# Fen's fear (2026-12-01): being left at the post office overnight. While it is dark and Fen is at
# home but Alder is far away, Fen's unease grows; it eases again when Alder comes home.
const LEFT_ALONE_CHILD := "fen"
const LEFT_ALONE_GUARDIAN := "alder"
const LEFT_ALONE_RATE := 0.55  # unease per minute; at home the calm easing takes 0.3, so a net +0.25
const LEFT_ALONE_DISTANCE := 350.0
const GUARDIAN_FRET_RATE := 0.15  # Alder's extra unease per minute while Fen is left alone
# Wren's fear of her own temper when tired (2026-12-01): a talk with Wren while her fatigue is at
# least TEMPER_FATIGUE eases loneliness only half as much and does not bring the two closer.
const TEMPER_VILLAGER := "wren"
const TEMPER_FATIGUE := 75.0
# Grum's fear of silence at the dinner table (2026-12-01): at home between 18 and 20 while Pebble is
# far from it, Grum's unease grows (net, like Fen's).
const DINNER_HOURS := [18, 20]
const WANDERLUST_OUTBOUND := "outbound"
const WANDERLUST_STAYING := "staying"
const WANDERLUST_RETURNING := "returning"
const WANDERLUST_RETURN_AFTER_ACTION := "return_after_action"
const RIDGE_CAIRN_POSITION := Vector2(1072, -240)
const RIDGE_CAIRN_SIGHT_RADIUS := 96.0
const RIDGE_CAIRN_INSPECT_RADIUS := 64.0
const RIDGE_CAIRN_FACT := "Three small stones frame the walkable high-ground stand on the Rocky Ridge trail. The cairn is a marker, not a resource."
const MINE_POSITION := Vector2(976, -272)
const MINE_SIGHT_RADIUS := 60.0
const MINE_FACT := "A timber-braced stone seam opens on the north spur of Rocky Ridge, where Grum can occasionally quarry ridge stone for the forest path."
const FOREST_PEBBLE_DEFAULT_POSITION := Vector2(192, 104)
const FOREST_PEBBLE_MOVE_RADIUS := 128.0
const MOVABLE_ITEM_SIGHT_RADIUS := 128.0
const VISITOR_RUSTLE_RADIUS := 96.0
const VISITOR_RUSTLE_LIFETIME := 60
const VISITOR_RUSTLE_APPROACH_CELLS := [Vector2i(0, -7), Vector2i(7, 0), Vector2i(0, 7),
	Vector2i(-7, 0), Vector2i(7, -7), Vector2i(7, 7), Vector2i(-7, 7), Vector2i(-7, -7)]
const OWL_START := Vector2(-208, 240)
const OWL_NEST := Vector2(-432, 112)
const OWL_GOAL_TARGETS := {"den": "deep_forest_nest"}
const HABITAT_RESIDENTS := {
	"scratchy": {"name": "Scratchy", "species": "cat", "home": "birch_shelter",
		"patrol": "birch_trail", "food": "forage_insects", "nocturnal": false,
		"stump_offset": Vector2(0, 8)},
	"wolfy": {"name": "Wolfy", "species": "wolf", "home": "ridge_shelter",
		"patrol": "ridge_cairn", "food": "forage", "nocturnal": true,
		"stump_offset": Vector2(-8, 0)},
	"rowan": {"name": "Rowan", "species": "fox", "home": "thicket_shelter",
		"patrol": "thicket_path", "food": "forage", "nocturnal": true,
		"stump_offset": Vector2(0, -8)},
	# Pasture animals (Kevin 2026-11-30): Woolly the sheep and Daisy the cow share the short-grass
	# pasture beside the root-fall commons.
	"woolly": {"name": "Woolly", "species": "sheep", "home": "pasture_shelter",
		"patrol": "pasture", "food": "graze_pasture", "nocturnal": false,
		"stump_offset": Vector2(8, 4)},
	"daisy": {"name": "Daisy", "species": "cow", "home": "pasture_shelter",
		"patrol": "pasture", "food": "graze_pasture", "nocturnal": false,
		"stump_offset": Vector2(-8, 4)},
}
const HABITAT_FAMILIAR_PAIRS := [["scratchy", "rowan"], ["wolfy", "rowan"], ["woolly", "daisy"]]
# Villagers who already know each other well at the start: parents and children, sisters, grandmother
# and granddaughters, Hazel and Tobias (oldest friends), and the three children who trade stones.
const VILLAGER_BOND_PAIRS := [["grum", "pebble"], ["alder", "fen"], ["marigold", "posy"], ["wren", "juni"],
	["marigold", "wren"], ["hazel", "marigold"], ["hazel", "wren"], ["hazel", "posy"], ["hazel", "juni"],
	["hazel", "tobias"], ["pebble", "fen"], ["pebble", "posy"]]
const LANDMARKS := {
	"home": Vector2(144, 120), "garden": Vector2(240, 120),
	"berries": Vector2(288, 216), "clover": Vector2(112, 224),
	"stump": Vector2(232, 176), "post": Vector2(176, 224),
	"brook": Vector2(328, 152), "den": Vector2(88, 160),
	"fern": Vector2(208, 248), "western_pines": Vector2(-112, 240),
	"lookout": Vector2(528, 208), "pond_shore": Vector2(688, 144),
	"marsh": Vector2(592, 432), "flower_opening": Vector2(336, 496),
	"ridge_cairn": RIDGE_CAIRN_POSITION, "mine": MINE_POSITION,
	"ferry_dock": Vector2(1232, 208),
	# The root-fall commons terrace (Kevin 2026-11-30), in front of the root-fall.
	"commons": Vector2(176, 72),
	"pasture": Vector2(16, -144), "pasture_shelter": Vector2(-48, -176),
	"birch_shelter": Vector2(368, -144), "birch_trail": Vector2(368, -80),
	"ridge_shelter": Vector2(1040, -176),
	"thicket_shelter": Vector2(-368, 528), "thicket_path": Vector2(-432, 464),
	"ashbark_door": Vector2(560, -240),
	"quill_door": Vector2(1520, -240),
	"underhill_door": Vector2(1488, 720),
	"mossback_door": Vector2(1200, 80),
	"burrowes_door": Vector2(-400, 848),
	"cobblestitch_door": Vector2(1616, 432),
	"ashbark_garden": Vector2(560, -208),
	"quill_garden": Vector2(1520, -208),
	"mossback_garden": Vector2(1200, 112),
	"cobblestitch_garden": Vector2(1648, 496),
	"underhill_garden": Vector2(1520, 784),
	"burrowes_garden": Vector2(-272, 848),
	# Homestead workplaces (manifest landmarks, 2026-12-01): crafts happen in the yard where the
	# work belongs instead of indoors.
	"stone_yard": Vector2(624, -240),
	"physic_garden": Vector2(-368, 848),
	"story_ring": Vector2(1648, 624),
	"dye_yard": Vector2(1712, 432),
	"playground": Vector2(1424, 688),
	"bakehouse": Vector2(-272, 848),
	# Drinking water (2026-12-01): the Lanternfold well and the Burrowes rain barrel join the brook,
	# the pond shore and the old ferry dock as places to drink.
	"well": Vector2(1520, 144),
	"burrowes_rain_barrel": Vector2(-236, 732)
}
const THOUGHT_LANDMARK_NAMES := {
	"home": "old clearing", "garden": "garden", "berries": "berry patch",
	"clover": "clover bank", "stump": "meeting stump", "post": "letter post",
	"brook": "brook", "den": "root den", "fern": "fern trail",
	"western_pines": "western pines", "lookout": "far-bank lookout",
	"pond_shore": "pond shore", "ferry_dock": "old ferry dock",
	"stone_yard": "Ashbark stone yard", "physic_garden": "Burrowes physic garden and drying shed",
	"story_ring": "story ring of stump seats", "playground": "Underhill playground",
	"bakehouse": "Burrowes bakehouse",
	"well": "Lanternfold well", "burrowes_rain_barrel": "Burrowes rain barrel", "dye_yard": "Cobblestitch dye yard and quilt frame", "pasture": "short-grass pasture",
	"commons": "root-fall commons",
	"pasture_shelter": "pasture corner", "marsh": "fern marsh", "ridge_cairn": "Rocky Ridge cairn",
	"flower_opening": "Flower Opening", "mine": "Rocky Ridge mine",
	"birch_shelter": "birch shelter", "birch_trail": "birch trail",
	"ridge_shelter": "Rocky Ridge shelter",
	"thicket_shelter": "Berry Thicket shelter", "thicket_path": "Berry Thicket path",
	"ashbark_door": "Ashbark homestead",
	"quill_door": "Quill house in Fernlight Grove",
	"underhill_door": "Underhill house",
	"mossback_door": "Mossback house on the brook",
	"burrowes_door": "Burrowes house by Dewmeadow",
	"cobblestitch_door": "Cobblestitch tailor house",
	"ashbark_garden": "Ashbark garden",
	"quill_garden": "Quill garden",
	"mossback_garden": "Mossback garden",
	"cobblestitch_garden": "Cobblestitch garden",
	"underhill_garden": "Underhill garden",
	"burrowes_garden": "Burrowes garden"
}
# The ten Wild Deep villagers are residents with a home at a homestead door (VillagerCast holds their
# bios, voices and homes). Until the goal ledger carries their goals, they may use these actions.
# Work that belongs to one villager's trade (see docs/knowledge/himp-removal-plan.md).
const VILLAGER_EXTRA_ACTIONS := {"grum": ["mine_work", "lay_ridge_stone", "sort_samples"],
	"marigold": ["sort_seeds", "dry_remedy", "bake_bread", "bring_remedy"], "fen": ["tally_frogs", "play_playground"], "hazel": ["write_down_story", "tell_story"],
	"juni": ["sew_doll_clothes", "play_playground"],
	"wren": ["stitch_quilt"], "alder": ["write_story", "collect_post", "deliver_post"], "pebble": ["find_stone", "play_playground"],
	"posy": ["tend_winter_flower", "play_playground", "bake_bread"], "tobias": ["mend_punt", "make_hand_lantern", "pole_the_punt", "watch_bloom"]}
# Personal crafts (docs/knowledge/villager-crafts.md): an action only its owner is offered, which adds
# to a saved count when it finishes at the right place. "max" 0 means no end. The count is context for
# the model; nothing here decides when a villager crafts.
const VILLAGER_CRAFTS := {
	"stitch_quilt": {"owner": "wren", "key": "quilt_squares", "max": 11, "name": "Quilt of the Year",
		"progress": "%d of %d squares stitched", "event": "%s stitched square %d of the Quilt of the Year."},
	"write_story": {"owner": "alder", "key": "story_pages", "max": 0, "name": "the story Alder is writing",
		"progress": "%d pages written", "event": "%s wrote page %d of a story."},
	"find_stone": {"owner": "pebble", "key": "warm_stones", "max": 0, "name": "Pebble's warm-stone collection",
		"progress": "%d smooth stones found", "event": "%s found smooth stone number %d along the fern trail."},
	# Posy's want: the first flower anyone has seen bloom in the deep winter. Tended only in winter.
	"tend_winter_flower": {"owner": "posy", "key": "winter_flower", "max": 6, "name": "Posy's winter flower",
		"progress": "%d of %d winter tendings", "event": "%s tended the winter flower in its pot (%d of 6).",
		"seasons": ["Winter"], "finish": "The winter flower in Posy's pot opened: the first anyone has seen bloom in the deep winter."},
	# Tobias's want: to cross the brook once more in a boat. He mends the old punt plank by plank.
	"mend_punt": {"owner": "tobias", "key": "punt_planks", "max": 8, "name": "the old ferry punt",
		"progress": "%d of %d planks mended", "event": "%s mended plank %d of the old ferry punt.",
		"finish": "Tobias finished mending the old ferry punt. It floats again."},
	# Bio crafts approved by Kevin 2026-11-30.
	"sort_samples": {"owner": "grum", "key": "sample_stones", "max": 0, "name": "Grum's sample-stone drawers",
		"progress": "%d sample stones labelled", "event": "%s labelled sample stone number %d for the drawers."},
	"tally_frogs": {"owner": "fen", "key": "frog_tally", "max": 0, "name": "Fen's frog tally",
		"progress": "%d frogs measured against his hat", "event": "%s measured frog number %d against his hat."},
	"write_down_story": {"owner": "hazel", "key": "stories_written", "max": 0, "name": "Hazel's story book",
		"progress": "%d stories written down", "event": "%s wrote story number %d into her story book."},
	"dry_remedy": {"owner": "marigold", "key": "remedies", "max": 0, "name": "Marigold's remedy shelf",
		"progress": "%d remedies on the shelf", "event": "%s dried herbs into remedy number %d for the shelf."},
	"sew_doll_clothes": {"owner": "juni", "key": "doll_outfits", "max": 0, "name": "the rag doll's wardrobe",
		"progress": "%d outfits sewn from scraps", "event": "%s sewed the rag doll outfit number %d from scraps."},
}
const CRAFT_HUNGER_LIMIT := 65.0  # too hungry to settle to a craft
# Talking with a named villager (Kevin 2026-11-30: one option per person, so the chooser can pick
# who). Offered for awake villagers the resident already knows, the closest few by bond and distance.
# The world only checks that the two meet; what is said is the model's.
const TALK_PREFIX := "talk_"
const TALK_RADIUS := 48.0
const TALK_OFFER_LIMIT := 3
const TALK_HUNGER_LIMIT := 70.0
const TALK_MINUTES := 20
const VILLAGER_ACTIONS := ["den", "social", "forage", "brook", "fern", "explore", "read", "garden", "harvest",
	"commons_bench", "light_lanterns", "tidy_terrace", "night_walk", "eat_winter_kale", "drink", "hear_story",
	"light_lane_lantern", "share_bread", "eat_commons_bread"]
# Drinking (2026-12-01; thirst used to rise with no way down). Offered to any resident but the fish
# once thirst passes DRINK_THIRST_MIN; the place is the nearest reachable water source.
const DRINK_PLACES := ["brook", "pond_shore", "ferry_dock", "well", "burrowes_rain_barrel"]
const DRINK_THIRST_MIN := 35.0
const DRINK_RELIEF := 70.0
# Hand lanterns (Kevin 2026-11-30): Tobias makes them and hands spares to villagers he talks with.
# A carried lantern glows after dusk, eases unease away from home and opens a lantern-lit night walk.
const HAND_LANTERN := "hand_lantern"
const HAND_LANTERN_MAKER := "tobias"
# Root-fall commons actions (Kevin 2026-11-30): sitting together on a bench, lighting the jar-lanterns
# at dusk (they stay dark unless someone does) and sweeping the terrace. Gnomes only.
const COMMONS_ACTIONS := ["commons_bench", "light_lanterns", "tidy_terrace"]
const COMMONS_GATHER_RADIUS := 48.0
const COMMONS_LANTERN_DARKNESS := 0.35
const ACTIONS := {
	"talk_grum": ["villager", "Talking with Grum", 20],
	"talk_alder": ["villager", "Talking with Alder", 20],
	"talk_tobias": ["villager", "Talking with Tobias", 20],
	"talk_marigold": ["villager", "Talking with Marigold", 20],
	"talk_wren": ["villager", "Talking with Wren", 20],
	"talk_hazel": ["villager", "Talking with Hazel", 20],
	"talk_pebble": ["villager", "Talking with Pebble", 20],
	"talk_fen": ["villager", "Talking with Fen", 20],
	"talk_posy": ["villager", "Talking with Posy", 20],
	"talk_juni": ["villager", "Talking with Juni", 20],
	"rest": ["home", "Resting in the old clearing", 85],
	"drink": ["brook", "Drinking water", 6],
	"play_playground": ["playground", "Playing at the Underhill playground", 30],
	"tell_story": ["story_ring", "Telling a story at the story ring", 45],
	"light_lane_lantern": ["lane_lantern", "Lighting a jar-lantern post on the lane", 6],
	"pole_the_punt": ["ferry_dock", "Poling the mended punt across the brook and back", 40],
	"watch_bloom": ["lookout", "Watching the far bank in flood bloom from the lookout", 35],
	"visit_window": ["cobblestitch_door", "Nosing around the Cobblestitch house under the lit window", 20],
	"bake_bread": ["bakehouse", "Baking bread in the Burrowes bakehouse", 45],
	"bring_remedy": ["villager", "Bringing a warming remedy to a chilled neighbour", 15],
	"share_bread": ["commons", "Leaving fresh loaves at the root-fall commons", 8],
	"eat_commons_bread": ["commons", "Eating a loaf left at the root-fall commons", 12],
	"hear_story": ["story_ring", "Sitting at the story ring to hear Hazel's story", 40],
	"collect_post": ["post", "Collecting letters from the letter post for the round", 10],
	"deliver_post": ["villager", "Delivering a letter to a neighbour's door", 8],
	"garden": ["garden", "Tending the garden", 23],
	"sort_seeds": ["garden", "Sorting garden seeds", 20],
	"harvest": ["garden", "Harvesting a carrot", 17],
	"read": ["post", "Checking the letter post", 13],
	"forage": ["berries", "Foraging for berries", 17],
	"graze": ["clover", "Nibbling clover", 17],
	"eat_clover_sprig": ["clover", "Eating a saved clover sprig", 12],
	"social": ["stump", "Visiting the meeting stump", 36],
	"brook": ["brook", "Listening by the brook", 21],
	"den": ["den", "Resting under the roots", 75],
	"survey_habitat": ["habitat", "Watching the local trail", 20],
	"catch_mouse": ["habitat", "Stalking a field mouse along the trail", 16],
	"graze_pasture": ["pasture", "Grazing the short grass in the pasture", 20],
	"commons_bench": ["commons", "Sitting on a bench at the root-fall commons", 36],
	"light_lanterns": ["commons", "Lighting the jar-lanterns at the root-fall commons", 10],
	"tidy_terrace": ["commons", "Sweeping leaves off the commons terrace", 15],
	"make_hand_lantern": ["den", "Making a hand lantern at his workbench", 35],
	"night_walk": ["fern", "Taking a lantern-lit walk along the fern trail", 30],
	"eat_winter_kale": ["den", "Eating a small winter kale from the pack at home", 12],
	"fern": ["fern", "Exploring the fern trail", 22],
	"western_walk": ["western_pines", "Resting among the western pines", 16],
	"lookout": ["lookout", "Watching the brook from the lookout", 28],
	"notice_rustle": ["shaken_tree", "Taking a moment to notice a tree rustle", 8],
	"inspect_cairn": ["ridge_cairn", "Inspecting the Rocky Ridge cairn", 12],
	"forage_insects": ["marsh", "Catching insects in the reeds", 13],
	"snap_prey": ["pond_shore", "Snapping at dragonflies, fireflies and worms by the pond", 14],
	"marsh": ["marsh", "Exploring the fern marsh", 24],
	"marsh_rest": ["marsh", "Resting beneath the marsh ferns", 70],
	"pond_play": ["pond_shore", "Playing by the pond", 20],
	"spread_seeds": ["flower_opening", "Spreading seeds in the Flower Opening", 20],
	"mine_work": ["mine", "Quarrying stone at the Rocky Ridge mine", 24],
	"lay_ridge_stone": ["stump", "Laying ridge stone along the forest path", 18],
	"stitch_quilt": ["dye_yard", "Stitching a square on the Quilt of the Year frame", 40],
	"write_story": ["den", "Writing a story at home", 30],
	"find_stone": ["fern", "Looking for smooth warm stones along the fern trail", 25],
	"tend_winter_flower": ["burrowes_garden", "Tending the winter flower in its pot", 25],
	"mend_punt": ["ferry_dock", "Mending the old ferry punt", 35],
	"sort_samples": ["stone_yard", "Labelling ridge sample stones in the stone yard", 30],
	"tally_frogs": ["brook", "Measuring frogs against his hat at the brook", 25],
	"write_down_story": ["story_ring", "Writing a story into the story book at the story ring", 35],
	"dry_remedy": ["physic_garden", "Drying herbs into a remedy in the drying shed", 30],
	"sew_doll_clothes": ["den", "Sewing the rag doll an outfit from scraps", 30],
	"push_pebble_north": ["forest_pebble", "Pushing a small pebble north", 8],
	"push_pebble_south": ["forest_pebble", "Pushing a small pebble south", 8],
	"push_pebble_east": ["forest_pebble", "Pushing a small pebble east", 8],
	"push_pebble_west": ["forest_pebble", "Pushing a small pebble west", 8],
	"explore": ["distant woodland", "Exploring a distant part of the forest", WANDERLUST_ACTION_MINUTES]
}
const MOVABLE_ITEM_PUSHES := {
	"push_pebble_north": {"item": "forest_pebble", "direction": Vector2i(0, -1), "name": "small_pebble_north", "direction_name": "north"},
	"push_pebble_south": {"item": "forest_pebble", "direction": Vector2i(0, 1), "name": "small_pebble_south", "direction_name": "south"},
	"push_pebble_east": {"item": "forest_pebble", "direction": Vector2i(1, 0), "name": "small_pebble_east", "direction_name": "east"},
	"push_pebble_west": {"item": "forest_pebble", "direction": Vector2i(-1, 0), "name": "small_pebble_west", "direction_name": "west"}
}
const MOVABLE_ITEM_DEFAULTS := {
	"forest_pebble": {"owner": "forest", "position": FOREST_PEBBLE_DEFAULT_POSITION,
		"radius": FOREST_PEBBLE_MOVE_RADIUS, "name": "small pebble"}
}
const FOOD := {"forage": "berries", "graze": "clover"}
const INVENTORY_SLOT_LIMIT := 5
const INVENTORY_ITEM_ORDER := ["packed_berry", "clover_sprig", "ridge_stone", "hand_lantern", "winter_kale", "loaf"]
const INVENTORY_ITEMS := {
	"packed_berry": preload("res://resources/items/packed_berry.tres"),
	"clover_sprig": preload("res://resources/items/clover_sprig.tres"),
	"ridge_stone": preload("res://resources/items/ridge_stone.tres"),
	"hand_lantern": preload("res://resources/items/hand_lantern.tres"),
	"winter_kale": preload("res://resources/items/winter_kale.tres"),
	"loaf": preload("res://resources/items/loaf.tres")
}
# Bread (2026-12-01, overnight run): the Burrowes household bakes at the bakehouse in their yard
# once a day, carries the loaves to the root-fall commons and leaves them there for anyone hungry.
# Loaves left at the commons go stale after BREAD_STALE_DAYS.
const BAKERS := ["marigold", "posy"]
const LOAVES_PER_BAKE := 3
const COMMONS_BREAD_LIMIT := 6
const BREAD_STALE_DAYS := 2
const BREAD_HUNGER_MIN := 40.0
# Remedies (2026-12-01): Marigold may take one from her shelf (the dry_remedy count) to the villager
# who is coldest or dampest, at least REMEDY_NEED_MIN; on reaching them it warms and dries them.
const HEALER := "marigold"
const REMEDY_NEED_MIN := 60.0
const REMEDY_RELIEF := 40.0
# Sharing food in a talk (2026-12-01): a villager carrying a loaf or a small kale gives one to the
# person they talk with when that person is hungry (SHARE_FOOD_HUNGER or more); they eat it there.
const SHARE_FOODS := ["loaf", "winter_kale"]
const SHARE_FOOD_HUNGER := 50.0
# Kevin 2026-11-30: a ripe winter kale breaks into four small kales for the harvester's inventory.
const KALE_PER_HARVEST := 4
# What the resident last ate or worked on, as a plain fact (Kevin 2026-11-30: worded as ready-made
# sentences they were copied into thoughts, "just like last time"). The prompt gets one only now and
# then (RECOLLECTION_WINDOW); the journal always shows it.
const ITEM_RECOLLECTIONS := {
	"forage": "Berries from the patch were sweet before.",
	"graze": "The clover bank had tender clover before.",
	"garden": "The carrot leaves were small at the last tending.",
	"harvest": "A carrot from the garden made a good meal.",
	"turnip_harvest": "An autumn turnip from the garden was tender.",
	"pond_feed": "Midges gather above the shallows.",
	"mine_work": "A clean ridge stone split at the mine.",
	"lay_ridge_stone": "A ridge stone was fitted along the forest path."
}
const RECOLLECTION_WINDOW := 180  # game minutes; the prompt carries the recollection in one window of three
const SHARED_PATH_PROJECT_LOCATION := "the forest path"
const MAX_NOTES := 24
const MAX_EVENTS := 36
const MAX_BOND_SCORE := 5
const GLADE_TERRAIN := preload("res://scripts/glade_terrain.gd")
const WEATHER_CYCLE := preload("res://scripts/weather_cycle.gd")
const GOAL_LEDGER := preload("res://scripts/goal_ledger.gd")
const GOAL_HISTORY := preload("res://scripts/goal_history.gd")
const GOAL_PACK_DIRECTORY := "res://resources/goals"
const WEATHER_MEMORIES := preload("res://scripts/weather_memories.gd")
const REGION_SIGHTINGS := preload("res://scripts/region_sightings.gd")
const SHARED_PATH_PROJECT := preload("res://scripts/shared_path_project.gd")
const CALENDAR := preload("res://scripts/world_calendar.gd")
const FORAGE_ECOLOGY := preload("res://scripts/forage_ecology.gd")
const AMBIENT_WILDLIFE := preload("res://scripts/ambient_wildlife.gd")
const SURFACE_WORMS := preload("res://scripts/surface_worms.gd")
const FIREFLY_LIGHTS := preload("res://scripts/firefly_lights.gd")
const DRAGONFLIES := preload("res://scripts/dragonflies.gd")
const FIELD_MICE := preload("res://scripts/field_mice.gd")
const HOMESTEAD_GARDENS := preload("res://scripts/homestead_gardens.gd")
const ACTION_AUDIO := preload("res://scripts/glade_action_audio.gd")
const RESIDENT_SUGGESTION := preload("res://scripts/resident_suggestion.gd")
const MOVABLE_ITEM := preload("res://scripts/glade_movable_item.gd")
const POND_FISH := preload("res://scripts/pond_fish.gd")
const OWL_RESIDENT := preload("res://scripts/owl_resident.gd")
const FLOWER_STEWARDSHIP := preload("res://scripts/flower_stewardship.gd")
const RESIDENT_TRACE_LEDGER := preload("res://scripts/resident_trace_ledger.gd")
const CONVERSATION_TOPIC_RESOLVER := preload("res://scripts/conversation_topics.gd")
const WORLD_HISTORY := preload("res://scripts/world_history_ledger.gd")
const MAX_SAVED_CONVERSATION_CHOICES := 1024

var terrain: GLADE_TERRAIN
var weather_cycle: GladeWeatherCycle
var weather_memory_system: GladeWeatherMemories = WEATHER_MEMORIES.new()
var weather_memory_facts: Dictionary = {}
# Last weather type seen (-1 before the first minute) and the latest change {from, to, minute}.
var weather_seen := -1
var weather_changed: Dictionary = {}
var region_sightings: Dictionary = {}
var region_sighting_system: GladeRegionSightings = REGION_SIGHTINGS.new()
var shared_path_project: Dictionary = {}
var shared_path_project_system: GladeSharedPathProject = SHARED_PATH_PROJECT.new()
var ambient_wildlife: AMBIENT_WILDLIFE
var surface_worms: SURFACE_WORMS
var firefly_lights: FIREFLY_LIGHTS
var dragonflies: DRAGONFLIES
var field_mice: FIELD_MICE
# Small prey the frog may take (the frog's own choice, validated here): how many are about, and when
# the next one returns. Dragonflies fly by day, fireflies glow at night, worms surface in rain.
const PREY_MAX := {"dragonfly": 8, "firefly": 12, "worm": 7,
	"mouse_birch_trail": 3, "mouse_ridge_cairn": 3, "mouse_thicket_path": 3}
# Field mice (Kevin 2026-11-30) live on each hunter's patrol ground; Scratchy, Wolfy and Rowan may
# choose to catch one there. Code-drawn ambience like the dragonflies, not residents.
const MOUSE_HUNGER_MIN := 30.0
const PREY_REGROW_MINUTES := 120
const FROG_GLOW_MINUTES := 90
var prey_stock: Dictionary = PREY_MAX.duplicate()
var prey_regrow_at: Dictionary = {}
var forage_ecology: ForageEcology = FORAGE_ECOLOGY.new()
var flower_stewardship: FlowerStewardship = FLOWER_STEWARDSHIP.new()
var resident_trace_ledger: ResidentTraceLedger = RESIDENT_TRACE_LEDGER.new()
var conversation_topic_resolver: ConversationTopics = CONVERSATION_TOPIC_RESOLVER.new()
var chosen_conversation_topics: Array[Dictionary] = []
var world_history_ledger: WorldHistoryLedger = WORLD_HISTORY.new()
var cast: Array[GladeResident] = []
var movable_world_items: Dictionary = {}
var notes: Array = []
var story_night := -1000000  # commons_night() of the last story evening, saved
var last_punt_day := -1  # day Tobias last poled the mended punt, saved
var last_bloom_day := -1  # day Tobias last watched the far bank bloom, saved
var bloom_seen := false  # Tobias has seen the flood bloom at least once, saved
var window_night := -1000000  # commons_night() of Rowan's last visit to the window, saved
var window_seen := 0  # times Juni has seen Rowan at the window, saved
var wants_met := {}  # want id -> world minute it was met (Fen's frog, Pebble's warm stone), saved
var remedy_patient := ""  # who Marigold set out to bring a remedy to (not saved: re-chosen on load)
var last_bake_day := -1  # day the Burrowes bakehouse oven was last fired, saved
var commons_bread := {"count": 0, "day": -1}  # loaves left at the commons and the day they were left, saved
var lane_lanterns_lit := {}  # lane jar-lantern placement name -> commons_night() it was lit, saved
var _lane_lantern_approach := {}  # placement name -> walkable cell beside the post (cached)
var events: Array = []
var foods := {"berries": 4, "clover": 4}
var meals_eaten := {"carrot": 0, "turnip": 0, "winter_kale": 0, "berries": 0, "clover": 0, "loaf": 0}
var resident_inventory: Dictionary = {}
var has_pocket_clover_sprig: bool:
	get:
		return inventory_count("pip", "clover_sprig") > 0
	set(value):
		if value:
			if inventory_count("pip", "clover_sprig") == 0:
				try_add_inventory_item("pip", "clover_sprig")
		else:
			_set_inventory_count("pip", "clover_sprig", 0)
var visitor_tree_rustle: Dictionary = {}
var visitor_note_sequence := 0
# Each homestead has its own small garden (the villagers tend them); see homestead_gardens.gd.
var homestead_gardens = HOMESTEAD_GARDENS.new()
# Goal ledger (docs/knowledge/goal-ledger.md): goals as data, shortlisted per resident, validated here.
var goal_ledger = GOAL_LEDGER.new()
var goal_progress := {"residents": {}, "last_done": {}, "abandoned": {}, "dormant": []}
var goal_history = GOAL_HISTORY.new()  # Goals and plain action picks per resident, for the Goals tab; saved.
# The active-goal step runner (see actions-and-goals-organization.md, "How a long chain is run").
const GOAL_URGENT_HUNGER := 70.0  # A non-food goal is dropped when hunger reaches this.
const GOAL_MAX_OPEN_MINUTES := 360  # A goal open longer than this (world minutes) is dropped.
const GOAL_REPLACED_REASON := "something else came up"  # An abandon for this reason is shown as "replaced".
const GOAL_MAX_FAILURES := 2 # Consecutive ticks the next step fails validation before the goal is dropped.
const GOAL_ABANDON_MEMORY_MINUTES := 720  # How long "I left X unfinished" stays in recent memories.
const GOAL_CHECKIN_MINUTES := 120  # With the chooser on, an open goal pauses for a "continue?" check this often.
const CHOOSER_CONTINUE := "continue"  # The chooser option id that keeps the open goal going.
var goal_checkin_minutes := GOAL_CHECKIN_MINUTES  # Set from the chooser settings.
var goal_checkin_on_weather := true
var chooser_checkins := false  # Set by the glade while the chooser is on and answering.
var goal_checkin_due := {}  # resident id -> why the open goal is waiting for a chooser check-in
var goal_checked_at := {}  # resident id -> world minute of the last check-in (not saved; defaults to the goal start)
var chooser_serial := {}  # resident id -> count of chooser decisions applied, so late thoughts can be matched
var _goal_done_today := {}  # resident id -> {"day": int, "counts": {goal id: int}}
var minute := START
var wanderlust_seed := 0
var manual_sun_angle_active := false
var manual_sun_angle_degrees := 0.0
var visits := 0
var last_social := -120
var last_commons_gathering := -120
var commons_lanterns_night := -1  # the night (see commons_night) whose lanterns someone lit
var last_terrace_tidy_day := -1
var last_mine_work_day := -1
var villager_crafts := {}  # VILLAGER_CRAFTS key -> count, saved with the world
var talked_with := {}  # resident id -> ids of villagers they have talked with (Hazel's true stories), saved
var last_western_visit_day := -1
var last_lookout_visit_day := -1
var accumulator := 0.0
var map_grid := AStarGrid2D.new()
var journal := GladeJournal.new()
var shade := CanvasModulate.new()
var moonlight_light := PointLight2D.new()
var save_ok := true
var inference_available := true
var _interactive := true
var _catching_up := false

func open_world(save_directory := "user://", interactive := true) -> void:
	_load_goal_ledger()
	journal.directory = save_directory
	_interactive = interactive
	foods = forage_ecology.reset(minute)
	_reset_movable_world_items()
	terrain = GLADE_TERRAIN.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.prop_feedback.interaction_feedback_requested.connect(_on_prop_interaction)
	terrain.tall_grass.resident_brushed.connect(_on_tall_grass_brushed)
	y_sort_enabled = true
	terrain.prop_feedback.set_up_foreground(self)
	terrain.village.set_up_foreground(self)
	weather_cycle = WEATHER_CYCLE.new()
	weather_cycle.name = "WeatherCycle"
	add_child(weather_cycle)
	ambient_wildlife = AMBIENT_WILDLIFE.new()
	ambient_wildlife.name = "AmbientWildlife"
	add_child(ambient_wildlife)
	surface_worms = SURFACE_WORMS.new()
	surface_worms.name = "SurfaceWorms"
	add_child(surface_worms)
	add_child(shade)
	var glow := Gradient.new()
	glow.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	glow.offsets = PackedFloat32Array([0.0, 1.0])
	var glow_texture := GradientTexture2D.new()
	glow_texture.gradient = glow
	glow_texture.width = 64
	glow_texture.height = 64
	glow_texture.fill = GradientTexture2D.FILL_RADIAL
	glow_texture.fill_from = Vector2(0.5, 0.5)
	glow_texture.fill_to = Vector2(1.0, 0.5)
	moonlight_light.texture = glow_texture
	moonlight_light.texture_scale = 5.5
	moonlight_light.color = Color("#a9c6ff")
	moonlight_light.energy = 0.0
	moonlight_light.shadow_enabled = false
	moonlight_light.position = GLADE_TERRAIN.MOONLIT_CLEARING_LANDMARK
	add_child(moonlight_light)
	firefly_lights = FIREFLY_LIGHTS.new()
	firefly_lights.name = "FireflyLights"
	add_child(firefly_lights)
	dragonflies = DRAGONFLIES.new()
	dragonflies.name = "Dragonflies"
	add_child(dragonflies)
	field_mice = FIELD_MICE.new()
	field_mice.name = "FieldMice"
	add_child(field_mice)
	var mouse_grounds := {}
	for area: String in FIELD_MICE.AREAS:
		mouse_grounds[area] = LANDMARKS[area]
	field_mice.setup(mouse_grounds)
	_build_grid()
	# The resident id stays "pip" so existing saves keep resolving the same rabbit.
	_add_resident("pip", "Fluffy", "rabbit", preload("res://art/rabbit.png"), LANDMARKS.clover)
	_add_resident("bramble", "Bramble", "hedgehog", preload("res://art/hedgehog.png"), LANDMARKS.den)
	_add_resident("moss", "Moss", "frog", preload("res://art/frog.png"), LANDMARKS.marsh)
	var fish := POND_FISH.new()
	fish.start_in_pond()
	add_child(fish)
	cast.append(fish)
	var owl: OWL_RESIDENT = OWL_RESIDENT.new()
	owl.configure("owl", "Sable", "owl", preload("res://art/owl.png"))
	owl.set_meta("nocturnal_schedule", true)
	owl.nest = OWL_NEST
	owl.spot = OWL_START
	owl.position = OWL_START
	owl.restore_thought("", [])
	add_child(owl)
	cast.append(owl)
	_add_habitat_resident("scratchy", preload("res://art/scratchy.png"))
	_add_habitat_resident("wolfy", preload("res://art/wolfy.png"))
	_add_habitat_resident("rowan", preload("res://art/rowan.png"))
	_add_habitat_resident("woolly", preload("res://art/sheep.png"))
	_add_habitat_resident("daisy", preload("res://art/cow.png"))
	for villager_id: String in VillagerCast.ids():
		var bio := VillagerCast.entry(villager_id)
		var home_key := VillagerCast.home(villager_id)
		_add_resident(villager_id, str(bio.name).split(" ")[0], "gnome",
			load(VillagerCast.sheet_path(villager_id)) as Texture2D, LANDMARKS[home_key])
	var saved := journal.read("world")
	var saved_wanderlust_seed: Variant = saved.get("wanderlust_seed")
	if _is_exact_integer_variant(saved_wanderlust_seed):
		wanderlust_seed = int(saved_wanderlust_seed)
	elif wanderlust_seed == 0:
		wanderlust_seed = randi()
	var previous_minute := minute
	var recap := ""
	if not saved.is_empty():
		_restore(saved)
	_seed_new_habitat_bonds(saved.get("actors", {}))
	if not saved.is_empty():
		previous_minute = minute
		recap = _catch_up(float(saved.get("saved_at", 0)))
	visits += 1
	if visits == 1:
		record("You found the glade.")
	elif minute - previous_minute >= 2:
		record("You returned after %d glade minutes away.%s" % [minute - previous_minute, recap])
	else:
		record("You returned to the glade.%s" % recap)
	for resident in cast:
		resident.reset_visual_position()
	_refresh_decor()
	if _interactive:
		var action_audio := ACTION_AUDIO.new()
		action_audio.name = "ActionAudio"
		add_child(action_audio)
		character_sound_requested.connect(action_audio.play_cue)
		terrain.prop_feedback.interaction_feedback_requested.connect(action_audio.on_prop_interaction)
		persist()

func _reset_movable_world_items() -> void:
	var pebble: GladeMovableItem = MOVABLE_ITEM.new("forest_pebble", "forest",
		FOREST_PEBBLE_DEFAULT_POSITION)
	movable_world_items = {"forest_pebble": pebble}

func _world_item(item_id: String) -> GladeMovableItem:
	var item: Variant = movable_world_items.get(item_id)
	return item as GladeMovableItem if item is GladeMovableItem else null

func _catch_up(saved_at: float) -> String:
	var away := int(maxf(0.0, Time.get_unix_time_from_system() - saved_at) / STEP)
	var catch_up_minutes := mini(away, DAY)
	if catch_up_minutes == 0:
		return ""
	var notes_read_before := _read_note_count()
	var seed_sorts_before := _world_history_kind_count("garden_seed_sorting")
	var mine_work_before := _world_history_kind_count("mine_work")
	var social_before := last_social
	var western_visit_before := last_western_visit_day
	var meals_before: Dictionary = meals_eaten.duplicate()
	_catching_up = true
	for tick in catch_up_minutes:
		advance()
	_catching_up = false
	var highlights: PackedStringArray = []
	var meal_kinds: PackedStringArray = []
	for food: String in ["carrot", "turnip", "winter_kale", "berries", "clover"]:
		var eaten: int = int(meals_eaten.get(food, 0)) - int(meals_before.get(food, 0))
		if eaten > 0:
			var meal_name := "carrots" if food == "carrot" else ("turnips" if food == "turnip"
				else GardenLifecycle.crop_name(food))
			meal_kinds.append(meal_name)
	if meal_kinds.size() == 1:
		highlights.append("Residents ate %s." % meal_kinds[0])
	elif meal_kinds.size() == 2:
		highlights.append("Residents ate %s and %s." % [meal_kinds[0], meal_kinds[1]])
	elif meal_kinds.size() > 2:
		highlights.append("Residents ate %s, %s, and %s." % [meal_kinds[0], meal_kinds[1], meal_kinds[2]])
	var newly_read := _read_note_count() - notes_read_before
	if newly_read == 1:
		highlights.append("A note was read.")
	elif newly_read > 1:
		highlights.append("%d notes were read." % newly_read)
	var seed_sorts := _world_history_kind_count("garden_seed_sorting") - seed_sorts_before
	if seed_sorts == 1:
		highlights.append("Seeds were sorted for a garden bed.")
	elif seed_sorts > 1:
		highlights.append("Seeds were sorted for %d garden beds." % seed_sorts)
	var mine_work_count := _world_history_kind_count("mine_work") - mine_work_before
	if mine_work_count == 1:
		highlights.append("Grum quarried a ridge stone at the mine.")
	elif mine_work_count > 1:
		highlights.append("Grum quarried ridge stone at the mine %d times." % mine_work_count)
	if last_social != social_before:
		highlights.append("Residents met at the stump.")
	if last_western_visit_day != western_visit_before:
		highlights.append("Bramble visited the western pines.")
	return " " + " ".join(highlights) if not highlights.is_empty() else ""

func _read_note_count() -> int:
	var count := 0
	for note: Dictionary in notes:
		if note.get("read", false):
			count += 1
	return count

func _build_grid() -> void:
	var west_edge := _cell(GLADE_TERRAIN.WORLD_BOUNDS.position).x
	var east_edge := GLADE_TERRAIN.BOUNDS.end.x * 4
	var north_edge := GLADE_TERRAIN.BOUNDS.position.y * 4
	var south_edge := GLADE_TERRAIN.BOUNDS.end.y * 4
	map_grid.region = Rect2i(west_edge, north_edge, east_edge - west_edge, south_edge - north_edge)
	map_grid.cell_size = Vector2(8, 8)
	map_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	map_grid.update()
	var scenery_obstacles := terrain.resident_navigation_obstacles()
	var route_tiles: Dictionary = {}
	var routes: Array = GLADE_TERRAIN.all_routes()
	var village_water: Dictionary = GLADE_TERRAIN.VILLAGE.water_cells()
	var water_crossings: Dictionary = GLADE_TERRAIN.water_crossing_cells()
	for route: Array in routes:
		for tile: Vector2i in route:
			route_tiles[tile] = true
	for y in range(map_grid.region.position.y, map_grid.region.end.y):
		for x in range(map_grid.region.position.x, map_grid.region.end.x):
			var point := Vector2(x * 8, y * 8)
			var clearing := pow((point.x - 209.0) / 176.0, 2) + pow((point.y - 157.0) / 125.0, 2)
			var water := pow((point.x - 375.0) / 37.0, 2) + pow((point.y - 183.0) / 86.0, 2)
			var tile := Vector2i(floori(point.x / GLADE_TERRAIN.TILE_SIZE), floori(point.y / GLADE_TERRAIN.TILE_SIZE))
			var open_trail: bool = route_tiles.has(tile)
			var bridge_approach := tile.y == 6 and tile.x >= 10 and tile.x <= 12
			var pond_water := GLADE_TERRAIN.WATER.contains_water(point) and not water_crossings.has(tile)
			var open_ground: bool = GLADE_TERRAIN.VILLAGE.is_open(tile) or GLADE_TERRAIN.PASTURE_RECT.has_point(tile)
			var blocked := (clearing > 1.0 and not open_trail and not open_ground) 				or (water < 1.1 and not bridge_approach) or pond_water or village_water.has(tile)
			map_grid.set_point_solid(Vector2i(x, y), blocked)
	_apply_navigation_obstacles(map_grid, scenery_obstacles)

func _apply_navigation_obstacles(grid: AStarGrid2D, obstacles: Array[Rect2]) -> void:
	for obstacle: Rect2 in obstacles:
		var first_x := ceili(obstacle.position.x / 8.0)
		var first_y := ceili(obstacle.position.y / 8.0)
		var end_x := ceili(obstacle.end.x / 8.0)
		var end_y := ceili(obstacle.end.y / 8.0)
		for y in range(first_y, end_y):
			for x in range(first_x, end_x):
				var cell := Vector2i(x, y)
				if grid.region.has_point(cell) and obstacle.has_point(Vector2(x * 8.0, y * 8.0)):
					grid.set_point_solid(cell, true)

func _add_resident(id: String, title: String, kind: String, sheet: Texture2D, start: Vector2,
		nocturnal_schedule: bool = false) -> void:
	var resident := GladeResident.new()
	resident.configure(id, title, kind, sheet)
	resident.set_meta("nocturnal_schedule", nocturnal_schedule)
	resident.spot = start
	resident.position = start
	resident.restore_thought("", [])
	add_child(resident)
	cast.append(resident)

func _add_habitat_resident(id: String, art: Texture2D) -> void:
	var habitat: Dictionary = HABITAT_RESIDENTS[id]
	_add_resident(id, habitat.name, habitat.species, art, LANDMARKS[habitat.home], habitat.nocturnal)

func _seed_new_habitat_bonds(saved_actors: Dictionary) -> void:
	for pair: Array in HABITAT_FAMILIAR_PAIRS + VILLAGER_BOND_PAIRS:
		if saved_actors.has(pair[0]) and saved_actors.has(pair[1]):
			continue
		var first := _conversation_resident(pair[0])
		var second := _conversation_resident(pair[1])
		if _bond_score(first, second) == 0:
			_increase_bond(first, second)

func set_inference_available(available: bool) -> void:
	inference_available = available

# All five needs on the 0-100 scale, higher more urgent. This is the `needs` shape the goal ledger
# filter reads (docs/knowledge/goal-ledger.md); wanderlust is derived from the existing trip clock.
func need_values(actor: GladeResident) -> Dictionary:
	var values := {"hunger": actor.hunger,
		"wanderlust": clampf(100.0 * actor.wanderlust_progress / WANDERLUST_THRESHOLD, 0.0, 100.0)}
	for need: String in NeedsTraits.STORED_NEEDS:
		values[need] = float(actor.needs.get(need, NeedsTraits.START_VALUES[need]))
	return values

# The `traits` shape the goal ledger reads: trait name to integer rating 1-5.
func trait_ratings(actor: GladeResident) -> Dictionary:
	return actor.profile_personality()

func wanderlust_multiplier(actor: GladeResident) -> float:
	# Unlisted species use a neutral 1.0× baseline derived from stable species identity.
	return float(WANDERLUST_SPECIES_MULTIPLIERS.get(actor.species, 1.0))

func _load_goal_ledger() -> void:
	var places: Array = LANDMARKS.keys()
	var items: Array = INVENTORY_ITEMS.keys()
	goal_ledger.load_directory(GOAL_PACK_DIRECTORY, {"known_places": places, "known_items": items})
	for problem: String in goal_ledger.errors:
		push_warning("Goal ledger: %s" % problem)

# The plain-data context the goal ledger reads (see goal-ledger.md, Integration point).
func _goal_context(actor: GladeResident) -> Dictionary:
	var inventory := {}
	var limits := {}
	for item_id: String in INVENTORY_ITEM_ORDER:
		var count := inventory_count(actor.id, item_id)
		if count > 0:
			inventory[item_id] = count
		var item := _inventory_item(item_id)
		if item != null:
			limits[item_id] = item.max_stack
	var weather := "clear"
	var current_weather: int = weather_cycle.weather_type if weather_cycle.manual_override \
		else WEATHER_CYCLE.weather_for_day(int(minute / DAY))
	if current_weather == WEATHER_CYCLE.WeatherType.DRIZZLE:
		weather = "drizzle"
	elif current_weather == WEATHER_CYCLE.WeatherType.MIST:
		weather = "mist"
	var familiar := false
	for peer in cast:
		if peer != actor and not peer is POND_FISH and _bond_score(actor, peer) > 0:
			familiar = true
	var day := int(minute / DAY)
	var today: Dictionary = _goal_done_today.get(actor.id, {})
	var progress: Dictionary = (goal_progress.residents as Dictionary).get(actor.id, {})
	return {
		"resident_id": actor.id, "species": actor.species, "traits": trait_ratings(actor),
		"needs": need_values(actor), "inventory": inventory, "item_limits": limits,
		"inventory_slots": INVENTORY_SLOT_LIMIT, "places": LANDMARKS.keys(), "minute": minute,
		"weather": weather,
		"facts": {"forage.berries_available": int(foods.get("berries", 0)),
			"garden.ready_count": _garden_ready_for(actor), "garden.empty_bed": _garden_has_empty_bed_for(actor),
			"mailbox.unread": _unread_note_count(actor.id) > 0, "bond.familiar_neighbor": familiar,
			"craft.unfinished": _craft_unfinished(actor), "season.name": current_season(),
			"bread.can_bake": _can_do(actor, "bake_bread"),
			"post.round_waiting": actor.id == POST_KEEPER and not _collectable_notes().is_empty(),
			"punt.mended": craft_count("mend_punt") >= int(VILLAGER_CRAFTS.mend_punt.max),
			"far_bank.bloom": far_bank_in_bloom(),
			"remedy.patient_waiting": actor.id == HEALER and _can_do(actor, "bring_remedy"),
			"lanes.dark_post": _can_do(actor, "light_lane_lantern")},
		"last_done": (goal_progress.last_done as Dictionary).get(actor.id, {}),
		"done_today": today.get("counts", {}) if int(today.get("day", -1)) == day else {},
		"done": progress.get("done", []), "current_goal": progress.get("goal", "")}

# A model reply may name a ledger goal (and optionally one of its steps). The ledger validates it
# against the live world; a rejection is final for the tick and is recorded, never replaced.
# Returns the legacy action to run, or "" when the reply is not a ledger proposal or was rejected.
func _ledger_action_for(actor: GladeResident, entry: Dictionary, outcome: Dictionary) -> String:
	var raw: Variant = entry.get("goal")
	if raw is Dictionary:
		raw = (raw as Dictionary).get("id")
	if not (raw is String and goal_ledger.goals.has(raw)):
		raw = entry.get("action")
	if not raw is String or not goal_ledger.goals.has(raw):
		return ""
	var ctx := _goal_context(actor)
	var proposal := {"goal": raw, "step": entry.get("step", "")}
	if ctx.current_goal == raw:
		proposal["done"] = ctx.done
	var verdict: Dictionary = goal_ledger.validate_proposal(ctx, proposal)
	outcome["ledger"] = verdict
	if not bool(verdict.ok):
		actor.last_action_result = "Goal %s rejected (%s): %s" % [raw, verdict.code, verdict.reason]
		return ""
	var step_id: String = str(verdict.step)
	if step_id.is_empty() and not (verdict.next_steps as Array).is_empty():
		step_id = str(verdict.next_steps[0])
	var legacy := str(goal_ledger.actions.get(step_id, {}).get("legacy_action", ""))
	if legacy.is_empty():
		actor.last_action_result = "Goal %s has no way to run step %s yet" % [raw, step_id]
		return ""
	outcome["ledger_step"] = step_id
	return legacy

# A plain action the model or the chooser picked (not a goal) goes into the Goals tab history.
func _record_action_pick(actor: GladeResident, action: String) -> void:
	var label := action
	if ACTIONS.has(action):
		label = str(ACTIONS[action][1])
	elif actor is POND_FISH and actor.ROUTINES.has(action):
		label = str(actor.ROUTINES[action][0])
	_flush_goal_finish(actor)
	goal_history.action(actor.id, action, label, minute)

# Goals whose last step was accepted and is still running: resident id -> true.
var _goal_finish_pending := {}

# Closes the Goals tab entry of a goal whose last step is over (or that a new pick replaces).
func _flush_goal_finish(actor: GladeResident) -> void:
	if _goal_finish_pending.erase(actor.id):
		goal_history.finish(actor.id, "completed", "", minute)

func _flush_finished_goals() -> void:
	for actor in cast:
		if _goal_finish_pending.has(actor.id) and ready_for_decision(actor):
			_flush_goal_finish(actor)

# Records the accepted step as progress; completing the last required step closes the goal.
func _ledger_record_step(actor: GladeResident, outcome: Dictionary) -> void:
	var verdict: Dictionary = outcome.get("ledger", {})
	var step_id := str(outcome.get("ledger_step", ""))
	var goal_id := str(verdict.get("goal", ""))
	if goal_id.is_empty() or step_id.is_empty():
		return
	_mark_done(actor, goal_id)
	var residents: Dictionary = goal_progress.residents
	var state: Dictionary = residents.get(actor.id, {})
	if str(state.get("goal", "")) != goal_id:
		state = {"goal": goal_id, "done": [], "started": minute, "failures": 0, "commitment": 0.0}
		_flush_goal_finish(actor)
		goal_history.begin(actor.id, goal_id, str(goal_ledger.goals[goal_id].label), minute)
	(state.done as Array).append(step_id)
	goal_history.sync_steps(actor.id, goal_id, state.done)
	state["failures"] = 0  # Progress clears the run of failed validations.
	residents[actor.id] = state
	var pending: Array = []
	var goal: Dictionary = goal_ledger.goals[goal_id]
	var required := 0
	var finished := 0
	for step: Dictionary in goal.steps:
		if bool(step.get("optional", false)):
			continue
		var wanted := int(step.get("repeat", 1))
		var times := (state.done as Array).count(step.action)
		required += wanted
		finished += mini(times, wanted)
		if times < wanted:
			pending.append(step.action)
	# Commitment grows with the work already done; the decider's "continue" weight will read it.
	state["commitment"] = float(finished) / float(maxi(1, required))
	if pending.is_empty():
		residents.erase(actor.id)
		_goal_friends_near.erase(actor.id)
		# The goal counts as done for the ledger now, but the Goals tab keeps it open until the resident
		# has actually finished the last step, so a one-step goal is visible while it runs.
		_goal_finish_pending[actor.id] = true
		var last: Dictionary = (goal_progress.last_done as Dictionary).get(actor.id, {})
		last[goal_id] = minute
		goal_progress.last_done[actor.id] = last
		var day := int(minute / DAY)
		var today: Dictionary = _goal_done_today.get(actor.id, {})
		if int(today.get("day", -1)) != day:
			today = {"day": day, "counts": {}}
		today.counts[goal_id] = int(today.counts.get(goal_id, 0)) + 1
		_goal_done_today[actor.id] = today

# --- Active-goal step runner -----------------------------------------------------------------
# The model names a goal once; while the goal stays open the world runs its remaining steps with
# no model call. The runner only continues what the model already chose and the ledger validates;
# it never invents a goal, step or thought. Interrupts drop the goal and hand the resident back
# to the model.

# Continues or abandons the open goal of every idle resident. Returns {resident id: true} for the
# residents whose goal went on (they are not offered to the model this tick).
func _continue_active_goals() -> Dictionary:
	var handled := {}
	_update_sleep_checkins()
	if not chooser_checkins:
		goal_checkin_due.clear()
	var residents: Dictionary = goal_progress.residents
	if residents.is_empty():
		return handled
	for actor in cast:
		if actor is POND_FISH or not residents.has(actor.id) or inference_excluded.has(actor.id) \
				or not ready_for_decision(actor):
			continue
		var state: Dictionary = residents[actor.id]
		var goal: Dictionary = goal_ledger.goals.get(str(state.get("goal", "")), {})
		if goal.is_empty():
			continue
		var interrupt := _goal_interrupt(actor, state, goal)
		if not interrupt.is_empty():
			_abandon_goal(actor, goal, interrupt)
			continue
		if chooser_checkins:
			var checkin := _goal_checkin_reason(actor, state)
			if not checkin.is_empty():
				# A soft decision point: leave the resident for the chooser, which sees "Continue" first.
				goal_checkin_due[actor.id] = checkin
				continue
		var step_id := _continue_goal_step(actor, state)
		if step_id.is_empty():
			state["failures"] = int(state.get("failures", 0)) + 1
			if int(state.failures) >= GOAL_MAX_FAILURES:
				_abandon_goal(actor, goal, "the next step would not work")
			continue
		handled[actor.id] = true
		record("%s kept going with %s." % [actor.label, str(goal.label).to_lower()])
	return handled

# The reason an open goal must be dropped now, or "". Hard rules only; softer choices are the decider's.
func _goal_interrupt(actor: GladeResident, state: Dictionary, goal: Dictionary) -> String:
	if actor.hunger >= GOAL_URGENT_HUNGER and not (goal.get("tags", []) as Array).has("food"):
		return "hunger grew sharp"
	if _near_menace(actor):
		return "Wolfy came near"
	if minute - int(state.get("started", minute)) > GOAL_MAX_OPEN_MINUTES:
		return "it had taken too long"
	return ""

# Validates the goal's next step against the live world and starts it like a model proposal.
# Returns the ledger step id that was started, or "" when it cannot run (nothing is substituted).
func _continue_goal_step(actor: GladeResident, state: Dictionary) -> String:
	var ctx := _goal_context(actor)
	var verdict: Dictionary = goal_ledger.validate_proposal(ctx, {"goal": state.goal, "done": state.done})
	if not bool(verdict.ok) or (verdict.next_steps as Array).is_empty():
		return ""
	var step_id: String = str(verdict.next_steps[0])
	var legacy := str(goal_ledger.actions.get(step_id, {}).get("legacy_action", ""))
	if legacy.is_empty() or not _can_do(actor, legacy) or not _has_action_route(actor, legacy):
		return ""
	_ledger_record_step(actor, {"ledger": verdict, "ledger_step": step_id})
	actor.preferred_companion_id = ""
	_choose(actor, legacy)
	return step_id

# Drops the goal: it goes on cooldown as a finished one does, the resident remembers leaving it,
# and the model is asked as usual.
func _abandon_goal(actor: GladeResident, goal: Dictionary, reason: String) -> void:
	var goal_id := str(goal.id)
	(goal_progress.residents as Dictionary).erase(actor.id)
	goal_history.finish(actor.id, "replaced" if reason == GOAL_REPLACED_REASON else "abandoned", reason, minute)
	goal_checkin_due.erase(actor.id)
	goal_checked_at.erase(actor.id)
	_goal_friends_near.erase(actor.id)
	var last: Dictionary = (goal_progress.last_done as Dictionary).get(actor.id, {})
	last[goal_id] = minute
	goal_progress.last_done[actor.id] = last
	goal_progress.abandoned[actor.id] = {"goal": goal_id, "reason": reason, "minute": minute}
	record("%s left %s unfinished when %s." % [actor.label, str(goal.label).to_lower(), reason])

# --- System 1 chooser (scripts/chooser.gd, docs/knowledge/system1-chooser.md) -------------------
# The chooser only picks among options built here from the same lists perception() offers; every
# pick goes through the same checks as a model reply, and a refused pick changes nothing.

# Why an open goal should pause for a chooser check-in at this step boundary, or "". Soft reasons
# only (hard ones abandon in _goal_interrupt): the sky changed since the last check, night fell (dawn
# for night residents), a friend came close, or a long while passed.
func _goal_checkin_reason(actor: GladeResident, state: Dictionary) -> String:
	var checked := int(goal_checked_at.get(actor.id, int(state.get("started", minute))))
	var friend := _friend_arrived(actor)  # Always looked at, so the next boundary compares with now.
	# goal_checkin_on_weather is the Settings "On events" box: weather, nightfall and friends.
	if goal_checkin_on_weather:
		if not weather_changed.is_empty() and int(weather_changed.get("minute", -1)) > checked:
			return "the weather changed"
		var nocturnal := bool(actor.get_meta("nocturnal_schedule", false))
		if crossed_minute_of_day(checked, minute, DAWN_MINUTE if nocturnal else NIGHTFALL_MINUTE):
			return "dawn came" if nocturnal else "night fell"
		if not friend.is_empty():
			return "%s came by" % friend
	if goal_checkin_minutes > 0 and minute - checked >= goal_checkin_minutes:
		return "a while has passed"
	return ""

const NIGHTFALL_MINUTE := 20 * 60  # Day residents get a goal check-in when night falls,
const DAWN_MINUTE := 6 * 60        # night residents when dawn comes.
const FRIEND_BOND := 3             # bond score from which a neighbour counts as a friend
const FRIEND_NEAR_DISTANCE := 96.0 # pixels: a friend this close has "come by"
var _goal_friends_near := {}       # resident id -> {friend id: true} at the last goal step boundary

# True when the world clock passed `minute_of_day` after `from` and up to `to`.
static func crossed_minute_of_day(from: int, to: int, minute_of_day: int) -> bool:
	return to > from and floori(float(to - minute_of_day) / DAY) > floori(float(from - minute_of_day) / DAY)

# The name of a friend (bond FRIEND_BOND+) who came within FRIEND_NEAR_DISTANCE since this resident's
# last goal step boundary, or "". The first look for a goal only records who is near.
func _friend_arrived(actor: GladeResident) -> String:
	var near := {}
	var arrived := ""
	for peer in cast:
		if peer == actor or peer is POND_FISH or _bond_score(actor, peer) < FRIEND_BOND:
			continue
		if peer.spot.distance_to(actor.spot) <= FRIEND_NEAR_DISTANCE:
			near[peer.id] = true
			if arrived.is_empty() and _goal_friends_near.has(actor.id) 					and not (_goal_friends_near[actor.id] as Dictionary).has(peer.id):
				arrived = peer.label
	_goal_friends_near[actor.id] = near
	return arrived

# --- Sleep check-ins ---------------------------------------------------------------------------
# A sleeper is asked for no thoughts, but with the chooser answering it gets a soft decision point
# every SLEEP_CHECKIN_MINUTES and at once when something wakes-worthy happens. The chooser sees
# "Keep sleeping" first; keeping it changes nothing, any other legal pick wakes the resident through
# the normal validation. There is no authored wake-up routine.

const SLEEP_CHECKIN_MINUTES := 30
const SLEEP_MORNING_MINUTE := 6 * 60  # Day sleepers get a check-in at this time of day.
var sleep_checkin_due := {}  # resident id -> why the check-in is due
var _sleep_since := {}
var _sleep_checked_at := {}
var _sleep_threat_answered := {}

# True while the resident rests or sleeps in place (the intents the sleep cue shows), not travelling.
func is_sleeping(actor: GladeResident) -> bool:
	return actor.intent in NeedsTraits.REST_INTENTS and actor.trail.is_empty() and not ready_for_decision(actor)

func is_sleep_action(action: String) -> bool:
	return action in NeedsTraits.REST_INTENTS

func _update_sleep_checkins() -> void:
	if not chooser_checkins:
		sleep_checkin_due.clear()
		_sleep_since.clear()
		_sleep_checked_at.clear()
		_sleep_threat_answered.clear()
		return
	for actor in cast:
		if not is_sleeping(actor):
			for table: Dictionary in [sleep_checkin_due, _sleep_since, _sleep_checked_at, _sleep_threat_answered]:
				table.erase(actor.id)
			continue
		if not _sleep_since.has(actor.id):
			_sleep_since[actor.id] = minute
		if not sleep_checkin_due.has(actor.id):
			var reason := _sleep_checkin_reason(actor)
			if not reason.is_empty():
				sleep_checkin_due[actor.id] = reason

func _sleep_threat(actor: GladeResident) -> String:
	if _near_menace(actor):
		return "Wolfy came near"
	if actor.hunger >= GOAL_URGENT_HUNGER:
		return "hunger grew sharp"
	return ""

func _sleep_checkin_reason(actor: GladeResident) -> String:
	var checked := int(_sleep_checked_at.get(actor.id, _sleep_since.get(actor.id, minute)))
	var threat := _sleep_threat(actor)
	if threat.is_empty():
		_sleep_threat_answered.erase(actor.id)
	elif not _sleep_threat_answered.has(actor.id):
		return threat
	if goal_checkin_on_weather and not weather_changed.is_empty() and int(weather_changed.get("minute", -1)) > checked \
			and int(weather_changed.get("to", -1)) == WEATHER_CYCLE.WeatherType.DRIZZLE:
		return "the rain began"
	for note: Dictionary in notes:
		if not note.get("read", false) and _note_is_for(note, actor.id) and int(note.get("minute", -1)) > checked:
			return "a note arrived"
	if not bool(actor.get_meta("nocturnal_schedule", false)):
		var morning := int(minute / DAY) * DAY + SLEEP_MORNING_MINUTE
		if checked < morning and minute >= morning:
			return "morning came"
	if minute - checked >= SLEEP_CHECKIN_MINUTES:
		return "a while has passed"
	return ""

# The chooser answered (or the world no longer needs) this sleeper's check-in.
func _answer_sleep_checkin(actor: GladeResident) -> void:
	sleep_checkin_due.erase(actor.id)
	_sleep_checked_at[actor.id] = minute
	if not _sleep_threat(actor).is_empty():
		_sleep_threat_answered[actor.id] = true

# "Continue: <goal>, step n of m" for a resident at a check-in, or {} when there is nothing to continue.
func _continue_option(actor: GladeResident) -> Dictionary:
	if sleep_checkin_due.has(actor.id):
		return {"id": CHOOSER_CONTINUE, "kind": "continue", "goal": "", "sleep": true, "label": "Keep sleeping",
			"weight": CONTINUE_SWITCH_COST}
	if not goal_checkin_due.has(actor.id):
		return {}
	var state: Dictionary = (goal_progress.residents as Dictionary).get(actor.id, {})
	var goal: Dictionary = goal_ledger.goals.get(str(state.get("goal", "")), {})
	if goal.is_empty():
		return {}
	var required := 0
	for step: Dictionary in goal.steps:
		if not bool(step.get("optional", false)):
			required += int(step.get("repeat", 1))
	var done := mini((state.get("done", []) as Array).size(), required)
	return {"id": CHOOSER_CONTINUE, "kind": "continue", "goal": str(goal.id),
		"label": "Continue: %s, step %d of %d" % [str(goal.label), done + 1, maxi(required, done + 1)],
		"weight": continue_weight(float(state.get("commitment", 0.0)))}

# Hysteresis for "continue": the chooser's probability for carrying on is multiplied by this before
# the pick (GladeChooser.weigh), so a resident does not drop what it is doing for an option it barely
# prefers. A switching cost for every continue, growing with the share of the goal already done.
# PROPOSALS to tune in play.
# Novelty weight (Kevin 2026-11-30, after a live session where no craft or talk was ever chosen):
# a resident's own pursuits (crafts, talking with a named villager, personal and habitat goals) weigh
# up to NOVELTY_MAX times more in the chooser's draw when not done for NOVELTY_MINUTES, and 1x right
# after doing them. The chooser still decides; generic options keep weight 1. Not saved: a reopened
# world starts every pursuit as fresh.
const NOVELTY_MAX := 3.0
const NOVELTY_MINUTES := 720
var last_done_minute := {}  # resident id -> {action or goal id: game minute last started}

func _mark_done(actor: GladeResident, id: String) -> void:
	var done: Dictionary = last_done_minute.get(actor.id, {})
	done[id] = minute
	last_done_minute[actor.id] = done

func _is_pursuit(id: String, kind: String) -> bool:
	if kind == "goal":
		return goal_ledger.goals.has(id) and str(goal_ledger.goals[id].get("category", "")) in ["personal", "habitat"]
	return VILLAGER_CRAFTS.has(id) or id.begins_with(TALK_PREFIX) or id == "catch_mouse"

func novelty_weight(actor: GladeResident, id: String, kind: String) -> float:
	if not _is_pursuit(id, kind):
		return 1.0
	var done: Dictionary = last_done_minute.get(actor.id, {})
	if not done.has(id):
		return NOVELTY_MAX
	var since := clampf(float(minute - int(done[id])) / NOVELTY_MINUTES, 0.0, 1.0)
	return 1.0 + (NOVELTY_MAX - 1.0) * since

const CONTINUE_SWITCH_COST := 1.5
const CONTINUE_COMMITMENT_WEIGHT := 2.0

static func continue_weight(commitment: float) -> float:
	return CONTINUE_SWITCH_COST * (1.0 + CONTINUE_COMMITMENT_WEIGHT * clampf(commitment, 0.0, 1.0))

# The chooser's option list for one perception() entry: continue first (at a check-in), then the
# legal offered actions, then the goal-ledger shortlist. Nothing outside those lists is offered.
func chooser_options(actor: GladeResident, context: Dictionary) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var continuing := _continue_option(actor)
	if not continuing.is_empty():
		options.append(continuing)
	var overrides := _goal_target_overrides(actor)
	for action: Variant in context.get("offered_actions", []):
		var id := str(action)
		var option := {"id": id, "kind": "action", "label": id, "target": "", "weight": novelty_weight(actor, id, "action")}
		if ACTIONS.has(id):
			option.label = str(ACTIONS[id][1])
			option.target = str(overrides.get(id, ACTIONS[id][0]))
		elif actor is POND_FISH and actor.ROUTINES.has(id):
			option.label = str(actor.ROUTINES[id][0])
			option.target = "pond_water"
		options.append(option)
	for entry: Variant in context.get("goal_ledger", []):
		if not entry is Dictionary or not goal_ledger.goals.has(str(entry.get("id", ""))):
			continue
		var goal: Dictionary = goal_ledger.goals[str(entry.id)]
		if not continuing.is_empty() and str(goal.id) == str(continuing.goal):
			continue
		options.append({"id": str(goal.id), "kind": "goal", "label": str(goal.label),
			"detail": str(goal.get("description", "")), "weight": novelty_weight(actor, str(goal.id), "goal")})
	return options

func _chooser_reject(actor: GladeResident, outcome: Dictionary, reason: String) -> Dictionary:
	outcome.reason = reason
	actor.last_action_result = "The chosen %s was refused: %s" % [str(outcome.get("chosen", "")), reason]
	return outcome

# Applies one chooser pick through the same validation as apply_thoughts(). choice: {id, kind};
# request: the perception() entry the options came from. Returns an outcome like apply_thoughts'
# ({resident, applied, result, reason, chosen, kind, action?, serial?}). A refusal is final for this
# decision: nothing is substituted, last_action_result says why, and the resident is asked again later.
func apply_choice(actor_id: String, choice: Dictionary, request: Dictionary) -> Dictionary:
	var kind := str(choice.get("kind", "action"))
	var chosen := str(choice.get("id", ""))
	var outcome := {"resident": actor_id, "applied": false, "result": "rejected", "reason": "",
		"chosen": chosen, "kind": kind, "source": "chooser"}
	var actor: GladeResident = null
	for member in cast:
		if member.id == actor_id:
			actor = member
	if actor == null:
		outcome.reason = "Unknown resident"
		return outcome
	var sleeper_checkin := sleep_checkin_due.has(actor.id) and is_sleeping(actor)
	if not ready_for_decision(actor) and not sleeper_checkin:
		outcome.reason = "Resident state changed while the chooser was running"
		return outcome
	if sleeper_checkin and kind == "continue":
		_answer_sleep_checkin(actor)  # Keep sleeping: nothing changes, the sleep carries on.
		outcome.applied = true
		outcome.result = "applied"
		outcome.reason = "Kept sleeping"
		outcome["action"] = actor.intent
		return outcome
	var state: Dictionary = (goal_progress.residents as Dictionary).get(actor.id, {})
	var open_goal: Dictionary = goal_ledger.goals.get(str(state.get("goal", "")), {})
	if kind == "continue" or (kind == "goal" and not open_goal.is_empty() and chosen == str(open_goal.id)):
		if open_goal.is_empty():
			return _chooser_reject(actor, outcome, "there is no open goal to continue")
		var step_id := _continue_goal_step(actor, state)
		if step_id.is_empty():
			state["failures"] = int(state.get("failures", 0)) + 1
			return _chooser_reject(actor, outcome, "the next step of %s would not work" % str(open_goal.label).to_lower())
		goal_checkin_due.erase(actor.id)
		goal_checked_at[actor.id] = minute
		record("%s kept going with %s." % [actor.label, str(open_goal.label).to_lower()])
		outcome.applied = true
		outcome.result = "applied"
		outcome.reason = "Continued the open goal"
		outcome["action"] = actor.intent
		outcome["ledger_step"] = step_id
		return outcome
	var allowed: Array = request.get("offered_actions", [])
	var action := ""
	var ledger_outcome := {}
	if actor is POND_FISH:
		if kind != "action" or not chosen in allowed or not actor.ROUTINES.has(chosen):
			return _chooser_reject(actor, outcome, "not one of Ripple's offered pond routines")
		_choose(actor, chosen)
		_record_action_pick(actor, chosen)
		return _chooser_applied(actor, outcome, chosen)
	if kind == "goal":
		if not goal_ledger.goals.has(chosen):
			outcome["ledger"] = {"ok": false, "code": "unknown_goal", "reason": "'%s' is not in the goal ledger" % chosen}
			return _chooser_reject(actor, outcome, "it is not a goal in the ledger")
		action = _ledger_action_for(actor, {"action": chosen}, ledger_outcome)
		outcome["ledger"] = ledger_outcome.get("ledger", {})
		if action.is_empty():
			# _ledger_action_for already wrote the ledger's reason into last_action_result.
			outcome.reason = actor.last_action_result
			return outcome
	elif kind == "action":
		if not chosen in allowed:
			return _chooser_reject(actor, outcome, "it was not among the offered actions")
		action = chosen
	else:
		return _chooser_reject(actor, outcome, "unknown option kind %s" % kind)
	if action == "notice_rustle" and request.get("visitor_disturbance", {}).get("sequence") != visitor_tree_rustle.get("sequence"):
		return _chooser_reject(actor, outcome, "the rustle has already passed")
	if not _can_do(actor, action) or not _has_action_route(actor, action):
		return _chooser_reject(actor, outcome, "the world no longer allows %s here" % action)
	if not open_goal.is_empty():
		_abandon_goal(actor, open_goal, GOAL_REPLACED_REASON)
	goal_checkin_due.erase(actor.id)
	if sleeper_checkin:
		_answer_sleep_checkin(actor)
		if not is_sleep_action(action):
			actor.until = -1  # A different pick wakes the sleeper; the new action sets its own timing.
	if kind == "goal":
		_ledger_record_step(actor, ledger_outcome)
		goal_checked_at[actor.id] = minute
		outcome["ledger_step"] = ledger_outcome.get("ledger_step", "")
	else:
		_record_action_pick(actor, action)
	actor.preferred_companion_id = ""
	_choose(actor, action)
	return _chooser_applied(actor, outcome, action)

func _chooser_applied(actor: GladeResident, outcome: Dictionary, action: String) -> Dictionary:
	chooser_serial[actor.id] = int(chooser_serial.get(actor.id, 0)) + 1
	outcome.applied = true
	outcome.result = "applied"
	outcome.reason = "Chosen by the chooser and accepted by the world"
	outcome["action"] = action
	outcome["serial"] = chooser_serial[actor.id]
	changed.emit()
	return outcome

# Applies thoughts written for decisions the chooser already made (requests carry chosen_action).
# The action in a reply is ignored; a thought is kept only while its decision is still the latest.
func apply_chosen_thoughts(batch: Dictionary, requests: Dictionary, outcomes: Array[Dictionary] = []) -> int:
	outcomes.clear()
	var applied := 0
	for actor in cast:
		if not requests.has(actor.id):
			continue
		var outcome := {"resident": actor.id, "applied": false, "result": "rejected", "reason": "", "freshness": ""}
		outcomes.append(outcome)
		var entry: Variant = batch.get(actor.id)
		if not entry is Dictionary or not entry.get("thought", "") is String:
			outcome.freshness = "failed"
			outcome.result = "missing" if entry == null else "rejected"
			outcome.reason = "No response entry for this resident" if entry == null else "Expected an object with a string thought"
			continue
		var request: Dictionary = requests[actor.id]
		var decision: Dictionary = request.get("chosen_action", {})
		if int(decision.get("serial", -1)) != int(chooser_serial.get(actor.id, 0)):
			outcome.reason = "A newer decision replaced the one this thought was about"
			continue
		if request.get("recent_thoughts") != actor.recent_thoughts():
			outcome.reason = "Resident state changed while inference was running"
			continue
		var thought_text := _fresh_thought_text(actor, str(entry.thought), outcome)
		if thought_text.is_empty():
			outcome.reason = "Thought was empty or repeated recent sentences"
			continue
		_set_thought(actor, thought_text)
		applied += 1
		outcome.applied = true
		outcome.result = "applied"
		outcome.reason = "Thought about the chosen %s" % str(decision.get("id", ""))
	changed.emit()
	return applied

func _goal_abandon_memory(actor: GladeResident) -> String:
	var note: Dictionary = (goal_progress.abandoned as Dictionary).get(actor.id, {})
	if note.is_empty() or minute - int(note.minute) > GOAL_ABANDON_MEMORY_MINUTES \
			or not goal_ledger.goals.has(note.goal):
		return ""
	return "I left %s unfinished when %s." % [str(goal_ledger.goals[note.goal].label).to_lower(), note.reason]

# The prey the frog could take now, firefly first at night, then dragonfly by day, then a worm in rain.
func _prey_choice() -> String:
	if firefly_lights != null and firefly_lights.visible and int(prey_stock.firefly) > 0:
		return "firefly"
	if dragonflies != null and dragonflies.visible and int(prey_stock.dragonfly) > 0:
		return "dragonfly"
	if surface_worms != null and surface_worms.visible and int(prey_stock.worm) > 0:
		return "worm"
	return ""

func _take_prey(kind: String) -> void:
	prey_stock[kind] = maxi(0, int(prey_stock[kind]) - 1)
	prey_regrow_at[kind] = minute + PREY_REGROW_MINUTES
	_show_prey_counts()

func _show_prey_counts() -> void:
	dragonflies.set_present_count(int(prey_stock.dragonfly))
	if field_mice != null:
		for area: String in FIELD_MICE.AREAS:
			field_mice.set_area_count(area, int(prey_stock.get("mouse_" + area, 0)))

func _mouse_key(actor: GladeResident) -> String:
	var habitat: Dictionary = HABITAT_RESIDENTS.get(actor.id, {})
	return "mouse_" + str(habitat.get("patrol", "")) if not habitat.is_empty() else ""

func _regrow_prey() -> void:
	for kind: String in PREY_MAX:
		if int(prey_stock[kind]) < int(PREY_MAX[kind]) and minute >= int(prey_regrow_at.get(kind, 0)):
			prey_stock[kind] = int(prey_stock[kind]) + 1
			prey_regrow_at[kind] = minute + PREY_REGROW_MINUTES
			_show_prey_counts()

# The garden key ("ashbark", ...) of a villager's household, or "" for anyone without one.
func _garden_ready_for(actor: GladeResident) -> int:
	var key := _garden_key(actor)
	return homestead_gardens.ready_count(key) if not key.is_empty() else 0

func _garden_has_empty_bed_for(actor: GladeResident) -> bool:
	var key := _garden_key(actor)
	return homestead_gardens.has_empty_bed(key) if not key.is_empty() else false

func _garden_key(actor: GladeResident) -> String:
	if not VillagerCast.has(actor.id):
		return ""
	return homestead_gardens.key_for_door(VillagerCast.home(actor.id))

func _can_tend_homestead_garden(actor: GladeResident, action: String) -> bool:
	var key := _garden_key(actor)
	if key.is_empty():
		return false
	var lifecycle: GardenLifecycle = homestead_gardens.lifecycle(key)
	if action == "harvest":
		var ripe := lifecycle.first_ripe_bed()
		if ripe < 0:
			return false
		# Kale goes into the pack (four small kales), so it needs room, not hunger.
		var ripe_bed: Dictionary = lifecycle.beds.get(lifecycle.bed_ids[ripe], {})
		if str(ripe_bed.get("crop_id", "")) == GardenLifecycle.WINTER_CROP and can_add_inventory_item(actor.id, "winter_kale"):
			return true
		return actor.hunger >= 45.0
	return lifecycle.next_bed_to_tend_in_season(int(homestead_gardens.gardens[key].tendings),
		current_season(), actor.id) >= 0

# Tends or harvests the villager's own garden on arrival; returns the trace action ("" if nothing happened).
func _arrive_homestead_garden(actor: GladeResident, action: String) -> String:
	var key := _garden_key(actor)
	if key.is_empty() or actor.spot.distance_to(homestead_gardens.tend_spot(key)) > 48.0 \
			or not _can_tend_homestead_garden(actor, action):
		actor.until = minute + 4
		return ""
	var entry: Dictionary = homestead_gardens.gardens[key]
	var lifecycle: GardenLifecycle = entry.lifecycle
	if action == "harvest":
		var ripe := lifecycle.first_ripe_bed()
		var bed: Dictionary = lifecycle.beds.get(lifecycle.bed_ids[ripe], {})
		var crop_id := str(bed.get("crop_id", "carrot"))
		if not GardenLifecycle.CROP_IDS.has(crop_id):
			crop_id = "carrot"
		lifecycle.transition(lifecycle.bed_ids[ripe], "harvest")
		if crop_id == GardenLifecycle.WINTER_CROP:
			var kept := 0
			while kept < KALE_PER_HARVEST and try_add_inventory_item(actor.id, "winter_kale"):
				kept += 1
			if kept > 0:
				actor.last_item_action = "harvest"
				record("%s harvested a winter kale from the %s garden and broke it into %d small kales." % [
					actor.label, key.capitalize(), kept])
				return "harvest"
		_eat_relief(actor)
		meals_eaten[crop_id] = int(meals_eaten.get(crop_id, 0)) + 1
		record("%s harvested and ate %s from the %s garden." % [actor.label,
			"some winter kale" if crop_id == GardenLifecycle.WINTER_CROP else "a " + crop_id, key.capitalize()])
		request_character_sound(&"meal", to_global(actor.spot))
		return "harvest"
	entry.tendings = int(entry.tendings) + 1
	var bed_index := lifecycle.next_bed_to_tend_in_season(int(entry.tendings), current_season(), actor.id)
	var sow := GardenLifecycle.crop_for_season(current_season(), actor.id)
	if bed_index >= 0 and lifecycle.tend_existing_crop(lifecycle.bed_ids[bed_index],
			sow if not sow.is_empty() else GardenLifecycle.WINTER_CROP):
		var tended: Dictionary = lifecycle.beds.get(lifecycle.bed_ids[bed_index], {})
		if str(tended.get("crop_id", "")) == GardenLifecycle.WINTER_CROP:
			record("%s tended the winter kale in the %s garden." % [actor.label, key.capitalize()])
		else:
			record("%s tended the %s garden." % [actor.label, key.capitalize()])
		NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_TEND_GAIN)
		return "garden"
	return ""

func _eat_relief(actor: GladeResident) -> void:
	actor.hunger = maxf(0.0, actor.hunger - NeedsTraits.EAT_RELIEF)
	NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_EAT_GAIN)

# Wolfy is the forest's menace; the fox and the owl stay his friends (docs/characters.md).
# What each resident feels about Wolfy, as context for the model only. The fox and the owl are his
# friends; everyone else keeps clear of him. Nothing here scripts a flee or follow routine.
func _menace_note(actor: GladeResident) -> String:
	if actor is POND_FISH or _conversation_resident("wolfy") == null:
		return ""
	if actor.id == "wolfy":
		return "Most of the forest keeps clear of you; only Rowan the fox and the owl are easy in your company."
	if actor.species in ["fox", "owl"]:
		return "Wolfy the wolf is your friend, whatever the rest of the forest thinks of him."
	return "Wolfy the wolf frightens you; you prefer to keep well clear of him."

func _near_menace(actor: GladeResident) -> bool:
	if actor.id == "wolfy" or actor.species in ["fox", "wolf", "owl"]:
		return false
	for other in cast:
		if other.id == "wolfy" and other.spot.distance_to(actor.spot) < NeedsTraits.MENACE_DISTANCE:
			return true
	return false

func _wanderlust_home_target(actor: GladeResident) -> String:
	if actor is OWL_RESIDENT:
		return "deep_forest_nest"
	var habitat: Dictionary = HABITAT_RESIDENTS.get(actor.id, {})
	if not habitat.is_empty():
		return str(habitat.home)
	if VillagerCast.has(actor.id):
		return VillagerCast.home(actor.id)
	return str(WANDERLUST_HOME_TARGETS.get(actor.id, ""))

func _wanderlust_home_position(actor: GladeResident) -> Vector2:
	if actor is OWL_RESIDENT:
		return actor.nest
	var target := _wanderlust_home_target(actor)
	return LANDMARKS.get(target, actor.spot)

func _wanderlust_destination_candidates(actor: GladeResident) -> Array[Vector2]:
	var home := _wanderlust_home_position(actor)
	var minimum_distance_squared := WANDERLUST_MIN_DISTANCE * WANDERLUST_MIN_DISTANCE
	var candidates: Array[Vector2] = []
	for y in range(map_grid.region.position.y, map_grid.region.end.y):
		for x in range(map_grid.region.position.x, map_grid.region.end.x):
			var cell := Vector2i(x, y)
			if map_grid.is_point_solid(cell):
				continue
			var destination := Vector2(cell) * map_grid.cell_size.x
			if not GLADE_TERRAIN.WORLD_BOUNDS.has_point(destination) \
					or destination.distance_squared_to(home) < minimum_distance_squared:
				continue
			candidates.append(destination)
	return candidates

func _choose_wanderlust_destination(actor: GladeResident) -> Variant:
	var candidates := _wanderlust_destination_candidates(actor)
	if candidates.is_empty():
		return null
	var random := RandomNumberGenerator.new()
	random.seed = hash("%d:%s:%d" % [wanderlust_seed, actor.id, actor.wanderlust_trips])
	return candidates[random.randi_range(0, candidates.size() - 1)]

func _advance_wanderlust(actor: GladeResident) -> void:
	match actor.wanderlust_phase:
		WANDERLUST_OUTBOUND:
			return
		WANDERLUST_STAYING:
			if minute >= actor.wanderlust_stay_until:
				_begin_wanderlust_return(actor)
			return
		WANDERLUST_RETURN_AFTER_ACTION:
			if actor.trail.is_empty() and actor.until <= minute:
				_begin_wanderlust_return(actor)
			return
		WANDERLUST_RETURNING:
			if actor.trail.is_empty():
				_begin_wanderlust_return(actor)
			return
	var rain_rate := WANDERLUST_RAIN_RATE if _wanderlust_is_raining() else 1.0
	actor.wanderlust_progress = minf(WANDERLUST_THRESHOLD,
		actor.wanderlust_progress + wanderlust_multiplier(actor) * rain_rate)

func _wanderlust_is_raining() -> bool:
	if not _catching_up and weather_cycle.manual_override:
		return weather_cycle.weather_type == WEATHER_CYCLE.WeatherType.DRIZZLE
	return WEATHER_CYCLE.weather_for_day(int(minute / DAY)) == WEATHER_CYCLE.WeatherType.DRIZZLE

func _start_wanderlust_trip(actor: GladeResident, destination: Vector2) -> bool:
	var home_target := _wanderlust_home_target(actor)
	var cell := _cell(destination)
	if actor is POND_FISH or home_target.is_empty() or not GLADE_TERRAIN.WORLD_BOUNDS.has_point(destination) \
			or not map_grid.region.has_point(cell) \
			or destination.distance_to(_wanderlust_home_position(actor)) < WANDERLUST_MIN_DISTANCE \
			or actor.wanderlust_phase != "":
		return false
	actor.wanderlust_trips += 1
	actor.wanderlust_progress = 0.0
	actor.wanderlust_phase = WANDERLUST_OUTBOUND
	actor.wanderlust_destination = destination
	actor.wanderlust_stay_until = -1
	actor.intent = "explore"
	actor.goal_activity = "explore"
	actor.goal_target = "distant woodland (%d, %d)" % [cell.x, cell.y]
	actor.last_action_result = "Set out for a distant part of the forest."
	var route := map_grid.get_point_path(_cell(actor.spot), cell)
	if route.is_empty():
		actor.last_action_result = "The distant route was blocked; heading home."
		record("%s could not reach a distant place and headed home." % actor.label)
		_begin_wanderlust_return(actor)
		return true
	actor.trail.assign(Array(route).slice(1))
	record("%s set out to explore a distant part of the forest." % actor.label)
	if actor.trail.is_empty():
		_arrive(actor)
	return true

func _begin_wanderlust_return(actor: GladeResident) -> void:
	if actor.wanderlust_phase == WANDERLUST_RETURNING and not actor.trail.is_empty():
		return
	actor.wanderlust_phase = WANDERLUST_RETURNING
	actor.wanderlust_stay_until = -1
	actor.intent = "return_home"
	actor.goal_activity = "return_home"
	actor.goal_target = _wanderlust_home_target(actor)
	actor.trail.clear()
	var home := _wanderlust_home_position(actor)
	if _cell(actor.spot) == _cell(home):
		_finish_wanderlust_return(actor)
		return
	var route := map_grid.get_point_path(_cell(actor.spot), _cell(home))
	if route.is_empty():
		actor.until = minute + 1
		return
	actor.trail.assign(Array(route).slice(1))
	if actor.trail.is_empty():
		_finish_wanderlust_return(actor)

func _finish_wanderlust_return(actor: GladeResident) -> void:
	actor.wanderlust_phase = ""
	actor.wanderlust_destination = Vector2.ZERO
	actor.wanderlust_stay_until = -1
	actor.intent = ""
	actor.goal_activity = ""
	actor.goal_target = ""
	actor.until = minute
	actor.last_action_result = "Returned home after exploring."
	record("%s returned home after exploring." % actor.label)

func _process(delta: float) -> void:
	if not _interactive or cast.is_empty():
		return
	accumulator += delta
	while accumulator >= STEP:
		accumulator -= STEP
		advance()
		_refresh_decor()
		if minute % 22 == 0:
			persist()
		changed.emit()
	for resident in cast:
		resident.step_visual(delta, accumulator)
	ambient_wildlife.step(delta, cast)

func _captured_goal_history() -> Dictionary:
	for actor in cast:
		_flush_goal_finish(actor)  # A goal whose last step was accepted counts as completed in a save.
	return goal_history.capture()

func advance() -> void:
	_flush_finished_goals()
	minute += 1
	resident_trace_ledger.prune(minute)
	_regrow_prey()
	forage_ecology.advance_to(minute, foods)
	for actor in cast:
		if actor is POND_FISH:
			if actor.advance_in_pond(minute):
				record("Ripple caught a midge in the pond shallows.")
			continue
		_advance_wanderlust(actor)
		actor.hunger = minf(100.0, actor.hunger + NeedsTraits.rate(actor.species, "hunger"))
		NeedsTraits.advance_stored(actor.needs, actor.species,
			bool(actor.get_meta("nocturnal_schedule", false)), posmod(minute, DAY),
			actor.trail.is_empty() and actor.until > minute and actor.intent in NeedsTraits.REST_INTENTS)
		if actor.glow_until > 0 and minute >= actor.glow_until:
			actor.glow_until = 0
			actor.set_glow(false)
		NeedsTraits.advance_moodlets(actor.needs, posmod(minute, DAY),
			_wanderlust_is_raining() and not under_roof(actor.spot),
			actor.trail.is_empty() and actor.until > minute and actor.intent in NeedsTraits.REST_INTENTS,
			current_season())
		var lantern_lit := lantern_lit_for(actor)
		actor.set_lantern_light(lantern_lit)
		actor.set_carrying_lantern(inventory_count(actor.id, HAND_LANTERN) > 0 and not is_sleeping(actor))
		NeedsTraits.advance_felt(actor.needs, actor.spot.distance_to(_wanderlust_home_position(actor)),
			posmod(minute, DAY), _near_menace(actor), not actor.trail.is_empty(),
			actor.trail.is_empty() and actor.until > minute and actor.intent in NeedsTraits.REST_INTENTS,
			lantern_lit)
		if actor.id == LEFT_ALONE_CHILD and left_alone_at_night(actor):
			actor.needs["unease"] = minf(100.0, float(actor.needs.get("unease", 0.0)) + LEFT_ALONE_RATE)
		# Alder's fear of being a bad guardian: away at night while Fen waits at home, he frets too.
		if actor.id == LEFT_ALONE_GUARDIAN:
			var ward := _conversation_resident(LEFT_ALONE_CHILD)
			if ward != null and left_alone_at_night(ward):
				actor.needs["unease"] = minf(100.0, float(actor.needs.get("unease", 0.0)) + GUARDIAN_FRET_RATE)
		if actor.id == "grum" and silent_dinner(actor):
			actor.needs["unease"] = minf(100.0, float(actor.needs.get("unease", 0.0)) + LEFT_ALONE_RATE)
		if not actor.trail.is_empty():
			if actor.advance_trail(STEP):
				_arrive(actor)
	_check_social()
	_check_commons_gathering()
	if not _catching_up and minute % CURIOSITY_LOOK_MINUTES == 0:
		look_around_for_new_things()
	_continue_active_goals()  # An offline model still lets a started goal finish.
	_observe_weather_memories()
	_observe_weather_change()

# Every resident looks around: things close by that they have not seen in this part of the forest
# raise curiosity (NeedsTraits.notice_things). Neighbours do not count; recent signs do. Skipped
# during offline catch-up, which nobody watched. Returns resident id -> new things noticed.
func look_around_for_new_things() -> Dictionary:
	var sightings := _awareness_sightings()
	var noticed := {}
	for actor in cast:
		if actor is POND_FISH or is_sleeping(actor):
			continue  # Ripple has no curiosity bar, and sleepers see nothing.
		var summary := SituationalAwareness.summarize(sightings, actor.spot,
			SituationalAwareness.KINDS, actor.id)
		var things: Array = []
		for section: String in ["close_by", "recent_signs"]:
			for entry: Variant in summary.get(section, []):
				things.append(str((entry as Dictionary).get("what", "")))
		var area := Vector2i((actor.spot / NeedsTraits.CURIOUS_AREA_PIXELS).floor())
		var quiet := actor.seen_things.is_empty() and not actor.has_looked_around
		actor.has_looked_around = true
		noticed[actor.id] = NeedsTraits.notice_things(actor.needs, actor.seen_things, things, area, quiet)
	return noticed

# Notes when the sky changes so residents can feel "rain started a little while ago". The first
# observation after a fresh start or an old save only records the current weather.
func _observe_weather_change() -> void:
	var current: int = weather_cycle.weather_type if weather_cycle.manual_override \
		else WEATHER_CYCLE.weather_for_day(int(minute / DAY))
	if weather_seen >= 0 and current != weather_seen:
		weather_changed = {"from": weather_seen, "to": current, "minute": minute}
	weather_seen = current

func _restore_weather_change(seen: Variant, changed: Variant) -> void:
	weather_seen = -1
	weather_changed = {}
	var valid_types := range(WEATHER_CYCLE.WeatherType.CLEAR, WEATHER_CYCLE.WeatherType.DRIZZLE + 1)
	if (seen is int or seen is float) and int(seen) in valid_types:
		weather_seen = int(seen)
	if changed is Dictionary:
		var from_type: Variant = changed.get("from")
		var to_type: Variant = changed.get("to")
		var at: Variant = changed.get("minute")
		if (from_type is int or from_type is float) and int(from_type) in valid_types \
				and (to_type is int or to_type is float) and int(to_type) in valid_types \
				and (at is int or at is float) and int(at) >= 0 and int(at) <= minute:
			weather_changed = {"from": int(from_type), "to": int(to_type), "minute": int(at)}

func _sky_change_text() -> String:
	if weather_changed.is_empty():
		return ""
	var age := minute - int(weather_changed.minute)
	if age < 0 or age > SKY_CHANGE_MINUTES:
		return ""
	var phrase := "the sky changed"
	match int(weather_changed.to):
		WEATHER_CYCLE.WeatherType.CLEAR:
			phrase = "the sky cleared"
		WEATHER_CYCLE.WeatherType.MIST:
			phrase = "soft mist drifted in"
		WEATHER_CYCLE.WeatherType.DRIZZLE:
			phrase = "gentle drizzle began"
	return "%s %s" % [phrase, "just now" if age <= 15 else "a little while ago"]

func _observe_weather_memories() -> void:
	var present_residents: Array[Dictionary] = []
	for actor in cast:
		if not actor.is_inside_tree() or actor is POND_FISH:
			continue
		present_residents.append({"id": actor.id, "intent": actor.intent, "outdoors": true,
			"region": terrain.region_name_at(actor.spot)})
	weather_memory_system.observe_minute(minute, present_residents, weather_memory_facts)

# True when the resident has a personal craft that is not finished (an endless craft never is).
func _craft_unfinished(actor: GladeResident) -> bool:
	for action: String in VILLAGER_CRAFTS:
		var craft: Dictionary = VILLAGER_CRAFTS[action]
		if str(craft.owner) == actor.id:
			return int(craft.max) == 0 or craft_count(action) < int(craft.max)
	return false

func craft_count(action: String) -> int:
	return int(villager_crafts.get(str(VILLAGER_CRAFTS.get(action, {}).get("key", "")), 0))

func _can_do(actor: GladeResident, action: String) -> bool:
	if actor is POND_FISH or not ACTIONS.has(action):
		return false
	if action.begins_with(TALK_PREFIX):
		return _can_talk(actor, action)
	if action == "explore":
		return not _wanderlust_home_target(actor).is_empty() and actor.wanderlust_phase.is_empty() \
			and actor.wanderlust_progress >= WANDERLUST_THRESHOLD
	var habitat: Dictionary = HABITAT_RESIDENTS.get(actor.id, {})
	if action == "drink":
		return float(actor.needs.get("thirst", 0.0)) >= DRINK_THIRST_MIN and not _drink_place(actor).is_empty()
	if action == "light_lane_lantern":
		return (actor.species == "gnome" and inventory_count(actor.id, HAND_LANTERN) > 0 and not is_sleeping(actor)
			and actor.hunger < CRAFT_HUNGER_LIMIT and 1.0 - sunlight_at(minute) >= COMMONS_LANTERN_DARKNESS
			and not _lane_lantern_target(actor).is_empty())
	if action == "bring_remedy":
		return (actor.id == HEALER and craft_count("dry_remedy") > 0 and not is_sleeping(actor)
			and actor.hunger < CRAFT_HUNGER_LIMIT and _remedy_patient_for(actor) != null)
	if action == "bake_bread":
		var bake_hour := posmod(minute, DAY) / 60.0
		return (actor.id in BAKERS and not is_sleeping(actor) and actor.hunger < CRAFT_HUNGER_LIMIT
			and bake_hour >= 6.0 and bake_hour < 16.0 and last_bake_day != int(minute / DAY)
			and can_add_inventory_item(actor.id, "loaf", LOAVES_PER_BAKE)
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.bakehouse)).is_empty())
	if action == "share_bread":
		return (actor.species == "gnome" and inventory_count(actor.id, "loaf") > 0 and not is_sleeping(actor)
			and commons_bread_count() < COMMONS_BREAD_LIMIT
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.commons)).is_empty())
	if action == "eat_commons_bread":
		return (actor.species == "gnome" and commons_bread_count() > 0 and actor.hunger >= BREAD_HUNGER_MIN
			and not is_sleeping(actor)
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.commons)).is_empty())
	if action == "watch_bloom":
		var bloom_hour := posmod(minute, DAY) / 60.0
		return (actor.id == "tobias" and not is_sleeping(actor) and far_bank_in_bloom()
			and bloom_hour >= 7.0 and bloom_hour < 19.0 and last_bloom_day != int(minute / DAY)
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.lookout)).is_empty())
	if action == "pole_the_punt":
		var punt_hour := posmod(minute, DAY) / 60.0
		var punt: Dictionary = VILLAGER_CRAFTS.mend_punt
		return (actor.id == str(punt.owner) and craft_count("mend_punt") >= int(punt.max) and not is_sleeping(actor)
			and actor.hunger < CRAFT_HUNGER_LIMIT and punt_hour >= 8.0 and punt_hour < 18.0
			and last_punt_day != int(minute / DAY)
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.ferry_dock)).is_empty())
	if action == "tell_story":
		return (actor.id == STORYTELLER and not is_sleeping(actor) and actor.hunger < CRAFT_HUNGER_LIMIT
			and 1.0 - sunlight_at(minute) >= STORY_DARKNESS and story_night != commons_night(minute)
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.story_ring)).is_empty())
	if action == "hear_story":
		return (actor.species == "gnome" and actor.id != STORYTELLER and not is_sleeping(actor)
			and _story_underway() and actor.hunger < 70.0
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.story_ring)).is_empty())
	if action == "play_playground":
		var play_hour := posmod(minute, DAY) / 60.0
		return (actor.id in PLAYGROUND_CHILDREN and not is_sleeping(actor) and actor.hunger < PLAY_HUNGER_LIMIT
			and play_hour >= 7.0 and play_hour < 19.0
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.playground)).is_empty())
	if action == "visit_window":
		var window_hour := posmod(minute, DAY) / 60.0
		return (actor.id == WINDOW_FOX and window_hour >= 19.0 and window_hour < 23.0
			and window_night != commons_night(minute) and actor.hunger < 60.0
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.cobblestitch_door)).is_empty())
	if not habitat.is_empty() and action not in ["den", "survey_habitat", "social", "catch_mouse", habitat.food]:
		return false
	if action == "graze_pasture":
		return actor.species in ["sheep", "cow"] and actor.hunger >= 20.0
	if action in COMMONS_ACTIONS:
		return _can_use_commons(actor, action)
	if action == "eat_winter_kale":
		return inventory_count(actor.id, "winter_kale") > 0 and actor.hunger >= 45.0
	if action == "make_hand_lantern":
		return actor.id == HAND_LANTERN_MAKER and actor.hunger < CRAFT_HUNGER_LIMIT \
			and can_add_inventory_item(actor.id, HAND_LANTERN) and _hand_lantern_wanted()
	if action == "night_walk":
		return actor.species == "gnome" and inventory_count(actor.id, HAND_LANTERN) > 0 and not is_sleeping(actor) \
			and actor.hunger < CRAFT_HUNGER_LIMIT and 1.0 - sunlight_at(minute) >= COMMONS_LANTERN_DARKNESS \
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.fern)).is_empty()
	if action == "catch_mouse":
		return not habitat.is_empty() and actor.hunger >= MOUSE_HUNGER_MIN 			and int(prey_stock.get(_mouse_key(actor), 0)) > 0
	if VillagerCast.has(actor.id) and action not in VILLAGER_ACTIONS \
			and action not in VILLAGER_EXTRA_ACTIONS.get(actor.id, []):
		return false
	if VillagerCast.has(actor.id) and action in ["garden", "harvest"]:
		return _can_tend_homestead_garden(actor, action)
	if action == "survey_habitat":
		return not habitat.is_empty()
	if MOVABLE_ITEM_PUSHES.has(action):
		return _world_item_push_plan(actor, action).size() > 0
	if action == "notice_rustle":
		if not _visitor_tree_rustle_is_active() \
				or actor.spot.distance_to(_visitor_tree_rustle_position()) > VISITOR_RUSTLE_RADIUS:
			return false
		if actor.intent == action:
			if actor.visitor_disturbance_sequence == int(visitor_tree_rustle.sequence) \
					or not actor.trail.is_empty() or actor.until > minute:
				return false
	if action == "western_walk":
		var hour := minute % DAY / 60.0
		return actor.id == "bramble" and hour >= 16 and hour < 19 and last_western_visit_day != int(minute / DAY)
	if action == "lookout" and actor.id == "pip":
		var hour := minute % DAY / 60.0
		return hour >= 14 and hour < 19 and last_lookout_visit_day != int(minute / DAY)
	if action == "spread_seeds":
		var hour := minute % DAY / 60.0
		var day := int(minute / DAY)
		return actor.id == "pip" and actor.hunger < 45.0 and hour >= 8.0 and hour < 18.0 \
			and flower_stewardship.can_advance_on_day(day)
	if action == "inspect_cairn":
		if actor.position.distance_to(RIDGE_CAIRN_POSITION) > RIDGE_CAIRN_INSPECT_RADIUS:
			return false
		return not map_grid.get_point_path(_cell(actor.position), _cell(RIDGE_CAIRN_POSITION)).is_empty()
	if action == "pond_play":
		var hour := minute % DAY / 60.0
		return hour >= 10 and hour < 19 and actor.hunger < 45.0
	if action == "sort_seeds" and actor.id == "marigold":
		var seed_key := _garden_key(actor)
		var seed_hour := posmod(minute, DAY) / 60.0
		return not seed_key.is_empty() and actor.hunger < 45.0 and seed_hour >= 8.0 and seed_hour < 18.0 \
			and actor.trail.is_empty() and actor.spot.distance_to(homestead_gardens.tend_spot(seed_key)) <= 48.0 \
			and homestead_gardens.lifecycle(seed_key).next_empty_bed() >= 0
	if action == "sort_seeds":
		return false
	if VILLAGER_CRAFTS.has(action):
		var craft: Dictionary = VILLAGER_CRAFTS[action]
		return actor.id == str(craft.owner) and actor.hunger < CRAFT_HUNGER_LIMIT 			and (int(craft.max) == 0 or craft_count(action) < int(craft.max)) 			and (not craft.has("seasons") or (craft.seasons as Array).has(current_season()))
	if action == "mine_work":
		var hour := posmod(minute, DAY) / 60.0
		var day := int(minute / DAY)
		return actor.id == "grum" and actor.hunger < 45.0 and hour >= 8.0 and hour < 18.0 \
			and last_mine_work_day != day and _has_familiar_bond(actor) \
			and can_add_inventory_item(actor.id, "ridge_stone") \
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.mine)).is_empty()
	if action == "lay_ridge_stone":
		var hour := posmod(minute, DAY) / 60.0
		var day := int(minute / DAY)
		var item := _inventory_item_for_action(action)
		return item != null and actor.id == "grum" and actor.hunger < 45.0 \
			and hour >= 8.0 and hour < 18.0 \
			and inventory_count(actor.id, item.item_id) > 0 \
			and _can_advance_shared_path_with_stone(actor, day) \
			and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.stump)).is_empty()
	if action == "snap_prey":
		return actor.id == "moss" and not _prey_choice().is_empty()
	if action == "forage_insects" and actor.id == "scratchy":
		return actor.hunger >= 45.0
	if action in ["forage_insects", "marsh", "marsh_rest"]:
		return actor.id == "moss"
	if FOOD.has(action):
		return forage_ecology.available(FOOD[action], minute, foods) > 0 and (action != "graze" or actor.id == "pip")
	if action == "eat_clover_sprig":
		var item := _inventory_item_for_action(action)
		return item != null and actor.id == "pip" and actor.hunger >= 45.0 \
			and inventory_count(actor.id, item.item_id) > 0
	match action:
		"rest", "garden", "harvest":
			return false  # Villagers tend and harvest through their homestead garden branch above.
		"den":
			return true
		"read":
			var readable := _readable_note(actor.id)
			return (actor.species == "gnome" and readable >= 0 and not map_grid.get_point_path(
				_cell(actor.spot), _cell(LANDMARKS[_read_place(actor, readable)])).is_empty())
		"collect_post":
			return (actor.id == POST_KEEPER and not _collectable_notes().is_empty()
				and _post_bag(actor.id).size() < POST_BAG_LIMIT
				and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.post)).is_empty())
		"deliver_post":
			return (actor.id == POST_KEEPER and not _post_bag(actor.id).is_empty()
				and not _delivery_door(actor).is_empty()
				and not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS[_delivery_door(actor)])).is_empty())
		"social":
			return minute - last_social > 45
	return true

func inventory_count(actor_id: String, item_id: String) -> int:
	var items: Variant = resident_inventory.get(actor_id, {})
	if not items is Dictionary:
		return 0
	var count: Variant = items.get(item_id, 0)
	return int(count) if _is_exact_integer_variant(count) and int(count) > 0 else 0

func inventory_slot_count(actor_id: String) -> int:
	var count := 0
	for item_id: String in INVENTORY_ITEM_ORDER:
		if inventory_count(actor_id, item_id) > 0:
			count += 1
	return count

func can_add_inventory_item(actor_id: String, item_id: String, quantity: int = 1) -> bool:
	var item := _inventory_item(item_id)
	if quantity <= 0 or item == null or not _has_inventory_holder(actor_id):
		return false
	var current := inventory_count(actor_id, item_id)
	if current + quantity > item.max_stack:
		return false
	return current > 0 or inventory_slot_count(actor_id) < INVENTORY_SLOT_LIMIT

func try_add_inventory_item(actor_id: String, item_id: String, quantity: int = 1) -> bool:
	if not can_add_inventory_item(actor_id, item_id, quantity):
		return false
	_set_inventory_count(actor_id, item_id, inventory_count(actor_id, item_id) + quantity)
	return true

func try_remove_inventory_item(actor_id: String, item_id: String, quantity: int = 1) -> bool:
	var current := inventory_count(actor_id, item_id)
	if quantity <= 0 or current < quantity:
		return false
	_set_inventory_count(actor_id, item_id, current - quantity)
	return true

func inventory_display(actor_id: String) -> String:
	var lines: Array[String] = ["Slots used: %d / %d" % [
		inventory_slot_count(actor_id), INVENTORY_SLOT_LIMIT]]
	var item_lines: Array[String] = []
	for item_id: String in INVENTORY_ITEM_ORDER:
		var count := inventory_count(actor_id, item_id)
		if count <= 0:
			continue
		var item := _inventory_item(item_id)
		if item == null:
			continue
		item_lines.append("%s   ×%d / %d\nUse: %s" % [
			item.display_name, count, item.max_stack, item.use_rule])
	if item_lines.is_empty():
		lines.append("Nothing carried.")
	else:
		lines.append_array(item_lines)
	return "\n\n".join(lines)

# Held stacks in slot order, for the two slot squares beside a resident's name.
func inventory_slot_entries(actor_id: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for item_id: String in INVENTORY_ITEM_ORDER:
		var count := inventory_count(actor_id, item_id)
		var item := _inventory_item(item_id)
		if count > 0 and item != null:
			entries.append({"id": item_id, "name": item.display_name, "count": count, "max": item.max_stack,
				"use": item.use_rule})
	return entries

func inventory_context(actor_id: String) -> Dictionary:
	var held: Array[Dictionary] = []
	for item_id: String in INVENTORY_ITEM_ORDER:
		var count := inventory_count(actor_id, item_id)
		if count <= 0:
			continue
		var item := _inventory_item(item_id)
		if item == null:
			continue
		held.append({
			"id": item.item_id,
			"name": item.display_name,
			"quantity": count,
			"max_stack": item.max_stack,
			"acquisition": item.acquisition_rule,
			"use": item.use_rule,
			"use_action": str(item.use_action)
		})
	return {
		"slots_used": inventory_slot_count(actor_id),
		"slot_capacity": INVENTORY_SLOT_LIMIT,
		"items": held
	}

func _inventory_item(item_id: String) -> ResidentItemData:
	return INVENTORY_ITEMS.get(item_id) as ResidentItemData

func _inventory_item_for_action(action: String) -> ResidentItemData:
	for item_id: String in INVENTORY_ITEM_ORDER:
		var item := _inventory_item(item_id)
		if item != null and item.use_action == StringName(action):
			return item
	return null

func _has_inventory_holder(actor_id: String) -> bool:
	for actor in cast:
		if actor.id == actor_id and not actor is POND_FISH:
			return true
	return false

func _set_inventory_count(actor_id: String, item_id: String, quantity: int) -> void:
	if not _has_inventory_holder(actor_id) or _inventory_item(item_id) == null:
		return
	var current := inventory_count(actor_id, item_id)
	if quantity <= 0:
		var current_items: Variant = resident_inventory.get(actor_id, {})
		if current_items is Dictionary:
			var updated_items: Dictionary = current_items.duplicate()
			updated_items.erase(item_id)
			if updated_items.is_empty():
				resident_inventory.erase(actor_id)
			else:
				resident_inventory[actor_id] = updated_items
		return
	if quantity > current and not can_add_inventory_item(actor_id, item_id, quantity - current):
		return
	var updated_items: Dictionary = resident_inventory.get(actor_id, {}).duplicate()
	updated_items[item_id] = quantity
	resident_inventory[actor_id] = updated_items

func _known_social_peer(actor: GladeResident, peer_id: String) -> GladeResident:
	if peer_id.is_empty() or peer_id == actor.id:
		return null
	for peer in cast:
		if peer == actor or peer.id != peer_id or peer is POND_FISH:
			continue
		return peer
	return null

# Companion pick (Kevin 2026-11-30): after a social choice, a second chooser call picks who to sit
# with. The options are the neighbours this resident knows who could come to the stump; the pick is
# validated like a model's preferred_companion and only sets the preference (the meeting still
# needs both to be there).
# Someone still needs a lantern: Tobias himself, or a villager with none.
func _hand_lantern_wanted() -> bool:
	if inventory_count(HAND_LANTERN_MAKER, HAND_LANTERN) == 0:
		return true
	for villager_id: String in VillagerCast.ids():
		if villager_id != HAND_LANTERN_MAKER and _has_inventory_holder(villager_id) \
				and inventory_count(villager_id, HAND_LANTERN) == 0:
			return true
	return false

# A carried lantern is lit while it is dark and its carrier is up and about.
func lantern_lit_for(actor: GladeResident) -> bool:
	return inventory_count(actor.id, HAND_LANTERN) > 0 and not is_sleeping(actor) \
		and 1.0 - sunlight_at(minute) >= COMMONS_LANTERN_DARKNESS

# Tobias keeps one lantern; a spare goes to a villager he talks with who has none.
func _hand_over_lantern(actor: GladeResident, peer: GladeResident) -> void:
	var maker: GladeResident = actor if actor.id == HAND_LANTERN_MAKER else (peer if peer.id == HAND_LANTERN_MAKER else null)
	if maker == null:
		return
	var other: GladeResident = peer if maker == actor else actor
	if inventory_count(maker.id, HAND_LANTERN) < 2 or inventory_count(other.id, HAND_LANTERN) > 0 \
			or not can_add_inventory_item(other.id, HAND_LANTERN):
		return
	if try_remove_inventory_item(maker.id, HAND_LANTERN) and try_add_inventory_item(other.id, HAND_LANTERN):
		record("%s gave %s a hand lantern." % [maker.label, other.label])

func _can_use_commons(actor: GladeResident, action: String) -> bool:
	if actor.species != "gnome" or is_sleeping(actor) or actor.hunger >= 70.0 \
			or map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS.commons)).is_empty():
		return false
	var hour := posmod(minute, DAY) / 60.0
	match action:
		"commons_bench":
			return minute - last_commons_gathering > 45
		"light_lanterns":
			return 1.0 - sunlight_at(minute) >= COMMONS_LANTERN_DARKNESS and not commons_lanterns_lit()
		"tidy_terrace":
			return actor.hunger < 45.0 and hour >= 8.0 and hour < 18.0 and last_terrace_tidy_day != int(minute / DAY)
	return false

# A night runs from noon to the next noon, so lanterns lit at dusk stay lit through the small hours.
static func commons_night(at_minute: int) -> int:
	return floori(float(at_minute - DAY / 2) / DAY)

func commons_lanterns_lit() -> bool:
	return commons_lanterns_night == commons_night(minute)

static func sunlight_at(at_minute: int) -> float:
	var minute_of_day := posmod(at_minute, DAY)
	return smoothstep(310.0, 470.0, float(minute_of_day)) * (1.0 - smoothstep(1060.0, 1280.0, float(minute_of_day)))

# Residents sitting at the commons together: like a meeting-stump visit, both feel less lonely and
# know each other better. Sitting alone still rests a little.
func _check_commons_gathering() -> void:
	if minute - last_commons_gathering <= 45:
		return
	var company: Array[GladeResident] = []
	for actor in cast:
		if actor.intent == "commons_bench" and actor.trail.is_empty() and actor.until > minute \
				and actor.spot.distance_to(LANDMARKS.commons) <= COMMONS_GATHER_RADIUS:
			company.append(actor)
	if company.size() < 2:
		return
	last_commons_gathering = minute
	for i in company.size():
		for j in range(i + 1, company.size()):
			_increase_bond(company[i], company[j])
	var names := PackedStringArray()
	for actor in company:
		actor.needs["social"] = maxf(0.0, float(actor.needs["social"]) - NeedsTraits.SOCIAL_VISIT_RELIEF)
		NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN)
		var companion := _preferred_companion(actor, company, actor.preferred_companion_id)
		if companion != null:
			actor.last_companion_id = companion.id
		actor.preferred_companion_id = ""
		names.append(actor.label)
	var group_names := ", ".join(names)
	if names.size() == 2:
		group_names = "%s and %s" % [names[0], names[1]]
	record("%s sat together on a bench at the root-fall commons." % group_names)

# A child arriving at the playground plays with the other children already there: each pair's bond
# grows and their loneliness eases. Returns true when someone was there to play with.
func _check_playground_company(arrived: GladeResident) -> bool:
	var company: Array[GladeResident] = [arrived]
	for actor in cast:
		if (actor != arrived and actor.intent == "play_playground" and actor.trail.is_empty()
				and actor.until > minute and actor.spot.distance_to(LANDMARKS.playground) <= PLAY_GATHER_RADIUS):
			company.append(actor)
	if company.size() < 2:
		return false
	var names := PackedStringArray()
	for actor in company:
		if actor != arrived:
			_increase_bond(arrived, actor)
		actor.needs["social"] = maxf(0.0, float(actor.needs["social"]) - NeedsTraits.SOCIAL_VISIT_RELIEF)
		names.append(actor.label)
	var group := "%s and %s" % [", ".join(names.slice(0, names.size() - 1)), names[names.size() - 1]]
	record("%s played together at the Underhill playground." % group)
	return true

# The awake villager most in need of warming or drying (cold or damp at least REMEDY_NEED_MIN) whom
# the healer can walk to; the healer herself is not her own patient.
func _remedy_patient_for(healer: GladeResident) -> GladeResident:
	var best: GladeResident = null
	var best_need := REMEDY_NEED_MIN - 0.001
	for other in cast:
		if other == healer or not VillagerCast.has(other.id):
			continue
		var need := maxf(float(other.needs.get("warmth", 0.0)), float(other.needs.get("damp", 0.0)))
		if need <= best_need:
			continue
		if map_grid.get_point_path(_cell(healer.spot), _cell(other.spot)).is_empty():
			continue
		best = other
		best_need = need
	return best

func _arrive_remedy(actor: GladeResident) -> void:
	var patient: GladeResident = null
	for other in cast:
		if other.id == remedy_patient:
			patient = other
	remedy_patient = ""
	if patient == null or actor.spot.distance_to(patient.spot) > TALK_RADIUS or craft_count("dry_remedy") <= 0:
		actor.until = minute + 4
		actor.last_action_result = "%s had moved on by the time I got there." % (patient.label if patient != null else "They")
		return
	actor.until = minute + int(ACTIONS.bring_remedy[2])
	villager_crafts["remedies"] = craft_count("dry_remedy") - 1
	patient.needs["warmth"] = maxf(0.0, float(patient.needs.get("warmth", 0.0)) - REMEDY_RELIEF)
	patient.needs["damp"] = maxf(0.0, float(patient.needs.get("damp", 0.0)) - REMEDY_RELIEF)
	NeedsTraits.add_contentment(patient.needs, NeedsTraits.CONTENT_VISIT_GAIN)
	NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_TEND_GAIN)
	_increase_bond(actor, patient)
	actor.last_action_result = "Gave %s a warming remedy." % patient.label
	record("%s brought %s a warming remedy from her shelf." % [actor.label, patient.label])

# Posy's want, to be taken seriously by Grum (2026-12-01): once her winter flower has bloomed, the
# first talk between the two of them is when Grum hears about it properly.
func _check_taken_seriously(first: GladeResident, second: GladeResident) -> void:
	var ids := [first.id, second.id]
	if not (ids.has("posy") and ids.has("grum")) or wants_met.has("posy.taken_seriously"):
		return
	if craft_count("tend_winter_flower") < int(VILLAGER_CRAFTS.tend_winter_flower.max):
		return
	wants_met["posy.taken_seriously"] = minute
	var posy: GladeResident = first if first.id == "posy" else second
	NeedsTraits.add_contentment(posy.needs, NeedsTraits.CONTENT_VISIT_GAIN * 2.0)
	record("Grum listened to Posy tell how she grew a flower in the deep winter, and nodded slowly: she is to be taken seriously.")

# In a talk, a carried loaf or small kale goes to whichever of the two is hungry, eaten on the spot.
func _share_food(first: GladeResident, second: GladeResident) -> void:
	for pair: Array in [[first, second], [second, first]]:
		var giver: GladeResident = pair[0]
		var taker: GladeResident = pair[1]
		if taker.hunger < SHARE_FOOD_HUNGER or taker.hunger <= giver.hunger:
			continue
		for food: String in SHARE_FOODS:
			if inventory_count(giver.id, food) > 0 and try_remove_inventory_item(giver.id, food):
				_eat_relief(taker)
				meals_eaten[food] = int(meals_eaten.get(food, 0)) + 1
				record("%s shared %s with %s." % [giver.label,
					"a loaf" if food == "loaf" else "a small winter kale", taker.label])
				return

# Spring, with a drizzle today or in the last BLOOM_RAIN_DAYS days: the far bank floods into bloom.
func far_bank_in_bloom() -> bool:
	if current_season() != BLOOM_SEASON:
		return false
	var today := int(minute / DAY)
	for day in range(today - BLOOM_RAIN_DAYS, today + 1):
		if WEATHER_CYCLE.weather_for_day(day) == WEATHER_CYCLE.WeatherType.DRIZZLE:
			return true
	return false

# Wants from the cast bios that the world has seen met, as short phrases for the model's context.
func wants_met_for(actor_id: String) -> Array[String]:
	var out: Array[String] = []
	match actor_id:
		"fen":
			if wants_met.has("fen.big_frog"):
				out.append("caught a frog bigger than his hat")
		"pebble":
			if wants_met.has("pebble.warm_stone"):
				out.append("found a stone that is warm in his hand")
		"tobias":
			if craft_count("mend_punt") >= int(VILLAGER_CRAFTS.mend_punt.max) and last_punt_day >= 0:
				out.append("crossed the brook in a boat once more")
			if bloom_seen:
				out.append("saw the far bank in full flood bloom")
		"juni":
			if window_seen > 0:
				out.append("Rowan came to the window")
		"posy":
			if craft_count("tend_winter_flower") >= int(VILLAGER_CRAFTS.tend_winter_flower.max):
				out.append("grew a flower that bloomed in the deep winter")
			if wants_met.has("posy.taken_seriously"):
				out.append("Grum takes her seriously")
		"wren":
			if craft_count("stitch_quilt") >= int(VILLAGER_CRAFTS.stitch_quilt.max):
				out.append("finished the Quilt of the Year")
		"hazel":
			if (talked_with.get("hazel", []) as Array).size() >= VillagerCast.ids().size() - 1:
				out.append("heard every villager's true story")
	return out

# Grum at home at dinner time while Pebble is far from it.
func silent_dinner(grum: GladeResident) -> bool:
	var hour := posmod(minute, DAY) / 60
	if hour < DINNER_HOURS[0] or hour >= DINNER_HOURS[1]:
		return false
	var home: Vector2 = LANDMARKS.get(VillagerCast.home(grum.id), grum.spot)
	var pebble := _conversation_resident("pebble")
	return (pebble != null and grum.spot.distance_to(home) <= NeedsTraits.HOME_NEAR_DISTANCE
		and pebble.spot.distance_to(home) > LEFT_ALONE_DISTANCE)

# Standing under a roof keeps the rain off (2026-12-01): for now only the commons rain shelter.
static func under_roof(point: Vector2) -> bool:
	return RootfallCommons.shelter_dry_area().has_point(point)

# Fen at home after dark while Alder is far from it.
func left_alone_at_night(child: GladeResident) -> bool:
	if 1.0 - sunlight_at(minute) < COMMONS_LANTERN_DARKNESS:
		return false
	var home: Vector2 = LANDMARKS.get(VillagerCast.home(child.id), child.spot)
	var guardian := _conversation_resident(LEFT_ALONE_GUARDIAN)
	return (guardian != null and child.spot.distance_to(home) <= NeedsTraits.HOME_NEAR_DISTANCE
		and guardian.spot.distance_to(home) > LEFT_ALONE_DISTANCE)

# A frog's size (0-99), fixed by when and which frog it is.
static func frog_size(at_minute: int, number: int) -> int:
	return posmod(hash([at_minute / 10, number, "frog"]), 100)

func frog_beats_hat(at_minute: int, number: int) -> bool:
	return CALENDAR.season_for_minute(at_minute) in ["Spring", "Summer"] and frog_size(at_minute, number) > FROG_HAT_SIZE

func stone_is_warm(at_minute: int) -> bool:
	var hour := posmod(at_minute, DAY) / 60
	var weather := weather_cycle.weather_type if weather_cycle != null and weather_cycle.manual_override \
		else WEATHER_CYCLE.weather_for_day(int(at_minute / DAY))
	return (CALENDAR.season_for_minute(at_minute) == "Summer" and hour >= WARM_STONE_HOURS[0]
		and hour < WARM_STONE_HOURS[1] and weather == WEATHER_CYCLE.WeatherType.CLEAR)

func _check_craft_want(actor: GladeResident, action: String, count: int) -> void:
	match action:
		"tally_frogs":
			if frog_beats_hat(minute, count):
				NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN * 2.0)
				if not wants_met.has("fen.big_frog"):
					wants_met["fen.big_frog"] = minute
					record("%s caught a frog bigger than his hat at last!" % actor.label)
				else:
					record("%s caught another frog bigger than his hat." % actor.label)
		"find_stone":
			if stone_is_warm(minute):
				NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN)
				if not wants_met.has("pebble.warm_stone"):
					wants_met["pebble.warm_stone"] = minute
					record("%s found a stone that is warm in his hand, sun-warmed on the fern trail." % actor.label)

# Loaves waiting at the commons, or 0 once they have gone stale.
func commons_bread_count() -> int:
	if int(minute / DAY) - int(commons_bread.get("day", -1)) > BREAD_STALE_DAYS:
		return 0
	return maxi(0, int(commons_bread.get("count", 0)))

# ---- Lane jar-lanterns ----

func lane_lantern_lit(post: String) -> bool:
	return int(lane_lanterns_lit.get(post, -1000000)) == commons_night(minute)

func lit_lane_lanterns() -> Dictionary:
	var out := {}
	for post: String in GladeVillage.lane_lantern_feet():
		out[post] = lane_lantern_lit(post)
	return out

# A walkable cell beside the post that the glade can reach, or none.
func _lane_lantern_cell(post: String) -> Variant:
	if _lane_lantern_approach.has(post):
		var cached: Variant = _lane_lantern_approach[post]
		return null if cached is bool else cached
	var foot: Vector2 = GladeVillage.lane_lantern_feet().get(post, Vector2.INF)
	if foot == Vector2.INF:
		return null
	var candidates: Array = []
	for dy in range(-6, 5):
		for dx in range(-5, 6):
			var point := foot + Vector2(dx * 8, dy * 8)
			if point.distance_to(foot) <= LANE_LANTERN_REACH:
				candidates.append(point)
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(foot) < b.distance_to(foot))
	_lane_lantern_approach[post] = false
	for point: Vector2 in candidates:
		var cell := _cell(point)
		if not map_grid.region.has_point(cell) or map_grid.is_point_solid(cell):
			continue
		if map_grid.get_point_path(_cell(LANDMARKS.home), cell).is_empty():
			continue
		_lane_lantern_approach[post] = cell
		return cell
	return null

# The nearest unlit lane jar-lantern post the resident can walk to tonight.
func _lane_lantern_target(actor: GladeResident) -> String:
	var best := ""
	var best_distance := INF
	var feet := GladeVillage.lane_lantern_feet()
	for post: String in feet:
		if lane_lantern_lit(post):
			continue
		var distance := actor.spot.distance_to(feet[post])
		if distance >= best_distance or _lane_lantern_cell(post) == null:
			continue
		best = post
		best_distance = distance
	return best

func _arrive_lane_lantern(actor: GladeResident) -> void:
	actor.until = minute + int(ACTIONS.light_lane_lantern[2])
	var feet := GladeVillage.lane_lantern_feet()
	for post: String in feet:
		if not lane_lantern_lit(post) and actor.spot.distance_to(feet[post]) <= LANE_LANTERN_REACH + 4.0:
			if not _can_do(actor, "light_lane_lantern"):
				break
			lane_lanterns_lit[post] = commons_night(minute)
			var near := _nearest_door_name(feet[post])
			record("%s lit the jar-lantern post%s." % [actor.label, (" by the " + near) if not near.is_empty() else ""])
			actor.last_action_result = "Lit a jar-lantern post on the lane."
			if terrain != null and terrain.village != null:
				terrain.village.set_lane_lanterns(lit_lane_lanterns(), 1.0 - sunlight_at(minute))
			return
	actor.last_action_result = "No unlit jar-lantern post within reach."
	actor.until = minute + 4

func _nearest_door_name(point: Vector2) -> String:
	var best := ""
	var best_distance := 12.0 * 32.0
	for key: String in LANDMARKS:
		if key.ends_with("_door") and point.distance_to(LANDMARKS[key]) < best_distance:
			best = key
			best_distance = point.distance_to(LANDMARKS[key])
	return str(THOUGHT_LANDMARK_NAMES.get(best, ""))

# Hazel at the story ring, telling tonight's story (arrived, still within her telling time).
func _story_teller_at_ring() -> GladeResident:
	if story_night != commons_night(minute):
		return null
	for actor in cast:
		if (actor.id == STORYTELLER and actor.intent == "tell_story" and actor.trail.is_empty()
				and actor.until > minute and actor.spot.distance_to(LANDMARKS.story_ring) <= STORY_RADIUS):
			return actor
	return null

# A story is underway or about to be: Hazel is telling it, or on her way to tell it tonight.
func _story_underway() -> bool:
	if _story_teller_at_ring() != null:
		return true
	for actor in cast:
		if actor.id == STORYTELLER and actor.intent == "tell_story" and not actor.trail.is_empty():
			return true
	return false

func companion_options(actor: GladeResident) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for peer in cast:
		if peer == actor or peer is POND_FISH or _bond_score(actor, peer) <= 0:
			continue
		if not _can_do(peer, "social") or not _has_action_route(peer, "social"):
			continue
		options.append({"id": peer.id, "kind": "companion", "label": "Sit with %s" % peer.label,
			"detail": "familiarity %d of %d" % [_bond_score(actor, peer), MAX_BOND_SCORE],
			"weight": 1.0 if peer.id == actor.last_companion_id else 1.5})
	return options

func apply_companion_choice(actor_id: String, peer_id: String) -> bool:
	var actor: GladeResident = null
	for member in cast:
		if member.id == actor_id:
			actor = member
	if actor == null or actor.intent not in ["social", "commons_bench"]:
		return false
	for option: Dictionary in companion_options(actor):
		if str(option.id) == peer_id:
			actor.preferred_companion_id = peer_id
			return true
	return false

func _social_preference_for_suggestion(actor: GladeResident, entry: Dictionary,
		action: String, allowed: Array) -> String:
	if action != "social" or not allowed.has("social"):
		return ""
	var goal: Variant = entry.get("goal")
	if not goal is Dictionary:
		return ""
	var requested: Variant = goal.get("preferred_companion")
	if not requested is String:
		return ""
	var peer_id: String = str(requested).strip_edges()
	var peer := _known_social_peer(actor, peer_id)
	if peer == null or _bond_score(actor, peer) <= 0 or not _can_do(peer, "social") \
			or not _has_action_route(peer, "social"):
		return ""
	return peer.id

func _choose(actor: GladeResident, action: String) -> void:
	_mark_done(actor, action)
	if actor is POND_FISH:
		if actor.choose_pond_action(action, minute):
			record("Ripple caught a midge in the pond shallows.")
		return
	if action == "explore":
		var destination: Variant = _choose_wanderlust_destination(actor)
		if destination is Vector2:
			_start_wanderlust_trip(actor, destination)
		return
	var route := _route_for_action(actor, action)
	if route.is_empty():
		return
	if actor.wanderlust_phase in [WANDERLUST_OUTBOUND, WANDERLUST_STAYING,
			WANDERLUST_RETURNING] and action != "explore":
		actor.wanderlust_phase = WANDERLUST_RETURN_AFTER_ACTION
		actor.wanderlust_stay_until = -1
	var goal := RESIDENT_SUGGESTION.goal_for(action, ACTIONS, _goal_target_overrides(actor))
	if action == "notice_rustle":
		actor.visitor_disturbance_sequence = int(visitor_tree_rustle.sequence)
	actor.intent = action
	actor.goal_activity = goal.activity
	actor.goal_target = goal.target
	actor.trail.assign(Array(route).slice(1))
	if actor.trail.is_empty():
		_arrive(actor)

func _talk_peer(action: String) -> GladeResident:
	var peer_id := action.trim_prefix(TALK_PREFIX)
	for peer in cast:
		if peer.id == peer_id:
			return peer
	return null

func _can_talk(actor: GladeResident, action: String) -> bool:
	var peer := _talk_peer(action)
	return VillagerCast.has(actor.id) and peer != null and peer != actor and VillagerCast.has(peer.id) \
		and _bond_score(actor, peer) > 0 and not is_sleeping(peer) and not is_sleeping(actor) \
		and actor.hunger < TALK_HUNGER_LIMIT and peer.wanderlust_phase.is_empty()

# The talk actions offered to a villager: known, awake villagers, closest bond first, then nearest.
func _talk_offers(actor: GladeResident) -> Array[String]:
	var offers: Array[String] = []
	if not VillagerCast.has(actor.id):
		return offers
	var peers: Array[GladeResident] = []
	for peer in cast:
		if _can_talk(actor, TALK_PREFIX + peer.id):
			peers.append(peer)
	peers.sort_custom(func(a: GladeResident, b: GladeResident) -> bool:
		var bond_a := _bond_score(actor, a)
		var bond_b := _bond_score(actor, b)
		if bond_a != bond_b:
			return bond_a > bond_b
		return actor.spot.distance_squared_to(a.spot) < actor.spot.distance_squared_to(b.spot))
	for peer in peers.slice(0, TALK_OFFER_LIMIT):
		offers.append(TALK_PREFIX + peer.id)
	return offers

# On arrival: if the other villager is still close and awake, the two talk. Both feel less lonely,
# their bond grows and each remembers it. Hazel keeps count of whose true story she has heard.
func _arrive_talk(actor: GladeResident, action: String) -> void:
	var peer := _talk_peer(action)
	if peer == null or actor.spot.distance_to(peer.spot) > TALK_RADIUS or is_sleeping(peer):
		actor.until = minute + 4
		actor.last_action_result = "%s had moved on by the time I got there." % (peer.label if peer != null else "They")
		return
	actor.until = minute + TALK_MINUTES
	var short_tempered: GladeResident = null
	for person: GladeResident in [actor, peer]:
		if person.id == TEMPER_VILLAGER and float(person.needs.get("fatigue", 0.0)) >= TEMPER_FATIGUE:
			short_tempered = person
	for person: GladeResident in [actor, peer]:
		person.needs["social"] = maxf(0.0, float(person.needs.get("social", 0.0))
			- NeedsTraits.SOCIAL_VISIT_RELIEF * (0.5 if short_tempered != null else 1.0))
		if short_tempered == null:
			NeedsTraits.add_contentment(person.needs, NeedsTraits.CONTENT_VISIT_GAIN)
	if short_tempered != null:
		var other: GladeResident = peer if short_tempered == actor else actor
		actor.last_companion_id = peer.id
		record("%s was tired and short with %s." % [short_tempered.label, other.label])
		return
	_increase_bond(actor, peer)
	actor.last_companion_id = peer.id
	_hand_over_lantern(actor, peer)
	_share_food(actor, peer)
	_check_taken_seriously(actor, peer)
	var heard: Array = talked_with.get(actor.id, [])
	var first_time := not heard.has(peer.id)
	if first_time:
		heard.append(peer.id)
		talked_with[actor.id] = heard
	if actor.id == "hazel" and first_time:
		record("Hazel heard %s's story, the true one (%d of %d)." % [peer.label, heard.size(), VillagerCast.ids().size() - 1])
	else:
		record("%s talked with %s." % [actor.label, peer.label])

func _route_for_action(actor: GladeResident, action: String) -> PackedVector2Array:
	if not ACTIONS.has(action):
		return PackedVector2Array()
	if action.begins_with(TALK_PREFIX):
		var peer := _talk_peer(action)
		if peer == null:
			return PackedVector2Array()
		return map_grid.get_point_path(_cell(actor.spot), _cell(peer.spot))
	if action == "explore":
		if actor.wanderlust_phase != WANDERLUST_OUTBOUND:
			return PackedVector2Array()
		return map_grid.get_point_path(_cell(actor.spot), _cell(actor.wanderlust_destination))
	if MOVABLE_ITEM_PUSHES.has(action):
		var plan := _world_item_push_plan(actor, action)
		if plan.is_empty():
			return PackedVector2Array()
		return map_grid.get_point_path(_cell(actor.spot), _cell(plan.approach))
	if action == "notice_rustle":
		return _visitor_tree_rustle_route(actor)
	if action == "bring_remedy":
		var patient := _remedy_patient_for(actor)
		if patient == null:
			return PackedVector2Array()
		remedy_patient = patient.id
		return map_grid.get_point_path(_cell(actor.spot), _cell(patient.spot))
	if action == "light_lane_lantern":
		var post := _lane_lantern_target(actor)
		if post.is_empty():
			return PackedVector2Array()
		return map_grid.get_point_path(_cell(actor.spot), _lane_lantern_approach[post])
	var habitat_target := _habitat_target(actor, action)
	var landmark: String = habitat_target if not habitat_target.is_empty() else ACTIONS[action][0]
	if not LANDMARKS.has(landmark):
		return PackedVector2Array()
	var destination: Vector2 = LANDMARKS[landmark]
	if actor is OWL_RESIDENT and action == "den":
		destination = actor.nest
	elif action == "social" and HABITAT_RESIDENTS.has(actor.id):
		destination += HABITAT_RESIDENTS[actor.id].stump_offset
	elif habitat_target.is_empty() and (action == "social" or action == "den"):
		destination += Vector2(8 * (cast.find(actor) % 6), 0)
	return map_grid.get_point_path(_cell(actor.spot), _cell(destination))

func _visitor_tree_rustle_route(actor: GladeResident) -> PackedVector2Array:
	if not _visitor_tree_rustle_is_active():
		return PackedVector2Array()
	var origin := _cell(actor.spot)
	var center := _cell(_visitor_tree_rustle_position())
	var best := PackedVector2Array()
	var best_steps := 2147483647
	for offset: Vector2i in VISITOR_RUSTLE_APPROACH_CELLS:
		var target := center + offset
		if not map_grid.region.has_point(target) or map_grid.is_point_solid(target):
			continue
		var path := map_grid.get_point_path(origin, target)
		if not path.is_empty() and path.size() < best_steps:
			best = path
			best_steps = path.size()
	return best

func _visitor_tree_rustle_position() -> Vector2:
	return Vector2(float(visitor_tree_rustle.get("x", 0.0)),
		float(visitor_tree_rustle.get("y", 0.0)))

func _visitor_tree_rustle_is_active() -> bool:
	return not visitor_tree_rustle.is_empty() \
		and not bool(visitor_tree_rustle.get("handled", true)) \
		and minute >= int(visitor_tree_rustle.get("minute", minute)) \
		and minute <= int(visitor_tree_rustle.get("expires_at", -1))

func _has_action_route(actor: GladeResident, action: String) -> bool:
	if action == "explore":
		return _can_do(actor, action)
	return not _route_for_action(actor, action).is_empty()

func _world_item_push_plan(actor: GladeResident, action: String) -> Dictionary:
	var push: Variant = MOVABLE_ITEM_PUSHES.get(action)
	if not push is Dictionary:
		return {}
	var item := _world_item(str(push.item))
	if item == null or actor.spot.distance_to(item.position) > MOVABLE_ITEM_SIGHT_RADIUS:
		return {}
	var direction: Vector2i = push.direction
	var source_cell := _cell(item.position)
	var target_cell := source_cell + direction
	var approach_cell := source_cell - direction
	var target := Vector2(target_cell) * 8.0
	var approach := Vector2(approach_cell) * 8.0
	if not map_grid.region.has_point(approach_cell) or map_grid.is_point_solid(approach_cell) \
			or not _is_movable_item_target_valid(item.item_id, target, actor):
		return {}
	return {"item": item, "target": target, "approach": approach}

func _is_movable_item_target_valid(item_id: String, target: Vector2,
		ignore_actor: GladeResident = null) -> bool:
	var definition: Variant = MOVABLE_ITEM_DEFAULTS.get(item_id)
	if not definition is Dictionary:
		return false
	if not GLADE_TERRAIN.WORLD_BOUNDS.has_point(target):
		return false
	var cell := _cell(target)
	if not map_grid.region.has_point(cell) or map_grid.is_point_solid(cell):
		return false
	var default_position: Vector2 = definition.position
	if target.distance_to(default_position) > float(definition.radius):
		return false
	if target.distance_to(default_position) >= 0.01:
		for landmark: String in LANDMARKS:
			if target.distance_to(LANDMARKS[landmark]) < 22.0:
				return false
	for other_id: String in movable_world_items:
		if other_id == item_id:
			continue
		var other := _world_item(other_id)
		if other != null and target.distance_to(other.position) < 32.0:
			return false
	for actor: GladeResident in cast:
		if actor == ignore_actor:
			continue
		if target.distance_to(actor.position) < 24.0:
			return false
	return true

func _cell(point: Vector2) -> Vector2i:
	return Vector2i((point / 8.0).round())

func _arrive(actor: GladeResident) -> void:
	var action := actor.intent
	var event_before: Dictionary = events.front() if not events.is_empty() else {}
	actor.last_action_result = "%s was unavailable on arrival." % action
	if action == "return_home":
		if actor.wanderlust_phase == WANDERLUST_RETURNING:
			_finish_wanderlust_return(actor)
		else:
			actor.until = minute + 1
		return
	if action == "explore":
		if actor.wanderlust_phase != WANDERLUST_OUTBOUND \
				or _cell(actor.spot) != _cell(actor.wanderlust_destination):
			actor.last_action_result = "The distant route ended early; heading home."
			_begin_wanderlust_return(actor)
			return
		actor.wanderlust_phase = WANDERLUST_STAYING
		actor.wanderlust_stay_until = minute + WANDERLUST_EXPLORATION_MINUTES
		actor.until = minute + WANDERLUST_ACTION_MINUTES
		actor.last_action_result = "Reached a distant part of the forest."
		record("%s reached a distant part of the forest." % actor.label)
		return
	if MOVABLE_ITEM_PUSHES.has(action):
		actor.until = minute + int(ACTIONS[action][2])
		if not _push_movable_world_item(actor, action):
			actor.until = minute + 4
			return
	if action == "eat_clover_sprig" and not _can_do(actor, action):
		actor.until = minute + 4
		return
	if action in ["mine_work", "lay_ridge_stone"] and not _can_do(actor, action):
		actor.until = minute + 4
		return
	if action == "notice_rustle":
		if not _visitor_tree_rustle_is_active() \
				or actor.visitor_disturbance_sequence != int(visitor_tree_rustle.sequence) \
				or actor.spot.distance_to(_visitor_tree_rustle_position()) > VISITOR_RUSTLE_RADIUS:
			actor.until = minute + 1
			return
		visitor_tree_rustle.handled = true
	if action == "read" and (actor.species != "gnome" or _readable_note(actor.id) < 0
			or _cell(actor.spot) != _cell(LANDMARKS[_read_place(actor, _readable_note(actor.id))])):
		return
	if action == "light_lane_lantern":
		_arrive_lane_lantern(actor)
		return
	if action == "bring_remedy":
		_arrive_remedy(actor)
		return
	var habitat_target := _habitat_target(actor, action)
	if not habitat_target.is_empty() and _cell(actor.spot) != _cell(LANDMARKS[habitat_target]):
		actor.until = minute + 4
		return
	var details: Array = ACTIONS[action]
	actor.until = minute + int(details[2])
	actor.last_action_result = "Reached %s." % str(THOUGHT_LANDMARK_NAMES.get(habitat_target,
		actor.goal_target))
	var trace_action := ""
	if VillagerCast.has(actor.id) and action in ["garden", "harvest"]:
		trace_action = _arrive_homestead_garden(actor, action)
		action = "homestead_garden"  # handled here by the homestead garden branch
	if action.begins_with(TALK_PREFIX):
		_arrive_talk(actor, action)
	match action:
		"forage", "graze":
			var food: String = FOOD[action]
			if forage_ecology.consume(food, minute, foods):
				trace_action = action
				_eat_relief(actor)
				meals_eaten[food] = int(meals_eaten[food]) + 1
				actor.last_item_action = action
				record("%s ate %s." % [actor.label, food])
				request_character_sound(&"clover_nibble" if action == "graze" else &"meal", to_global(actor.spot))
				if actor.id == "pip" and action == "graze" \
						and forage_ecology.available("clover", minute, foods) > 0 \
						and can_add_inventory_item(actor.id, "clover_sprig"):
					if try_add_inventory_item(actor.id, "clover_sprig"):
						if forage_ecology.consume("clover", minute, foods):
							record("Pip tucked one clover sprig into a pocket for later.")
						else:
							try_remove_inventory_item(actor.id, "clover_sprig")
			else:
				actor.until = minute + 4
		"eat_clover_sprig":
			if not try_remove_inventory_item(actor.id, "clover_sprig"):
				actor.until = minute + 4
				return
			_eat_relief(actor)
			meals_eaten.clover = int(meals_eaten.clover) + 1
			actor.last_item_action = "graze"
			record("Pip ate a saved clover sprig.")
			request_character_sound(&"clover_nibble", to_global(actor.spot))
		"sort_seeds":
			if _sort_garden_seeds(actor) < 0:
				actor.until = minute + 4
				actor.last_action_result = "Seed sorting was unavailable on arrival."
			else:
				NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_TEND_GAIN)
		"read":
			var index := _readable_note(actor.id)
			if index >= 0:
				notes[index]["read"] = true
				record("%s read your note%s." % [actor.label,
					" at home" if bool(notes[index].get("delivered", false)) else ""])
		"collect_post":
			var taken := 0
			for index: int in _collectable_notes():
				if _post_bag(actor.id).size() >= POST_BAG_LIMIT:
					break
				notes[index]["carried"] = true
				taken += 1
			if taken > 0:
				record("%s collected %s from the letter post for his round." % [actor.label,
					"a letter" if taken == 1 else "%d letters" % taken])
		"deliver_post":
			var door := _delivery_door(actor)
			for index: int in _post_bag(actor.id):
				if VillagerCast.home(str(notes[index].get("to", ""))) == door:
					notes[index]["carried"] = false
					notes[index]["delivered"] = true
					var peer := _conversation_resident(str(notes[index].to))
					record("%s delivered a letter to %s's door." % [actor.label,
						peer.label if peer != null else str(notes[index].to)])
		"western_walk":
			var visit_day := int(minute / DAY)
			if actor.spot == LANDMARKS.western_pines and last_western_visit_day != visit_day:
				last_western_visit_day = visit_day
				record("Bramble walked to the western pines.")
		"lookout":
			if actor.spot != LANDMARKS.lookout:
				return
			if actor.id == "pip":
				var visit_day := int(minute / DAY)
				if last_lookout_visit_day == visit_day:
					return
				last_lookout_visit_day = visit_day
			record("%s reached the far-bank lookout." % actor.label)
		"spread_seeds":
			if actor.id == "pip" and actor.hunger < 45.0 \
					and actor.spot.distance_to(LANDMARKS.flower_opening) <= 4.0 \
					and flower_stewardship.advance_to_day(int(minute / DAY)):
				record("Pip spread seeds in the Flower Opening.")
				NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_TEND_GAIN)
		"snap_prey":
			var prey := _prey_choice()
			if prey.is_empty() or actor.spot.distance_to(LANDMARKS.pond_shore) > 48.0:
				actor.until = minute + 4
				return
			_take_prey(prey)
			_eat_relief(actor)
			trace_action = "forage_insects"
			match prey:
				"firefly":
					actor.glow_until = minute + FROG_GLOW_MINUTES
					actor.set_glow(true)
					record("%s ate a firefly and glowed softly for a while." % actor.label)
				"dragonfly":
					record("%s snapped a dragonfly out of the air." % actor.label)
				_:
					record("%s caught a worm at the water's edge." % actor.label)
		"forage_insects":
			_eat_relief(actor)
			trace_action = action
			record("%s caught an insect in the fern marsh." % actor.label)
		"eat_winter_kale":
			if not try_remove_inventory_item(actor.id, "winter_kale"):
				actor.until = minute + 4
				return
			_eat_relief(actor)
			meals_eaten["winter_kale"] = int(meals_eaten.get("winter_kale", 0)) + 1
			actor.last_item_action = action
			record("%s ate a small winter kale from the pack." % actor.label)
		"make_hand_lantern":
			if not _can_do(actor, action):
				actor.until = minute + 4
				return
			if try_add_inventory_item(actor.id, HAND_LANTERN):
				villager_crafts["hand_lanterns_made"] = int(villager_crafts.get("hand_lanterns_made", 0)) + 1
				actor.last_item_action = action
				NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_TEND_GAIN)
				record("%s made a hand lantern (number %d)." % [actor.label, int(villager_crafts.hand_lanterns_made)])
		"night_walk":
			if not lantern_lit_for(actor):
				actor.until = minute + 4
				return
			trace_action = action
			actor.needs["boredom"] = maxf(0.0, float(actor.needs.get("boredom", 0.0)) - 30.0)
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN * 0.5)
			record("%s took a lantern-lit walk along the fern trail." % actor.label)
		"commons_bench":
			trace_action = action
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN * 0.5)
			record("%s sat on a bench at the root-fall commons." % actor.label)
		"light_lanterns":
			if commons_lanterns_lit():
				actor.last_action_result = "Someone had already lit the lanterns."
			else:
				commons_lanterns_night = commons_night(minute)
				trace_action = action
				record("%s lit the jar-lanterns at the root-fall commons." % actor.label)
				_refresh_decor()
		"tidy_terrace":
			if last_terrace_tidy_day == int(minute / DAY):
				actor.last_action_result = "The terrace had already been swept today."
			else:
				last_terrace_tidy_day = int(minute / DAY)
				trace_action = action
				NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN * 0.5)
				record("%s swept the leaves off the commons terrace." % actor.label)
		"bake_bread":
			if not _can_do(actor, action):
				actor.until = minute + 4
				return
			last_bake_day = int(minute / DAY)
			try_add_inventory_item(actor.id, "loaf", LOAVES_PER_BAKE)
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_TEND_GAIN)
			actor.last_item_action = action
			record("%s baked %d loaves in the Burrowes bakehouse." % [actor.label, LOAVES_PER_BAKE])
		"share_bread":
			var left := 0
			while (inventory_count(actor.id, "loaf") > 0 and commons_bread_count() + left < COMMONS_BREAD_LIMIT
					and try_remove_inventory_item(actor.id, "loaf")):
				left += 1
			if left == 0:
				actor.until = minute + 4
				return
			commons_bread = {"count": commons_bread_count() + left, "day": int(minute / DAY)}
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN)
			actor.last_item_action = action
			record("%s left %s at the root-fall commons for anyone hungry." % [actor.label,
				"a loaf" if left == 1 else "%d loaves" % left])
		"eat_commons_bread":
			if commons_bread_count() <= 0:
				actor.last_action_result = "The bread at the commons was all gone."
				actor.until = minute + 4
				return
			commons_bread["count"] = commons_bread_count() - 1
			_eat_relief(actor)
			meals_eaten["loaf"] = int(meals_eaten.get("loaf", 0)) + 1
			actor.last_item_action = action
			record("%s ate a loaf of bread left at the root-fall commons." % actor.label)
		"visit_window":
			if window_night == commons_night(minute) or actor.spot.distance_to(LANDMARKS.cobblestitch_door) > 48.0:
				actor.until = minute + 4
				return
			window_night = commons_night(minute)
			actor.needs["boredom"] = maxf(0.0, float(actor.needs.get("boredom", 0.0)) - 20.0)
			var watcher: GladeResident = _conversation_resident(WINDOW_WATCHER)
			if (watcher != null and not is_sleeping(watcher) and watcher.trail.is_empty()
					and watcher.spot.distance_to(LANDMARKS.cobblestitch_door) <= WINDOW_HOME_RADIUS):
				window_seen += 1
				NeedsTraits.add_contentment(watcher.needs, NeedsTraits.CONTENT_VISIT_GAIN * 2.0)
				_increase_bond(watcher, actor)
				if window_seen == 1:
					record("Rowan came to the Cobblestitch window, and Juni was there to see him, as she had wished.")
				else:
					record("Rowan came to the Cobblestitch window again; Juni saw him.")
			else:
				record("%s nosed around the Cobblestitch house under the window." % actor.label)
		"watch_bloom":
			if not _can_do(actor, action):
				actor.until = minute + 4
				return
			last_bloom_day = int(minute / DAY)
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN * (2.0 if not bloom_seen else 1.0))
			if not bloom_seen:
				bloom_seen = true
				record("Tobias saw the far bank in full flood bloom from the lookout, as he had hoped to once more.")
			else:
				record("%s watched the far bank bloom from the lookout." % actor.label)
		"pole_the_punt":
			if not _can_do(actor, action):
				actor.until = minute + 4
				return
			last_punt_day = int(minute / DAY)
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN * 2.0)
			actor.needs["boredom"] = maxf(0.0, float(actor.needs.get("boredom", 0.0)) - 40.0)
			var rider: GladeResident = null
			for other in cast:
				if (other != actor and other.species == "gnome" and other.trail.is_empty() and not is_sleeping(other)
						and other.spot.distance_to(LANDMARKS.ferry_dock) <= PUNT_RIDER_RADIUS):
					rider = other
					break
			if rider != null:
				_increase_bond(actor, rider)
				NeedsTraits.add_contentment(rider.needs, NeedsTraits.CONTENT_VISIT_GAIN)
				record("%s poled the old punt across the brook and back, with %s aboard." % [actor.label, rider.label])
			else:
				record("%s poled the old punt across the brook and back." % actor.label)
		"tell_story":
			if story_night == commons_night(minute) or 1.0 - sunlight_at(minute) < STORY_DARKNESS:
				actor.until = minute + 4
				return
			story_night = commons_night(minute)
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN)
			record("%s began telling a story at the story ring." % actor.label)
		"hear_story":
			var teller := _story_teller_at_ring()
			if teller == null:
				actor.last_action_result = "Nobody was telling a story at the story ring just then."
				actor.until = minute + 4
				return
			_increase_bond(actor, teller)
			actor.needs["social"] = maxf(0.0, float(actor.needs["social"]) - NeedsTraits.SOCIAL_VISIT_RELIEF)
			teller.needs["social"] = maxf(0.0, float(teller.needs["social"]) - NeedsTraits.SOCIAL_VISIT_RELIEF * 0.5)
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN)
			actor.needs["boredom"] = maxf(0.0, float(actor.needs.get("boredom", 0.0)) - 20.0)
			record("%s sat at the story ring and heard %s's story." % [actor.label, teller.label])
		"play_playground":
			actor.needs["boredom"] = maxf(0.0, float(actor.needs.get("boredom", 0.0)) - 30.0)
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN * 0.5)
			if not _check_playground_company(actor):
				record("%s played on the swing at the Underhill playground." % actor.label)
		"drink":
			var thirst := float(actor.needs.get("thirst", 0.0))
			actor.needs["thirst"] = maxf(0.0, thirst - DRINK_RELIEF)
			actor.last_action_result = "Drank at the %s." % str(THOUGHT_LANDMARK_NAMES.get(habitat_target, "water"))
		"graze_pasture":
			_eat_relief(actor)
			trace_action = "graze"
			record("%s grazed the short grass in the pasture." % actor.label)
		"catch_mouse":
			var mouse_key := _mouse_key(actor)
			if int(prey_stock.get(mouse_key, 0)) <= 0:
				actor.until = minute + 4
				actor.last_action_result = "The mice had all gone to ground."
				return
			_take_prey(mouse_key)
			_eat_relief(actor)
			trace_action = "forage_insects"
			record("%s pounced on a field mouse along the %s." % [actor.label, THOUGHT_LANDMARK_NAMES[habitat_target]])
		"survey_habitat":
			if not habitat_target.is_empty():
				record("%s watched the %s." % [actor.label, THOUGHT_LANDMARK_NAMES[habitat_target]])
		"den":
			trace_action = "nest" if actor is OWL_RESIDENT else "den"
		"inspect_cairn":
			if actor.spot.distance_to(RIDGE_CAIRN_POSITION) > 4.0:
				actor.until = minute + 4
				return
			record("%s inspected the Rocky Ridge trail cairn." % actor.label)
		"notice_rustle":
			record("%s paused to listen after a nearby tree rustled." % actor.label)
		"pond_play":
			record("%s played beside the pond." % actor.label)
		"stitch_quilt", "write_story", "find_stone", "tend_winter_flower", "mend_punt", 				"sort_samples", "tally_frogs", "write_down_story", "dry_remedy", "sew_doll_clothes":
			var craft_place := LANDMARKS.get(_habitat_target(actor, action) if not _habitat_target(actor, action).is_empty()
				else str(ACTIONS[action][0]), actor.spot) as Vector2
			if not _can_do(actor, action) or actor.spot.distance_to(craft_place) > 48.0:
				actor.until = minute + 4
				return
			var craft: Dictionary = VILLAGER_CRAFTS[action]
			var count := craft_count(action) + 1
			villager_crafts[str(craft.key)] = count
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_TEND_GAIN)
			record(str(craft.event) % [actor.label, count])
			_check_craft_want(actor, action, count)
			if int(craft.max) > 0 and count >= int(craft.max) and craft.has("finish"):
				record(str(craft.finish))
		"mine_work":
			if _quarry_ridge_stone(actor):
				actor.last_item_action = action
			else:
				actor.until = minute + 4
		"lay_ridge_stone":
			if _lay_ridge_stone_on_shared_path(actor):
				actor.last_item_action = action
				NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_TEND_GAIN)
			else:
				actor.until = minute + 4
	if not trace_action.is_empty():
		resident_trace_ledger.record(trace_action, actor.id, actor.spot, minute)
	if not events.is_empty() and events[0] != event_before:
		actor.last_action_result = str(events[0].text)
	if action == "notice_rustle" and _interactive:
		persist()

func _push_movable_world_item(actor: GladeResident, action: String) -> bool:
	var plan := _world_item_push_plan(actor, action)
	if plan.is_empty() or _cell(actor.spot) != _cell(plan.approach):
		return false
	var item: GladeMovableItem = plan.item
	var previous_position := item.position
	var previous_mover := item.last_moved_by
	var previous_events: Array = events.duplicate(true)
	item.position = plan.target
	item.last_moved_by = actor.id
	var push: Dictionary = MOVABLE_ITEM_PUSHES[action]
	var direction := str(push.direction_name)
	var item_name := str(MOVABLE_ITEM_DEFAULTS[item.item_id].name)
	record("%s pushed the %s %s." % [actor.label, item_name, direction])
	_refresh_decor()
	if not persist():
		item.position = previous_position
		item.last_moved_by = previous_mover
		events = previous_events
		_refresh_decor()
		return false
	changed.emit()
	return true


func _sort_garden_seeds(actor: GladeResident) -> int:
	if not _can_do(actor, "sort_seeds"):
		return -1
	var garden_key := _garden_key(actor)
	var lifecycle: GardenLifecycle = homestead_gardens.lifecycle(garden_key)
	var bed_index := lifecycle.next_empty_bed()
	if bed_index < 0:
		return -1
	var bed_id: String = lifecycle.bed_ids[bed_index]
	var crop_id := GardenLifecycle.crop_for_season(current_season(), actor.id)
	if crop_id.is_empty():
		return -1
	var day := int(minute / DAY)
	var previous_history := world_history_ledger.capture_state()
	var idempotency_key := "garden_seed_sort:%s:%d:%d" % [actor.id, minute, bed_index]
	if not world_history_ledger.append_record(idempotency_key, "garden_seed_sorting",
			day, [actor.id], terrain.region_name_at(actor.spot), crop_id, bed_index + 1):
		return -1
	if not lifecycle.sort_seeds(bed_id, crop_id):
		world_history_ledger.restore_state(previous_history)
		return -1
	record("%s sorted %s seeds for garden bed %d." % [actor.label, GardenLifecycle.crop_name(crop_id), bed_index + 1])
	_refresh_decor()
	return bed_index

func _has_familiar_bond(actor: GladeResident) -> bool:
	for peer in cast:
		if peer != actor and not peer is POND_FISH and _bond_score(actor, peer) > 0:
			return true
	return false

func _can_advance_shared_path_with_stone(actor: GladeResident, day: int) -> bool:
	if day < 0:
		return false
	if shared_path_project.is_empty():
		if day <= 0:
			return false
		return _preferred_familiar_partner(actor) != null
	var pair: Array = shared_path_project.get("pair", [])
	if pair.size() != 2 or not pair.has(actor.id):
		return false
	var partner_id := str(pair[0] if pair[1] == actor.id else pair[1])
	var partner := _known_social_peer(actor, partner_id)
	if partner == null or _bond_score(actor, partner) <= 0:
		return false
	var stage := int(shared_path_project.get("stage", 0))
	if stage >= SHARED_PATH_PROJECT.MAX_STAGE:
		return false
	if stage == 0:
		return day > maxi(0, int(shared_path_project.get("first_meeting_day", -1)))
	return day > int(shared_path_project.get("last_progress_day", -1))

func _preferred_familiar_partner(actor: GladeResident) -> GladeResident:
	var candidates: Array[GladeResident] = []
	for peer in cast:
		if peer != actor and not peer is POND_FISH and _bond_score(actor, peer) > 0:
			candidates.append(peer)
	return _preferred_companion(actor, candidates, actor.preferred_companion_id)

func _quarry_ridge_stone(actor: GladeResident) -> bool:
	if not _can_do(actor, "mine_work") or actor.spot.distance_to(LANDMARKS.mine) > 8.0:
		return false
	var day := int(minute / DAY)
	var idempotency_key := "mine_work:%s:%d" % [actor.id, day]
	var previous_history := world_history_ledger.capture_state()
	var next_count := inventory_count(actor.id, "ridge_stone") + 1
	if not world_history_ledger.append_record(idempotency_key, "mine_work",
			day, [actor.id], terrain.region_name_at(actor.spot), "ridge_stone", next_count):
		return false
	if not try_add_inventory_item(actor.id, "ridge_stone"):
		world_history_ledger.restore_state(previous_history)
		return false
	last_mine_work_day = day
	record("%s quarried a ridge stone at the Rocky Ridge mine." % actor.label)
	return true

func _lay_ridge_stone_on_shared_path(actor: GladeResident) -> bool:
	var day := int(minute / DAY)
	if not _can_do(actor, "lay_ridge_stone") or actor.spot.distance_to(LANDMARKS.stump) > 20.0:
		return false
	var partner: GladeResident
	if shared_path_project.is_empty():
		partner = _preferred_familiar_partner(actor)
	else:
		var pair: Array = shared_path_project.get("pair", [])
		if pair.size() == 2 and pair.has(actor.id):
			var partner_id := str(pair[0] if pair[1] == actor.id else pair[1])
			partner = _known_social_peer(actor, partner_id)
	if partner == null or _bond_score(actor, partner) <= 0:
		return false
	var project_pair := shared_path_project_system.select_pair([actor.id, partner.id])
	if project_pair.size() != 2:
		return false
	var previous_stage := int(shared_path_project.get("stage", 0))
	var next_stage := previous_stage + 1
	if next_stage > SHARED_PATH_PROJECT.MAX_STAGE:
		return false
	if not try_remove_inventory_item(actor.id, "ridge_stone"):
		return false
	if shared_path_project.is_empty():
		shared_path_project = {
			"pair": project_pair,
			"first_meeting_day": maxi(0, day - 1),
			"start_day": day,
			"last_progress_day": day,
			"stage": 1,
			"completion_day": -1
		}
	elif previous_stage == 0:
		shared_path_project["stage"] = 1
		shared_path_project["start_day"] = day
		shared_path_project["last_progress_day"] = day
	else:
		shared_path_project["stage"] = next_stage
		shared_path_project["last_progress_day"] = day
		if next_stage == SHARED_PATH_PROJECT.MAX_STAGE and int(shared_path_project.get("completion_day", -1)) < 0:
			shared_path_project["completion_day"] = day
	var stage_key := "shared_path:stage:%s:%s:%d" % [project_pair[0], project_pair[1], next_stage]
	world_history_ledger.append_record(stage_key, "shared_path_stage",
		day, project_pair, terrain.region_name_at(actor.spot), "ridge_stone", next_stage)
	if next_stage == SHARED_PATH_PROJECT.MAX_STAGE:
		var completion_day := int(shared_path_project.get("completion_day", day))
		world_history_ledger.append_record("shared_path:complete:%s:%s:%d" % [
			project_pair[0], project_pair[1], completion_day], "shared_path_completion",
			completion_day, project_pair, "", "forest_path", SHARED_PATH_PROJECT.MAX_STAGE)
	_increase_bond(actor, partner)
	record("%s laid a ridge stone along the forest path (stage %d)." % [actor.label, next_stage])
	_refresh_decor()
	return true

func _set_thought(actor: GladeResident, value: String) -> void:
	actor.add_thought(value, _interactive and not _catching_up)

func _remembered_companion(actor: GladeResident) -> String:
	for peer in cast:
		if peer != actor and peer.id == actor.last_companion_id:
			return peer.label
	return ""

func _bond_score(actor: GladeResident, peer: GladeResident) -> int:
	return clampi(int(actor.relationships.get(peer.id, 0)), 0, MAX_BOND_SCORE)

func _increase_bond(first: GladeResident, second: GladeResident) -> void:
	if first == second or first.id.is_empty() or second.id.is_empty():
		return
	var next_score := mini(MAX_BOND_SCORE, _bond_score(first, second) + 1)
	first.relationships[second.id] = next_score
	second.relationships[first.id] = next_score

func _preferred_companion(actor: GladeResident, eligible: Array[GladeResident],
		requested_id: String = "") -> GladeResident:
	var preferred: GladeResident
	for peer in eligible:
		if peer == actor:
			continue
		if preferred == null or _bond_score(actor, peer) > _bond_score(actor, preferred) or (
			_bond_score(actor, peer) == _bond_score(actor, preferred) and (
				(peer.id == requested_id and preferred.id != requested_id)
				or ((peer.id == requested_id) == (preferred.id == requested_id) and peer.id < preferred.id))):
			preferred = peer
	return preferred

func _check_social() -> void:
	if minute - last_social <= 45:
		return
	var company: Array[GladeResident] = []
	for actor in cast:
		if actor.spot.distance_to(LANDMARKS.stump) <= 20.0 and actor.intent == "social" and actor.trail.is_empty() and actor.until > minute:
			company.append(actor)
	if company.size() >= 2:
		last_social = minute
		var meeting_ids: Array[String] = []
		for actor in company:
			meeting_ids.append(actor.id)
		var prior_completion_day := int(shared_path_project.get("completion_day", -1))
		shared_path_project_system.observe_meeting(meeting_ids, int(minute / DAY), shared_path_project)
		var completion_day := int(shared_path_project.get("completion_day", -1))
		if prior_completion_day < 0 and completion_day >= 0:
			var project_pair: Array[String] = []
			for resident_id: Variant in shared_path_project.get("pair", []):
				if resident_id is String:
					project_pair.append(resident_id)
			if project_pair.size() == 2:
				world_history_ledger.append_record("shared_path:complete:%s:%s:%d" % [
					project_pair[0], project_pair[1], completion_day], "shared_path_completion",
					completion_day, project_pair, "", "forest_path", SHARED_PATH_PROJECT.MAX_STAGE)
		var names := PackedStringArray()
		for i in company.size():
			for j in range(i + 1, company.size()):
				_increase_bond(company[i], company[j])
		for actor in company:
			actor.needs["social"] = maxf(0.0, float(actor.needs["social"]) - NeedsTraits.SOCIAL_VISIT_RELIEF)
			NeedsTraits.add_contentment(actor.needs, NeedsTraits.CONTENT_VISIT_GAIN)
			var companion := _preferred_companion(actor, company, actor.preferred_companion_id)
			if companion == null:
				actor.preferred_companion_id = ""
				continue
			names.append(actor.label)
			actor.last_companion_id = companion.id
			actor.preferred_companion_id = ""
		var group_names := ", ".join(names)
		if names.size() == 2:
			group_names = "%s and %s" % [names[0], names[1]]
		record("%s shared a quiet visit." % group_names)
		_share_weather_memory(company)

func _share_weather_memory(company: Array[GladeResident]) -> void:
	for recipient in company:
		var speakers: Array[GladeResident] = []
		for candidate in company:
			if candidate != recipient and weather_memory_system.has_firsthand_to_share(
				candidate.id, recipient.id, weather_memory_facts):
				speakers.append(candidate)
		while not speakers.is_empty():
			var speaker := _preferred_companion(recipient, speakers)
			if speaker == null:
				break
			if weather_memory_system.share_firsthand(speaker.id, speaker.label, recipient.id, weather_memory_facts):
				return
			speakers.erase(speaker)

func conversation_topic_candidates() -> Array[Dictionary]:
	var known_residents := _conversation_resident_ids()
	var shared_events: Array[Dictionary] = resident_trace_ledger.traces.duplicate(true)
	return conversation_topic_resolver.resolve(weather_memory_facts, shared_events,
		known_residents, int(minute / DAY))

func select_conversation_topic(first_id: String, second_id: String, topic_id: String) -> bool:
	var first := _conversation_resident(first_id)
	var second := _conversation_resident(second_id)
	if first == null or second == null or first == second or topic_id.is_empty():
		return false
	if not _resident_at_stump_for_conversation(first) \
			or not _resident_at_stump_for_conversation(second):
		return false
	var selected: Dictionary = {}
	for topic: Dictionary in conversation_topic_candidates():
		if str(topic.get("topic_id", "")) == topic_id:
			selected = topic
			break
	if selected.is_empty() or not _conversation_topic_supports_pair(selected, first_id, second_id):
		return false
	var pair: Array[String] = [first_id, second_id]
	pair.sort()
	var choice_day := int(minute / DAY)
	if _has_conversation_topic_choice(pair, choice_day, topic_id):
		return false
	var before := chosen_conversation_topics.duplicate(true)
	chosen_conversation_topics.append({"pair": pair, "day": choice_day,
		"topic_id": topic_id, "topic_day": int(selected.get("day", choice_day)),
		"kind": str(selected.get("kind", ""))})
	while chosen_conversation_topics.size() > MAX_SAVED_CONVERSATION_CHOICES:
		chosen_conversation_topics.pop_front()
	if not persist():
		chosen_conversation_topics = before
		return false
	changed.emit()
	return true

func _conversation_resident_ids() -> Array[String]:
	var resident_ids: Array[String] = []
	for actor: GladeResident in cast:
		if not actor is POND_FISH and not actor.id.is_empty():
			resident_ids.append(actor.id)
	return resident_ids

func _conversation_resident(resident_id: String) -> GladeResident:
	for actor: GladeResident in cast:
		if actor.id == resident_id and not actor is POND_FISH:
			return actor
	return null

func _resident_at_stump_for_conversation(actor: GladeResident) -> bool:
	return actor.intent == "social" and actor.trail.is_empty() \
		and actor.spot.distance_to(LANDMARKS.stump) <= 20.0

func _conversation_topic_supports_pair(topic: Dictionary, first_id: String, second_id: String) -> bool:
	var kind := str(topic.get("kind", ""))
	var source_id := str(topic.get("resident_id", ""))
	if kind == CONVERSATION_TOPIC_RESOLVER.RAIN_TOPIC:
		if source_id.is_empty() or str(topic.get("shared_by", "")) != source_id:
			return false
		var recipient_id := second_id if first_id == source_id else first_id
		if first_id != source_id and second_id != source_id:
			return false
		return _has_shared_rain_memory(recipient_id, topic, source_id)
	if kind == CONVERSATION_TOPIC_RESOLVER.ACTION_TOPIC:
		return source_id == first_id or source_id == second_id
	return false

func _has_shared_rain_memory(recipient_id: String, topic: Dictionary, source_id: String) -> bool:
	var memories: Variant = weather_memory_facts.get(recipient_id, [])
	if not memories is Array:
		return false
	for memory: Variant in memories:
		if not memory is Dictionary:
			continue
		if memory.get("kind") == WEATHER_MEMORIES.SHARED \
				and str(memory.get("speaker_id", "")) == source_id \
				and str(memory.get("source_witness_id", "")) == source_id \
				and int(memory.get("day", -1)) == int(topic.get("day", -2)) \
				and str(memory.get("region", "")) == str(topic.get("region", "")):
			return true
	return false

func _has_conversation_topic_choice(pair: Array[String], day: int, topic_id: String) -> bool:
	for choice: Dictionary in chosen_conversation_topics:
		if int(choice.get("day", -1)) == day and str(choice.get("topic_id", "")) == topic_id \
				and choice.get("pair", []) == pair:
			return true
	return false

func request_character_sound(cue: StringName, world_position: Vector2) -> void:
	if _interactive and not _catching_up and can_process():
		character_sound_requested.emit(cue, world_position)

func _on_tall_grass_brushed(world_position: Vector2) -> void:
	request_character_sound(&"leaf_rustle", world_position)

# A note is addressed to one resident ("to"; older saves have no recipient and mean the post-keeper). An empty
# recipient asks about any resident's mail.
func _note_is_for(note: Dictionary, recipient: String) -> bool:
	return recipient.is_empty() or str(note.get("to", POST_KEEPER)) == recipient

func _unread_note(recipient := "") -> int:
	for i in range(notes.size()):
		if not notes[i].get("read", false) and _note_is_for(notes[i], recipient):
			return i
	return -1

# The first unread note the recipient can read now: one still at the post or one delivered to their
# door. A note in Alder's bag waits until he delivers it.
func _readable_note(recipient: String) -> int:
	for i in range(notes.size()):
		if (not notes[i].get("read", false) and _note_is_for(notes[i], recipient)
				and not bool(notes[i].get("carried", false))):
			return i
	return -1

func _read_place(actor: GladeResident, index: int) -> String:
	if index >= 0 and bool(notes[index].get("delivered", false)) and VillagerCast.has(actor.id):
		return VillagerCast.home(actor.id)
	return "post"

# Unread notes at the post addressed to a villager other than the post keeper.
func _collectable_notes() -> Array[int]:
	var out: Array[int] = []
	for i in range(notes.size()):
		var note: Dictionary = notes[i]
		var to := str(note.get("to", POST_KEEPER))
		if (not note.get("read", false) and not bool(note.get("carried", false))
				and not bool(note.get("delivered", false)) and to != POST_KEEPER and VillagerCast.has(to)):
			out.append(i)
	return out

# Unread notes in the post keeper's bag (one post keeper, so the carrier is implied).
func _post_bag(_carrier: String) -> Array[int]:
	var out: Array[int] = []
	for i in range(notes.size()):
		if bool(notes[i].get("carried", false)) and not notes[i].get("read", false):
			out.append(i)
	return out

# The door of the nearest addressee among the letters in the bag.
func _delivery_door(actor: GladeResident) -> String:
	var best := ""
	for index: int in _post_bag(actor.id):
		var door := VillagerCast.home(str(notes[index].get("to", "")))
		if LANDMARKS.has(door) and (best.is_empty()
				or actor.spot.distance_squared_to(LANDMARKS[door]) < actor.spot.distance_squared_to(LANDMARKS[best])):
			best = door
	return best

# True while an unread note still sits at the letter post (not in the bag, not delivered).
func _note_waiting_at_post() -> bool:
	for note: Dictionary in notes:
		if (not note.get("read", false) and not bool(note.get("carried", false))
				and not bool(note.get("delivered", false))):
			return true
	return false

func _unread_note_count(recipient := "") -> int:
	var count := 0
	for note: Dictionary in notes:
		if not note.get("read", false) and _note_is_for(note, recipient):
			count += 1
	return count

# Residents who can read a letter: the gnome villagers. Animals cannot.
func note_recipients() -> Array[GladeResident]:
	var out: Array[GladeResident] = []
	for actor in cast:
		if actor is GladeResident and not actor is POND_FISH and actor.species == "gnome":
			out.append(actor)
	return out

func leave_note(raw: String, recipient := POST_KEEPER) -> bool:
	var message := raw.strip_edges().left(220)
	if message.is_empty():
		return false
	var before_notes := notes.duplicate()
	var before_events := events.duplicate()
	var before_history := world_history_ledger.capture_state()
	var before_sequence := visitor_note_sequence
	var addressee := recipient if _conversation_resident(recipient) != null else POST_KEEPER
	notes.append({"text": message, "minute": minute, "read": false, "to": addressee})
	if notes.size() > MAX_NOTES:
		notes.pop_front()
	visitor_note_sequence += 1
	world_history_ledger.append_record("visitor_note:%d:%d" % [int(minute / DAY), visitor_note_sequence],
		"visitor_note_submission", int(minute / DAY), [], "", "letter_post")
	record("You left a note at the letter post.")
	if not persist():
		notes = before_notes
		events = before_events
		visitor_note_sequence = before_sequence
		world_history_ledger.restore_state(before_history)
		return false
	_refresh_decor()
	changed.emit()
	return true

func ready_for_decision(actor: GladeResident) -> bool:
	if actor is POND_FISH:
		return actor.ready_in_pond(minute)
	return actor.trail.is_empty() and actor.until <= minute

func activity(actor: GladeResident) -> String:
	if actor.wanderlust_phase == WANDERLUST_RETURNING or actor.intent == "return_home":
		return "Returning home after exploring"
	if actor.wanderlust_phase == WANDERLUST_STAYING and actor.intent == "explore" \
			and not ready_for_decision(actor):
		return "Exploring a distant part of the forest"
	if ready_for_decision(actor):
		return "Waiting for the next decision"
	if actor is POND_FISH:
		return actor.pond_activity()
	if not ACTIONS.has(actor.intent):
		return "Taking in the morning"
	var habitat_target := _habitat_target(actor, actor.intent)
	if not habitat_target.is_empty():
		var description := "Walking to" if not actor.trail.is_empty() else (
			"Resting at" if actor.intent == "den" else "Watching")
		return "%s the %s" % [description, THOUGHT_LANDMARK_NAMES[habitat_target]]
	if not actor.trail.is_empty():
		var names := {"home":"the old clearing", "garden":"the garden", "post":"the letter post",
			"berries":"the berry patch", "clover":"the clover bank", "stump":"the meeting stump", "commons":"the root-fall commons",
			"brook":"the brook", "den":"the roots", "fern":"the fern trail",
			"western_pines":"the western pines", "lookout":"the far-bank lookout",
			"pond_shore":"the pond", "marsh":"the fern marsh", "ridge_cairn":"the Rocky Ridge cairn",
			"flower_opening":"the Flower Opening", "mine":"the Rocky Ridge mine"}
		if actor is OWL_RESIDENT and actor.intent == "den":
			return "Walking to the deep forest nest"
		if actor.intent.begins_with(TALK_PREFIX):
			var peer := _talk_peer(actor.intent)
			return "Walking over to %s" % (peer.label if peer != null else "a neighbour")
		var place := str(ACTIONS[actor.intent][0])
		if names.has(place):
			return "Walking to " + str(names[place])
		if THOUGHT_LANDMARK_NAMES.has(place):
			return "Walking to the " + str(THOUGHT_LANDMARK_NAMES[place])
		return str(ACTIONS[actor.intent][1])
	if actor is OWL_RESIDENT and actor.intent == "den":
		return "Resting in the deep forest nest"
	return ACTIONS[actor.intent][1]

func recent_memories(actor: GladeResident, for_prompt := false) -> Array[String]:
	var memories: Array[String] = []
	var companion := _remembered_companion(actor)
	if not companion.is_empty():
		memories.append("Sat with %s at the meeting stump." % companion)
	var recall_now := not for_prompt or posmod(hash(actor.id) + int(minute / RECOLLECTION_WINDOW), 3) == 0
	if recall_now and ITEM_RECOLLECTIONS.has(actor.last_item_action):
		memories.append(ITEM_RECOLLECTIONS[actor.last_item_action])
	var project_memory := _shared_path_completion_memory(actor)
	if not project_memory.is_empty():
		memories.append(project_memory)
	var abandoned := _goal_abandon_memory(actor)
	if not abandoned.is_empty():
		memories.append(abandoned)
	memories.append_array(weather_memory_system.recent_for(actor.id, weather_memory_facts))
	return memories

func _shared_path_completion_memory(actor: GladeResident) -> String:
	if shared_path_project.is_empty():
		return ""
	if int(shared_path_project.get("stage", 0)) < SHARED_PATH_PROJECT.MAX_STAGE:
		return ""
	var completion_day := int(shared_path_project.get("completion_day", -1))
	if completion_day < 0:
		return ""
	var pair: Array = shared_path_project.get("pair", [])
	if pair.size() != 2 or not pair.has(actor.id):
		return ""
	var partner_id := str(pair[0] if pair[1] == actor.id else pair[1])
	for peer in cast:
		if peer.id == partner_id:
			return "Completed the shared path project with %s at %s on Day %d." % [
				peer.label, SHARED_PATH_PROJECT_LOCATION, completion_day + 1]
	return ""

# One inference request covers at most MAX_INFERENCE_BATCH waiting residents, so the prompt stays small
# for a local model however large the cast grows. Waiting residents take turns: the next request
# starts with whoever follows the last one asked.
const MAX_INFERENCE_BATCH := 10
var inference_batch_limit := MAX_INFERENCE_BATCH  # Tests that need the whole cast in one request raise it.
var _inference_cursor := 0
var inference_excluded := {}  # Resident ids that already have a request in flight; they are not asked again.

# The residents waiting for a decision, in the order the next request would take them (the rotation
# starts after the last one asked). Shared by _inference_batch_ids() and peek_next_decision().
func _waiting_in_order(continuing: Dictionary, excluded: Dictionary) -> Array[GladeResident]:
	var ready: Array[GladeResident] = []
	for offset in cast.size():
		var actor: GladeResident = cast[(_inference_cursor + offset) % cast.size()]
		if (ready_for_decision(actor) or sleep_checkin_due.has(actor.id)) \
				and not excluded.has(actor.id) and not continuing.has(actor.id):
			ready.append(actor)
	return ready

# Who the next one-at-a-time decision (the chooser's) would ask, without changing anything: no goal
# is continued and the rotation does not move. Residents mid-goal that are not at a check-in are
# skipped, as the real request skips the ones whose goal runs on.
func peek_next_decision(excluded := {}) -> GladeResident:
	var continuing := {}
	for resident_id: Variant in goal_progress.residents:
		if not goal_checkin_due.has(resident_id):
			continuing[resident_id] = true
	var ready := _waiting_in_order(continuing, excluded)
	return null if ready.is_empty() else ready[0]

# limit: how many to take (-1 uses inference_batch_limit). The chooser asks for one at a time.
func _inference_batch_ids(limit := -1) -> Dictionary:
	var take := inference_batch_limit if limit < 0 else limit
	var continuing := _continue_active_goals()  # Residents mid-goal carry on without a model call.
	var ready := _waiting_in_order(continuing, inference_excluded)
	var ids := {}
	for actor in ready.slice(0, take):
		ids[actor.id] = true
	if ready.size() > take and take > 0:
		_inference_cursor = (cast.find(ready[take - 1]) + 1) % cast.size()
	return ids

# ready_only picks the next waiting residents (up to batch_limit, -1 for inference_batch_limit);
# only_ids instead builds the entries of exactly those residents, ready or not.
func perception(share_note: bool, ready_only := false, only_ids := {}, batch_limit := -1) -> Array[Dictionary]:
	var batch: Array[Dictionary] = []
	var sightings := _awareness_sightings()  # Scanned once per request, shared by every resident.
	var chosen_for_batch := _inference_batch_ids(batch_limit) if ready_only else only_ids
	for actor in cast:
		if (ready_only or not only_ids.is_empty()) and not chosen_for_batch.has(actor.id):
			continue
		var actions: Array[String] = []
		var offered_goals: Array[Dictionary] = []
		var target_overrides := _goal_target_overrides(actor)
		var talk_offers := _talk_offers(actor)
		for action in ACTIONS:
			if str(action).begins_with(TALK_PREFIX) and not talk_offers.has(action):
				continue
			if _can_do(actor, action) \
					and _has_action_route(actor, action):
				actions.append(action)
				offered_goals.append(RESIDENT_SUGGESTION.goal_for(action, ACTIONS, target_overrides))
		if actor is POND_FISH:
			for action: String in actor.ROUTINES:
				actions.append(action)
				offered_goals.append({"activity": action, "target": "pond_water"})
		var character := {
			"voice": actor.thought_voice(),
			"personality": actor.profile_personality(),
			"traits": actor.traits_line(),
			"quirks": VillagerCast.quirks(actor.id),
			"usual_activities": actor.profile_abilities()
		}
		if actor is OWL_RESIDENT:
			character["home"] = "deep forest nest"
		if HABITAT_RESIDENTS.has(actor.id):
			character["home"] = THOUGHT_LANDMARK_NAMES[HABITAT_RESIDENTS[actor.id].home]
		if VillagerCast.has(actor.id):
			character["home"] = THOUGHT_LANDMARK_NAMES[VillagerCast.home(actor.id)]
		var menace_note := _menace_note(actor)
		if not menace_note.is_empty():
			character["wolfy"] = menace_note
		var context := {
			"id": actor.id,
			"name": actor.label,
			"species": actor.species,
			"character": character,
			"offered_actions": actions,
			"offered_goals": offered_goals
		}
		context.merge(_thought_situation(actor), true)
		var surroundings := SituationalAwareness.summarize(sightings, actor.spot,
			SituationalAwareness.KINDS, actor.id)
		var sky_change := _sky_change_text()
		if not sky_change.is_empty():
			surroundings["sky_change"] = sky_change
		context["surroundings"] = surroundings
		if not actor is POND_FISH:
			context["goal_ledger"] = goal_ledger.shortlist(_goal_context(actor))
		if not actor is POND_FISH:
			var home_target := _wanderlust_home_target(actor)
			context["wanderlust"] = {
				"status": "ready" if actions.has("explore") else "building",
				"progress_percent": roundi(100.0 * actor.wanderlust_progress / WANDERLUST_THRESHOLD),
				"trait_multiplier": wanderlust_multiplier(actor),
				"home": THOUGHT_LANDMARK_NAMES.get(home_target, "home"),
				"minimum_distance_tiles": 20
			}
		if actions.has("sort_seeds"):
			var seed_key := _garden_key(actor)
			var seed_lifecycle: GardenLifecycle = homestead_gardens.lifecycle(seed_key)
			var seed_bed_index := seed_lifecycle.next_empty_bed()
			if seed_bed_index >= 0:
				context["garden_seed_sorting"] = {
					"bed": seed_lifecycle.bed_ids[seed_bed_index],
					"crop": GardenLifecycle.crop_name(GardenLifecycle.crop_for_season(current_season(), actor.id)),
					"state": "empty; seeds unsorted",
				}
		for craft_action: String in VILLAGER_CRAFTS:
			var craft: Dictionary = VILLAGER_CRAFTS[craft_action]
			if actor.id == str(craft.owner):
				var progress := str(craft.progress) % ([craft_count(craft_action), int(craft.max)]
					if int(craft.max) > 0 else [craft_count(craft_action)])
				context["craft"] = {"name": str(craft.name), "progress": progress,
					"finished": int(craft.max) > 0 and craft_count(craft_action) >= int(craft.max)}
		if actor.id == "hazel":
			var heard: Array = talked_with.get(actor.id, [])
			var not_yet: PackedStringArray = []
			for peer_id: String in VillagerCast.ids():
				if peer_id != actor.id and not heard.has(peer_id):
					not_yet.append(peer_id.capitalize())
			context["true_stories"] = {"heard": heard.size(), "of": VillagerCast.ids().size() - 1,
				"not_yet_heard": ", ".join(not_yet)}
		if actions.has("mine_work"):
			var partner := _preferred_familiar_partner(actor)
			context["mine_work"] = {
				"mine": THOUGHT_LANDMARK_NAMES.mine,
				"region": "Rocky Ridge",
				"resource": "ridge_stone",
				"companion": partner.label if partner != null else "",
				"project_stage": int(shared_path_project.get("stage", 0)),
			}
		if actions.has("lay_ridge_stone"):
			context["shared_path_stone"] = {
				"resource": "ridge_stone",
				"quantity": inventory_count(actor.id, "ridge_stone"),
				"current_stage": int(shared_path_project.get("stage", 0)),
				"next_stage": mini(SHARED_PATH_PROJECT.MAX_STAGE, int(shared_path_project.get("stage", 0)) + 1),
			}
		if _unread_note(actor.id) >= 0:
			var unread_index := _unread_note(actor.id)
			var mailbox := {"unread_count": _unread_note_count(actor.id)}
			if unread_index >= 0:
				var note_minute := int(notes[unread_index].get("minute", minute))
				mailbox["oldest_unread_day"] = maxi(1, int(note_minute / DAY) + 1)
			context["mailbox"] = mailbox
		var met := wants_met_for(actor.id)
		if not met.is_empty():
			context["wants_met"] = met
		if actor.id == POST_KEEPER and (not _collectable_notes().is_empty() or not _post_bag(actor.id).is_empty()):
			var post_round := {"waiting_at_post": _collectable_notes().size(), "in_bag": _post_bag(actor.id).size()}
			if not _post_bag(actor.id).is_empty():
				post_round["next_door"] = str(THOUGHT_LANDMARK_NAMES.get(_delivery_door(actor), ""))
			context["post_round"] = post_round
		if share_note and actor.species == "gnome":
			for i in range(notes.size() - 1, -1, -1):
				if notes[i].get("read", false) and _note_is_for(notes[i], actor.id):
					context["visitor_note"] = notes[i].text
					break
		batch.append(context)
	return batch

func _goal_target_overrides(actor: GladeResident) -> Dictionary:
	var targets: Dictionary = OWL_GOAL_TARGETS.duplicate() if actor is OWL_RESIDENT else {}
	targets["explore"] = "distant woodland"
	if float(actor.needs.get("thirst", 0.0)) >= DRINK_THIRST_MIN:
		targets["drink"] = _drink_place(actor)
	if _readable_note(actor.id) >= 0 and VillagerCast.has(actor.id):
		targets["read"] = _read_place(actor, _readable_note(actor.id))
	if actor.id == POST_KEEPER and not _post_bag(actor.id).is_empty():
		targets["deliver_post"] = _delivery_door(actor)
	if actor.id == HEALER and craft_count("dry_remedy") > 0:
		var patient := _remedy_patient_for(actor)
		if patient != null:
			targets["bring_remedy"] = patient.id
	if inventory_count(actor.id, HAND_LANTERN) > 0 and 1.0 - sunlight_at(minute) >= COMMONS_LANTERN_DARKNESS:
		targets["light_lane_lantern"] = "jar-lantern post"
	if VillagerCast.has(actor.id):
		targets["den"] = _habitat_target(actor, "den")
		for craft_action: String in VILLAGER_EXTRA_ACTIONS.get(actor.id, []):
			if VILLAGER_CRAFTS.has(craft_action) and ACTIONS[craft_action][0] == "den":
				targets[craft_action] = targets["den"]
		if not _garden_key(actor).is_empty():
			targets["garden"] = _habitat_target(actor, "garden")
			targets["harvest"] = targets["garden"]
			targets["sort_seeds"] = targets["garden"]
	if HABITAT_RESIDENTS.has(actor.id):
		targets["den"] = _habitat_target(actor, "den")
		targets["survey_habitat"] = _habitat_target(actor, "survey_habitat")
		targets["catch_mouse"] = targets["survey_habitat"]
	if VillagerCast.has(actor.id):
		for peer_id: String in VillagerCast.ids():
			targets[TALK_PREFIX + peer_id] = peer_id
	for action: String in MOVABLE_ITEM_PUSHES:
		targets[action] = str(MOVABLE_ITEM_PUSHES[action].name)
	if _visitor_tree_rustle_is_active():
		targets["notice_rustle"] = "shaken_tree_%d" % int(visitor_tree_rustle.sequence)
	return targets

# The nearest water source the resident can walk to, or "" when none is reachable.
func _drink_place(actor: GladeResident) -> String:
	var by_distance := DRINK_PLACES.duplicate()
	by_distance.sort_custom(func(a: String, b: String) -> bool:
		return actor.spot.distance_squared_to(LANDMARKS[a]) < actor.spot.distance_squared_to(LANDMARKS[b]))
	for place: String in by_distance:
		if _cell(actor.spot) == _cell(LANDMARKS[place]) or not map_grid.get_point_path(_cell(actor.spot), _cell(LANDMARKS[place])).is_empty():
			return place
	return ""

func _habitat_target(actor: GladeResident, action: String) -> String:
	if action == "drink":
		return _drink_place(actor)
	if action == "deliver_post":
		return _delivery_door(actor) if not _post_bag(actor.id).is_empty() else ""
	if action == "read":
		var readable := _readable_note(actor.id)
		return _read_place(actor, readable) if readable >= 0 and VillagerCast.has(actor.id) else ""
	var habitat: Dictionary = HABITAT_RESIDENTS.get(actor.id, {})
	if VillagerCast.has(actor.id) and (action in ["den", "make_hand_lantern", "eat_winter_kale"] or (VILLAGER_CRAFTS.has(action) and ACTIONS[action][0] == "den")):
		return VillagerCast.home(actor.id)
	if VillagerCast.has(actor.id) and action in ["garden", "harvest", "sort_seeds"] and not _garden_key(actor).is_empty():
		return "%s_garden" % _garden_key(actor)
	if action == "den":
		return habitat.get("home", "")
	if action in ["survey_habitat", "catch_mouse"]:
		return habitat.get("patrol", "")
	return ""

func _thought_needs(actor: GladeResident) -> Dictionary:
	var values := need_values(actor)
	var needs := {"hunger": roundi(actor.hunger), "hunger_level": _thought_hunger_level(actor.hunger)}
	for need: String in NeedsTraits.NEEDS:
		if need != "hunger":
			needs[need] = roundi(float(values[need]))
	needs["summary"] = NeedsTraits.summary(values)
	var moodlets := PackedStringArray()
	for moodlet: String in NeedsTraits.MOODLETS:
		var value := float(actor.needs.get(moodlet, NeedsTraits.MOODLET_START[moodlet]))
		needs[moodlet] = roundi(value)
		var phrase := NeedsTraits.moodlet_phrase(moodlet, value)
		if not phrase.is_empty():
			moodlets.append(phrase)
	if not moodlets.is_empty():
		needs["feeling"] = ", ".join(moodlets)
	return needs

func _thought_hunger_level(hunger: float) -> String:
	if hunger >= 65.0:
		return "very hungry"
	if hunger >= 45.0:
		return "hungry"
	if hunger >= 25.0:
		return "peckish"
	return "satisfied"

func _thought_time_period() -> String:
	var hour := int(posmod(minute, DAY) / 60)
	if hour < 6:
		return "night"
	if hour < 12:
		return "morning"
	if hour < 18:
		return "afternoon"
	return "evening"

# --- Situational awareness -------------------------------------------------------------------
# Each source returns sightings {"kind", "pos" (world-local), "name"?, "state"?}. SituationalAwareness
# turns the ones near a resident into density words. To teach residents about a new kind of thing,
# call register_awareness_source with a Callable that returns its sightings.
var awareness_sources: Dictionary = {}

# Meaning of the small-prop atlas row (source 1, y == LOCAL_PROPS_ROW), read from art/forest_props.png.
# Update when that sprite row changes. Unlisted columns still count, under a generic kind.
const AWARENESS_SMALL_PROPS := {
	0: &"mushrooms", 1: &"logs", 2: &"rocks", 3: &"ferns", 4: &"logs", 5: &"mushrooms",
	6: &"mushrooms", 7: &"mushrooms", 8: &"logs", 9: &"bushes", 10: &"ferns", 11: &"acorns",
	12: &"rocks", 13: &"rocks", 14: &"cattails",
}
const AWARENESS_TREE_COLUMNS := [6, 8, 10, 12]
const CURIOSITY_LOOK_MINUTES := 30  # how often residents look around for new things
const SKY_CHANGE_MINUTES := 120  # How long a weather change is still worth mentioning.
const SIGN_MINUTES := 90  # How long a neighbour's trace counts as a recent sign.
const SIGN_PHRASES := {
	"forage": "foraged berries", "graze": "grazed on clover", "forage_insects": "caught insects",
	"garden": "tended the garden", "harvest": "harvested a crop", "den": "rested in a den",
	"nest": "rested in a nest",
}
const RIPE_FOOD_WORDS := {"berries": "ripe", "clover": "ready"}

func register_awareness_source(id: StringName, source: Callable) -> void:
	awareness_sources[id] = source

func _awareness_sightings() -> Array[Dictionary]:
	if awareness_sources.is_empty():
		_register_default_awareness_sources()
	var sightings: Array[Dictionary] = []
	for id: StringName in awareness_sources:
		sightings.append_array(awareness_sources[id].call())
	return sightings

func _register_default_awareness_sources() -> void:
	register_awareness_source(&"props", _awareness_props)
	register_awareness_source(&"tiles", _awareness_tiles)
	register_awareness_source(&"tall_grass", _awareness_tall_grass)
	register_awareness_source(&"flowers", _awareness_flowers)
	register_awareness_source(&"water", _awareness_water)
	register_awareness_source(&"wildlife", _awareness_wildlife)
	register_awareness_source(&"food", _awareness_food)
	register_awareness_source(&"homestead_gardens", _awareness_homestead_gardens)
	register_awareness_source(&"neighbours", _awareness_neighbours)
	register_awareness_source(&"recent_signs", _awareness_recent_signs)

func _awareness_cell_position(layer: TileMapLayer, cell: Vector2i) -> Vector2:
	return to_local(layer.to_global(layer.map_to_local(cell)))

func _awareness_props() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	for prop: Dictionary in terrain.prop_feedback.props:
		var pivot := prop.get("pivot") as Node2D
		if pivot == null:
			continue
		var kind := &"trees" if prop.get("kind") == &"tree" else StringName(str(prop.get("kind", "")) + "s")
		sightings.append({"kind": kind, "pos": to_local(pivot.global_position)})
	return sightings

func _awareness_tiles() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	var forest := terrain.get_node("Forest") as TileMapLayer
	for cell: Vector2i in forest.get_used_cells():
		var atlas := forest.get_cell_atlas_coords(cell)
		# Trees are 2x2 stamps; only the top-left tile counts so each tree is one sighting.
		if atlas.y == 3 and atlas.x in AWARENESS_TREE_COLUMNS:
			sightings.append({"kind": &"trees", "pos": _awareness_cell_position(forest, cell)})
	for layer_name: String in ["ForestFloor", "OldGrowth", "PondBankPlantsAndStones"]:
		var layer := terrain.get_node(layer_name) as TileMapLayer
		for cell: Vector2i in layer.get_used_cells():
			var source_id := layer.get_cell_source_id(cell)
			var atlas := layer.get_cell_atlas_coords(cell)
			var kind: StringName = &"undergrowth"
			if layer_name == "OldGrowth":
				kind = &"old_growth"
			elif source_id == 1 and atlas.y == GLADE_TERRAIN.LOCAL_PROPS_ROW:
				kind = AWARENESS_SMALL_PROPS.get(atlas.x, &"plants")
			elif source_id == 0 and atlas.y == 8 and atlas.x in [10, 11]:
				kind = &"logs"
			sightings.append({"kind": kind, "pos": _awareness_cell_position(layer, cell)})
	return sightings

func _awareness_tall_grass() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	for patch: Variant in terrain.tall_grass.patch_sprites:
		var sprite := patch as Sprite2D
		if sprite != null and sprite.visible:
			sightings.append({"kind": &"tall_grass", "pos": to_local(sprite.global_position),
				"name": "tall grass patch"})
	return sightings

func _awareness_flowers() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	var layer: TileMapLayer = terrain.flower_stewardship_layer
	if layer != null:
		for cell: Vector2i in layer.get_used_cells():
			sightings.append({"kind": &"flowers", "pos": _awareness_cell_position(layer, cell)})
	return sightings

func _awareness_water() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	var brook := terrain.get_node("Brook") as TileMapLayer
	for cell: Vector2i in brook.get_used_cells():
		var centre := Vector2(cell * GLADE_TERRAIN.TILE_SIZE) + Vector2.ONE * GLADE_TERRAIN.TILE_SIZE * 0.5
		var rapids := GLADE_TERRAIN.WATER.kind_at(centre) == GLADE_TERRAIN.WATER.Kind.RAPIDS
		sightings.append({"kind": &"water", "pos": _awareness_cell_position(brook, cell),
			"name": "river rapids" if rapids else "brook water"})
	var step := int(GLADE_TERRAIN.TILE_SIZE)
	var bounds := GLADE_TERRAIN.POND.ART_BOUNDS
	for x in range(0, bounds.size.x, step):
		for y in range(0, bounds.size.y, step):
			sightings.append({"kind": &"water", "name": "pond water",
				"pos": to_local(terrain.to_global(Vector2(bounds.position + Vector2i(x, y)) + Vector2(step, step) / 2.0))})
	return sightings

func _awareness_wildlife() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	if ambient_wildlife != null:
		for insect: Variant in ambient_wildlife.insects:
			sightings.append({"kind": &"insects", "pos": insect.spot})
	if field_mice != null:
		for mouse: Variant in field_mice.mice:
			if mouse.present:
				sightings.append({"kind": &"mice", "pos": mouse.spot})
	if dragonflies != null and dragonflies.visible:
		for fly: Variant in dragonflies.dragonflies:
			if fly.present:
				sightings.append({"kind": &"dragonflies", "pos": fly.spot})
	if firefly_lights != null and firefly_lights.visible:
		for firefly: Variant in firefly_lights.fireflies:
			if firefly.light != null and firefly.light.energy > 0.0:
				sightings.append({"kind": &"fireflies", "pos": to_local(firefly.light.global_position)})
	return sightings

func _awareness_food() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	for food_id: String in FOOD.values():
		var stock := int(foods.get(food_id, 0))
		if stock > 0 and LANDMARKS.has(food_id):
			sightings.append({"kind": &"food", "pos": LANDMARKS[food_id],
				"name": str(THOUGHT_LANDMARK_NAMES.get(food_id, food_id)),
				"state": "%d %s" % [stock, RIPE_FOOD_WORDS.get(food_id, "ready")]})
	return sightings

# Ripe crops in each homestead garden, one sighting at its tend spot.
func _awareness_homestead_gardens() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	for key: String in homestead_gardens.keys():
		var lifecycle: GardenLifecycle = homestead_gardens.lifecycle(key)
		var ripe := {}
		for bed_id: String in lifecycle.bed_ids:
			var bed: Dictionary = lifecycle.beds.get(bed_id, {})
			if int(bed.get("growth_stage", 0)) >= GardenLifecycle.MAX_GROWTH_STAGE:
				ripe[str(bed.get("crop_id", "carrot"))] = int(ripe.get(str(bed.get("crop_id", "carrot")), 0)) + 1
		if ripe.is_empty():
			continue
		var parts: Array[String] = []
		for crop: String in ripe:
			parts.append("%d %s" % [ripe[crop], crop])
		sightings.append({"kind": &"garden", "pos": homestead_gardens.tend_spot(key),
			"name": str(THOUGHT_LANDMARK_NAMES["%s_garden" % key]), "state": "%s ripe" % " and ".join(parts)})
	return sightings

# Other residents in sight and what each is doing; the resident itself is dropped by "id".
func _awareness_neighbours() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	for peer in cast:
		var doing := activity(peer)
		sightings.append({"kind": &"neighbours", "pos": peer.spot, "id": peer.id, "name": peer.label,
			"state": doing.left(1).to_lower() + doing.substr(1)})
	return sightings

# Where another resident recently foraged, tended or rested, from the trace ledger.
func _awareness_recent_signs() -> Array[Dictionary]:
	var sightings: Array[Dictionary] = []
	var labels := {}
	for peer in cast:
		labels[peer.id] = peer.label
	for trace: Dictionary in resident_trace_ledger.traces:
		var age := minute - int(trace.get("minute", minute))
		var resident_id := str(trace.get("resident_id", ""))
		if age < 0 or age > SIGN_MINUTES or not labels.has(resident_id) \
				or not SIGN_PHRASES.has(trace.get("action")):
			continue
		var where: Array = trace.get("location", [0.0, 0.0])
		sightings.append({"kind": &"recent_signs", "pos": Vector2(where[0], where[1]), "id": resident_id,
			"name": "%s %s" % [labels[resident_id], SIGN_PHRASES[trace.action]],
			"state": "just now" if age < 5 else "%d minutes ago" % (roundi(age / 5.0) * 5)})
	return sightings

func _thought_nearby(actor: GladeResident) -> Dictionary:
	var places: Array[String] = []
	var residents: Array[String] = []
	for landmark: String in LANDMARKS:
		if actor.spot.distance_to(LANDMARKS[landmark]) <= 74.0:
			places.append(str(THOUGHT_LANDMARK_NAMES.get(landmark, landmark)))
	if actor is OWL_RESIDENT and actor.spot.distance_to(actor.nest) <= 74.0:
		places.append("deep forest nest")
	for peer in cast:
		if peer != actor and actor.spot.distance_to(peer.spot) <= 74.0:
			residents.append(peer.label)
	return {"places": places, "residents": residents}

func _thought_ground_clues(actor: GladeResident) -> Array[Dictionary]:
	var clues: Array[Dictionary] = []
	if actor.spot.distance_to(RIDGE_CAIRN_POSITION) <= RIDGE_CAIRN_SIGHT_RADIUS:
		clues.append({"id": "ridge_cairn", "type": "stone cairn",
			"region": "Rocky Ridge", "fact": RIDGE_CAIRN_FACT})
	if actor.spot.distance_to(MINE_POSITION) <= MINE_SIGHT_RADIUS:
		clues.append({"id": "rocky_ridge_mine", "type": "stone mine",
			"region": "Rocky Ridge", "fact": MINE_FACT})
	return clues

func _movable_item_context(actor: GladeResident) -> Array[Dictionary]:
	var context: Array[Dictionary] = []
	for item_id: String in MOVABLE_ITEM_DEFAULTS:
		var item := _world_item(item_id)
		if item == null or actor.spot.distance_to(item.position) > MOVABLE_ITEM_SIGHT_RADIUS:
			continue
		context.append({"id": item.item_id, "name": str(MOVABLE_ITEM_DEFAULTS[item_id].name),
			"owner": item.owner, "position": [item.position.x, item.position.y],
			"movement": "push one clear map cell"})
	return context

func _thought_relationships(actor: GladeResident) -> Array[Dictionary]:
	var relationships: Array[Dictionary] = []
	for peer in cast:
		if peer == actor:
			continue
		var bond := _bond_score(actor, peer)
		if bond > 0:
			relationships.append({"id": peer.id, "resident": peer.label, "familiarity": bond})
	return relationships

func _thought_location(actor: GladeResident) -> Dictionary:
	var region := terrain.region_name_at(actor.spot)
	var place := region
	if actor is OWL_RESIDENT and actor.spot.distance_to(actor.nest) <= 74.0:
		place = "deep forest nest"
	elif actor is OWL_RESIDENT and actor.goal_target == OWL_GOAL_TARGETS.den:
		place = "trail toward the deep forest nest"
	elif HABITAT_RESIDENTS.has(actor.id):
		var home: String = HABITAT_RESIDENTS[actor.id].home
		if actor.spot.distance_to(LANDMARKS[home]) <= 24.0:
			place = THOUGHT_LANDMARK_NAMES[home]
	return {"region": region, "place": place}

func _thought_situation(actor: GladeResident) -> Dictionary:
	return {
		"time": clock_text(),
		"time_period": _thought_time_period(),
		"needs": _thought_needs(actor),
		"hunger": roundi(actor.hunger),
		"activity": activity(actor),
		"mood": actor.mood_cue(),
		"relationships": _thought_relationships(actor),
		"nearby": _thought_nearby(actor),
		"inventory": inventory_context(actor.id),
		"movable_items": _movable_item_context(actor),
		"ground_clues": _thought_ground_clues(actor),
		"goal": {"activity": actor.goal_activity, "target": actor.goal_target},
		"open_goal": open_goal_summary(actor),
		"current_action": current_action_label(actor),
		"last_action_result": actor.last_action_result,
		"location": _thought_location(actor),
		"region": terrain.region_name_at(actor.spot),
		"weather": WEATHER_CYCLE.weather_name(weather_cycle.weather_type),
		"day": int(minute / DAY) + 1,
		"recent_thoughts": actor.recent_thoughts(),
		"recent_events": recent_memories(actor, true),
		"visitor_disturbance": _visitor_disturbance_context(actor)
	}

# The resident's open ledger goal for the thought writer: {label, step, of, doing}, or
# {label: "no open goal"} when none is open. "doing" is the step the goal is on now.
func open_goal_summary(actor: GladeResident) -> Dictionary:
	var state: Dictionary = (goal_progress.residents as Dictionary).get(actor.id, {})
	var goal: Dictionary = goal_ledger.goals.get(str(state.get("goal", "")), {})
	if goal.is_empty():
		return {"label": "no open goal"}
	var done: Array = state.get("done", [])
	var required := 0
	var doing := ""
	for step: Dictionary in goal.steps:
		if bool(step.get("optional", false)):
			continue
		var wanted := int(step.get("repeat", 1))
		required += wanted
		if doing.is_empty() and done.count(step.action) < wanted:
			doing = str(goal_ledger.actions.get(str(step.action), {}).get("label", step.action))
	return {"label": str(goal.label), "step": mini(done.size(), required - 1) + 1 if required > 0 else 1,
		"of": maxi(required, 1), "doing": doing}

# What the resident is doing right now, by the action's own label ("none" when idle).
func current_action_label(actor: GladeResident) -> String:
	if ACTIONS.has(actor.intent):
		return str(ACTIONS[actor.intent][1])
	if actor is POND_FISH and actor.ROUTINES.has(actor.intent):
		return str(actor.ROUTINES[actor.intent][0])
	return "none"

func _visitor_disturbance_context(actor: GladeResident) -> Dictionary:
	if not _visitor_tree_rustle_is_active() \
			or actor.spot.distance_to(_visitor_tree_rustle_position()) > VISITOR_RUSTLE_RADIUS:
		return {}
	if actor.intent == "notice_rustle" and (actor.visitor_disturbance_sequence \
			== int(visitor_tree_rustle.sequence) or not actor.trail.is_empty() or actor.until > minute):
		return {}
	return {"kind": "tree_rustle", "sequence": int(visitor_tree_rustle.sequence),
		"minutes_ago": minute - int(visitor_tree_rustle.minute),
		"description": "A nearby tree rustled after the visitor touched it."}

func _thought_request_is_current(actor: GladeResident, request: Dictionary) -> bool:
	# Hunger changes while the model is thinking. Live action checks still enforce meal requirements.
	return request.get("recent_thoughts") == actor.recent_thoughts() \
		and request.get("activity") == activity(actor) \
		and request.get("relationships") == _thought_relationships(actor) \
		and request.get("weather") == WEATHER_CYCLE.weather_name(weather_cycle.weather_type) \
		and request.get("day") == int(minute / DAY) + 1

func apply_thoughts(batch: Dictionary, offered: Dictionary, requests: Dictionary = {},
		outcomes: Array[Dictionary] = []) -> int:
	outcomes.clear()
	var applied := 0
	for actor in cast:
		if not requests.is_empty() and not requests.has(actor.id):
			continue
		var outcome := {"resident": actor.id, "applied": false, "result": "rejected", "reason": "",
			"freshness": ""}
		outcomes.append(outcome)
		if not batch.has(actor.id):
			outcome.freshness = "failed"
			outcome.result = "missing"
			outcome.reason = "No response entry for this resident"
			continue
		var entry: Variant = batch.get(actor.id)
		if not entry is Dictionary or not entry.get("thought", "") is String:
			outcome.freshness = "failed"
			outcome.reason = "Expected an object with a string thought"
			continue
		var request: Dictionary = requests.get(actor.id, {})
		if not ready_for_decision(actor):
			outcome.reason = "Resident state changed while inference was running"
			continue
		var thought_text := _fresh_thought_text(actor, str(entry.get("thought", "")), outcome)
		if not thought_text.is_empty() and (request.is_empty() or _thought_request_is_current(actor, request)):
			_set_thought(actor, thought_text)
			applied += 1
			outcome.applied = true
			outcome.result = "applied"
			outcome.reason = "Current thought and history updated%s" % \
				("; bubble visible" if actor.thought_bubble.visible else "; bubble not shown")
		elif thought_text.is_empty():
			outcome.reason = "Thought was empty or repeated recent sentences"
		else:
			outcome.freshness = ""
			outcome.reason = "Resident state changed while inference was running"
		var allowed: Array = request.get("offered_actions", offered.get(actor.id, []))
		var goal: Variant = entry.get("goal")
		var proposed: Variant = entry.get("action", goal if goal is String else "")
		if actor is POND_FISH:
			if goal is Dictionary and goal.get("target") == "pond_water":
				proposed = goal.get("activity")
			if proposed is String and proposed in allowed and actor.ROUTINES.has(proposed):
				_choose(actor, proposed)
				_record_action_pick(actor, proposed)
				outcome["action"] = proposed
			continue
		var ledger_action := _ledger_action_for(actor, entry, outcome)
		var action := ledger_action if not ledger_action.is_empty() \
			else RESIDENT_SUGGESTION.action_for(entry, allowed, ACTIONS, _goal_target_overrides(actor))
		if action.is_empty() and goal is String and goal in allowed:
			action = goal
		if action == "notice_rustle" and not request.is_empty() and request.get("visitor_disturbance", {}).get("sequence") != visitor_tree_rustle.get("sequence"):
			continue
		if action == "notice_rustle" and requests.is_empty():
			var expected_goal := RESIDENT_SUGGESTION.goal_for(
				action, ACTIONS, _goal_target_overrides(actor))
			if entry.get("goal", {}) != expected_goal:
				continue
		if (action in allowed or action == ledger_action) and _can_do(actor, action) \
				and _has_action_route(actor, action):
			if action == ledger_action:
				_ledger_record_step(actor, outcome)
			else:
				_record_action_pick(actor, action)
			actor.preferred_companion_id = _social_preference_for_suggestion(actor, entry, action, allowed) if action == "social" else ""
			_choose(actor, action)
			outcome["action"] = action
	changed.emit()
	return applied

# The reply's thought, trimmed to 140 characters, or "" when every sentence repeats a recent one.
# Sets outcome.freshness: fresh (all new), partial (some sentences repeated), repeated (all did).
func _fresh_thought_text(actor: GladeResident, raw: String, outcome: Dictionary) -> String:
	var thought_text: String = raw.strip_edges().replace("\r\n", " ") \
		.replace("\n", " ").replace("\r", " ").left(140).strip_edges()
	# Reject only a thought made entirely of earlier sentences. When some wording is new, keep the
	# whole thought so it reads naturally instead of as a trimmed fragment.
	var new_wording := _remove_recent_thought_sentences(actor, thought_text)
	if new_wording.is_empty():
		thought_text = ""
	# A reply that is only stale because the world moved on is not judged either way (the caller clears it).
	if thought_text.is_empty():
		outcome.freshness = "repeated"
	elif new_wording.length() < thought_text.length():
		outcome.freshness = "partial"
	else:
		outcome.freshness = "fresh"
	return thought_text

func _remove_recent_thought_sentences(actor: GladeResident, value: String) -> String:
	var sentence_pattern := RegEx.new()
	sentence_pattern.compile("[^.!?]+[.!?]*")
	var previous_sentences: Dictionary = {}
	for previous: String in actor.recent_thoughts():
		for match: RegExMatch in sentence_pattern.search_all(previous.replace("’", "'")):
			previous_sentences[match.get_string().strip_edges().to_lower().rstrip(".!?")] = true
	var fresh_sentences: Array[String] = []
	for match: RegExMatch in sentence_pattern.search_all(value.replace("’", "'")):
		var sentence := match.get_string().strip_edges()
		if not previous_sentences.has(sentence.to_lower().rstrip(".!?")):
			fresh_sentences.append(sentence)
	return " ".join(fresh_sentences)

func record(message: String) -> void:
	events.push_front({"minute": minute, "text": message})
	if events.size() > MAX_EVENTS:
		events.pop_back()

func _on_prop_interaction(kind: StringName, source: StringName, world_position: Vector2) -> void:
	if kind != &"tree" or source != &"visitor":
		return
	var local_position := to_local(world_position)
	visitor_tree_rustle = {"sequence": int(visitor_tree_rustle.get("sequence", 0)) + 1,
		"x": local_position.x, "y": local_position.y, "minute": minute,
		"expires_at": minute + VISITOR_RUSTLE_LIFETIME, "handled": false}
	if _interactive:
		persist()

func _restore_visitor_tree_rustle(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var sequence_value: Variant = value.get("sequence", 0)
	var x_value: Variant = value.get("x", null)
	var y_value: Variant = value.get("y", null)
	var at_value: Variant = value.get("minute", null)
	var expiry_value: Variant = value.get("expires_at", null)
	if not (sequence_value is int or sequence_value is float) or int(sequence_value) <= 0 \
			or not (x_value is int or x_value is float) \
			or not (y_value is int or y_value is float) \
			or not (at_value is int or at_value is float) \
			or not (expiry_value is int or expiry_value is float):
		return {}
	var position := Vector2(float(x_value), float(y_value))
	var at := int(at_value)
	var expires_at := int(expiry_value)
	if not position.is_finite() or at > minute or expires_at < minute \
			or expires_at < at or minute - at > VISITOR_RUSTLE_LIFETIME:
		return {}
	var matching_tree := false
	for prop: Dictionary in terrain.prop_feedback.props:
		var pivot: Node2D = prop.get("pivot")
		if prop.get("kind") == &"tree" and is_instance_valid(pivot) \
			and to_local(pivot.to_global(Vector2.ZERO)).distance_to(position) <= 1.0:
			matching_tree = true
			break
	if not matching_tree:
		return {}
	return {"sequence": int(sequence_value), "x": position.x, "y": position.y,
		"minute": at, "expires_at": expires_at, "handled": bool(value.get("handled", false))}

func _world_history_kind_count(kind: String) -> int:
	var count := 0
	for history_record: Dictionary in world_history_ledger.records:
		if str(history_record.get("kind", "")) == kind:
			count += 1
	return count

func clock_text(at := -1) -> String:
	var time := minute if at < 0 else at
	var hours := int(time % DAY / 60.0)
	return "%02d:%02d" % [hours, time % 60]

func current_season() -> String:
	return CALENDAR.season_for_minute(minute)

func current_day_in_season() -> int:
	return CALENDAR.day_in_season_for_minute(minute)

func record_camera_center_sighting(world_point: Vector2) -> bool:
	if terrain == null:
		return false
	var region := terrain.region_name_at(world_point)
	if not region_sighting_system.record(region, int(minute / DAY), world_point, region_sightings):
		return false
	if _interactive:
		persist()
	return true

func _capture_movable_world_items() -> Dictionary:
	var saved_items := {}
	for item_id: String in movable_world_items:
		var item := _world_item(item_id)
		if item != null:
			saved_items[item_id] = item.capture_state()
	return saved_items

func _restore_movable_world_items(raw: Variant) -> void:
	_reset_movable_world_items()
	# Older saves kept a visitor acorn ("world_items.visitor_acorn", "has_visitor_acorn"); it is ignored.
	var saved_items: Dictionary = raw if raw is Dictionary else {}
	if saved_items.has("forest_pebble"):
		var pebble_defaults: Dictionary = MOVABLE_ITEM_DEFAULTS.forest_pebble
		movable_world_items["forest_pebble"] = MOVABLE_ITEM.restore("forest_pebble",
			str(pebble_defaults.owner), pebble_defaults.position, saved_items.forest_pebble)
	for item_id: String in movable_world_items:
		var item := _world_item(item_id)
		var default_position: Vector2 = MOVABLE_ITEM_DEFAULTS[item_id].position
		if item != null and not _is_valid_restored_item_position(item_id, item.position):
			item.position = default_position

func _is_valid_restored_item_position(item_id: String, position: Vector2) -> bool:
	if position.distance_to(MOVABLE_ITEM_DEFAULTS[item_id].position) < 0.01:
		var cell := _cell(position)
		return GLADE_TERRAIN.WORLD_BOUNDS.has_point(position) \
			and map_grid.region.has_point(cell) and not map_grid.is_point_solid(cell)
	return _is_movable_item_target_valid(item_id, position)

func _finite_number(value: Variant) -> bool:
	if not value is int and not value is float:
		return false
	var number := float(value)
	return not is_nan(number) and not is_inf(number)

func persist() -> bool:
	forage_ecology.advance_to(minute, foods)
	var actors := {}
	for actor in cast:
		var points: Array = []
		for point in actor.trail:
			points.append([point.x, point.y])
		actors[actor.id] = {"x": actor.spot.x, "y": actor.spot.y, "intent": actor.intent,
			"goal_activity": actor.goal_activity, "goal_target": actor.goal_target,
			"trail": points, "until": actor.until, "hunger": actor.hunger, "thought": actor.thought,
			"thought_history": actor.thought_history,
			"last_companion_id": actor.last_companion_id,
			"preferred_companion_id": actor.preferred_companion_id,
			"last_item_action": actor.last_item_action,
			"last_action_result": actor.last_action_result,
			"visitor_disturbance_sequence": actor.visitor_disturbance_sequence,
			"wanderlust_progress": actor.wanderlust_progress,
			"wanderlust_phase": actor.wanderlust_phase,
			"wanderlust_destination_x": actor.wanderlust_destination.x,
			"wanderlust_destination_y": actor.wanderlust_destination.y,
			"wanderlust_stay_until": actor.wanderlust_stay_until,
			"wanderlust_trips": actor.wanderlust_trips,
			"needs": actor.needs.duplicate(),
			"seen_things": actor.seen_things.duplicate(),
			"glow_until": actor.glow_until,
			"relationships": actor.relationships.duplicate(true)}
		if actor is POND_FISH:
			actors[actor.id].merge(actor.capture_pond_state())
		elif actor is OWL_RESIDENT:
			actors[actor.id]["nest"] = [actor.nest.x, actor.nest.y]
	var resident_traces := resident_trace_ledger.capture_state(minute)
	save_ok = journal.write("world", {"minute": minute, "visits": visits, "notes": notes,
		"events": events, "foods": foods, "last_social": last_social,
		"last_commons_gathering": last_commons_gathering, "commons_lanterns_night": commons_lanterns_night, "story_night": story_night, "last_punt_day": last_punt_day,
		"last_bloom_day": last_bloom_day, "bloom_seen": bloom_seen,
		"window_night": window_night, "window_seen": window_seen, "wants_met": wants_met,
		"last_bake_day": last_bake_day, "commons_bread": commons_bread,
		"lane_lanterns_lit": lane_lanterns_lit,
		"last_terrace_tidy_day": last_terrace_tidy_day,
		"flower_stewardship": flower_stewardship.capture_state(),
		"weather_memories": weather_memory_facts.duplicate(true),
		"weather_seen": weather_seen, "weather_changed": weather_changed.duplicate(),
		"region_sightings": region_sightings.duplicate(true),
		"world_history": world_history_ledger.capture_state(),
		"resident_traces": resident_traces,
		"chosen_conversation_topics": chosen_conversation_topics.duplicate(true),
		"shared_path_project": shared_path_project.duplicate(true),
		"last_mine_work_day": last_mine_work_day,
		"villager_crafts": villager_crafts.duplicate(),
		"talked_with": talked_with.duplicate(true),
		"forage_patches": forage_ecology.capture_state(foods),
		"resident_inventory": resident_inventory.duplicate(true),
		"goal_ledger": goal_ledger.progress_for_save(goal_progress),
		"goal_history": _captured_goal_history(),
		"homestead_gardens": homestead_gardens.capture_state(),
		"prey_stock": prey_stock.duplicate(), "prey_regrow_at": prey_regrow_at.duplicate(),
		"world_items": _capture_movable_world_items(),
		"has_pocket_clover_sprig": has_pocket_clover_sprig,
		"visitor_tree_rustle": visitor_tree_rustle.duplicate(true),
		"visitor_note_sequence": visitor_note_sequence,
		"last_western_visit_day": last_western_visit_day,
		"last_lookout_visit_day": last_lookout_visit_day,
		"actors": actors, "wanderlust_seed": wanderlust_seed,
		"saved_at": Time.get_unix_time_from_system()})
	return save_ok

func _restore(saved: Dictionary) -> void:
	minute = int(saved.get("minute", START))
	flower_stewardship.restore_state(saved.get("flower_stewardship", null), int(minute / DAY))
	var trace_residents: Array[String] = []
	for actor in cast:
		if not actor is POND_FISH:
			trace_residents.append(actor.id)
	resident_trace_ledger.restore_state(saved.get("resident_traces", []), trace_residents, minute)
	visits = int(saved.get("visits", 0))
	# Older saves kept Himp's own garden ("garden", "garden_plots", "carrot_growth", "garden_lifecycle"); it is dropped.
	last_social = int(saved.get("last_social", -120))
	last_commons_gathering = int(saved.get("last_commons_gathering", -120))
	commons_lanterns_night = int(saved.get("commons_lanterns_night", -1))
	story_night = int(saved.get("story_night", -1000000))
	last_punt_day = int(saved.get("last_punt_day", -1))
	last_bloom_day = int(saved.get("last_bloom_day", -1))
	bloom_seen = bool(saved.get("bloom_seen", false))
	window_night = int(saved.get("window_night", -1000000))
	window_seen = maxi(0, int(saved.get("window_seen", 0)))
	wants_met = {}
	var saved_wants: Variant = saved.get("wants_met", {})
	if saved_wants is Dictionary:
		for want: Variant in saved_wants:
			if str(want) in ["fen.big_frog", "pebble.warm_stone", "posy.taken_seriously"]:
				wants_met[str(want)] = int(saved_wants[want])
	last_bake_day = int(saved.get("last_bake_day", -1))
	var saved_bread: Variant = saved.get("commons_bread", {})
	commons_bread = {"count": clampi(int(saved_bread.get("count", 0)), 0, COMMONS_BREAD_LIMIT),
		"day": int(saved_bread.get("day", -1))} if saved_bread is Dictionary else {"count": 0, "day": -1}
	lane_lanterns_lit = {}
	var saved_lanes: Variant = saved.get("lane_lanterns_lit", {})
	if saved_lanes is Dictionary:
		for post: Variant in saved_lanes:
			if GladeVillage.lane_lantern_feet().has(str(post)):
				lane_lanterns_lit[str(post)] = int(saved_lanes[post])
	last_terrace_tidy_day = int(saved.get("last_terrace_tidy_day", -1))
	last_mine_work_day = int(saved.get("last_mine_work_day", -1))
	villager_crafts.clear()
	var saved_crafts: Variant = saved.get("villager_crafts")
	if saved_crafts is Dictionary:
		for craft: Dictionary in VILLAGER_CRAFTS.values():
			var value: Variant = (saved_crafts as Dictionary).get(str(craft.key))
			if _is_exact_integer_variant(value) and int(value) > 0:
				villager_crafts[str(craft.key)] = int(value) if int(craft.max) == 0 else mini(int(value), int(craft.max))
	talked_with = {}
	var saved_talks: Variant = saved.get("talked_with")
	if saved_talks is Dictionary:
		for talker: Variant in saved_talks:
			var heard: Variant = (saved_talks as Dictionary)[talker]
			if talker is String and VillagerCast.has(talker) and heard is Array:
				var known: Array = []
				for peer_id: Variant in heard:
					if peer_id is String and VillagerCast.has(peer_id) and peer_id != talker and not known.has(peer_id):
						known.append(peer_id)
				talked_with[talker] = known
	last_western_visit_day = int(saved.get("last_western_visit_day", -1))
	last_lookout_visit_day = int(saved.get("last_lookout_visit_day", -1))
	weather_memory_facts = weather_memory_system.restore_state(saved.get("weather_memories", {}))
	_restore_weather_change(saved.get("weather_seen", null), saved.get("weather_changed", null))
	chosen_conversation_topics = _restore_conversation_topic_choices(
		saved.get("chosen_conversation_topics", []), int(minute / DAY))
	region_sightings = region_sighting_system.restore_state(saved.get("region_sightings", {}))
	world_history_ledger.restore_state(saved.get("world_history", []))
	var valid_project_residents: Array[String] = []
	for actor in cast:
		valid_project_residents.append(actor.id)
	shared_path_project = shared_path_project_system.restore_state(
		saved.get("shared_path_project", {}), valid_project_residents)
	_restore_resident_inventory(saved.get("resident_inventory", null), saved)
	goal_progress = goal_ledger.restore_progress(saved.get("goal_ledger", null))
	goal_history.restore(saved.get("goal_history", null))
	goal_history.reconcile(goal_progress.residents, goal_ledger, minute)
	homestead_gardens.restore_state(saved.get("homestead_gardens", null))
	var saved_prey: Variant = saved.get("prey_stock")
	prey_stock = PREY_MAX.duplicate()
	if saved_prey is Dictionary:
		for kind: String in PREY_MAX:
			var count: Variant = (saved_prey as Dictionary).get(kind)
			if _is_exact_integer_variant(count):
				prey_stock[kind] = clampi(int(count), 0, int(PREY_MAX[kind]))
	var saved_regrow: Variant = saved.get("prey_regrow_at")
	prey_regrow_at = {}
	if saved_regrow is Dictionary:
		for kind: String in PREY_MAX:
			if _is_exact_integer_variant((saved_regrow as Dictionary).get(kind)):
				prey_regrow_at[kind] = int(saved_regrow[kind])
	_show_prey_counts()
	_restore_movable_world_items(saved.get("world_items", null))
	visitor_tree_rustle = _restore_visitor_tree_rustle(saved.get("visitor_tree_rustle", {}))
	notes = saved.get("notes", [])
	visitor_note_sequence = maxi(0, int(saved.get("visitor_note_sequence", notes.size())))
	events = saved.get("events", [])
	foods.merge(saved.get("foods", {}), true)
	forage_ecology.restore_state(saved.get("forage_patches", {}), foods, minute, foods)
	var actors: Dictionary = saved.get("actors", {})
	for actor in cast:
		actor.relationships.clear()
		var saved_actor: Variant = actors.get(actor.id)
		var state: Dictionary = saved_actor if saved_actor is Dictionary else {}
		actor.last_action_result = str(state.get("last_action_result", ""))
		if actor is POND_FISH:
			if not state.is_empty():
				actor.restore_pond_state(state)
			continue
		if state.is_empty():
			continue
		if actor is OWL_RESIDENT:
			actor.nest = _restore_owl_nest(state.get("nest", null))
		actor.spot = Vector2(state.x, state.y)
		actor.intent = state.intent
		actor.visitor_disturbance_sequence = maxi(0,
			int(state.get("visitor_disturbance_sequence", 0)))
		actor.goal_activity = str(state.get("goal_activity", actor.intent))
		actor.goal_target = str(state.get("goal_target", ACTIONS[actor.intent][0] if ACTIONS.has(actor.intent) else ""))
		actor.until = int(state.until)
		actor.hunger = float(state.hunger)
		actor.needs = NeedsTraits.restore_stored(state.get("needs"))
		actor.seen_things.clear()
		var saved_seen: Variant = state.get("seen_things")
		if saved_seen is Array:
			for thing: Variant in saved_seen:
				if thing is String and actor.seen_things.size() < NeedsTraits.CURIOUS_MEMORY:
					actor.seen_things.append(thing)
		var saved_glow: Variant = state.get("glow_until")
		actor.glow_until = int(saved_glow) if _is_exact_integer_variant(saved_glow) and int(saved_glow) > minute else 0
		actor.set_glow(actor.glow_until > 0)
		var saved_wanderlust_progress: Variant = state.get("wanderlust_progress", 0.0)
		if _finite_number(saved_wanderlust_progress):
			actor.wanderlust_progress = clampf(float(saved_wanderlust_progress), 0.0,
				WANDERLUST_THRESHOLD)
		var saved_wanderlust_phase: Variant = state.get("wanderlust_phase", "")
		if saved_wanderlust_phase is String and saved_wanderlust_phase in ["", WANDERLUST_OUTBOUND,
				WANDERLUST_STAYING, WANDERLUST_RETURNING, WANDERLUST_RETURN_AFTER_ACTION]:
			actor.wanderlust_phase = saved_wanderlust_phase
		var saved_destination_x: Variant = state.get("wanderlust_destination_x", 0.0)
		var saved_destination_y: Variant = state.get("wanderlust_destination_y", 0.0)
		if _finite_number(saved_destination_x) and _finite_number(saved_destination_y):
			actor.wanderlust_destination = Vector2(float(saved_destination_x),
				float(saved_destination_y))
		var saved_stay_until: Variant = state.get("wanderlust_stay_until", -1)
		if _is_exact_integer_variant(saved_stay_until):
			actor.wanderlust_stay_until = int(saved_stay_until)
		var saved_trips: Variant = state.get("wanderlust_trips", 0)
		if _is_exact_integer_variant(saved_trips):
			actor.wanderlust_trips = maxi(0, int(saved_trips))
		var thought_history: Array = state.get("thought_history", [])
		actor.restore_thought(str(state.get("thought", actor.thought)), thought_history)
		var companion_id: Variant = state.get("last_companion_id")
		if companion_id is String:
			actor.last_companion_id = companion_id
			if _remembered_companion(actor).is_empty():
				actor.last_companion_id = ""
		var preferred_companion_id: Variant = state.get("preferred_companion_id", "")
		if preferred_companion_id is String \
				and _known_social_peer(actor, preferred_companion_id) != null:
			actor.preferred_companion_id = preferred_companion_id
		else:
			actor.preferred_companion_id = ""
		var item_action: Variant = state.get("last_item_action")
		if item_action is String and ITEM_RECOLLECTIONS.has(item_action):
			actor.last_item_action = item_action
		var saved_relationships: Variant = state.get("relationships", {})
		if saved_relationships is Dictionary:
			for peer_id: Variant in saved_relationships:
				if peer_id is String and peer_id != actor.id and actors.has(peer_id):
					var saved_score: Variant = saved_relationships[peer_id]
					if saved_score is int or saved_score is float:
						var score := clampi(int(saved_score), 0, MAX_BOND_SCORE)
						if score > 0:
							actor.relationships[peer_id] = score
		for point: Array in state.get("trail", []):
			actor.trail.append(Vector2(point[0], point[1]))
	_reroute_restored_trails()
	_restore_wanderlust_routes()
	_normalize_relationships()

func _restore_wanderlust_routes() -> void:
	for actor: GladeResident in cast:
		if actor is POND_FISH or actor.wanderlust_phase.is_empty():
			continue
		if actor.wanderlust_phase == WANDERLUST_OUTBOUND:
			var destination_cell := _cell(actor.wanderlust_destination)
			if not GLADE_TERRAIN.WORLD_BOUNDS.has_point(actor.wanderlust_destination) \
					or not map_grid.region.has_point(destination_cell) \
					or map_grid.is_point_solid(destination_cell) \
					or actor.wanderlust_destination.distance_to(_wanderlust_home_position(actor)) \
						< WANDERLUST_MIN_DISTANCE:
				_begin_wanderlust_return(actor)
				continue
			var route := map_grid.get_point_path(_cell(actor.spot), destination_cell)
			if route.is_empty():
				actor.last_action_result = "The distant route was blocked; heading home."
				_begin_wanderlust_return(actor)
			else:
				actor.intent = "explore"
				actor.goal_activity = str(ACTIONS.explore[1])
				actor.goal_target = "distant woodland (%d, %d)" % [destination_cell.x,
					destination_cell.y]
				actor.trail.assign(Array(route).slice(1))
				if actor.trail.is_empty():
					_arrive(actor)
		elif actor.wanderlust_phase == WANDERLUST_STAYING:
			if _cell(actor.spot) != _cell(actor.wanderlust_destination) \
					or actor.wanderlust_stay_until < 0:
				_begin_wanderlust_return(actor)
			else:
				actor.intent = "explore"
		elif actor.wanderlust_phase == WANDERLUST_RETURNING:
			actor.intent = "return_home"
			actor.trail.clear()
			_begin_wanderlust_return(actor)
		elif actor.wanderlust_phase == WANDERLUST_RETURN_AFTER_ACTION:
			if not actor.trail.is_empty():
				var destination := _route_for_action(actor, actor.intent)
				if destination.is_empty():
					actor.trail.clear()
					actor.until = minute
				else:
					actor.trail.assign(Array(destination).slice(1))

func _reroute_restored_trails() -> void:
	for actor: GladeResident in cast:
		if actor is POND_FISH or actor.trail.is_empty():
			continue
		var crosses_scenery := false
		for point: Vector2 in actor.trail:
			var cell := _cell(point)
			if not map_grid.region.has_point(cell) or map_grid.is_point_solid(cell):
				crosses_scenery = true
				break
		if not crosses_scenery:
			continue
		var start_cell := _cell(actor.spot)
		var destination_cell := _cell(actor.trail.back())
		if not map_grid.region.has_point(start_cell) or map_grid.is_point_solid(start_cell) \
				or not map_grid.region.has_point(destination_cell) \
				or map_grid.is_point_solid(destination_cell):
			continue
		var route := map_grid.get_point_path(start_cell, destination_cell)
		if not route.is_empty():
			actor.trail.assign(Array(route).slice(1))

func _restore_resident_inventory(raw: Variant, saved: Dictionary) -> void:
	resident_inventory.clear()
	if raw is Dictionary:
		for actor in cast:
			if actor is POND_FISH:
				continue
			var saved_items: Variant = raw.get(actor.id, {})
			if not saved_items is Dictionary:
				continue
			for item_id: String in INVENTORY_ITEM_ORDER:
				var quantity: Variant = saved_items.get(item_id, 0)
				if not _is_exact_integer_variant(quantity) or int(quantity) <= 0:
					continue
				var item := _inventory_item(item_id)
				if item == null:
					continue
				try_add_inventory_item(actor.id, item_id, mini(int(quantity), item.max_stack))
		return
	# Older saves stored the two carried foods as booleans.
	# The old pocket berry belonged to Himp, who no longer packs berries; it is dropped.
	var legacy_sprig: Variant = saved.get("has_pocket_clover_sprig", false)
	if legacy_sprig is bool and legacy_sprig:
		try_add_inventory_item("pip", "clover_sprig")

func _restore_owl_nest(raw: Variant) -> Vector2:
	if raw is Array and raw.size() == 2 \
			and (raw[0] is int or raw[0] is float) and (raw[1] is int or raw[1] is float):
		var candidate := Vector2(float(raw[0]), float(raw[1]))
		if GLADE_TERRAIN.WORLD_BOUNDS.has_point(candidate):
			var cell := _cell(candidate)
			if map_grid.region.has_point(cell) and not map_grid.is_point_solid(cell) \
					and not map_grid.get_point_path(_cell(OWL_START), cell).is_empty():
				return candidate
	return OWL_NEST

func _restore_conversation_topic_choices(raw: Variant, current_day: int) -> Array[Dictionary]:
	var restored: Array[Dictionary] = []
	if not raw is Array or current_day < 0:
		return restored
	var known_residents := _conversation_resident_ids()
	for value: Variant in raw:
		if not value is Dictionary:
			continue
		var pair_value: Variant = value.get("pair", [])
		var day_value: Variant = value.get("day")
		var topic_day_value: Variant = value.get("topic_day", day_value)
		var topic_id_value: Variant = value.get("topic_id")
		var kind_value: Variant = value.get("kind")
		if not pair_value is Array or pair_value.size() != 2 \
				or not pair_value[0] is String or not pair_value[1] is String \
				or not _is_exact_integer_variant(day_value) \
				or not _is_exact_integer_variant(topic_day_value) \
				or not topic_id_value is String or not kind_value is String:
			continue
		var first_id: String = pair_value[0]
		var second_id: String = pair_value[1]
		var topic_id: String = topic_id_value
		var kind: String = kind_value
		var choice_day := int(day_value)
		var topic_day := int(topic_day_value)
		if first_id == second_id or not known_residents.has(first_id) \
				or not known_residents.has(second_id) or choice_day < 0 or choice_day > current_day \
				or topic_day < 0 or topic_day > current_day or topic_id.is_empty() \
				or topic_id.length() > 192:
			continue
		if (kind == CONVERSATION_TOPIC_RESOLVER.RAIN_TOPIC and not topic_id.begins_with("rain:")) \
				or (kind == CONVERSATION_TOPIC_RESOLVER.ACTION_TOPIC and not topic_id.begins_with("action:")) \
				or kind not in [CONVERSATION_TOPIC_RESOLVER.RAIN_TOPIC,
					CONVERSATION_TOPIC_RESOLVER.ACTION_TOPIC]:
			continue
		var pair: Array[String] = [first_id, second_id]
		pair.sort()
		var duplicate := false
		for existing: Dictionary in restored:
			if int(existing.day) == choice_day and str(existing.topic_id) == topic_id \
					and existing.pair == pair:
				duplicate = true
				break
		if duplicate:
			continue
		restored.append({"pair": pair, "day": choice_day, "topic_id": topic_id,
			"topic_day": topic_day, "kind": kind})
	if restored.size() > MAX_SAVED_CONVERSATION_CHOICES:
		restored = restored.slice(restored.size() - MAX_SAVED_CONVERSATION_CHOICES)
	return restored

func _is_exact_integer_variant(value: Variant) -> bool:
	if not value is int and not value is float:
		return false
	var numeric := float(value)
	return not is_nan(numeric) and not is_inf(numeric) and float(int(numeric)) == numeric

func _normalize_relationships() -> void:
	for actor in cast:
		for peer in cast:
			if peer == actor:
				continue
			var reciprocal_score := maxi(_bond_score(actor, peer), _bond_score(peer, actor))
			if reciprocal_score > 0:
				actor.relationships[peer.id] = reciprocal_score
				peer.relationships[actor.id] = reciprocal_score
			else:
				actor.relationships.erase(peer.id)

# Dev tools only: light the grove as noon or midnight without moving the world clock or saves.
var false_time := ""

func _display_minute() -> int:
	match false_time:
		"day":
			return 720
		"night":
			return 0
	return minute

func set_false_time(mode: String) -> void:
	false_time = mode if mode in ["day", "night"] else ""
	_refresh_decor()
	changed.emit()

func _refresh_decor() -> void:
	var shown_minute := _display_minute()
	var minute_of_day := shown_minute % DAY
	var sunlight := smoothstep(310.0, 470.0, float(minute_of_day)) * (1.0 - smoothstep(1060.0, 1280.0, float(minute_of_day)))
	var natural_sun_angle := clampf(float(posmod(shown_minute, DAY) - 720) / 4.0, -90.0, 90.0)
	var sun_angle := manual_sun_angle_degrees if manual_sun_angle_active else natural_sun_angle
	shade.color = Color("#607298").lerp(Color.WHITE, sunlight)
	terrain.set_daylight_shadow(sun_angle, sunlight)
	for actor in cast:
		if actor is GladeResident:
			actor.set_sun_angle(sun_angle)
	moonlight_light.energy = (1.0 - sunlight) * 0.52
	if terrain.commons_props != null:
		terrain.commons_props.set_darkness((1.0 - sunlight) if commons_lanterns_lit() else 0.0)
		terrain.commons_props.set_bread(commons_bread_count())
	if terrain.village != null:
		terrain.village.set_lane_lanterns(lit_lane_lanterns(), 1.0 - sunlight)
	firefly_lights.set_world_minute(shown_minute)
	dragonflies.set_world_minute(shown_minute)
	dragonflies.set_present_count(int(prey_stock.dragonfly))
	weather_cycle.set_world_minute(minute)
	surface_worms.set_world_minute(minute, weather_cycle)
	terrain.set_shared_path_stage(int(shared_path_project.get("stage", 0)))
	terrain.set_season(current_season())
	terrain.update_landmarks(false, foods.berries, foods.clover, _note_waiting_at_post())
	terrain.update_movable_items(movable_world_items)
	terrain.update_resident_traces(resident_trace_ledger.traces, minute, cast, map_grid)
	terrain.update_homestead_gardens(homestead_gardens)
	terrain.update_flower_stewardship(flower_stewardship.stage, cast)

func natural_sun_angle_degrees() -> float:
	return clampf(float(posmod(minute, DAY) - 720) / 4.0, -90.0, 90.0)

func set_manual_weather(weather_type: int) -> void:
	weather_cycle.set_manual_weather(weather_type)
	_observe_weather_change()
	_refresh_decor()
	changed.emit()

func resume_natural_weather() -> void:
	weather_cycle.resume_natural_weather(minute)
	_observe_weather_change()
	_refresh_decor()
	changed.emit()

func set_manual_sun_angle(angle_degrees: float) -> void:
	manual_sun_angle_active = true
	manual_sun_angle_degrees = clampf(angle_degrees, -90.0, 90.0)
	_refresh_decor()
	changed.emit()

func resume_natural_sun_angle() -> void:
	manual_sun_angle_active = false
	_refresh_decor()
	changed.emit()
