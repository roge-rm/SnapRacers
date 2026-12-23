class_name Scenery
extends Node3D

## Dresses a track with everything around it, built out of bricks.
##
## The road runs out onto grass on both sides, and nothing solid goes within
## RUNOFF of it. Where two stretches of road run close, a line of soft tire
## stacks goes halfway across the grass between them. Past the grass there's a
## grandstand and a pit building on the start straight, billboards on the
## straights, flags at the start and marshal posts at the corners. Each course
## has a theme (a peach farm, a coal mine, a desert city, a castle) with its
## own landmarks, trees and buildings, and its own colours for the ground,
## curbs, walls and sky.
##
## It works out how far every patch of ground is from the road, so nothing goes
## on the road or too close to it, and the big landmarks go where you'll see
## them. Everything is placed from a seed made from the course's name, so a
## course looks the same every time.

const CELL := 4.0 # metres, for the map of how far the ground is from the road
const REACH := 80.0 # how far out from the road scenery goes
const MAX_FILLERS := 280
## How many undergrowth plants at most, and how far past the runoff they go.
const MAX_UNDERGROWTH := 400
const UNDERGROWTH_REACH := 10.0 # metres
## Only scenery closer to the road than this is solid. Nothing further out
## can be hit, so lower graphics settings can leave some out.
const SOLID_REACH := 60.0
## Props with more room than this (see Props.ROOM) sit at the lowest ground
## under them on a slope.
const BIG_ON_SLOPES := 4.0
## Grass between the edge of the road and anything you could hit.
const RUNOFF := 10.0
## Props this small (by Props.ROOM) come down whole when hit. Bigger ones only
## break where they're hit.
const SMALL := 3.2
## Props too big to break, like hills and lakes.
## Where each lamp along the road is (see _lamp_posts()).
var lamps: Array[Vector3] = []
## The colour of the lamps that aren't the usual warm white, by their index
## in `lamps`, like the glow round lava (see CourseLamps.light_map()).
var lamp_colours := {}
const UNBREAKABLE := ["mountain", "snowy_peak", "mesa", "butte", "karst", "waterfall", "volcano", "slag_heap", "dune", "lake", "pond", "lava_pool", "old_banking", "red_roof", "bridge",
	"icebreaker", "ice_cave", "hot_air_balloon", "airship", "falls_isle", "rainbow", "weather_vane", "windmill_isle", "sky_lighthouse", "sky_dock", "sky_isle", "cloud_puff"]
## Two stretches of road closer than this (middle to middle) get a line of
## tire stacks between them.
const BARRIER_REACH := 2.0 * TrackPiece.TILE
## How far apart the stacks in a line are, and how far apart the spots
## between the roads are worked out.
const STACK_EVERY := 0.8
const BARRIER_STEP := 4.0
## Indoors: how far past the curbs the barriers run, how far the hall's walls
## are from the road, and how high the roof beams are.
const INDOOR_RUNOFF := 3.0
const HALL_MARGIN := 40.0
const HALL_HEIGHT := 12.0
## A stadium's stands: STAND_ROWS rows of seats, each ROW_DEPTH deep and
## ROW_RISE higher than the one in front, which is one brick figure high in
## the crowd's pattern (see CROWD in BrickShaders.BLOCK), behind a wall
## STAND_FRONT high, built in pieces about STAND_PIECE long. Indoors the roof
## beams are STADIUM_BEAMS apart. The field is drawn FIELD_GAP inside the
## stands. All in metres.
const STAND_ROWS := 16
const ROW_DEPTH := 1.2
const ROW_RISE := 0.8
const STAND_FRONT := 1.6
const STAND_PIECE := 40.0
const STADIUM_BEAMS := 24.0
const FIELD_GAP := 2.0
## Each stadium's field, as the shader numbers them (see "field" in
## BrickShaders.BASEPLATE).
const FIELDS := {"football": 1, "speedway": 2, "baseball": 3, "arena": 4, "ice": 5, "athletics": 6}
## Split islands at least this wide, in metres, get a few trees or such.
const ISLAND_PROPS := 20.0
## Up in the sky, how many islands go around the road at most, and clouds
## below it.
const SKY_ISLANDS := 40
const SKY_CLOUDS := 40
## How far the shore is past the furthest road on the sea's side, how wide
## the beach is, and how far out the sea goes.
const SHORE_GAP := 55.0
const BEACH := 16.0
const SEA_OUT := 900.0
## On an island the sea comes in ISLAND_SHORE past the kerbs, past the
## runoff (Race.RUNOFF) and well before a kart's too far off to be put back
## (Race.LOST), so running wide ends in a splash. The last ISLAND_BEACH of
## the land is beach. Bays narrower than twice ISLAND_FILL are filled in so
## the shore stays smooth. On a hilly island the ground is at sea level for
## ISLAND_WET inside the shore and eases up to the road from there. Beside a
## sea along one side it eases down to the sea over ISLAND_RAMP inside the
## beach.
const ISLAND_SHORE := 16.0
const ISLAND_BEACH := 10.0
const ISLAND_WET := 6.0
const ISLAND_FILL := 50.0
const ISLAND_RAMP := 24.0
## How far under the lowest road on the ground the sea keeps.
const ISLAND_STEP := 1.0
## Painted grass, sand, mud, gravel and ash count as land on an island, so
## painting them out at sea makes islands of their own (see island_shores()).
## Their coast is COAST past the squares, the beach and a little ground, with
## bays narrower than twice COAST_FILL filled in and a wobble of up to
## COAST_WOBBLE either way so it doesn't follow the squares.
const LAND_PAINT := ["grass", "sand", "mud", "gravel", "ash"]
const COAST := ISLAND_BEACH + 4.0
const COAST_FILL := 12.0
const COAST_WOBBLE := 2.5
## With painted islands the sea near the land is cut in squares this wide.
const SEA_TILE := 64.0
## An island's grass patches start PATCH_RINGS rings in from the beach, one
## every PATCH_CELL metres, with as much grass as there can be past the last.
const PATCH_CELL := 8.0
const PATCH_RINGS := 5
## How far apart the hall's roof beams and the lights along them are.
const BEAM_EVERY := 16.0
const LIGHT_EVERY := 12.0
## Outdoors, how far apart the lamp posts along the road are. They take turns
## on each side.
const LAMP_EVERY := 20.0
## Painted ground (see PaintedAreas) lies this far above the ground, and a
## pool of water or lava this far above its level. Its field is sampled every
## PAINT_STEP metres.
const PAINT_LIFT := 0.07
## Lava and slime light the ground round them at night from spots this far
## apart along their edge and this high over them, in metres.
const PAINT_LAMP_GAP := 16.0
const PAINT_LAMP_HEIGHT := 3.0
## How far apart the bales along a hay bale ramp stand, in metres.
const BALE_EVERY := 2.8
## Road this far above the ground passes over what's under a jump, in metres.
const JUMP_CLEAR := 3.0
## The colour of the glow round each type that burns.
const GLOW_LIGHT := {"lava": Color("#ff7a2e"), "slime": Color("#9cf060")}
const PAINT_STEP := 2.0
## The pattern on each painted type and on its edge band (see "grain" in
## BrickShaders.BLOCK): 1 mud, 2 gravel, 3 sand, 4 ice, 5 crust, 6 lava,
## 7 slime, 8 grass. Water has the sea's own surface.
const PAINT_GRAIN := {
	"water": [0, 3], "lava": [6, 5], "slime": [7, 5],
	"mud": [1, 1], "gravel": [2, 2], "ash": [2, 2], "sand": [3, 3], "ice": [4, 4],
	"grass": [8, 8],
}

## Each theme: ground colour, curb and wall colours, the sky, its landmarks
## (placed first, biggest first) and its fillers with how often each turns
## up. A theme by the sea has "sea", and the sea runs along one side of the
## course with a sandy beach, a pier and boats. One with "island" has the
## sea all round instead, with the shore following the course's outline (see
## island_shore()). "floor" is what you drive on
## beside the road (grass, sand, snow, dirt, mud, hall). An indoor theme also has
## the colour behind everything, and the colours of the hall and its lights.
## A theme up in the sky has "void": there's no ground, and floating islands
## and clouds go under and around the road instead (see _sky_islands()).
## A theme in the mountains has "peaks": a ring of big snowy peaks stands far
## out round the course (see _far_peaks()). A canyon theme has "mesas": a
## ring of red mesas and buttes stands far out instead (see _far_mesas()),
## and "mesas_out" says how far past the scenery, 70 m if it's left out.
## A jungle theme has "karsts": a ring of tall green topped rock towers
## stands far out (see _far_karsts()). "undergrowth" is small cheap fillers
## packed in thick along the road (see _undergrowth()), and "filler_reach"
## keeps the fillers within that many metres past the runoff, 64 if it's
## left out. A city theme has "skyline": a ring of tall lit towers stands
## far out (see _far_skyline()), and "undergrowth_max" caps how many
## undergrowth props it gets, MAX_UNDERGROWTH if it's left out.
## "filler_max" caps the fillers the same way, MAX_FILLERS if it's left out.
## "drop" puts road up in the air on a ridge, with the ground falling away
## that many metres below the hills beside it, like a mountain road (see
## Terrain).
## "undergrowth_from" is how many metres past the kerb undergrowth can start,
## for plants that aren't solid, like corn (the runoff if it's left out).
## "lantern_posts" swaps the lamp posts for wooden ones with lanterns, and
## "lamp_every" sets how far apart they stand.
## "sea_side" (0 south, 1 north, 2 east, 3 west) and "shore" (metres past the
## road, SHORE_GAP if it's left out) say where a sea theme's sea is, instead of
## picking a side from the course's name. "beach_colour" is the colour of the
## strip along it. "dock_lamps" swaps the lamp posts for dark dock ones.
## "fair_lamps" swaps the lamp posts for fairground ones hung with bulbs,
## "bulbs" hangs an arch of bulbs over the start line (see TrackBuilder), and
## "coaster" gives raised road rails and a chain (see TrackBuilder).
## "aurora" fills the night sky with slow green and violet bands (see
## SkyAndSun).
## "pit" digs the ground that many metres down under the gap of a jump split's
## jump, with lava on the floor, and a kart that falls in is reset (see
## Terrain._dig_pits()).
## "jump_hay" dresses a jump in hay bales (see _hay_jump()).
## "gravity" is how much of gravity karts and what they throw fall with once
## they're off the ground, 1 if it's left out (see Kart.air_gravity).
## "space_sky" makes the sky black with stars and the Earth (see SkyAndSun),
## "craters" scatters that many small craters in the ground (see Terrain) and
## "tube" puts glass walls and arches over walled road (see TrackBuilder).
## "litter" draws the ground as a jungle floor with fallen leaves and bare
## dirt. It's only a look, the grip stays the floor's.
## "grass" on an island draws patches of grass in that colour over the
## ground, more of them further in from the shore (see grass_patches()).
## It's only a look too.
## "stadium" puts stands all round the course where a hall's walls go, with the
## crowd, a roof edge, floodlights and big screens (see _build_stadium()),
## and that sport's field drawn on the ground (see field_lines()): football,
## speedway, baseball, arena, ice or athletics. "seats" is the colour of the
## seats and "stand_front" the wall along the front of the stands, the wall
## colour if it's left out. An indoor stadium is roofed like the hall.
const THEMES := {
	"orchard": {
		"ground": "#4b9f4a", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#c4281c",
		"landmarks": ["barn", "silo", "pond", "barn"],
		"fillers": {"peach": 6, "broadleaf": 2, "hay": 2, "fence": 2, "bush": 1, "house": 1},
	},
	"trulli": {
		"ground": "#8fa251", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#c4281c",
		"landmarks": ["church", "trullo", "trullo", "trullo"],
		"fillers": {"olive": 6, "trullo": 2, "cypress": 1, "rocks": 1, "villa": 1},
	},
	"lake": {
		"ground": "#4b9f4a", "curbs": ["#0d69ab", "#f2f2f2"], "wall": "#0d69ab",
		"landmarks": ["lake", "lake", "villa", "villa"],
		"fillers": {"lemon": 3, "cypress": 4, "villa": 1, "bush": 1},
	},
	"mine": {
		"ground": "#5e8a4c", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#7b2e2f",
		"landmarks": ["headframe", "slag_heap", "chimney", "headframe"],
		"fillers": {"birch": 3, "house": 2, "broadleaf": 2, "rocks": 2, "chimney": 1},
	},
	"delta": {
		"ground": "#5a9150", "curbs": ["#237841", "#f2f2f2"], "wall": "#0d69ab",
		"landmarks": ["lake", "lighthouse", "stilt_hut", "stilt_hut"],
		"fillers": {"reeds": 5, "pond": 2, "stilt_hut": 1, "bush": 2, "birch": 1},
	},
	"pit": {
		"ground": "#a08058", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#da8540",
		"floor": "dirt",
		"landmarks": ["excavator", "wind_turbine", "wind_turbine", "slag_heap"],
		"fillers": {"rocks": 4, "containers": 1, "wind_turbine": 1, "bush": 2},
	},
	"industry": {
		"ground": "#8f978f", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#0d69ab",
		"floor": "dirt",
		"landmarks": ["factory", "factory", "crane", "tanks"],
		"fillers": {"containers": 4, "chimney": 1, "tanks": 1, "bush": 1},
	},
	"amber": {
		"ground": "#4b9f4a", "curbs": ["#da8540", "#f2f2f2"], "wall": "#da8540",
		"landmarks": ["bridge", "church", "house", "house"],
		"fillers": {"birch": 4, "pine": 2, "house": 2, "bush": 1},
	},
	"timber": {
		"ground": "#3f8040", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#c4281c",
		"landmarks": ["mountain", "mountain", "lake", "cabin"],
		"fillers": {"pine": 6, "maple": 3, "cabin": 1, "rocks": 1},
	},
	"frost": {
		"ground": "#e6edf2", "curbs": ["#0d69ab", "#f2f2f2"], "wall": "#0d69ab",
		"sky": ["#7ea7d8", "#e6eef6"],
		"floor": "snow",
		"landmarks": ["mountain", "cottage", "cottage", "church"],
		"fillers": {"snowy_pine": 7, "cottage": 1, "snowman": 1, "rocks": 1},
	},
	"desert": {
		"ground": "#d9c38c", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#d7c599",
		"sky": ["#4d8fd6", "#f2e2c4"],
		"floor": "sand",
		"landmarks": ["skyscraper", "skyscraper", "skyscraper", "skyscraper", "skyscraper", "dune"],
		"fillers": {"dune": 3, "palm": 4, "tent": 1, "rocks": 1},
	},
	"railway": {
		"ground": "#4b9f4a", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#237841",
		"landmarks": ["station", "church", "castle_wall", "house"],
		"fillers": {"broadleaf": 4, "pine": 3, "house": 1, "bush": 1},
	},
	"windmill": {
		"ground": "#c9aa6c", "curbs": ["#d8261c", "#f2cd37"], "wall": "#c4281c",
		"sky": ["#3f86d6", "#dce8f2"],
		"floor": "sand",
		"landmarks": ["big_windmill", "big_windmill", "big_windmill", "house"],
		"fillers": {"windmill": 2, "olive": 3, "rocks": 2, "house": 1, "bush": 1},
	},
	"space": {
		"ground": "#8fae6a", "curbs": ["#0d69ab", "#f2f2f2"], "wall": "#0d69ab",
		"landmarks": ["rocket", "radar", "radar", "factory"],
		"fillers": {"palm": 5, "radar": 1, "bush": 2},
	},
	"volcano": {
		"ground": "#5c534c", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#7b2e2f",
		"sky": ["#6d7c96", "#e8b98a"],
		"floor": "dirt",
		"landmarks": ["volcano", "ruins", "ruins", "lava_pool", "lava_pool"],
		"fillers": {"rocks": 4, "lava_pool": 1, "cypress": 2, "ruins": 1},
	},
	"volcano_ash": {
		"ground": "#5e5750", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#3a3634",
		"sky": ["#5f6b82", "#e0a070"], "floor": "ash",
		"landmarks": ["volcano", "smoking_vent", "basalt_columns", "lava_pool", "smoking_vent"],
		"fillers": {"rocks": 3, "obsidian": 2, "basalt_columns": 2, "smoking_vent": 1, "lava_pool": 1, "ruins": 1},
		"undergrowth": {"rocks": 2, "obsidian": 1}, "undergrowth_max": 160,
	},
	"volcano_bluffs": {
		"ground": "#6a6058", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#3a3634",
		"sky": ["#66728c", "#e8b080"], "floor": "ash", "drop": 24.0,
		"supports": "rock", "supports_colour": "#3a3d42",
		"landmarks": ["volcano", "basalt_columns", "smoking_vent", "lava_pool", "basalt_columns"],
		"fillers": {"basalt_columns": 3, "rocks": 3, "obsidian": 1, "smoking_vent": 1, "lava_pool": 1},
		"undergrowth": {"rocks": 2, "basalt_columns": 1}, "undergrowth_max": 160,
	},
	"volcano_caldera": {
		"ground": "#544d48", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#3a3634",
		"sky": ["#2a2630", "#7a4a3a"], "floor": "ash",
		"supports": "rock", "supports_colour": "#2f3237",
		"landmarks": ["lava_pool", "ruins", "basalt_columns", "lava_pool", "volcano"],
		"fillers": {"rocks": 3, "obsidian": 2, "basalt_columns": 2, "lava_pool": 2, "ruins": 1, "smoking_vent": 1},
		"undergrowth": {"rocks": 2, "obsidian": 1}, "undergrowth_max": 160,
	},
	"volcano_night": {
		"ground": "#665c54", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#3a3634",
		"sky": ["#3a3446", "#e0885a"], "floor": "ash", "drop": 20.0, "pit": 9.0,
		"supports": "rock", "supports_colour": "#3a3d42",
		"landmarks": ["volcano", "smoking_vent", "obsidian", "basalt_columns", "lava_pool"],
		"fillers": {"obsidian": 3, "rocks": 3, "smoking_vent": 2, "basalt_columns": 1, "lava_pool": 1},
		"undergrowth": {"rocks": 2, "obsidian": 1}, "undergrowth_max": 160,
	},
	"moon_base": {
		"ground": "#8f9094", "curbs": ["#f2f2f2", "#0d69ab"], "wall": "#c9ccd1",
		"sky": ["#020309", "#0c0f1a", "#4a4842"], "floor": "ash", "space_sky": true,
		"gravity": 0.45, "craters": 18, "tube": true, "supports_colour": "#b9bcc2",
		"landmarks": ["glass_dome", "rocket", "lander", "glass_dome", "radar"],
		"fillers": {"rocks": 4, "radar": 1, "tanks": 1, "glass_dome": 1, "moon_rover": 1},
		"undergrowth": {"rocks": 2}, "undergrowth_max": 120,
	},
	"moon_leap": {
		"ground": "#96979a", "curbs": ["#f2f2f2", "#0d69ab"], "wall": "#c9ccd1",
		"sky": ["#020309", "#0c0f1a", "#4a4842"], "floor": "ash", "space_sky": true,
		"gravity": 0.45, "craters": 24, "drop": 12.0, "supports": "rock", "supports_colour": "#7a7770",
		"landmarks": ["moon_rover", "lander", "glass_dome", "radar"],
		"fillers": {"rocks": 5, "radar": 1, "moon_rover": 1, "tanks": 1},
		"undergrowth": {"rocks": 2}, "undergrowth_max": 120,
	},
	"moon_rim": {
		"ground": "#8c8d91", "curbs": ["#f2f2f2", "#0d69ab"], "wall": "#c9ccd1",
		"sky": ["#020309", "#0c0f1a", "#4a4842"], "floor": "ash", "space_sky": true,
		"gravity": 0.45, "craters": 16, "drop": 10.0, "supports": "rock", "supports_colour": "#7a7770",
		"landmarks": ["rocket", "launch_gantry", "radar", "glass_dome"],
		"fillers": {"rocks": 4, "radar": 2, "tanks": 1, "moon_rover": 1},
		"undergrowth": {"rocks": 2}, "undergrowth_max": 120,
	},
	"castle": {
		"ground": "#4b9f4a", "curbs": ["#d8261c", "#f2cd37"], "wall": "#635f61",
		"landmarks": ["castle", "lake", "tower", "tower"],
		"fillers": {"tent": 3, "broadleaf": 3, "castle_wall": 1, "house": 1},
	},
	"sakura": {
		"ground": "#4b9f4a", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#c4281c",
		"landmarks": ["ferris_wheel", "pagoda", "lake", "pagoda"],
		"fillers": {"sakura": 5, "pine": 2, "bush": 2, "house": 1},
	},
	"ardennes": {
		"ground": "#3f7a3a", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#237841",
		"sky": ["#6f9bd0", "#dde6ee"],
		"landmarks": ["mountain", "church", "cottage", "cabin"],
		"fillers": {"pine": 6, "broadleaf": 3, "cottage": 1, "rocks": 1},
	},
	"royal_park": {
		"ground": "#4b9f4a", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#c4281c",
		"landmarks": ["old_banking", "villa", "lake", "villa"],
		"fillers": {"broadleaf": 5, "cypress": 2, "bush": 2, "villa": 1},
	},
	"kent_downs": {
		"ground": "#4b9f4a", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#f2f3f2",
		"landmarks": ["oast_house", "spectator_bank", "oast_house", "barn"],
		"fillers": {"broadleaf": 4, "bush": 3, "fence": 2, "hay": 1},
	},
	"brittany": {
		"ground": "#5a9a48", "curbs": ["#0d69ab", "#f2f2f2"], "wall": "#0d69ab",
		"landmarks": ["standing_stones", "spectator_bank", "church", "standing_stones"],
		"fillers": {"broadleaf": 3, "bush": 3, "rocks": 2, "house": 1, "pine": 1},
	},
	"varmland": {
		"ground": "#3f7f3a", "curbs": ["#f2cd37", "#0d69ab"], "wall": "#7b2e2f",
		"landmarks": ["spectator_bank", "lake", "cottage", "cottage"],
		"fillers": {"pine": 6, "birch": 2, "rocks": 2, "cottage": 1},
	},
	"trondelag": {
		"ground": "#4f8f45", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#143044",
		"sky": ["#5f8fc6", "#e8eef2"],
		"landmarks": ["control_tower", "spectator_bank", "mountain", "cabin"],
		"fillers": {"pine": 4, "birch": 3, "rocks": 2, "cabin": 1},
	},
	"hall_red": {
		"indoor": true, "backdrop": "#1a1c22", "floor": "hall", "hall": "#e4e4e0", "lights": "#fff4d6",
		"ground": "#9b9b99", "curbs": ["#c4281c", "#f2f3f2"], "wall": "#c4281c",
		"landmarks": ["viewing_deck", "kart_office", "kart_row", "kart_row"],
		"fillers": {"tire_pile": 3, "pallets": 2, "kart_row": 1},
	},
	"hall_green": {
		"indoor": true, "backdrop": "#161c1a", "floor": "hall", "hall": "#dfe6e0", "lights": "#e8f6ff",
		"ground": "#959794", "curbs": ["#4b9f4a", "#f2f3f2"], "wall": "#237841",
		"landmarks": ["viewing_deck", "kart_office", "kart_row"],
		"fillers": {"tire_pile": 2, "pallets": 2, "kart_row": 1},
	},
	"hall_blue": {
		"indoor": true, "backdrop": "#161a22", "floor": "hall", "hall": "#e0e4ea", "lights": "#f4f8ff",
		"ground": "#999a9d", "curbs": ["#0d69ab", "#f2f3f2"], "wall": "#0d69ab",
		"landmarks": ["viewing_deck", "kart_office", "kart_row", "kart_row"],
		"fillers": {"tire_pile": 3, "pallets": 1, "kart_row": 1},
	},
	"hall_neon": {
		"indoor": true, "backdrop": "#120d1c", "floor": "hall", "hall": "#3a3346", "lights": "#e4adc8",
		"ground": "#7b7982", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#7a3fa0",
		"landmarks": ["viewing_deck", "kart_office", "kart_row"],
		"fillers": {"tire_pile": 3, "pallets": 1, "kart_row": 1},
	},
	"park_wonder": {
		"ground": "#4b9f4a", "curbs": ["#0d69ab", "#f2cd37"], "wall": "#0d69ab",
		"supports": "lattice", "supports_colour": "#f2cd37",
		"landmarks": ["mountain", "ferris_wheel", "drop_tower", "carousel"],
		"fillers": {"broadleaf": 3, "bush": 2, "tent": 1, "pine": 2},
	},
	"park_lake": {
		"ground": "#58a84e", "curbs": ["#c4281c", "#f2f3f2"], "wall": "#c4281c",
		"supports": "lattice", "supports_colour": "#f2f3f2",
		"landmarks": ["lake", "lighthouse", "drop_tower", "carousel"],
		"fillers": {"broadleaf": 3, "bush": 2, "tent": 1, "reeds": 1},
	},
	"park_carolina": {
		"ground": "#4f9a45", "curbs": ["#da8540", "#f2f3f2"], "wall": "#da8540",
		"supports": "lattice", "supports_colour": "#0d69ab",
		"landmarks": ["ferris_wheel", "carousel", "drop_tower", "tent"],
		"fillers": {"pine": 3, "broadleaf": 2, "tent": 1, "bush": 2},
	},
	"gran_canaria": {
		"ground": "#dcc693", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#f2f3f2",
		"sky": ["#3e8fe0", "#f6ead2"], "sea": true, "floor": "sand",
		"landmarks": ["beach_hotel", "lighthouse", "sandcastle", "beach_hotel"],
		"fillers": {"palm": 5, "parasols": 3, "beach_hut": 2, "windsurf": 2, "lifeguard_tower": 1, "dune": 1},
	},
	"sardinia": {
		"ground": "#a3a466", "curbs": ["#0d69ab", "#f2f2f2"], "wall": "#f2f3f2",
		"sky": ["#3a86d8", "#eef2f4"], "sea": true,
		"landmarks": ["watchtower", "villa", "lighthouse", "villa"],
		"fillers": {"stone_pine": 4, "olive": 2, "rocks": 3, "bush": 2, "villa": 1, "parasols": 1},
	},
	"malta": {
		"ground": "#cdb984", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#d9b77e",
		"sky": ["#3f8ad8", "#f4ead6"], "sea": true, "floor": "sand",
		"landmarks": ["harbour_fort", "church", "harbour_fort", "watchtower"],
		"fillers": {"rocks": 3, "palm": 2, "cactus": 2, "olive": 1, "house": 1},
	},
	"phillip_island": {
		"ground": "#62a14b", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#c4281c",
		"sky": ["#4f8fd0", "#e6eef2"], "sea": true,
		"landmarks": ["lighthouse", "spectator_bank", "control_tower", "penguins"],
		"fillers": {"gum_tree": 3, "bush": 3, "penguins": 1, "rocks": 1, "fence": 1},
	},
	"island": {
		"ground": "#d7c599", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#f2f3f2",
		"sky": ["#3e8fe0", "#f6ead2"], "island": true, "floor": "sand", "grass": "#6aaa4c",
		"landmarks": ["lighthouse", "sandcastle", "lifeguard_tower", "beach_hut"],
		"fillers": {"palm": 6, "parasols": 2, "beach_hut": 2, "lifeguard_tower": 1, "bush": 2, "rocks": 1},
	},
	"park_desert": {
		"ground": "#d9c38c", "curbs": ["#c4281c", "#f2f3f2"], "wall": "#c4281c",
		"supports": "lattice", "supports_colour": "#c4281c", "sky": ["#3f86d6", "#f4e9d0"],
		"floor": "sand",
		"landmarks": ["red_roof", "skyscraper", "dune", "dune"],
		"fillers": {"palm": 4, "dune": 1, "cactus": 1, "rocks": 1},
	},
	"sky": {
		"ground": "#4b9f4a", "curbs": ["#0d69ab", "#f2f3f2"], "wall": "#f2f3f2",
		"sky": ["#3c8fe0", "#d6ecfa", "#a7d2f0"], "void": true,
		"landmarks": [],
		"fillers": {},
	},
	"sky_falls": {
		"ground": "#4b9f4a", "curbs": ["#5ab4e5", "#f2f3f2"], "wall": "#f2f3f2",
		"sky": ["#3c8fe0", "#d6ecfa", "#a7d2f0"], "void": true,
		"landmarks": ["falls_isle", "rainbow", "falls_isle", "hot_air_balloon"],
		"fillers": {"sky_isle": 5, "cloud_puff": 3, "hot_air_balloon": 1},
		"filler_max": 40,
	},
	"sky_isles": {
		"ground": "#4b9f4a", "curbs": ["#f2cd37", "#0d69ab"], "wall": "#0d69ab",
		"sky": ["#4a96e0", "#e2f0fa", "#b4d8f0"], "void": true,
		"landmarks": ["windmill_isle", "weather_vane", "windmill_isle", "weather_vane", "hot_air_balloon"],
		"fillers": {"sky_isle": 5, "cloud_puff": 3, "hot_air_balloon": 1},
		"filler_max": 40,
	},
	"sky_port": {
		"ground": "#4b9f4a", "curbs": ["#c4281c", "#f2f3f2"], "wall": "#c4281c",
		"sky": ["#3a84d4", "#f0e6d6", "#b0cfe8"], "void": true,
		"landmarks": ["sky_dock", "airship", "airship", "sky_lighthouse"],
		"fillers": {"sky_isle": 4, "cloud_puff": 4, "airship": 1},
		"filler_max": 34,
	},
	"sky_balloons": {
		"ground": "#4b9f4a", "curbs": ["#da8540", "#f2f3f2"], "wall": "#f2f3f2",
		"sky": ["#4290dc", "#f6e8d8", "#bcd8ee"], "void": true,
		"landmarks": ["hot_air_balloon", "rainbow", "hot_air_balloon", "sky_lighthouse", "hot_air_balloon"],
		"fillers": {"hot_air_balloon": 4, "sky_isle": 3, "cloud_puff": 3},
		"filler_max": 44,
	},
	"alps_meadow": {
		"ground": "#5b9e46", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#c4281c",
		"sky": ["#3a86d8", "#e6eef6"], "peaks": true,
		"landmarks": ["alpine_church", "chalet", "chalet", "snowy_peak"],
		"fillers": {"pine": 5, "cows": 3, "chalet": 1, "fence": 1, "rocks": 1, "hay": 1},
	},
	"alps_snow": {
		"ground": "#e6edf2", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#0d69ab",
		"sky": ["#5f96d8", "#e8f0f8"], "peaks": true, "floor": "snow",
		"landmarks": ["ski_jump", "snowy_chalet", "snowy_chalet", "alpine_church"],
		"fillers": {"snowy_pine": 7, "snowy_chalet": 1, "snowman": 1, "rocks": 1},
	},
	"alps_lake": {
		"ground": "#54964a", "curbs": ["#0d69ab", "#f2f2f2"], "wall": "#0d69ab",
		"sky": ["#3f8ad8", "#e2ecf4"], "peaks": true,
		"landmarks": ["cable_car", "lake", "chalet", "alpine_church"],
		"fillers": {"pine": 4, "birch": 2, "chalet": 1, "cows": 2, "rocks": 1},
	},
	"alps_pass": {
		"ground": "#8a9670", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#635f61",
		"sky": ["#4a86cc", "#eaf0f6"], "peaks": true,
		"drop": 26.0, "supports": "rock", "supports_colour": "#7f7b76",
		"landmarks": ["snowy_peak", "cable_car", "snowy_chalet", "snowy_peak"],
		"fillers": {"rocks": 5, "snowy_pine": 3, "pine": 1, "cows": 1, "snowman": 1},
	},
	"canyon_cactus": {
		"ground": "#c69c74", "curbs": ["#a0452e", "#f2f3f2"], "wall": "#a0452e",
		"sky": ["#3f86d6", "#f4dcc0"], "mesas": true, "floor": "dirt",
		"landmarks": ["mesa", "saloon", "water_tower", "windpump"],
		"fillers": {"saguaro": 7, "cactus": 2, "red_rocks": 2},
	},
	"canyon_ranch": {
		"ground": "#c8a27a", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#694030",
		"sky": ["#4a8ed8", "#f2e0c6"], "mesas": true, "mesas_out": 10.0, "floor": "dirt",
		"landmarks": ["butte", "mesa", "water_tower", "saloon", "windpump", "butte"],
		"fillers": {"saguaro": 5, "red_rocks": 4, "cactus": 3, "windpump": 1, "water_tower": 1, "fence": 1},
	},
	"canyon_mesa": {
		"ground": "#bb8a68", "curbs": ["#a0452e", "#f2f3f2"], "wall": "#8e3b27",
		"sky": ["#3a80d0", "#f6d8b8"], "mesas": true, "floor": "dirt",
		"supports": "rock", "supports_colour": "#a0452e",
		"landmarks": ["mesa", "butte", "mesa", "butte"],
		"fillers": {"red_rocks": 5, "saguaro": 2, "cactus": 2},
	},
	"canyon_mine": {
		"ground": "#c09670", "curbs": ["#f2cd37", "#694030"], "wall": "#694030",
		"sky": ["#4588d4", "#f0dcc4"], "mesas": true, "floor": "dirt",
		"landmarks": ["mine_carts", "butte", "water_tower", "saloon"],
		"fillers": {"red_rocks": 3, "cactus": 2, "mine_carts": 1, "windpump": 1, "saguaro": 1},
	},
	"jungle_canopy": {
		"ground": "#356e30", "curbs": ["#a5ca18", "#1b2a34"], "wall": "#237841",
		"sky": ["#4a92d0", "#e4efe0"], "karsts": true,
		"landmarks": ["canopy_walk", "canopy_walk", "parrots", "jungle_hut", "parrots"],
		"fillers": {"jungle_tree": 4, "jungle_sapling": 4, "palm": 1, "bush": 1},
		"filler_reach": 34.0, "litter": true,
		"undergrowth": {"fern": 3, "jungle_sapling": 2, "jungle_bush": 3},
	},
	"jungle_falls": {
		"ground": "#3b6e31", "curbs": ["#a5ca18", "#f2f3f2"], "wall": "#0d69ab",
		"sky": ["#5590c8", "#e2ece2"], "karsts": true,
		"landmarks": ["waterfall", "canopy_walk", "waterfall", "jungle_hut", "pond"],
		"fillers": {"jungle_tree": 4, "jungle_sapling": 4, "palm": 1, "bush": 1},
		"filler_reach": 34.0, "litter": true,
		"undergrowth": {"fern": 3, "jungle_sapling": 2, "jungle_bush": 3},
	},
	"jungle_temple": {
		"ground": "#46783a", "curbs": ["#a0452e", "#f2f3f2"], "wall": "#958a73",
		"sky": ["#3f8ad8", "#eaf0dc"], "karsts": true,
		"landmarks": ["stepped_pyramid", "stone_head", "stone_head", "ruins", "stone_head"],
		"fillers": {"jungle_tree": 4, "jungle_sapling": 4, "palm": 1, "ruins": 1},
		"filler_reach": 34.0, "litter": true,
		"undergrowth": {"fern": 3, "jungle_sapling": 2, "jungle_bush": 3},
	},
	"jungle_swamp": {
		"ground": "#5a6a34", "curbs": ["#a5ca18", "#694030"], "wall": "#694030",
		"sky": ["#6a8aa8", "#d8e0d8"], "karsts": true, "floor": "mud",
		"landmarks": ["karst", "jungle_hut", "jungle_hut", "jungle_hut", "karst"],
		"fillers": {"jungle_tree": 4, "jungle_sapling": 3, "pond": 1, "palm": 1, "bush": 1},
		"filler_reach": 34.0,
		"undergrowth": {"fern": 2, "reeds": 1, "jungle_sapling": 2, "jungle_bush": 3},
	},
	"city_tokyo": {
		"ground": "#5d6266", "curbs": ["#c4281c", "#f2f3f2"], "wall": "#f2f3f2",
		"sky": ["#3f6aa8", "#dfe6ee"], "skyline": true, "floor": "dirt",
		"landmarks": ["tunnel_mouth", "neon_tower", "neon_tower", "pagoda", "neon_tower"],
		"fillers": {"city_block": 6, "neon_sign": 2, "street_tree": 2, "armco": 1},
		"filler_reach": 44.0,
		"undergrowth": {"street_tree": 2, "traffic_light": 1, "neon_sign": 1},
		"undergrowth_max": 70,
	},
	"city_dubai": {
		"ground": "#a8977a", "curbs": ["#f5cd2f", "#1b2a34"], "wall": "#d7c599",
		"sky": ["#4a8ed8", "#f2e6d2"], "skyline": true, "floor": "dirt",
		"landmarks": ["spire_tower", "spire_tower", "skyscraper", "skyscraper", "spire_tower"],
		"fillers": {"city_block": 6, "palm": 2, "neon_sign": 1, "armco": 1},
		"filler_reach": 44.0,
		"undergrowth": {"street_tree": 1, "traffic_light": 1},
		"undergrowth_max": 70,
	},
	"city_london": {
		"ground": "#5f665e", "curbs": ["#c4281c", "#f2f3f2"], "wall": "#c4281c",
		"sky": ["#5a7fa8", "#e2e6ea"], "skyline": true, "floor": "dirt",
		"landmarks": ["clock_tower", "double_decker", "townhouses", "double_decker", "townhouses"],
		"fillers": {"townhouses": 5, "city_block": 2, "street_tree": 3, "double_decker": 1, "armco": 1},
		"filler_reach": 44.0,
		"undergrowth": {"street_tree": 2, "phone_box": 1, "traffic_light": 1},
		"undergrowth_max": 70,
	},
	"city_bangkok": {
		"ground": "#5e625a", "curbs": ["#f5cd2f", "#c4281c"], "wall": "#f5cd2f",
		"sky": ["#4a86c8", "#e8e6dc"], "skyline": true, "floor": "dirt",
		"landmarks": ["overpass", "chedi", "overpass", "chedi"],
		"fillers": {"city_block": 6, "neon_sign": 2, "tuk_tuk": 1, "armco": 1},
		"filler_reach": 44.0,
		"undergrowth": {"street_tree": 2, "tuk_tuk": 1, "traffic_light": 1, "neon_sign": 1},
		"undergrowth_max": 70,
	},
	"golden_hills": {
		"ground": "#a8965c", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#da8540",
		"sky": ["#3f86d6", "#e8eef2"], "floor": "dirt",
		"landmarks": ["mountain", "mountain", "barn", "house"],
		"fillers": {"broadleaf": 4, "rocks": 3, "bush": 2, "fence": 1},
	},
	"farm_fields": {
		"ground": "#5a9e45", "curbs": ["#b8321f", "#f2f3f2"], "wall": "#b8321f",
		"sky": ["#4a95dc", "#eaf2e6"],
		"landmarks": ["barn", "silo", "big_windmill", "pond", "barn"],
		"fillers": {"broadleaf": 2, "hay": 3, "bales": 1, "fence": 4, "cows": 1, "bush": 2, "hedge_row": 2, "scarecrow": 1, "tractor": 1, "barn": 1, "silo": 1},
		"filler_reach": 60.0, "jump_hay": true, "lantern_posts": true, "lamp_every": 32.0,
		"undergrowth": {"corn": 1}, "undergrowth_from": 16.0, "undergrowth_max": 300,
	},
	"farm_corn": {
		"ground": "#6a9a3e", "curbs": ["#b8321f", "#f2f3f2"], "wall": "#b8321f",
		"sky": ["#4a95dc", "#eaf2e6"],
		"landmarks": ["silo", "barn", "scarecrow", "house"],
		"fillers": {"corn": 5, "broadleaf": 1, "hay": 2, "fence": 3, "bush": 1, "scarecrow": 1, "tractor": 1},
		"filler_reach": 50.0, "jump_hay": true, "lantern_posts": true, "lamp_every": 32.0,
		"undergrowth": {"corn": 1}, "undergrowth_from": 3.0, "undergrowth_max": 500,
	},
	"harbour_docks": {
		"ground": "#8c8a84", "curbs": ["#d8261c", "#f2f3f2"], "wall": "#23405f",
		"sky": ["#4f9ad8", "#eef0ec"], "sea": true, "sea_side": 3, "beach_colour": "#a9a7a0",
		"landmarks": ["crane", "market_stalls", "containers", "tanks"],
		"fillers": {"containers": 3, "pallets": 2, "market_stalls": 1, "tanks": 1, "beach_hut": 1, "rocks": 1},
		"dock_lamps": true, "lamp_every": 28.0,
	},
	"harbour_yard": {
		"ground": "#9a9894", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#4a4f55",
		"sky": ["#5a9ad2", "#e8ecee"], "sea": true, "sea_side": 3, "shore": 24.0, "beach_colour": "#a9a7a0",
		"landmarks": ["container_ship", "containers", "tanks", "factory"],
		"fillers": {"containers": 6, "pallets": 2, "tanks": 1, "factory": 1, "rocks": 1},
		"dock_lamps": true, "lamp_every": 28.0,
	},
	"harbour_quay": {
		"ground": "#8a8680", "curbs": ["#0d69ab", "#f2f3f2"], "wall": "#0d69ab",
		"sky": ["#4f9ad8", "#f0eee8"], "sea": true, "sea_side": 1, "shore": 26.0, "beach_colour": "#a9a7a0",
		"landmarks": ["clock_tower", "factory", "crane", "tanks"],
		"fillers": {"containers": 3, "pallets": 2, "factory": 1, "tanks": 1, "rocks": 1},
		"dock_lamps": true, "lamp_every": 28.0,
	},
	"harbour_breakwater": {
		"ground": "#8f8b82", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#7f7b76",
		"sky": ["#4a92d4", "#e8eef0"], "island": true, "beach_colour": "#8f8b82",
		"landmarks": ["lighthouse", "harbour_fort", "tanks", "crane"],
		"fillers": {"containers": 2, "pallets": 1, "tanks": 1, "rocks": 3},
		"dock_lamps": true, "lamp_every": 28.0,
	},
	"polar_plain": {
		"ground": "#eef3f7", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#0d69ab",
		"sky": ["#6f9ed4", "#e6f0f8"], "peaks": true, "floor": "snow",
		"landmarks": ["igloo", "igloo", "igloo", "radar", "snowy_peak"],
		"fillers": {"snowy_pine": 8, "igloo": 1, "penguins": 3, "snowman": 2, "iceberg": 2, "rocks": 2, "tent": 1},
		"filler_reach": 60.0, "filler_max": 520,
		"undergrowth": {"snowy_pine": 3, "rocks": 1, "penguins": 1}, "undergrowth_max": 260,
	},
	"polar_glacier": {
		"ground": "#e4ecf2", "curbs": ["#0d69ab", "#f2f2f2"], "wall": "#0d69ab",
		"sky": ["#6a9ad2", "#e2eef7"], "peaks": true, "floor": "snow",
		"landmarks": ["iceberg", "iceberg", "tent", "snowy_peak", "iceberg"],
		"fillers": {"iceberg": 5, "snowy_pine": 5, "rocks": 4, "tent": 1, "snowmobiles": 1, "snowman": 1},
		"filler_reach": 60.0, "filler_max": 520,
		"undergrowth": {"iceberg": 1, "snowy_pine": 2, "rocks": 2}, "undergrowth_max": 240,
	},
	"polar_fjord": {
		"ground": "#e8eef3", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#7f7b76",
		"sky": ["#5f94cf", "#e4eef6"], "peaks": true, "floor": "snow", "sea": true, "sea_side": 1, "shore": 40.0, "beach_colour": "#e8f3f9",
		"landmarks": ["lighthouse", "cabin", "boats", "snowy_peak", "cabin"],
		"fillers": {"snowy_pine": 7, "iceberg": 3, "cabin": 1, "penguins": 2, "rocks": 3, "snowman": 1},
		"filler_reach": 60.0, "filler_max": 520,
		"undergrowth": {"snowy_pine": 3, "rocks": 1, "penguins": 1}, "undergrowth_max": 240,
	},
	"polar_night": {
		"ground": "#d4dce8", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#0d69ab",
		"sky": ["#16224a", "#3a4a78"], "peaks": true, "floor": "snow", "aurora": true,
		"landmarks": ["igloo", "radar", "cabin", "igloo", "snowy_peak"],
		"fillers": {"snowy_pine": 8, "igloo": 1, "penguins": 2, "snowman": 2, "iceberg": 2, "rocks": 2, "cabin": 1},
		"filler_reach": 60.0, "filler_max": 520, "lamp_every": 30.0,
		"undergrowth": {"snowy_pine": 3, "rocks": 1, "penguins": 1}, "undergrowth_max": 260,
	},
	"fair_rides": {
		"ground": "#6a9c4c", "curbs": ["#d8261c", "#f2f2f2"], "wall": "#c4281c",
		"sky": ["#3f78cc", "#f6dfc4"], "supports": "lattice", "supports_colour": "#f2f3f2",
		"landmarks": ["ferris_wheel", "carousel", "big_top", "waltzer", "drop_tower"],
		"fillers": {"hoopla": 2, "coconut_shy": 2, "candyfloss_stall": 2, "tent": 2, "flag": 3, "neon_sign": 1, "billboard": 1, "fans": 2, "bush": 1, "broadleaf": 1},
		"filler_reach": 56.0, "filler_max": 460, "fair_lamps": true, "lamp_every": 20.0, "bulbs": true,
		"undergrowth": {"bush": 1}, "undergrowth_max": 120,
	},
	"fair_coaster": {
		"ground": "#7a8a5a", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#c4281c",
		"sky": ["#16224a", "#4a3f78"], "supports": "lattice", "supports_colour": "#d8261c",
		"landmarks": ["ferris_wheel", "coaster_station", "drop_tower", "big_top", "teacups"],
		"fillers": {"hoopla": 2, "coconut_shy": 1, "candyfloss_stall": 2, "tent": 1, "flag": 3, "neon_sign": 2, "billboard": 1, "fans": 2, "bush": 1},
		"filler_reach": 56.0, "filler_max": 460, "fair_lamps": true, "lamp_every": 20.0, "bulbs": true, "coaster": true,
		"undergrowth": {"bush": 1}, "undergrowth_max": 120,
	},
	"stadium_football": {
		"ground": "#3f9a3e", "curbs": ["#f2f3f2", "#0d69ab"], "wall": "#0d69ab",
		"sky": ["#4f86cc", "#e6eef4"], "stadium": "football", "seats": "#0d69ab",
		"landmarks": ["scoreboard", "camera_tower"],
		"fillers": {"flag": 2, "billboard": 2, "camera_tower": 1, "fans": 1},
		"filler_reach": 24.0, "filler_max": 40,
	},
	"stadium_speedway": {
		"ground": "#a3a49f", "floor": "concrete", "curbs": ["#f2cd37", "#1b2a34"], "wall": "#f2cd37",
		"sky": ["#5a8ccc", "#ece6da"], "stadium": "speedway", "seats": "#c4281c", "stand_front": "#f2f3f2",
		"landmarks": ["pit_building", "scoreboard", "camera_tower"],
		"fillers": {"tire_stack": 3, "marshal_post": 2, "flag": 2, "billboard": 1},
		"filler_reach": 24.0, "filler_max": 50,
	},
	"stadium_baseball": {
		"ground": "#4a9a40", "curbs": ["#c4281c", "#f2f3f2"], "wall": "#c4281c",
		"sky": ["#4f8ad0", "#eef0ea"], "stadium": "baseball", "seats": "#0d69ab", "stand_front": "#237841",
		"landmarks": ["scoreboard", "camera_tower"],
		"fillers": {"flag": 2, "billboard": 2, "fans": 1},
		"filler_reach": 24.0, "filler_max": 40,
	},
	"stadium_arena": {
		"indoor": true, "backdrop": "#141210", "floor": "dirt", "hall": "#4a4650", "lights": "#fff1d0",
		"ground": "#74553a", "curbs": ["#da8540", "#1b2a34"], "wall": "#da8540",
		"stadium": "arena", "seats": "#1b2a34", "stand_front": "#1b2a34", "jump_hay": true,
		"landmarks": ["scoreboard", "camera_tower"],
		"fillers": {"hay": 4, "tire_pile": 2, "flag": 2},
		"filler_reach": 24.0, "filler_max": 60,
	},
	"stadium_ice": {
		"indoor": true, "backdrop": "#0e141c", "floor": "ice", "hall": "#dfe6ee", "lights": "#eef6ff",
		"ground": "#bcd8e8", "curbs": ["#c4281c", "#f2f3f2"], "wall": "#0d69ab",
		"stadium": "ice", "seats": "#c4281c", "stand_front": "#f2f3f2",
		"landmarks": ["scoreboard"],
		"fillers": {"flag": 1, "billboard": 1, "barrier_stack": 2},
		"filler_reach": 24.0, "filler_max": 30,
	},
	"stadium_athletics": {
		"ground": "#4b9f4a", "curbs": ["#f2f3f2", "#c4281c"], "wall": "#c4281c",
		"sky": ["#5590d2", "#eaeef0"], "stadium": "athletics", "seats": "#da8540",
		"landmarks": ["podium", "scoreboard"],
		"fillers": {"flag": 3, "billboard": 1, "camera_tower": 1},
		"filler_reach": 24.0, "filler_max": 40,
	},
}

## More props each theme offers in the track editor's "This theme" tab. The
## scenery never places these by itself, so built courses look the same.
const THEME_EXTRAS := {
	"orchard": ["beehives", "well"], "trulli": ["well"], "kent_downs": ["sheep", "duck_pond"], "brittany": ["sheep", "well"],
	"alps_meadow": ["sheep", "beehives"], "golden_hills": ["sheep"],
	"farm_fields": ["sheep", "well", "duck_pond", "beehives"], "farm_corn": ["well", "beehives", "duck_pond"],
	"frost": ["snowman_family", "sled_dogs"], "alps_snow": ["snowman_family", "ski_hut"], "trondelag": ["ice_fishing_hut"],
	"phillip_island": ["penguin_colony", "seals"],
	"polar_plain": ["penguin_colony", "snowman_family", "sled_dogs", "polar_bear"],
	"polar_glacier": ["penguin_colony", "seals", "polar_bear"],
	"polar_fjord": ["seals", "ice_fishing_hut", "sled_dogs"],
	"polar_night": ["snowman_family", "sled_dogs", "ice_fishing_hut", "polar_bear"],
	"desert": ["camels", "oasis", "tumbleweed"], "park_desert": ["cactus_garden", "rusty_car"],
	"canyon_cactus": ["cactus_garden", "tumbleweed"], "canyon_ranch": ["rusty_car", "tumbleweed"],
	"canyon_mesa": ["tumbleweed", "rusty_car"], "canyon_mine": ["rusty_car"],
	"jungle_canopy": ["tree_house", "monkeys"], "jungle_falls": ["monkeys", "totem"],
	"jungle_temple": ["temple_stairs", "totem", "monkeys"], "jungle_swamp": ["tree_house"],
	"city_tokyo": ["bus_stop", "taxi_rank", "food_truck"], "city_dubai": ["fountain", "taxi_rank"],
	"city_london": ["bus_stop", "fountain", "taxi_rank"], "city_bangkok": ["food_truck", "bus_stop"],
	"gran_canaria": ["palm_hut", "surfboards", "deck_chairs", "ice_cream_van", "crabs"],
	"sardinia": ["deck_chairs", "crabs", "pier_end"], "malta": ["pier_end", "ice_cream_van"],
	"island": ["palm_hut", "surfboards", "crabs"], "harbour_breakwater": ["pier_end"],
	"sky": ["kites", "rock_ring"], "sky_falls": ["rock_ring"], "sky_isles": ["rock_ring", "kites"], "sky_balloons": ["kites"],
	"space": ["satellite_dish", "astronauts"], "moon_base": ["satellite_dish", "astronauts", "moon_flag"],
	"moon_leap": ["astronauts", "rock_ring", "moon_flag"], "moon_rim": ["satellite_dish", "rock_ring", "moon_flag"],
	"park_wonder": ["swing_ride", "hot_dog_stand", "balloon_seller"], "park_lake": ["hot_dog_stand", "balloon_seller"],
	"park_carolina": ["hot_dog_stand"], "fair_rides": ["swing_ride", "hot_dog_stand", "balloon_seller"], "fair_coaster": ["swing_ride", "balloon_seller"],
	"hall_red": ["scoreboard", "podium", "camera_tower"], "hall_green": ["scoreboard", "podium", "camera_tower"],
	"hall_blue": ["scoreboard", "podium", "camera_tower"], "hall_neon": ["scoreboard", "podium", "camera_tower"],
	"stadium_football": ["grandstand", "podium", "start_lights"], "stadium_speedway": ["grandstand", "start_lights", "podium"],
	"stadium_baseball": ["grandstand", "podium"], "stadium_arena": ["grandstand", "start_lights", "podium", "tire_stack"],
	"stadium_ice": ["grandstand", "podium", "camera_tower"], "stadium_athletics": ["grandstand", "start_lights", "camera_tower"],
}

var track: TrackPath
var theme: Dictionary
## Only the landmarks put down by hand, with no trackside things or trees,
## for the track editor.
var only_landmarks := false
## Places kept clear of scenery, as [middle, radius] (like the dirt inside a
## cut bend).
var keep_clear: Array = []
## Strips to keep clear too, like a railway: [from, to, half width] each.
var keep_off: Array = []

var _rng := RandomNumberGenerator.new()
var _kit := SceneryKit.new()
var _placed: Array = [] # [position, radius], and how far down it reaches for sky props in Props.DEPTH
## The sea, seen from above, as (x, z), or empty. `_out` is the way from the
## shore out to sea.
var _sea := Rect2()
var _out := Vector2.ZERO
## On an island, the shore seen from above, then the shore of each island
## painted out at sea (see island_shores()), which cells of the distance map
## are dry land a little inside them where things can stand, and how high the
## sea is.
var _shore := PackedVector2Array()
var _shores: Array[PackedVector2Array] = []
var _dry := PackedByteArray()
var _sea_level := 0.0
## Only the sea and beach, for the track editor.
var only_sea := false
## Where the water's too deep to drive, filled in as it builds.
var water := DeepWater.new()
## The painted ground it builds, less any squares out in an island's sea.
var paint := PaintedAreas.new()
## The hills on a hilly course, so painted ground can lie exactly on them.
var terrain: Terrain
var _origin := Vector2.ZERO
var _cols := 0
var _rows := 0
var _dist := PackedFloat32Array()
var _near := PackedVector2Array() # the nearest road point to each cell
var _road_clear := 10.0
## Indoors, the hall's floor seen from above, as (x, z). Outdoors it's empty.
var _hall := Rect2()
## How high the ground is at a spot (x, z), for hilly courses. It's flat
## unless the track builder says otherwise.
var ground: Callable = func(_x: float, _z: float) -> float: return 0.0
var _hash := {} # 16 m cell -> track sample indices
## Whether the theme has no ground, with everything floating on islands.
var _floating := false
## The last course whose grass patches were worked out, held weakly so it
## can go when the race does, and its map (see grass_patches()).
static var _patches_of: WeakRef
static var _patch_map: ImageTexture
## The last course island_shores() worked out, the paint it had then and its
## shores, as the scenery, the ground and the painted squares all ask.
static var _shores_of: WeakRef
static var _shores_paint := 0
static var _shores_were: Array[PackedVector2Array] = []
static var _patch_area := Color()


static func theme_named(id: String) -> Dictionary:
	return THEMES.get(id, THEMES["orchard"])


## How much of gravity karts and what they throw fall with off the ground on
## a course with this theme. The theme travels with the course, so every
## device in a race uses the same value.
static func gravity_of(id: String) -> float:
	return float(theme_named(id).get("gravity", 1.0))


func _init(path: TrackPath, theme_id: String) -> void:
	track = path
	theme = theme_named(theme_id)
	_floating = theme.get("void", false)
	_rng.seed = hash(track.name)


func _ready() -> void:
	_road_clear = track.width * 0.5 + TrackPath.KERB + RUNOFF
	_map_distances()
	_hash_track()
	var indoor: bool = theme.get("indoor", false)
	if indoor or theme.has("stadium"):
		_hall = _hall_floor()
	if theme.get("sea", false):
		_plan_sea()
		_sea_level = _side_sea_level()
		water.sea = _sea
		water.sea_level = _sea_level + 0.05
	if theme.get("island", false):
		_shores = island_shores(track)
		if not _shores.is_empty():
			_shore = _shores[0]
		_dry = inside_all(shrunk(_shores, ISLAND_BEACH * 0.5), _origin + Vector2.ONE * CELL * 0.5, _cols, _rows, CELL)
		_sea_level = island_level(track, _shores)
		water.set_island(_shores, _sea_level + 0.05)
	# Painted water and lava are deep water, at the level the hills give
	# each pool (see Terrain), and nothing else stands on painted ground.
	if not _floating:
		paint = paint_of(track)
	if paint.has_deep():
		var levels := terrain.paint_levels if terrain != null else paint.surface_levels(ground)
		for square: Vector2i in levels:
			water.paint_tops[square] = levels[square] + PAINT_LIFT
	water.paint = paint
	if not _dry.is_empty() and not paint.is_empty():
		for i in _dry.size():
			if _dry[i] == 1 and paint.covered(_vec3(_centre(i % _cols, i / _cols)), CELL * 0.5):
				_dry[i] = 0
	if not only_sea:
		_dress(indoor)
	# The sea's waves and boats have their own random numbers, so they sit
	# the same in the track editor's sea-only build as in the race.
	_rng.seed = hash(track.name + " sea")
	if _sea.size != Vector2.ZERO:
		_build_sea()
	if not _shore.is_empty():
		_build_island()
	_build_paint()
	_paint_lamps()
	_build_waters()
	# Only things near the road need to be solid. And nothing that ended up on
	# the road itself may be, or karts would pile into it (the walls keep
	# them off everything else).
	var road_edge := track.width * 0.5 + TrackPath.KERB
	_kit.solids = _kit.solids.filter(func(s): return _distance_at(s[0].origin) < SOLID_REACH and not _on_road(s[0].origin, road_edge))
	_kit.build(self).gravity = float(theme.get("gravity", 1.0))


## Everything but the sea: trackside, landmarks, fillers and the theme's
## far scenery.
func _dress(indoor: bool) -> void:
	if not only_landmarks:
		_trackside()
		if not _floating:
			_under_jumps()
	# Landmarks put down by hand go exactly where they were put, though a
	# spanning one beside the road may be turned or made smaller to keep off
	# it (see Props.fitted()). Without any, the theme places its own where
	# you'll see them.
	var clear := track.width * 0.5 + TrackPath.KERB + TrackBuilder.WALL_THICKNESS + Props.LANDMARK_GAP
	for placed in track.landmarks:
		var mark := Props.fitted(placed, track.points, clear)
		if mark.is_empty():
			continue
		var at: Array = mark.get("at", [0.0, 0.0])
		_add(str(mark.get("prop", "")), Vector3(float(at[0]), 0.0, float(at[1])), int(mark.get("facing", 0)), mark)
	if track.landmarks.is_empty() and not only_landmarks:
		var landmarks: Array = theme.get("landmarks", [])
		landmarks = landmarks.duplicate()
		landmarks.sort_custom(func(a, b): return Props.ROOM.get(a, 3.0) > Props.ROOM.get(b, 3.0))
		for lm in landmarks:
			_place_landmark(lm)
	if not only_landmarks:
		_fill()
		_undergrowth()
		if _floating:
			_sky_islands()
		if theme.has("stadium"):
			_build_stadium()
		elif indoor:
			_build_hall()
		if theme.get("peaks", false):
			_far_peaks()
		if theme.get("mesas", false):
			_far_mesas()
		if theme.get("karsts", false):
			_far_karsts()
		if theme.get("skyline", false):
			_far_skyline()


# How far the ground is from the road.

func _map_distances() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in track.points:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	_origin = lo - Vector2.ONE * REACH
	_cols = int((hi.x - lo.x + REACH * 2.0) / CELL) + 1
	_rows = int((hi.y - lo.y + REACH * 2.0) / CELL) + 1
	_dist.resize(_cols * _rows)
	_dist.fill(INF)
	_near.resize(_cols * _rows)
	# A split's branches count as road too, each as narrow as the road or less.
	var road := track.points.duplicate()
	if track.has_splits:
		for k in track.points.size():
			if track.split_sample(k):
				road.append(track.points[k] + track.rights[k] * track.branch_lefts[k].x)
				road.append(track.points[k] + track.rights[k] * track.branch_rights[k].x)
	for p in road:
		var flat := Vector2(p.x, p.z)
		var c := _cell_of(flat)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var cx := c.x + dx
				var cy := c.y + dy
				if cx < 0 or cy < 0 or cx >= _cols or cy >= _rows:
					continue
				var i := cy * _cols + cx
				var d := _centre(cx, cy).distance_to(flat)
				if d < _dist[i]:
					_dist[i] = d
					_near[i] = flat
	# Spread the nearest road point out across the map in two sweeps, one
	# forwards and one backwards (the usual trick for a distance map).
	for pass_back in [false, true]:
		var ys := range(_rows) if not pass_back else range(_rows - 1, -1, -1)
		var xs := range(_cols) if not pass_back else range(_cols - 1, -1, -1)
		var step := -1 if not pass_back else 1
		for y in ys:
			for x in xs:
				var i: int = y * _cols + x
				var here := _centre(x, y)
				for n in [Vector2i(x + step, y), Vector2i(x, y + step), Vector2i(x + step, y + step), Vector2i(x - step, y + step)]:
					if n.x < 0 or n.y < 0 or n.x >= _cols or n.y >= _rows:
						continue
					var j: int = n.y * _cols + n.x
					if _dist[j] == INF:
						continue
					var d: float = here.distance_to(_near[j])
					if d < _dist[i]:
						_dist[i] = d
						_near[i] = _near[j]


func _cell_of(flat: Vector2) -> Vector2i:
	return Vector2i(int((flat.x - _origin.x) / CELL), int((flat.y - _origin.y) / CELL))


func _centre(x: int, y: int) -> Vector2:
	return _origin + Vector2(x + 0.5, y + 0.5) * CELL


func _distance_at(at: Vector3) -> float:
	var c := _cell_of(Vector2(at.x, at.z))
	if c.x < 0 or c.y < 0 or c.x >= _cols or c.y >= _rows:
		return INF
	return _dist[c.y * _cols + c.x]


func _hash_track() -> void:
	for k in track.points.size():
		var p := track.points[k]
		var key := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
		if not _hash.has(key):
			_hash[key] = []
		_hash[key].append(k)


## Whether anything within `radius` of `at` is road that isn't within `skip`
## metres along the track of the sample `own` (so a tire stack can sit beside
## its own corner but not on the next bit of road over).
func _near_other_road(at: Vector3, radius: float, own: int, skip: float) -> bool:
	var key := Vector2i(floori(at.x / 16.0), floori(at.z / 16.0))
	var cells := 1 if not track.has_splits else 2
	for dx in range(-cells, cells + 1):
		for dy in range(-cells, cells + 1):
			for k in _hash.get(key + Vector2i(dx, dy), []):
				var along := absf(track.distances[k] - track.distances[own])
				along = minf(along, track.length - along)
				if along < skip:
					continue
				var p := track.points[k]
				# A split's branches reach further out than the road.
				var wider := radius if not track.has_splits else radius + track.outer_half(k) - track.width * 0.5
				if Vector2(p.x - at.x, p.z - at.z).length() < wider:
					return true
	return false


## _near_other_road() for the whole road, except that beside a split's
## island it goes by the branches' own edges, so things in the island can
## still be solid.
func _on_road(at: Vector3, radius: float) -> bool:
	if not track.has_splits:
		return _near_other_road(at, radius, 0, 0.0)
	var flat := Vector2(at.x, at.z)
	var key := Vector2i(floori(at.x / 16.0), floori(at.z / 16.0))
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			for k in _hash.get(key + Vector2i(dx, dy), []):
				var p := track.points[k]
				var lanes := track.lanes_of(k) if track.split_sample(k) else PackedVector2Array()
				if lanes.size() > 1:
					var across := (flat - Vector2(p.x, p.z)).dot(Vector2(track.rights[k].x, track.rights[k].z).normalized())
					if across > lanes[0].y and across < lanes[1].x:
						if track.lane_gap(k, flat) < radius - track.width * 0.5:
							return true
						continue
				var wider := radius + track.outer_half(k) - track.width * 0.5
				if Vector2(p.x - at.x, p.z - at.z).length() < wider:
					return true
	return false


func _free(at: Vector3, radius: float, runoff := RUNOFF) -> bool:
	if _distance_at(at) < _road_clear - RUNOFF + runoff + radius:
		return false
	for spot in _placed:
		if Vector2(spot[0].x - at.x, spot[0].z - at.z).length() < spot[1] + radius:
			return false
	for spot in keep_clear:
		if Vector2(spot[0].x - at.x, spot[0].z - at.z).length() < spot[1] + radius:
			return false
	return not _on_strip(at, radius) and not _painted(at, radius)


## Whether any painted ground is within `radius` of `at`.
func _painted(at: Vector3, radius: float) -> bool:
	if track.waters.covered(at, radius):
		return true
	if paint.is_empty():
		return false
	return paint.covered(at, radius) or (radius > PaintedAreas.CELL and paint.covered(at, radius * 0.5))


static func _vec3(flat: Vector2) -> Vector3:
	return Vector3(flat.x, 0.0, flat.y)


## How many small things (ones that come down whole) stand within `radius`
## of `at`, or -1 if it isn't clear ground: too near the road, under
## something big, on a railway, in the sea, outside the hall or up in the sky.
## Without `off_road` it can be right by the road.
func clutter_at(at: Vector3, radius: float, off_road := true) -> int:
	if _floating or (off_road and _distance_at(at) < _road_clear + radius) or _on_strip(at, radius) or not _inside_hall(at, radius) or _painted(at, radius):
		return -1
	for spot in keep_clear:
		if Vector2(spot[0].x - at.x, spot[0].z - at.z).length() < spot[1] + radius:
			return -1
	var small := 0
	for spot in _placed:
		if Vector2(spot[0].x - at.x, spot[0].z - at.z).length() < spot[1] + radius:
			if spot[1] > SMALL:
				return -1
			small += 1
	return small


## Whether anything within `radius` of `at` is on one of the strips in
## `keep_off`.
func _on_strip(at: Vector3, radius: float) -> bool:
	for strip in keep_off:
		var a := Vector2(strip[0].x, strip[0].z)
		var b := Vector2(strip[1].x, strip[1].z)
		var p := Vector2(at.x, at.z)
		var t := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), 0.001), 0.0, 1.0)
		if p.distance_to(a.lerp(b, t)) < strip[2] + radius:
			return true
	return false


## Which quarter turn faces from `at` toward the road.
func _facing_road(at: Vector3) -> int:
	var c := _cell_of(Vector2(at.x, at.z))
	var i := clampi(c.y, 0, _rows - 1) * _cols + clampi(c.x, 0, _cols - 1)
	var to := _near[i] - Vector2(at.x, at.z)
	return _facing_for(Vector3(to.x, 0.0, to.y))


## The quarter turn whose front (+Z at facing 0) points most along `dir`.
static func _facing_for(dir: Vector3) -> int:
	if absf(dir.x) > absf(dir.z):
		return 1 if dir.x > 0.0 else 3
	return 0 if dir.z > 0.0 else 2


## The spot moved up or down onto the ground.
func _grounded(at: Vector3) -> Vector3:
	return Vector3(at.x, ground.call(at.x, at.z), at.z)


## A prop's spot on the ground. One wider than BIG_ON_SLOPES sits at the lowest
## of its middle and four corners, so nothing hangs out over a slope. Lakes,
## ponds and lava pools stay at their middle, so the ground doesn't come up
## through their water.
func _grounded_prop(prop: String, at: Vector3) -> Vector3:
	var room: float = Props.ROOM.get(prop, 3.0)
	if room <= BIG_ON_SLOPES or prop in ["lake", "pond", "lava_pool"]:
		return _grounded(at)
	var corner := room * 0.7
	var low: float = ground.call(at.x, at.z)
	for dx in [-corner, corner]:
		for dz in [-corner, corner]:
			low = minf(low, ground.call(at.x + dx, at.z + dz))
	return Vector3(at.x, low, at.z)


## `island` is for fillers put in a split's island, which stand on its deck
## when it's raised, like props put down by hand.
func _add(prop: String, at: Vector3, facing := -1, mark := {}, island := false) -> void:
	# A boat put down by hand on water floats on it.
	var afloat := Props.afloat_height(mark, track.waters, water) if not mark.is_empty() else NAN
	# One put in a raised split's island stands on its deck.
	var deck := track.island_deck(Vector2(at.x, at.z)) if island or not mark.is_empty() else NAN
	if not is_nan(deck):
		at = Vector3(at.x, deck, at.z)
	elif is_nan(afloat):
		at = _grounded_prop(prop, at)
	else:
		at = Vector3(at.x, afloat, at.z)
	var f := facing if facing >= 0 else _facing_road(at)
	var stack := prop == "tire_stack" or prop == "barrier_stack"
	if stack:
		_kit.begin("tires", false, true)
	elif not UNBREAKABLE.has(prop):
		_kit.begin(prop, Props.ROOM.get(prop, 3.0) <= SMALL)
	var had := _kit.boxes.size()
	_kit.ground = ground if is_nan(deck) else Callable()
	if prop == "lamp_post":
		lamps.append(Props.lamp_post(_kit, at, f))
	elif mark.has("angle") or mark.has("scale"):
		Props.add_mark(_kit, mark, at, _rng)
	else:
		Props.add(_kit, prop, at, _rng, f)
	_kit.done()
	_kit.ground = ground
	# A lake or pond's water tiles are deep water.
	if prop == "lake" or prop == "pond":
		for k in range(had, _kit.boxes.size()):
			var box: Array = _kit.boxes[k]
			if box[2] == SceneryKit.WATER:
				var shape: Transform3D = box[0]
				var size := shape.basis.get_scale()
				water.add_pool(shape.origin, Vector2(size.x, size.z), shape.origin.y + size.y * 0.5)
	var room: float = Props.room_of(mark) if not mark.is_empty() else Props.ROOM.get(prop, 3.0)
	if Props.DEPTH.has(prop):
		_placed.append([at, room, Props.DEPTH[prop]])
	else:
		_placed.append([at, room])


# Along the road.

func _trackside() -> void:
	_split_noses()
	_island_props()
	# Up in the sky there's nothing to cut across on, so no tire stacks.
	if not _floating:
		_tire_lines()
	if theme.get("indoor", false):
		_barrier_lines()
	else:
		_lamp_posts()
	var edge := track.width * 0.5 + TrackPath.KERB + RUNOFF
	_start_area(edge)
	var straight_run := 0.0
	var board_side := 1.0
	var boards := [Color(theme.curbs[0]), Props.BLUE, Props.YELLOW, Props.GREEN, Props.WHITE]
	var corners := 0
	for k in track.points.size():
		var p := track.points[k]
		var d := track.distances[k]
		var ahead := track.forwards[(k + 4) % track.points.size()]
		var behind := track.forwards[(k - 4 + track.points.size()) % track.points.size()]
		# How much the road turns over 8 m, positive turning left. Over 0.2 is
		# a proper corner (tighter than about 40 m), not a gentle slant.
		var turn := behind.cross(ahead).y
		# Nothing for marshals and billboards to stand on up in the sky.
		var flat_ground := p.y < 0.6 and track.ups[k].y > 0.95 and track.solids[k] and not track.stickies[k] and not _floating
		if absf(turn) > 0.2 and flat_ground:
			straight_run = 0.0
			# The outside of a left turn is on the right, and the other way
			# around.
			var outside := signf(turn)
			if int(d) % 97 == 0:
					corners += 1
					var post := p + track.rights[k] * outside * (edge + 4.0)
					post = _grounded(post)
					if _free(post, 1.5) and not _near_other_road(post, edge + 3.0, k, 25.0):
						_kit.begin("marshal_post", true)
						Props.marshal_post(_kit, post, _facing_for(p - post))
						_kit.done()
						# Every other corner has a few fans watching too.
						var fans_at := _grounded(p + track.rights[k] * outside * (edge + 9.0))
						if corners % 2 == 0 and _free(fans_at, 3.5) and not _near_other_road(fans_at, edge + 7.0, k, 25.0):
							Props.fan_line(_kit, fans_at, _facing_for(p - fans_at), _rng)
							_placed.append([fans_at, 3.5])
						_placed.append([post, 1.5])
		elif flat_ground:
			straight_run += 1.0
			if straight_run > 30.0 and int(straight_run) % 40 == 0:
				var spot := p + track.rights[k] * board_side * (edge + 3.5)
				spot = _grounded(spot)
				if _free(spot, 3.2) and not _near_other_road(spot, edge + 3.0, k, 25.0):
					_kit.begin("billboard", true)
					Props.billboard(_kit, spot, _facing_for(p - spot), boards[_rng.randi() % boards.size()])
					_kit.done()
					_placed.append([spot, 3.2])
				board_side = -board_side


## A few tire stacks on the nose of each split's island, where the branches
## part and where they meet again.
func _split_noses() -> void:
	if not track.has_splits:
		return
	var colours := [Color(theme.curbs[0]), Props.WHITE]
	var count := track.points.size()
	for k in count:
		var next := (k + 1) % count
		if not (track.split_sample(k) or track.split_sample(next)):
			continue
		var here := track.lanes_of(k).size()
		var there := track.lanes_of(next).size()
		if here == there:
			continue
		# Into the island from its tip, where it's wide enough for a stack.
		var inward := 1.0 if there > here else -1.0
		var spot := float(track.distances[next if there > here else k])
		var placed := 0
		var ahead := 0.0
		while placed < 3 and ahead < 30.0:
			var d := spot + inward * ahead
			var lanes := track.lanes_at(d)
			ahead += 0.4
			if lanes.size() < 2:
				continue
			var middle := (lanes[0].y + lanes[1].x) * 0.5
			if lanes[1].x - lanes[0].y < 1.6 + 0.8 * placed:
				continue
			var at := track.point_at(d) + track.right_at(d) * middle
			_kit.begin("tires", false, true)
			Props.barrier_stack(_kit, _grounded(at), colours[placed % 2])
			_kit.done()
			_placed.append([at, 1.0])
			placed += 1
			ahead += 0.6


## A few of the theme's smaller fillers down the middle of each big split
## island, like the wide split's.
func _island_props() -> void:
	if not track.has_splits:
		return
	# Small fillers, as often as the theme has them, without fences.
	var choices: Array = []
	var fillers: Dictionary = theme.get("fillers", {})
	for prop: String in fillers:
		if Props.ROOM.get(prop, 3.0) <= 2.8 and prop != "fence":
			for n in int(fillers[prop]):
				choices.append(prop)
	if choices.is_empty():
		choices = ["bush"]
	var next := -INF
	var flip := 1.0
	for k in track.points.size():
		var d := track.distances[k]
		var lanes := track.lanes_of(k)
		if lanes.size() < 2 or lanes[1].x - lanes[0].y < ISLAND_PROPS or d < next:
			continue
		var gap := lanes[1].x - lanes[0].y
		var middle := (lanes[0].y + lanes[1].x) * 0.5 + flip * gap * 0.15
		var at := track.points[k] + track.rights[k] * middle
		next = d + 18.0
		flip = -flip
		# The island's own middle is on the middle line, so only what's
		# already been put down counts.
		var clear := not _painted(at, 2.0)
		for spot in _placed:
			clear = clear and Vector2(spot[0].x - at.x, spot[0].z - at.z).length() >= spot[1] + 3.0
		if clear:
			_add(choices[_rng.randi() % choices.size()], at, -1, {}, true)


## Lamp posts along the road, just past the runoff, taking turns on each side,
## on the flat away from other road (so never under a bridge). Where each
## lamp is goes in `lamps`, so the road can be lit around it at night (see
## CourseLamps).
func _lamp_posts() -> void:
	var edge := track.width * 0.5 + TrackPath.KERB + RUNOFF + 1.5
	var side := 1.0
	var next := 0.0
	for k in track.points.size():
		var d := track.distances[k]
		if d < next:
			continue
		var p := track.points[k]
		# On the ground (hills and all), not up on a bridge or a jump.
		var on_ground: bool = p.y - ground.call(p.x, p.z) < 0.6 and track.ups[k].y > 0.95 and track.solids[k] and not track.stickies[k]
		if not on_ground:
			continue
		var post := _grounded(p + track.rights[k] * side * edge)
		if _free(post, 1.0) and not _near_other_road(post, edge - 1.0, k, 30.0):
			_kit.begin("lamp_post", true)
			var face := _facing_for(p - post)
			if theme.get("lantern_posts", false):
				lamps.append(Props.lantern_post(_kit, post, face))
			elif theme.get("fair_lamps", false):
				lamps.append(Props.fair_lamp(_kit, post, face))
			elif theme.get("dock_lamps", false):
				lamps.append(Props.dock_lamp(_kit, post, face))
			else:
				lamps.append(Props.lamp_post(_kit, post, face))
			_kit.done()
			_pad(post, 3.5)
			_placed.append([post, 1.0])
			next = d + theme.get("lamp_every", LAMP_EVERY)
			side = -side


## Lines of soft tire stacks halfway across the grass wherever two stretches of
## road at the same level run close together, so nobody cuts across from one to
## the other.
##
## Every few metres it looks straight out to each side for other road well away
## from this bit of the lap. Each gap is only done from the stretch that comes
## first around the lap, so it's not lined twice.
func _tire_lines() -> void:
	var edge := track.width * 0.5 + TrackPath.KERB
	var count := track.points.size()
	var colours := [Color(theme.curbs[0]), Props.WHITE]
	for side in [-1.0, 1.0]:
		# The spot between the roads at each step, or INF where there's none.
		var spots: Array[Vector3] = []
		var next := 0.0
		for k in count:
			if track.distances[k] < next:
				continue
			next = track.distances[k] + BARRIER_STEP
			spots.append(_between(k, side, edge))
		var stacks := 0
		for n in spots.size():
			var a := spots[n]
			var b := spots[(n + 1) % spots.size()]
			if a == Vector3.INF or b == Vector3.INF or a.distance_to(b) > BARRIER_STEP * 2.0:
				continue
			var steps := maxi(1, int(a.distance_to(b) / STACK_EVERY))
			for i in steps:
				var at := a.lerp(b, float(i) / steps)
				if (not keep_off.is_empty() and _on_strip(at, 1.0)) or _painted(at, 1.0):
					continue
				_kit.begin("tires", false, true)
				Props.barrier_stack(_kit, at, colours[(stacks / 3) % 2])
				_kit.done()
				stacks += 1
			if not _painted(a, 1.0):
				_placed.append([a, 2.0])


## Indoors, a low soft barrier runs along both sides of the road a little way
## past the curbs, the way an indoor kart track is lined all the way round.
## It leaves gaps where other road comes close, and on raised road, which has
## its own walls.
func _barrier_lines() -> void:
	var out := track.width * 0.5 + TrackPath.KERB + INDOOR_RUNOFF
	var colours := [Color(theme.curbs[0]), Color(theme.curbs[1])]
	var count := track.points.size()
	for side in [-1.0, 1.0]:
		var last := Vector3.INF
		var next := 0.0
		var pieces := 0
		for n in count + 1:
			var k := n % count
			if n < count and track.distances[k] < next:
				continue
			next = track.distances[k] + BARRIER_STEP * 0.75
			var p := track.points[k]
			var spot := Vector3.INF
			if track.solids[k] and not track.stickies[k] and p.y < TrackBuilder.RAISED and track.ups[k].y > 0.95:
				# On a split it goes outside that side's branch.
				var reach := out
				if track.split_sample(k):
					var branch: Vector2 = track.branch_lefts[k] if side < 0.0 else track.branch_rights[k]
					reach = maxf(out, branch.x * side + branch.y * 0.5 + TrackPath.KERB + INDOOR_RUNOFF)
				spot = _grounded(p + track.rights[k] * side * reach)
				if _near_other_road(spot, out - 0.5, k, 30.0):
					spot = Vector3.INF
			if spot != Vector3.INF and last != Vector3.INF and last.distance_to(spot) < BARRIER_STEP * 2.0:
				var along := spot - last
				var basis := Basis.looking_at(Vector3(along.x, 0.0, along.z).normalized(), Vector3.UP)
				var size := Vector3(0.6, 0.9, along.length() + 0.3)
				var centre := (last + spot) * 0.5 + Vector3.UP * size.y * 0.5
				_kit.turned_box(centre, size, basis, colours[(pieces / 2) % 2], SceneryKit.SMOOTH)
				_kit.soft_box(Transform3D(basis, centre), size)
				pieces += 1
			last = spot


## The hall's floor: the course from above with room all round it. A
## stadium's stands go round the same.
func _hall_floor() -> Rect2:
	return hall_floor(track)


static func hall_floor(path: TrackPath) -> Rect2:
	var box := Rect2(Vector2(path.points[0].x, path.points[0].z), Vector2.ZERO)
	for p in path.points:
		box = box.expand(Vector2(p.x, p.z))
	return box.grow(HALL_MARGIN)


## Whether something `room` across fits inside the hall. Outdoors there's no
## hall and everything fits.
func _inside_hall(at: Vector3, room: float) -> bool:
	if _sea.size != Vector2.ZERO and _sea.grow(BEACH * 0.5 + room).has_point(Vector2(at.x, at.z)):
		return false
	if not _dry.is_empty():
		for spot in [Vector2(at.x, at.z), Vector2(at.x + room, at.z), Vector2(at.x - room, at.z), Vector2(at.x, at.z + room), Vector2(at.x, at.z - room)]:
			var c := _cell_of(spot)
			if c.x < 0 or c.y < 0 or c.x >= _cols or c.y >= _rows or _dry[c.y * _cols + c.x] == 0:
				return false
	return _hall.size == Vector2.ZERO or _hall.grow(-room - 2.0).has_point(Vector2(at.x, at.z))


# By the sea.

## Which side the sea's on, picked from the course's name so it stays put,
## and where the shore is.
func _plan_sea() -> void:
	var side := sea_side(track)
	_sea = side[0]
	_out = side[1]


## The sea along one side of a course, as [the sea seen from above as (x, z),
## the way from the shore out to sea].
static func sea_side(path: TrackPath) -> Array:
	var low := Vector2(INF, INF)
	var high := -Vector2(INF, INF)
	for p in path.points:
		low = low.min(Vector2(p.x, p.z))
		high = high.max(Vector2(p.x, p.z))
	var look := theme_named(path.theme)
	var side: int = look.get("sea_side", absi(hash(path.name + " sea")) % 4)
	var gap: float = look.get("shore", SHORE_GAP)
	var wide := SEA_OUT * 2.0 + (high - low).length()
	var middle := (low + high) * 0.5
	match side:
		0:
			return [Rect2(Vector2(middle.x - wide * 0.5, high.y + gap), Vector2(wide, SEA_OUT)), Vector2(0, 1)]
		1:
			return [Rect2(Vector2(middle.x - wide * 0.5, low.y - gap - SEA_OUT), Vector2(wide, SEA_OUT)), Vector2(0, -1)]
		2:
			return [Rect2(Vector2(high.x + gap, middle.y - wide * 0.5), Vector2(SEA_OUT, wide)), Vector2(1, 0)]
		_:
			return [Rect2(Vector2(low.x - gap - SEA_OUT, middle.y - wide * 0.5), Vector2(SEA_OUT, wide)), Vector2(-1, 0)]


## How far a spot (x, z) is inland from the shore of a sea_side(), in metres.
## It's below 0 out at sea.
static func inland_of(spot: Vector2, side: Array) -> float:
	var sea: Rect2 = side[0]
	var out: Vector2 = side[1]
	var shore := sea.position if out.x + out.y > 0.0 else sea.end
	return (shore - spot).dot(out)


## How high the sea beside a hilly course is: as low as the hills get along
## its shore past the course, so it never floods the land.
static func sea_level(path: TrackPath, side: Array) -> float:
	if not path.has_relief():
		return 0.0
	var sea: Rect2 = side[0]
	var out: Vector2 = side[1]
	var along := Vector2(out.y, out.x).abs()
	var shore := sea.position if out.x + out.y > 0.0 else sea.end
	var low := INF
	var high := -INF
	for p in path.points:
		var a := Vector2(p.x, p.z).dot(along)
		low = minf(low, a)
		high = maxf(high, a)
	var reach := REACH + 45.0
	var level := INF
	var a := low - reach
	while a <= high + reach:
		var spot := shore * out.abs() + along * a
		level = minf(level, path.ground_height(spot.x, spot.y))
		a += 8.0
	return level


## How high the sea along one side is drawn. On a hilly course that's as high
## as the ground gets near the shore, so no hill pokes up through it.
func _side_sea_level() -> float:
	var level := 0.0
	var shore_mid := _sea.get_center() - _out * _sea.size.dot(_out.abs()) * 0.5
	var along := Vector2(_out.y, _out.x).abs()
	for k in range(-20, 21):
		for d in [0.0, 20.0, 40.0]:
			var spot: Vector2 = shore_mid + along * k * 20.0 + _out * d
			level = maxf(level, ground.call(spot.x, spot.y))
	return level


## The sea and its beach, a pier out into it, waves breaking on the sand,
## and boats out on the water.
func _build_sea() -> void:
	var level := _sea_level
	var shore_mid := _sea.get_center() - _out * _sea.size.dot(_out.abs()) * 0.5
	var along := Vector2(_out.y, _out.x).abs()
	var centre := _sea.get_center()
	var sea_size := Vector3(_sea.size.x, 0.2, _sea.size.y)
	_kit.box(Vector3(centre.x, level - 0.05, centre.y), sea_size, Color("#1e6fb5"), SceneryKit.WATER, false)
	# The beach, a band of sand along the shore on the land side.
	var beach := _sea.grow_individual(
		BEACH if _out.x > 0.0 else 0.0, BEACH if _out.y > 0.0 else 0.0,
		BEACH if _out.x < 0.0 else 0.0, BEACH if _out.y < 0.0 else 0.0)
	var beach_centre := beach.get_center()
	var sand := Color(theme.get("beach_colour", Props.TAN.to_html()))
	_kit.box(Vector3(beach_centre.x, level - 0.08, beach_centre.y), Vector3(beach.size.x, 0.2, beach.size.y), sand, SceneryKit.SMOOTH, false)
	# Waves breaking just off the sand.
	for k in range(-24, 25):
		var spot: Vector2 = shore_mid + along * (k * 18.0 + _rng.randf_range(-5.0, 5.0)) + _out * _rng.randf_range(2.0, 9.0)
		var size := Vector3(along.x, 0.0, along.y) * _rng.randf_range(5.0, 11.0) + Vector3(_out.x, 0.0, _out.y).abs() * 0.5 + Vector3.UP * 0.12
		_kit.box(Vector3(spot.x, level + 0.08, spot.y), size, Props.WHITE, SceneryKit.SMOOTH, false)
	# A pier straight out from the middle of the shore.
	var pier_from := shore_mid - _out * 6.0
	for k in 12:
		var spot: Vector2 = pier_from + _out * (k * 4.0 + 2.0)
		var deck := Vector3(along.x, 0.0, along.y) * 4.0 + Vector3(_out.x, 0.0, _out.y).abs() * 4.1 + Vector3.UP * 0.3
		_kit.box(Vector3(spot.x, level + 1.2, spot.y), deck, Props.BROWN, SceneryKit.SMOOTH, false)
		for side in [-1.8, 1.8]:
			var post: Vector2 = spot + along * side
			_kit.box(Vector3(post.x, level - 1.0, post.y), Vector3(0.3, 2.2, 0.3), Props.DARK_TAN, SceneryKit.BRICK, false)
	var end := pier_from + _out * 50.0
	_kit.box(Vector3(end.x, level + 1.35, end.y), Vector3(3.0, 2.4, 3.0), Props.WHITE, SceneryKit.BRICK, false)
	_kit.box(Vector3(end.x, level + 3.75, end.y), Vector3(3.4, 0.3, 3.4), Props.RED, SceneryKit.SMOOTH, false)
	# Boats out on the water.
	for k in 7:
		var spot: Vector2 = shore_mid + along * _rng.randf_range(-260.0, 260.0) + _out * _rng.randf_range(40.0, 300.0)
		_boat(Vector3(spot.x, level, spot.y), _rng.randf() * TAU)


## A little boat: a hull, a deck and, for most, a mast and sail.
func _boat(at: Vector3, heading: float) -> void:
	Props.boat(_kit, at, heading, _rng)


# On an island.

## The island's shore seen from above, as (x, z): the road grown out by
## ISLAND_SHORE past its kerbs and the landmarks put down by hand by their
## room and the beach, with the bays filled in. Empty if there's no road.
static func island_shore(path: TrackPath) -> PackedVector2Array:
	var line := PackedVector2Array()
	# On a split the road's outer edges are further out, so each side gets
	# its own line, the middle one moved out to where its edge is.
	var lefts := PackedVector2Array()
	var rights := PackedVector2Array()
	# Road going up a loop or a wall ride is left out, since doubling back
	# over itself confuses Clipper, and the road either side covers it.
	var step := maxi(1, path.points.size() / 400)
	for k in range(0, path.points.size(), step):
		if path.ups[k].y > 0.7:
			var p := Vector2(path.points[k].x, path.points[k].z)
			line.append(p)
			if path.has_splits:
				var lanes := path.lanes_of(k)
				var right := Vector2(path.rights[k].x, path.rights[k].z)
				lefts.append(p + right * (lanes[0].x + path.width * 0.5))
				rights.append(p + right * (lanes[lanes.size() - 1].y - path.width * 0.5))
	if line.size() < 2:
		return PackedVector2Array()
	if path.closes:
		line.append(line[0])
		if path.has_splits:
			lefts.append(lefts[0])
			rights.append(rights[0])
	var reach := path.width * 0.5 + TrackPath.KERB + ISLAND_SHORE
	var shore := largest(Geometry2D.offset_polyline(line, reach, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
	for edge in [lefts, rights]:
		if edge.size() >= 2:
			shore = largest(Geometry2D.merge_polygons(shore, largest(Geometry2D.offset_polyline(edge, reach, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))))
	# Each landmark joins on by a spit of land to the nearest road.
	for mark in path.landmarks:
		var at_list: Array = mark.get("at", [0.0, 0.0])
		var at := Vector2(float(at_list[0]), float(at_list[1]))
		var room: float = Props.ROOM.get(str(mark.get("prop", "")), 3.0) + RUNOFF + ISLAND_BEACH
		var nearest := line[0]
		for p in line:
			if p.distance_squared_to(at) < nearest.distance_squared_to(at):
				nearest = p
		var spit := largest(Geometry2D.offset_polyline(PackedVector2Array([nearest, at]), room, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
		shore = largest(Geometry2D.merge_polygons(shore, spit))
	shore = largest(Geometry2D.offset_polygon(shore, ISLAND_FILL, Geometry2D.JOIN_ROUND))
	return largest(Geometry2D.offset_polygon(shore, -ISLAND_FILL, Geometry2D.JOIN_ROUND))


## Every shore of an island course: island_shore() first, with any painted
## land that reaches past it joined on, then each island of painted land out
## at sea. Just island_shore() if no painted land reaches past it, and empty
## if there's no road.
static func island_shores(path: TrackPath) -> Array[PackedVector2Array]:
	var paint := path.all_paint()
	var painted := hash([paint.to_dict(), paint.grid_to_world])
	if _shores_of != null and _shores_of.get_ref() == path and _shores_paint == painted:
		return _shores_were.duplicate()
	var shores := _work_out_shores(path)
	_shores_of = weakref(path)
	_shores_paint = painted
	_shores_were = shores.duplicate()
	return shores


static func _work_out_shores(path: TrackPath) -> Array[PackedVector2Array]:
	var shores: Array[PackedVector2Array] = []
	var main := island_shore(path)
	if main.is_empty():
		return shores
	var apart: Array[PackedVector2Array] = []
	var joined := false
	for patch in _land_patches(path):
		# Painted land well inside the shore changes nothing.
		if Geometry2D.clip_polygons(patch, main).is_empty():
			continue
		apart.append(patch)
	# Join on each patch that touches the shore, until none do. Filling in
	# the shore's new bays can bring it up to another patch.
	var more := true
	while more:
		more = false
		for k in range(apart.size() - 1, -1, -1):
			if not Geometry2D.intersect_polygons(apart[k], main).is_empty():
				main = largest(Geometry2D.merge_polygons(main, apart[k]))
				apart.remove_at(k)
				joined = true
				more = true
		if more:
			main = largest(Geometry2D.offset_polygon(main, COAST_FILL, Geometry2D.JOIN_ROUND))
			main = largest(Geometry2D.offset_polygon(main, -COAST_FILL, Geometry2D.JOIN_ROUND))
	shores.append(main)
	shores.append_array(apart)
	return shores


## The outlines of a course's painted land (see LAND_PAINT), each grown out
## by COAST, rounded and wobbled into a natural looking coast. Only squares
## the ground under the course reaches far enough past count, as there's no
## ground further out. In the order of their first square, row by row.
static func _land_patches(path: TrackPath) -> Array[PackedVector2Array]:
	var patches: Array[PackedVector2Array] = []
	var paint := path.all_paint()
	if paint.is_empty() or path.points.is_empty():
		return patches
	var ground := Rect2(Vector2(path.points[0].x, path.points[0].z), Vector2.ZERO)
	for p in path.points:
		ground = ground.expand(Vector2(p.x, p.z))
	ground = ground.grow(REACH + 45.0 - COAST - COAST_WOBBLE)
	var ground_outline := PackedVector2Array([ground.position, Vector2(ground.end.x, ground.position.y), ground.end, Vector2(ground.position.x, ground.end.y)])
	var mirrored := paint.grid_to_world.determinant() < 0.0
	# Each row of land squares as one box, grown round, then joined up.
	for run: Array in paint.to_dict().runs:
		if not run[3] in LAND_PAINT:
			continue
		var low := Vector2(run[1], run[0]) * PaintedAreas.CELL
		var box := Rect2(low, Vector2(run[2], 1) * PaintedAreas.CELL)
		if not mirrored:
			box = box.intersection(ground)
		if box.size.x <= 0.0 or box.size.y <= 0.0:
			continue
		var corners := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
		if mirrored:
			corners = largest(Geometry2D.intersect_polygons(paint.grid_to_world * corners, ground_outline))
			if corners.is_empty():
				continue
		var piece := largest(Geometry2D.offset_polygon(corners, COAST, Geometry2D.JOIN_ROUND))
		for k in range(patches.size() - 1, -1, -1):
			if not Geometry2D.intersect_polygons(patches[k], piece).is_empty():
				piece = largest(Geometry2D.merge_polygons(patches[k], piece))
				patches.remove_at(k)
		patches.append(piece)
	for k in patches.size():
		var patch := largest(Geometry2D.offset_polygon(patches[k], COAST_FILL, Geometry2D.JOIN_ROUND))
		patch = largest(Geometry2D.offset_polygon(patch, -COAST_FILL, Geometry2D.JOIN_ROUND))
		patches[k] = _wobbled(patch)
	# The wobble can push two close patches into each other, so join those
	# again, into the earlier one, as inside tests count an overlap as sea.
	var more := true
	while more:
		more = false
		for i in patches.size():
			for k in range(patches.size() - 1, i, -1):
				if not Geometry2D.intersect_polygons(patches[i], patches[k]).is_empty():
					patches[i] = largest(Geometry2D.merge_polygons(patches[i], patches[k]))
					patches.remove_at(k)
					more = true
	return patches


## A coast with points every few metres, each moved in or out by up to
## COAST_WOBBLE in smooth waves that go by where it is, so the same coast
## always wobbles the same way.
static func _wobbled(coast: PackedVector2Array) -> PackedVector2Array:
	if coast.size() < 3:
		return coast
	var even := PackedVector2Array()
	for i in coast.size():
		var a := coast[i]
		var b := coast[(i + 1) % coast.size()]
		var steps := maxi(1, ceili(a.distance_to(b) / 4.0))
		for n in steps:
			even.append(a.lerp(b, float(n) / steps))
	var outward := signf(_area(even))
	var moved := PackedVector2Array()
	moved.resize(even.size())
	for i in even.size():
		var p := even[i]
		var along := (even[(i + 1) % even.size()] - even[i - 1]).normalized()
		var out := Vector2(along.y, -along.x) * outward
		var wave := 0.6 * sin(p.x * 0.09 + 1.3 * sin(p.y * 0.05)) + 0.4 * sin(p.y * 0.13 - 0.7 * sin(p.x * 0.07) + 1.1)
		moved[i] = p + out * wave * COAST_WOBBLE
	# Clipper tidies up any corner the wobble folded over.
	return largest(Geometry2D.merge_polygons(moved, PackedVector2Array()))


## Each of some outlines grown in by `by`, the biggest piece of each, leaving
## out any that vanish.
static func shrunk(shores: Array[PackedVector2Array], by: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for shore in shores:
		var inner := largest(Geometry2D.offset_polygon(shore, -by))
		if not inner.is_empty():
			out.append(inner)
	return out


## Which points of a grid are inside any of some outlines that don't
## overlap (see inside_grid()).
static func inside_all(polygons: Array[PackedVector2Array], origin: Vector2, cols: int, rows: int, cell: float) -> PackedByteArray:
	return inside_grid(polygons, origin, cols, rows, cell)


## Gives an island's ground its patches of grass (see "grass" in THEMES):
## none on the sand by the shore, then more and more of them further in.
## Which spots are how far in is a small map, worked out once per course.
static func grass_patches(material: ShaderMaterial, path: TrackPath) -> void:
	var theme := theme_named(path.theme)
	if not theme.has("grass") or not theme.get("island", false):
		return
	if _patches_of == null or _patches_of.get_ref() != path:
		_patches_of = weakref(path)
		_patch_map = null
		var shores := island_shores(path)
		if shores.is_empty():
			return
		var box := Rect2(shores[0][0], Vector2.ZERO)
		for shore in shores:
			for p in shore:
				box = box.expand(p)
		box = box.grow(PATCH_CELL)
		var cols := int(box.size.x / PATCH_CELL) + 1
		var rows := int(box.size.y / PATCH_CELL) + 1
		var amount := PackedFloat32Array()
		amount.resize(cols * rows)
		amount.fill(0.0)
		for j in PATCH_RINGS:
			var ring := shrunk(shores, ISLAND_BEACH + 4.0 + j * PATCH_CELL)
			if ring.is_empty():
				break
			var inside := inside_all(ring, box.position, cols, rows, PATCH_CELL)
			for i in inside.size():
				amount[i] += inside[i] / float(PATCH_RINGS)
		var image := Image.create_empty(cols, rows, false, Image.FORMAT_L8)
		for z in rows:
			for x in cols:
				image.set_pixel(x, z, Color(amount[z * cols + x], 0.0, 0.0))
		_patch_map = ImageTexture.create_from_image(image)
		# Texel centres sit on the grid's points.
		var corner := box.position - Vector2.ONE * PATCH_CELL * 0.5
		_patch_area = Color(corner.x, corner.y, 1.0 / (cols * PATCH_CELL), 1.0 / (rows * PATCH_CELL))
	if _patch_map == null:
		return
	TrackBuilder.make_fancy(material)
	material.set_shader_parameter("patches", 1.0)
	material.set_shader_parameter("patch_colour", Color(theme.grass))
	material.set_shader_parameter("patch_map", _patch_map)
	material.set_shader_parameter("patch_area", _patch_area)


## How high the sea is round an island: as low as the hills get along its
## shores, so it never floods the land, and ISLAND_STEP under the lowest road
## on the ground, or less where that road rises and falls less than that.
static func island_level(path: TrackPath, shores: Array[PackedVector2Array]) -> float:
	if not path.has_relief() or shores.is_empty() or shores[0].is_empty():
		return 0.0
	var level := INF
	for shore in shores:
		for p in shore:
			level = minf(level, path.ground_height(p.x, p.y))
	var low := INF
	var high := -INF
	for k in path.points.size():
		var y := path.points[k].y
		if path.solids[k] and y - path.grounds[k] < TrackBuilder.RAISED:
			low = minf(low, y)
			high = maxf(high, path.grounds[k])
	return minf(level, low - minf(high - low, ISLAND_STEP)) if low < INF else level


## Whether a point is inside a polygon, counting edges crossed going along
## +x from it.
static func inside(polygon: PackedVector2Array, point: Vector2) -> bool:
	var crossed := false
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		if (a.y <= point.y) != (b.y <= point.y) and a.x + (point.y - a.y) / (b.y - a.y) * (b.x - a.x) > point.x:
			crossed = not crossed
	return crossed


## Which points of a grid are inside a polygon, 1 for in and 0 for out, as
## rows of `cols`. Point (x, y) is at origin + (x, y) * cell. Each row is
## filled between the edges crossing it.
## `polygon` can also be an array of outlines that don't overlap.
static func inside_grid(polygon: Variant, origin: Vector2, cols: int, rows: int, cell: float) -> PackedByteArray:
	var grid := PackedByteArray()
	grid.resize(cols * rows)
	grid.fill(0)
	var crossings := []
	crossings.resize(rows)
	for y in rows:
		crossings[y] = []
	for outline: PackedVector2Array in (polygon if polygon is Array else [polygon]):
		for i in outline.size():
			var a := outline[i]
			var b := outline[(i + 1) % outline.size()]
			if a.y == b.y:
				continue
			# The rows this edge crosses, counting its lower end and not its upper.
			var first := maxi(0, ceili((minf(a.y, b.y) - origin.y) / cell))
			var last := mini(rows - 1, ceili((maxf(a.y, b.y) - origin.y) / cell) - 1)
			for y in range(first, last + 1):
				var z := origin.y + y * cell
				crossings[y].append(a.x + (z - a.y) / (b.y - a.y) * (b.x - a.x))
	for y in rows:
		var xs: Array = crossings[y]
		xs.sort()
		for j in range(0, xs.size() - 1, 2):
			var from := maxi(0, ceili((xs[j] - origin.x) / cell))
			var to := mini(cols - 1, floori((xs[j + 1] - origin.x) / cell))
			for x in range(from, to + 1):
				grid[y * cols + x] = 1
	return grid


## The biggest of some polygons, which is the outside one when Clipper hands
## back an outline and its holes.
static func largest(polygons: Array) -> PackedVector2Array:
	var best := PackedVector2Array()
	var most := -1.0
	for polygon in polygons:
		var area := absf(_area(polygon))
		if area > most:
			most = area
			best = polygon
	return best


static func _area(polygon: PackedVector2Array) -> float:
	var sum := 0.0
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		sum += a.x * b.y - b.x * a.y
	return sum * 0.5


## Triangles covering `outer` but not `hole`, as a flat list of corners.
## Clipper can't triangulate a polygon with a hole, so it's cut into four
## around `centre`, a spot that's usually inside the hole. Any quarter that
## still has a hole of its own, which happens when the hole curls round or
## the spot isn't in it, is cut in two through that hole again and again
## until none is left.
static func _ring_triangles(outer: PackedVector2Array, hole: PackedVector2Array, centre: Vector2) -> PackedVector2Array:
	var box := Rect2(outer[0], Vector2.ZERO)
	for p in outer:
		box = box.expand(p)
	box = box.expand(centre).grow(1.0)
	var corners := []
	for sx in [box.position.x, box.end.x]:
		for sy in [box.position.y, box.end.y]:
			corners.append(Vector2(sx, sy))
	var out := PackedVector2Array()
	# Clipper turns every outline it hands back the same way, and holes the
	# other way.
	var outline_way := Geometry2D.is_polygon_clockwise(largest(Geometry2D.intersect_polygons(outer, outer)))
	for corner in corners:
		var quarter := PackedVector2Array([centre, Vector2(corner.x, centre.y), corner, Vector2(centre.x, corner.y)])
		for piece in Geometry2D.intersect_polygons(quarter, outer):
			if Geometry2D.is_polygon_clockwise(piece) == outline_way:
				out.append_array(_less_hole(piece, hole, outline_way))
	return out


## Triangles covering `piece`, which has no hole, less `hole`. If what's left
## has a hole, the piece is cut in two across the middle of it, so each half
## of the hole reaches the cut.
static func _less_hole(piece: PackedVector2Array, hole: PackedVector2Array, outline_way: bool, depth := 0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var parts := Geometry2D.clip_polygons(piece, hole)
	var holes := parts.filter(func(part): return Geometry2D.is_polygon_clockwise(part) != outline_way)
	if holes.is_empty() or depth >= 8:
		for part in parts:
			if Geometry2D.is_polygon_clockwise(part) == outline_way:
				out.append_array(_triangles_of(part))
		return out
	var inner := Rect2(holes[0][0], Vector2.ZERO)
	for p in holes[0]:
		inner = inner.expand(p)
	var box := Rect2(piece[0], Vector2.ZERO)
	for p in piece:
		box = box.expand(p)
	box = box.grow(1.0)
	var middle := inner.get_center()
	var halves: Array[Rect2] = []
	if inner.size.x > inner.size.y:
		halves = [Rect2(box.position, Vector2(middle.x - box.position.x, box.size.y)), Rect2(Vector2(middle.x, box.position.y), Vector2(box.end.x - middle.x, box.size.y))]
	else:
		halves = [Rect2(box.position, Vector2(box.size.x, middle.y - box.position.y)), Rect2(Vector2(box.position.x, middle.y), Vector2(box.size.x, box.end.y - middle.y))]
	for half in halves:
		var cut := PackedVector2Array([half.position, Vector2(half.end.x, half.position.y), half.end, Vector2(half.position.x, half.end.y)])
		for bit in Geometry2D.intersect_polygons(cut, piece):
			if Geometry2D.is_polygon_clockwise(bit) == outline_way:
				out.append_array(_less_hole(bit, hole, outline_way, depth + 1))
	return out


## Triangles covering a polygon with no holes. Ear clipping now and then
## gives up on an awkward one, which is cut in half and tried again.
static func _triangles_of(polygon: PackedVector2Array, depth := 0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var corners := Geometry2D.triangulate_polygon(polygon)
	if not corners.is_empty() or depth >= 6:
		for i in corners:
			out.append(polygon[i])
		return out
	var box := Rect2(polygon[0], Vector2.ZERO)
	for p in polygon:
		box = box.expand(p)
	var halves: Array[Rect2] = []
	if box.size.x > box.size.y:
		halves = [Rect2(box.position, Vector2(box.size.x * 0.5, box.size.y)), Rect2(box.position + Vector2(box.size.x * 0.5, 0.0), Vector2(box.size.x * 0.5, box.size.y))]
	else:
		halves = [Rect2(box.position, Vector2(box.size.x, box.size.y * 0.5)), Rect2(box.position + Vector2(0.0, box.size.y * 0.5), Vector2(box.size.x, box.size.y * 0.5))]
	for half in halves:
		var r := half.grow(0.01)
		var cut := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		for piece in Geometry2D.intersect_polygons(cut, polygon):
			out.append_array(_triangles_of(piece, depth + 1))
	return out


## A flat mesh from triangles seen from above, at height `y`, with the same
## kind of vertices as a box so it draws with the bricks' shader as it is.
static func _flat_mesh(triangles: PackedVector2Array, y: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, triangles.size() - 2, 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		# Facing up, whichever way round they came.
		if (b - a).cross(c - a) < 0.0:
			var swap := b
			b = c
			c = swap
		for p in [a, b, c]:
			tool.set_normal(Vector3.UP)
			tool.set_uv(p * 0.01)
			tool.add_vertex(Vector3(p.x, y, p.y))
	tool.index()
	tool.generate_tangents()
	return tool.commit()


## One flat mesh drawn as a single instance with the bricks' material, in a
## colour and a surface (see SceneryKit), casting no shadow.
func _flat_draw(mesh: ArrayMesh, colour: Color, surface: int, grain := 0) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = 1
	multi.set_instance_transform(0, Transform3D.IDENTITY)
	multi.set_instance_color(0, colour)
	multi.set_instance_custom_data(0, Color(float(surface), float(grain), 0.0, 0.0))
	var draw := MultiMeshInstance3D.new()
	draw.multimesh = multi
	draw.material_override = SceneryKit.material()
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw)
	return draw


## The sea all round an island, the beach inside the shore, waves breaking
## just off it and boats out on the water.
func _build_island() -> void:
	var level := _sea_level
	var centre := Vector2(track.points[0].x, track.points[0].z)
	var box := Rect2(_shore[0], Vector2.ZERO)
	for shore in _shores:
		for p in shore:
			box = box.expand(p)
	var far := box.grow(SEA_OUT)
	var sea_outline := PackedVector2Array([far.position, Vector2(far.end.x, far.position.y), far.end, Vector2(far.position.x, far.end.y)])
	var sea := _ring_triangles(sea_outline, _shore, centre) if _shores.size() == 1 else _sea_round(far, _shores)
	var inland := largest(Geometry2D.offset_polygon(_shore, -ISLAND_BEACH, Geometry2D.JOIN_ROUND))
	var beach := _ring_triangles(_shore, inland, centre) if not inland.is_empty() else PackedVector2Array()
	# Islands of painted land out at sea: holes in the sea, each with a beach
	# round it, all sand if it's small.
	for k in range(1, _shores.size()):
		var inner := largest(Geometry2D.offset_polygon(_shores[k], -ISLAND_BEACH, Geometry2D.JOIN_ROUND))
		if inner.is_empty():
			beach.append_array(_triangles_of(_shores[k]))
		else:
			var middle := Rect2(inner[0], Vector2.ZERO)
			for p in inner:
				middle = middle.expand(p)
			beach.append_array(_ring_triangles(_shores[k], inner, middle.get_center()))
	_flat_draw(_flat_mesh(sea, level + 0.05), Color("#1e6fb5"), SceneryKit.WATER)
	if not beach.is_empty():
		_flat_draw(_flat_mesh(beach, level + 0.04), Color(theme.get("beach_colour", Props.TAN.to_html())), SceneryKit.SMOOTH)
	_waves(_shore, level)
	# Boats out on the water, clear of the land.
	var tries := 0
	var boats := 0
	while boats < 7 and tries < 60:
		tries += 1
		var from := _shore[_rng.randi() % _shore.size()]
		var away := (from - box.get_center()).normalized()
		var spot := from + away * _rng.randf_range(40.0, 260.0)
		var clear := true
		for check in [spot, spot + Vector2(8, 0), spot - Vector2(8, 0), spot + Vector2(0, 8), spot - Vector2(0, 8)]:
			for shore in _shores:
				clear = clear and not inside(shore, check)
		if clear:
			_boat(Vector3(spot.x, level, spot.y), _rng.randf() * TAU)
			boats += 1
	for k in range(1, _shores.size()):
		_waves(_shores[k], level)


## Waves breaking just off the sand, one every so often round a shore.
## Clipper turns the shore the same way every time, so which side is out
## comes from which way round it goes.
func _waves(shore: PackedVector2Array, level: float) -> void:
	var outward := signf(_area(shore))
	var next := 0.0
	var gone := 0.0
	for i in shore.size():
		var a := shore[i]
		var b := shore[(i + 1) % shore.size()]
		var length := a.distance_to(b)
		while next < gone + length:
			var along := (b - a) / maxf(length, 0.001)
			var out := Vector2(along.y, -along.x) * outward
			var mid := a + along * (next - gone)
			var spot := mid + out * _rng.randf_range(2.0, 8.0)
			var size := Vector3(0.5, 0.12, _rng.randf_range(5.0, 10.0))
			var turn := Basis.looking_at(Vector3(along.x, 0.0, along.y), Vector3.UP)
			_kit.turned_box(Vector3(spot.x, level + 0.14, spot.y), size, turn, Props.WHITE, SceneryKit.SMOOTH)
			next += _rng.randf_range(14.0, 22.0)
		gone += length


## Triangles covering `far` less some islands that don't overlap. Round the
## islands it's cut in SEA_TILE squares, each less the islands that reach
## it, so no piece is ever big.
static func _sea_round(far: Rect2, shores: Array[PackedVector2Array]) -> PackedVector2Array:
	var outline := PackedVector2Array([far.position, Vector2(far.end.x, far.position.y), far.end, Vector2(far.position.x, far.end.y)])
	var outline_way := Geometry2D.is_polygon_clockwise(largest(Geometry2D.intersect_polygons(outline, outline)))
	var boxes: Array[Rect2] = []
	var land := Rect2(shores[0][0], Vector2.ZERO)
	for shore in shores:
		var box := Rect2(shore[0], Vector2.ZERO)
		for p in shore:
			box = box.expand(p)
		boxes.append(box)
		land = land.merge(box)
	land = land.grow(1.0)
	var out := PackedVector2Array()
	# The open sea round the tiles, in four strips.
	for strip in [Rect2(far.position, Vector2(far.size.x, land.position.y - far.position.y)), Rect2(Vector2(far.position.x, land.end.y), Vector2(far.size.x, far.end.y - land.end.y)), Rect2(Vector2(far.position.x, land.position.y), Vector2(land.position.x - far.position.x, land.size.y)), Rect2(Vector2(land.end.x, land.position.y), Vector2(far.end.x - land.end.x, land.size.y))]:
		out.append_array(_rect_triangles(strip))
	var cols := ceili(land.size.x / SEA_TILE)
	var rows := ceili(land.size.y / SEA_TILE)
	for z in rows:
		for x in cols:
			var tile := Rect2(land.position + Vector2(x, z) * SEA_TILE, Vector2.ONE * SEA_TILE).intersection(land)
			var pieces: Array[PackedVector2Array] = [PackedVector2Array([tile.position, Vector2(tile.end.x, tile.position.y), tile.end, Vector2(tile.position.x, tile.end.y)])]
			var cut := false
			for k in shores.size():
				if not boxes[k].intersects(tile):
					continue
				cut = true
				var left: Array[PackedVector2Array] = []
				for piece in pieces:
					left.append_array(_cut_out(piece, shores[k], outline_way))
				pieces = left
			if not cut:
				out.append_array(_rect_triangles(tile))
				continue
			for piece in pieces:
				out.append_array(_triangles_of(piece))
	return out


## Two triangles covering a box.
static func _rect_triangles(box: Rect2) -> PackedVector2Array:
	var a := box.position
	var b := Vector2(box.end.x, box.position.y)
	var c := box.end
	var d := Vector2(box.position.x, box.end.y)
	return PackedVector2Array([a, b, c, a, c, d])


## The pieces of `piece`, which has no hole, left once `hole` is cut out of
## it, none with a hole: one that would have is cut in two across it first,
## like _less_hole().
static func _cut_out(piece: PackedVector2Array, hole: PackedVector2Array, outline_way: bool, depth := 0) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var parts := Geometry2D.clip_polygons(piece, hole)
	var holes := parts.filter(func(part): return Geometry2D.is_polygon_clockwise(part) != outline_way)
	if holes.is_empty() or depth >= 8:
		for part in parts:
			if Geometry2D.is_polygon_clockwise(part) == outline_way:
				out.append(part)
		return out
	var inner := Rect2(holes[0][0], Vector2.ZERO)
	for p in holes[0]:
		inner = inner.expand(p)
	var box := Rect2(piece[0], Vector2.ZERO)
	for p in piece:
		box = box.expand(p)
	box = box.grow(1.0)
	var middle := inner.get_center()
	var halves: Array[Rect2] = []
	if inner.size.x > inner.size.y:
		halves = [Rect2(box.position, Vector2(middle.x - box.position.x, box.size.y)), Rect2(Vector2(middle.x, box.position.y), Vector2(box.end.x - middle.x, box.size.y))]
	else:
		halves = [Rect2(box.position, Vector2(box.size.x, middle.y - box.position.y)), Rect2(Vector2(box.position.x, middle.y), Vector2(box.size.x, box.end.y - middle.y))]
	for half in halves:
		var cut := PackedVector2Array([half.position, Vector2(half.end.x, half.position.y), half.end, Vector2(half.position.x, half.end.y)])
		for bit in Geometry2D.intersect_polygons(cut, piece):
			if Geometry2D.is_polygon_clockwise(bit) == outline_way:
				out.append_array(_cut_out(bit, hole, outline_way, depth + 1))
	return out


# Painted ground.

## The course's painted ground, less any squares whose middle is out in an
## island's sea.
static func paint_of(path: TrackPath) -> PaintedAreas:
	var all := path.all_paint()
	if all.is_empty() or not theme_named(path.theme).get("island", false):
		return all
	var shores := island_shores(path)
	var kept := PaintedAreas.new()
	kept.grid_to_world = all.grid_to_world
	if shores.is_empty():
		return kept
	# Read the shore against the square centres in the paint's own grid.
	for i in shores.size():
		shores[i] = all.grid_to_world * shores[i]
	# The grid only covers the islands, so its size goes by the course.
	var reach := Rect2(shores[0][0], Vector2.ZERO)
	for shore in shores:
		for p in shore:
			reach = reach.expand(p)
	var lo := PaintedAreas.square_at(reach.position.x, reach.position.y)
	var hi := PaintedAreas.square_at(reach.end.x, reach.end.y)
	var cols := hi.x - lo.x + 1
	var land := inside_all(shores, PaintedAreas.middle_of(lo), cols, hi.y - lo.y + 1, PaintedAreas.CELL)
	for square: Vector2i in all.squares:
		if square.x < lo.x or square.y < lo.y or square.x > hi.x or square.y > hi.y:
			continue
		if land[(square.y - lo.y) * cols + square.x - lo.x] == 1:
			kept.squares[square] = all.squares[square]
	return kept


## The painted water and the sea along one side of a course that isn't built,
## for putting boats on. Heights are the course's ground's, which the built
## terrain can differ from a little.
static func float_water(path: TrackPath) -> DeepWater:
	var out := DeepWater.new()
	var look := theme_named(path.theme)
	if look.get("void", false) or path.points.is_empty():
		return out
	if look.get("sea", false):
		var side := sea_side(path)
		out.sea = side[0]
		out.sea_level = maxf(sea_level(path, side) - 0.02, 0.0) + 0.05
	out.paint = paint_of(path)
	if out.paint.has_deep():
		var levels := out.paint.surface_levels(path.ground_height)
		for square: Vector2i in levels:
			out.paint_tops[square] = levels[square] + PAINT_LIFT
	return out


## One mesh for the middle of each painted type and one for its edge band, cut
## from the field sampled every PAINT_STEP metres (see PaintedAreas). Where
## two types meet, each takes the side where its field is stronger. Water and
## lava lie flat at their pool's level, over its whole edge on hills so the
## shore is where the ground comes up through it; the rest lies on the ground.
func _build_paint() -> void:
	if paint.is_empty():
		return
	var step := PAINT_STEP
	var base := paint.grid_to_world * terrain.origin if terrain != null else Vector2.ZERO
	var reach := PaintedAreas.BLUR * 0.5 + step
	# Each type's field at every node near a square, added up square by square:
	# node -> its row in `weights`, which has a slot per type.
	var names: Array = []
	for type: String in paint.squares.values():
		if not type in names:
			names.append(type)
	var kinds := names.size()
	var rows := {}
	var nodes: Array[Vector2i] = []
	var weights := PackedFloat32Array()
	var half := PaintedAreas.BLUR * 0.5
	var share := 1.0 / (PaintedAreas.BLUR * PaintedAreas.BLUR)
	for square: Vector2i in paint.squares:
		var t := names.find(paint.squares[square])
		var lo := Vector2(square) * PaintedAreas.CELL
		var hi := lo + Vector2.ONE * PaintedAreas.CELL
		var a := ((lo - Vector2.ONE * reach - base) / step).floor()
		var b := ((hi + Vector2.ONE * reach - base) / step).ceil()
		for z in range(int(a.y), int(b.y) + 1):
			var at_z := base.y + z * step
			var oz := maxf(0.0, minf(at_z + half, hi.y) - maxf(at_z - half, lo.y))
			for x in range(int(a.x), int(b.x) + 1):
				var node := Vector2i(x, z)
				var row: int = rows.get(node, -1)
				if row < 0:
					row = rows.size()
					rows[node] = row
					nodes.append(node)
					weights.resize(weights.size() + kinds)
				var at_x := base.x + x * step
				var ox := maxf(0.0, minf(at_x + half, hi.x) - maxf(at_x - half, lo.x))
				weights[row * kinds + t] += ox * oz * share
	# The strongest field at each node and the next strongest, so a type can
	# tell how far it's ahead of the others there.
	var best := PackedFloat32Array()
	var best_type := PackedInt32Array()
	var second := PackedFloat32Array()
	best.resize(nodes.size())
	best_type.resize(nodes.size())
	second.resize(nodes.size())
	# The cells each type reaches EDGE in at some corner, by the cell's first
	# corner.
	var reached: Array[Dictionary] = []
	for t in kinds:
		reached.append({})
	var cell: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	for row in nodes.size():
		var first := 0.0
		var next := 0.0
		var first_type := -1
		for t in kinds:
			var w := weights[row * kinds + t]
			if w > first:
				next = first
				first = w
				first_type = t
			elif w > next:
				next = w
			if w >= PaintedAreas.EDGE:
				for c in cell:
					reached[t][nodes[row] - c] = true
		best[row] = first
		best_type[row] = first_type
		second[row] = next
	for t in kinds:
		var type: String = names[t]
		var info: Dictionary = PaintedAreas.TYPES[type]
		var pool: bool = info.effect != ""
		var hills := terrain != null
		var middle: Array = []
		var band: Array = []
		# Whole cells in a flat middle, by row, joined up into strips after.
		var full := {}
		for node: Vector2i in reached[t]:
			var corners: Array[Vector4] = []
			var top := 0.0
			var low := INF
			var apart := INF
			for c in cell:
				var row: int = rows.get(node + c, -1)
				var own := 0.0
				var other := 0.0
				if row >= 0:
					own = weights[row * kinds + t]
					other = second[row] if best_type[row] == t else best[row]
				var at := base + Vector2(node + c) * step
				corners.append(Vector4(at.x, at.y, own, own - other))
				top = maxf(top, own)
				low = minf(low, own)
				apart = minf(apart, own - other)
			if top < PaintedAreas.EDGE:
				continue
			var shore := false
			if pool and hills:
				var first := paint.world_at(Vector2(corners[0].x, corners[0].y))
				var level := water.paint_top(first.x, first.y) - PAINT_LIFT
				for corner: Vector4 in corners:
					var at := paint.world_at(Vector2(corner.x, corner.y))
					shore = shore or terrain.surface_at(at.x, at.y) > level - 0.05
			if low >= PaintedAreas.DEEP and apart >= 0.0 and (not hills or (pool and not shore)):
				if not full.has(node.y):
					full[node.y] = []
				full[node.y].append(node.x)
				continue
			for tri in [[0, 1, 2], [1, 3, 2]]:
				var piece: Array[Vector4] = [corners[tri[0]], corners[tri[1]], corners[tri[2]]]
				piece = _clip(piece, 2, PaintedAreas.EDGE, true)
				if apart < 0.0:
					piece = _clip(piece, 3, 0.0, true)
				if piece.size() < 3:
					continue
				if pool and hills:
					middle.append(piece)
					# The edge lies on the ground wherever that comes up to the
					# pool's level, and the pool covers the rest.
					if shore:
						band.append(piece)
				else:
					middle.append(_clip(piece, 2, PaintedAreas.DEEP, true))
				band.append(_clip(piece, 2, PaintedAreas.DEEP, false))
		for z: int in full:
			var xs: Array = full[z]
			xs.sort()
			var from: int = xs[0]
			for k in xs.size():
				if k + 1 < xs.size() and xs[k + 1] == xs[k] + 1:
					continue
				var a := base + Vector2(from, z) * step
				var b := base + Vector2(xs[k] + 1, z + 1) * step
				middle.append([Vector4(a.x, a.y, 1, 1), Vector4(b.x, a.y, 1, 1), Vector4(b.x, b.y, 1, 1), Vector4(a.x, b.y, 1, 1)])
				if k + 1 < xs.size():
					from = xs[k + 1]
		var grain: Array = PAINT_GRAIN[type]
		var surface := SceneryKit.WATER if info.surface == "water" else SceneryKit.GROUND
		var colours := paint_colours(type, theme)
		var mesh := _paint_mesh(middle, pool)
		if mesh != null:
			_flat_draw(mesh, colours[0], surface, grain[0]).name = "Paint %s" % type
		mesh = _paint_mesh(band, false)
		if mesh != null:
			_flat_draw(mesh, colours[1], SceneryKit.GROUND, grain[1]).name = "Paint %s edge" % type


## A painted type's colour and its edge's on a theme. Grass is the theme's
## own: its island grass, or its ground where that's grass.
static func paint_colours(type: String, looks: Dictionary) -> Array[Color]:
	var info: Dictionary = PaintedAreas.TYPES[type]
	if type != "grass":
		return [info.colour, info.edge]
	var green: Color = info.colour
	if looks.has("grass"):
		green = Color(looks.grass)
	elif looks.get("floor", "grass") == "grass" and not looks.get("indoor", false) and looks.has("ground"):
		green = Color(looks.ground)
	return [green, green.lightened(0.08)]


## Each lake and river: a flat lake and a ribbon of river at their surface
## (see Waters), and lava's night lights along its edges.
func _build_waters() -> void:
	if _floating or not track.waters.has_real() or not track.waters.settled:
		return
	var waters := track.waters
	for b in waters.bodies.size():
		var body: Dictionary = waters.bodies[b]
		if body.has("cells"):
			continue
		var lava: bool = body.type == "lava"
		var mesh := waters.lake_mesh(b) if body.kind == "lake" else waters.river_mesh(b)
		if mesh == null:
			continue
		var surface := SceneryKit.GROUND if lava else (SceneryKit.RIVER if body.kind == "river" else SceneryKit.WATER)
		var grain: int = PAINT_GRAIN["lava"][0] if lava else 0
		_flat_draw(mesh, Color.WHITE, surface, grain).name = "%s %s %d" % [body.type.capitalize(), body.kind, b]
	for spot in waters.lava_edges(PAINT_LAMP_GAP):
		lamp_colours[lamps.size()] = GLOW_LIGHT.lava
		lamps.append(spot + Vector3.UP * PAINT_LAMP_HEIGHT)


## Spots of light round the edge of lava and slime, about every
## PAINT_LAMP_GAP metres, into `lamps`, so at night their glow lights the
## ground round them (see CourseLamps). No real lights.
func _paint_lamps() -> void:
	if not paint.has_deep():
		return
	var taken := {}
	var edges: Array[Vector2i] = []
	for square: Vector2i in paint.squares:
		var type: String = paint.squares[square]
		if PaintedAreas.effect_of(type) != "burn":
			continue
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if paint.square_type(square + d) != type:
				edges.append(square)
				break
	edges.sort()
	var gap := PAINT_LAMP_GAP / PaintedAreas.CELL
	for square in edges:
		var near := false
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var other: Variant = taken.get(square + Vector2i(dx, dz))
				if other != null and Vector2(square - (other as Vector2i)).length() < gap:
					near = true
		if near:
			continue
		taken[square] = square
		var middle := paint.world_at(PaintedAreas.middle_of(square))
		lamp_colours[lamps.size()] = GLOW_LIGHT.get(paint.squares[square], CourseLamps.COLOUR)
		lamps.append(Vector3(middle.x, water.paint_top(middle.x, middle.y) + PAINT_LAMP_HEIGHT, middle.y))


## What's left of a flat polygon of (x, z, field, field less the strongest
## other type's) on one side of `cut` in component `which`: at or above it,
## or at or below.
static func _clip(piece: Array[Vector4], which: int, cut: float, above: bool) -> Array[Vector4]:
	var count := piece.size()
	# All on one side is the usual case, and needs no new corners.
	var kept := 0
	for i in count:
		if (piece[i][which] - cut) * (1.0 if above else -1.0) >= 0.0:
			kept += 1
	if kept == count:
		return piece
	var out: Array[Vector4] = []
	if kept == 0:
		return out
	for i in count:
		var a := piece[i]
		var b := piece[(i + 1) % count]
		var va := (a[which] - cut) * (1.0 if above else -1.0)
		var vb := (b[which] - cut) * (1.0 if above else -1.0)
		if va >= 0.0:
			out.append(a)
		if (va >= 0.0) != (vb >= 0.0):
			out.append(a.lerp(b, va / (va - vb)))
	return out


## A mesh of flat polygons (see _clip()): a pool's at its level, the rest on
## the ground with its slope, PAINT_LIFT up. Null if there's nothing.
func _paint_mesh(pieces: Array, pool: bool) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	# Most corners are shared by several pieces, so each one is placed once:
	# where it is -> its index.
	var placed := {}
	var slopes := {}
	var handedness := paint.grid_to_world.determinant()
	for piece: Array in pieces:
		for i in range(1, piece.size() - 1):
			var corners := [piece[0], piece[i], piece[i + 1]]
			# Facing up, whichever way round they came.
			var a := Vector2(corners[0].x, corners[0].y)
			var turn := (Vector2(corners[1].x, corners[1].y) - a).cross(Vector2(corners[2].x, corners[2].y) - a)
			if absf(turn) < 0.0001:
				continue
			if turn * handedness < 0.0:
				corners = [corners[0], corners[2], corners[1]]
			for c: Vector4 in corners:
				var key := Vector2(c.x, c.y)
				var index: int = placed.get(key, -1)
				if index < 0:
					index = points.size()
					placed[key] = index
					var at := paint.world_at(key)
					if pool:
						points.append(Vector3(at.x, water.paint_top(at.x, at.y), at.y))
						normals.append(Vector3.UP)
					else:
						points.append(Vector3(at.x, _paint_ground(at.x, at.y) + PAINT_LIFT, at.y))
						normals.append(_paint_normal(at.x, at.y, slopes))
				order.append(index)
	if order.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _paint_ground(x: float, z: float) -> float:
	return terrain.surface_at(x, z) if terrain != null else ground.call(x, z)


## The ground's normal at the nearest point of the hills' grid, kept in
## `slopes` by that point.
func _paint_normal(x: float, z: float, slopes: Dictionary) -> Vector3:
	if terrain == null:
		return Vector3.UP
	var d := Terrain.CELL
	var node := Vector2i(roundi((x - terrain.origin.x) / d), roundi((z - terrain.origin.y) / d))
	var normal: Vector3 = slopes.get(node, Vector3.ZERO)
	if normal == Vector3.ZERO:
		var at := terrain.origin + Vector2(node) * d
		normal = Vector3(_paint_ground(at.x - d, at.y) - _paint_ground(at.x + d, at.y), d * 2.0, _paint_ground(at.x, at.y - d) - _paint_ground(at.x, at.y + d)).normalized()
		slopes[node] = normal
	return normal


## The hall around an indoor course: its walls with a coloured band round
## them, posts holding it up, and roof beams across it with rows of lights
## hanging under them. There's no roof over the top, so the sun still lights
## the floor, and the dark past the beams looks like the roof.
func _build_hall() -> void:
	var r := _hall
	var wall := Color(theme.get("hall", "#e4e4e0"))
	var band := Color(theme.wall)
	var light := Color(theme.get("lights", "#fff4d6"))
	var middle := r.get_center()
	# The four walls, each with a band along its inside.
	var walls := [
		[Vector3(middle.x, 0.0, r.position.y), Vector3(r.size.x + 1.0, HALL_HEIGHT, 1.0), Vector3(0.0, 0.0, 0.6)],
		[Vector3(middle.x, 0.0, r.end.y), Vector3(r.size.x + 1.0, HALL_HEIGHT, 1.0), Vector3(0.0, 0.0, -0.6)],
		[Vector3(r.position.x, 0.0, middle.y), Vector3(1.0, HALL_HEIGHT, r.size.y + 1.0), Vector3(0.6, 0.0, 0.0)],
		[Vector3(r.end.x, 0.0, middle.y), Vector3(1.0, HALL_HEIGHT, r.size.y + 1.0), Vector3(-0.6, 0.0, 0.0)],
	]
	for w in walls:
		_kit.box(w[0], w[1], wall, SceneryKit.BRICK, false)
		var strip: Vector3 = w[1] * Vector3(1.0, 0.0, 1.0) - w[2].abs() * 0.8 + Vector3(0.0, 1.2, 0.0)
		_kit.box(w[0] + w[2] + Vector3.UP * 3.0, strip, band, SceneryKit.SMOOTH, false)
	# Posts along the long walls and a beam across from each pair, with lights
	# along it. The beams go across the narrow way.
	var long_x := r.size.x >= r.size.y
	var length := r.size.x if long_x else r.size.y
	var span := r.size.y if long_x else r.size.x
	var along := BEAM_EVERY
	while along < length:
		var x := r.position.x + along if long_x else middle.x
		var z := middle.y if long_x else r.position.y + along
		var beam := Vector3(0.6, 1.0, span) if long_x else Vector3(span, 1.0, 0.6)
		_kit.box(Vector3(x, HALL_HEIGHT - 1.0, z), beam, Props.DARK_GREY, SceneryKit.SMOOTH, false)
		for end in [-0.5, 0.5]:
			var post := Vector3(x, 0.0, z + span * end) if long_x else Vector3(x + span * end, 0.0, z)
			post -= (Vector3(0.0, 0.0, signf(end)) if long_x else Vector3(signf(end), 0.0, 0.0)) * 1.0
			_kit.box(post, Vector3(1.0, HALL_HEIGHT - 1.0, 1.0), Props.LIGHT_GREY, SceneryKit.BRICK, false)
		var across := LIGHT_EVERY * 0.5
		while across < span:
			var at := Vector3(x, HALL_HEIGHT - 1.4, r.position.y + across) if long_x else Vector3(r.position.x + across, HALL_HEIGHT - 1.4, z)
			var size := Vector3(0.5, 0.25, 3.0) if long_x else Vector3(3.0, 0.25, 0.5)
			_kit.box(at, size, light, SceneryKit.GLOW, false)
			across += LIGHT_EVERY
		along += BEAM_EVERY


## Stands all round a stadium theme's course, where a hall's walls would be:
## rows of seats full of crowd rising away from the field behind a wall of
## boards, and a back wall. Outdoors a roof covers the back rows with a
## coloured edge and lights under it, and floodlight towers stand at the
## corners. Indoors the back walls go up to roof beams across the whole
## stadium with lights under them, like the hall, and a screen hangs in the
## middle. Big screens look down from both ends. Each side runs on past the
## corners, so the sides overlap there and the rows meet in a square corner.
## Nothing here is solid or breaks, like the hall.
func _build_stadium() -> void:
	var r := _hall
	var middle := r.get_center()
	var indoor: bool = theme.get("indoor", false)
	var seats := Color(theme.get("seats", "#8a8a8a"))
	var front := Color(theme.get("stand_front", theme.wall))
	var back_wall := Color(theme.get("hall", "#d8d6d0"))
	var depth := STAND_ROWS * ROW_DEPTH + 1.6
	var top := STAND_FRONT + STAND_ROWS * ROW_RISE
	var roof := top + 4.5 if not indoor else top + 8.0
	var long_x := r.size.x >= r.size.y
	# Each side: the middle of its edge by the field, the way along it, the
	# way out from the field and how long the edge is.
	var sides := [
		[Vector2(middle.x, r.position.y), Vector2.RIGHT, Vector2.UP, r.size.x],
		[Vector2(middle.x, r.end.y), Vector2.RIGHT, Vector2.DOWN, r.size.x],
		[Vector2(r.position.x, middle.y), Vector2.DOWN, Vector2.LEFT, r.size.y],
		[Vector2(r.end.x, middle.y), Vector2.DOWN, Vector2.RIGHT, r.size.y],
	]
	var highest := -INF
	for side in sides:
		var edge: Vector2 = side[0]
		var along: Vector2 = side[1]
		var out: Vector2 = side[2]
		var length: float = side[3] + depth * 2.0
		# The stand sits on the ground along its front on average, on a whole
		# number of rows so the crowd's pattern lines up with them, and reaches
		# down to the lowest ground under it.
		var low := INF
		var front_sum := 0.0
		var front_count := 0
		var a := -length * 0.5
		while a <= length * 0.5:
			for o in [0.0, depth * 0.5, depth]:
				var spot: Vector2 = edge + along * a + out * o
				var y: float = ground.call(spot.x, spot.y)
				low = minf(low, y)
				if o == 0.0:
					front_sum += y
					front_count += 1
			a += 8.0
		var base := roundf(front_sum / front_count / ROW_RISE) * ROW_RISE
		highest = maxf(highest, base)
		var pieces := maxi(1, ceili(length / STAND_PIECE))
		var piece := length / pieces
		for n in pieces:
			var centre: Vector2 = edge + along * (-length * 0.5 + piece * (n + 0.5))
			_stand_piece(centre, along, out, piece, base, low - 1.0, depth, roof, seats, front, back_wall, indoor)
		# A big screen over the middle of each end.
		var end := (absf(along.x) > 0.5) != long_x
		if end:
			_big_screen(edge, along, out, base, depth, roof, indoor, minf(26.0, side[3] * 0.3))
	if indoor:
		_stadium_roof(r.grow(depth), highest + roof, middle, long_x)
	else:
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				var corner := middle + Vector2(cx * (r.size.x * 0.5 + depth + 5.0), cz * (r.size.y * 0.5 + depth + 5.0))
				_floodlight(Vector3(corner.x, ground.call(corner.x, corner.y), corner.y), highest + roof + 20.0, middle)
	_field_props()


## One piece of a stand, `length` along `along`, its front edge's middle at
## `centre` and its rows going up away from the field along `out`, from
## `base` and down to `under`.
func _stand_piece(centre: Vector2, along: Vector2, out: Vector2, length: float, base: float, under: float, depth: float, roof: float, seats: Color, front: Color, back_wall: Color, indoor: bool) -> void:
	var walk := base + STAND_FRONT
	# The wall along the front, with boards along its field side.
	_stand_box(centre, along, out, 0.3, under, walk + 1.0, length, 0.6, front, SceneryKit.SMOOTH)
	_stand_box(centre, along, out, 1.1, under, walk, length, 1.0, Props.LIGHT_GREY, SceneryKit.BRICK)
	var boards := [Color(theme.wall), Props.WHITE, Props.YELLOW, Props.BLUE, Props.RED]
	var count := maxi(1, int(length / 8.0))
	for k in count:
		var a := -length * 0.5 + (k + 0.5) * length / count
		var spot := centre + along * a
		var board: Color = boards[(k + int(absf(spot.x + spot.y) / 8.0)) % boards.size()]
		_stand_box(spot, along, out, -0.05, walk - 0.2, walk + 0.8, length / count - 0.4, 0.1, board, SceneryKit.SMOOTH)
	# The rows of seats, the crowd on them.
	for k in STAND_ROWS:
		var o := 1.6 + (k + 0.5) * ROW_DEPTH
		_stand_box(centre, along, out, o, under, walk + (k + 1) * ROW_RISE, length, ROW_DEPTH, seats, SceneryKit.CROWD)
	_stand_box(centre, along, out, depth + 0.4, under, base + roof, length, 0.8, back_wall, SceneryKit.BRICK)
	if indoor:
		return
	# A roof over the back rows, with a coloured edge and lights under it.
	var lip := depth * 0.45
	_stand_box(centre, along, out, (lip + depth + 0.8) * 0.5, base + roof, base + roof + 0.5, length, depth + 0.8 - lip, Props.WHITE, SceneryKit.SMOOTH)
	_stand_box(centre, along, out, lip, base + roof - 0.9, base + roof + 0.7, length, 0.4, Color(theme.wall), SceneryKit.SMOOTH)
	_stand_box(centre, along, out, lip + 0.4, base + roof - 1.2, base + roof - 0.9, length - 2.0, 0.4, Color("#fff4d6"), SceneryKit.GLOW)
	# Speedway stands have a tall catch fence in front.
	if theme.get("stadium", "") == "speedway":
		var a := -length * 0.5
		while a < length * 0.5:
			_stand_box(centre + along * a, along, out, -0.3, under, walk + 6.0, 0.15, 0.15, Props.DARK_GREY, SceneryKit.SMOOTH)
			a += 5.0
		for k in 5:
			_stand_box(centre, along, out, -0.3, walk + 1.5 + k * 1.1, walk + 1.55 + k * 1.1, length, 0.05, Props.LIGHT_GREY, SceneryKit.SMOOTH)


## A box along a stand: `o` out from the field's edge, from `low` up to
## `high`, `length` along it and `thick` across.
func _stand_box(centre: Vector2, along: Vector2, out: Vector2, o: float, low: float, high: float, length: float, thick: float, colour: Color, surface: int) -> void:
	var spot := centre + out * o
	var size := Vector3(length, high - low, thick) if absf(along.x) > 0.5 else Vector3(thick, high - low, length)
	_kit.box(Vector3(spot.x, low, spot.y), size, colour, surface, false)


## A big screen showing the race order, up over the middle of one end of the
## stadium and facing the field.
func _big_screen(edge: Vector2, along: Vector2, out: Vector2, base: float, depth: float, roof: float, indoor: bool, wide: float) -> void:
	# Indoors it's on the back wall, between the top row and the beams.
	var top := STAND_FRONT + STAND_ROWS * ROW_RISE
	var high := wide * 0.42 if not indoor else minf(wide * 0.42, roof - top - 3.0)
	var bottom := base + (roof + 0.6 if not indoor else top + 1.0)
	var o := depth * 0.7 if not indoor else depth - 0.2
	_stand_box(edge, along, out, o, bottom, bottom + high, wide, 1.0, Props.DARK_GREY, SceneryKit.SMOOTH)
	_stand_box(edge, along, out, o - 0.55, bottom + 0.5, bottom + high - 0.5, wide - 1.0, 0.1, Props.BLACK, SceneryKit.SMOOTH)
	if not indoor:
		for a in [-wide * 0.3, wide * 0.3]:
			_stand_box(edge + along * a, along, out, o, base + roof, bottom, 0.8, 0.8, Props.DARK_GREY, SceneryKit.SMOOTH)
	var places := [Props.YELLOW, Props.LIGHT_GREY, Props.ORANGE, Props.WHITE, Props.WHITE]
	var row := (high - 1.6) / places.size()
	for k in places.size():
		var y := bottom + high - 0.8 - (k + 1) * row
		var name := wide * (0.3 + 0.15 * float((k * 7 + 3) % 5) / 4.0)
		_stand_box(edge + along * (-wide * 0.5 + 1.4), along, out, o - 0.62, y + row * 0.2, y + row * 0.8, row * 0.6, 0.05, places[k], SceneryKit.GLOW)
		_stand_box(edge + along * (-wide * 0.5 + 2.4 + name * 0.5), along, out, o - 0.62, y + row * 0.35, y + row * 0.65, name, 0.05, Props.WHITE, SceneryKit.GLOW)
		_stand_box(edge + along * (wide * 0.5 - 2.5), along, out, o - 0.62, y + row * 0.35, y + row * 0.65, 3.0, 0.05, Props.YELLOW, SceneryKit.GLOW)
	_stand_box(edge, along, out, o - 0.6, bottom + high - 0.45, bottom + high + 0.6, wide, 0.2, Color(theme.wall), SceneryKit.SMOOTH)


## A floodlight tower outside a corner of an open stadium, its bank of lamps
## tilted down at the field.
func _floodlight(foot: Vector3, top: float, middle: Vector2) -> void:
	_kit.box(foot + Vector3.DOWN, Vector3(3.0, 2.0, 3.0), Props.CONCRETE, SceneryKit.BRICK, false)
	_kit.box(foot + Vector3.UP, Vector3(1.2, top - foot.y - 1.0, 1.2), Props.LIGHT_GREY, SceneryKit.SMOOTH, false)
	var to := Vector3(middle.x - foot.x, 0.0, middle.y - foot.z).normalized()
	var face := Basis.looking_at(to, Vector3.UP) * Basis(Vector3.RIGHT, -0.45)
	var head := Vector3(foot.x, top + 2.5, foot.z)
	_kit.turned_box(head, Vector3(9.0, 6.0, 0.6), face, Props.DARK_GREY)
	for x in 4:
		for y in 3:
			_kit.turned_box(head + face * Vector3(-3.3 + x * 2.2, -1.9 + y * 1.9, -0.35), Vector3(1.8, 1.4, 0.2), face, Color("#fff8e0"), SceneryKit.GLOW)


## The roof of an indoor stadium: beams right across it the narrow way, with
## lights along them over the field and a screen hanging in the middle.
func _stadium_roof(r: Rect2, y: float, middle: Vector2, long_x: bool) -> void:
	var light := Color(theme.get("lights", "#fff4d6"))
	var length := r.size.x if long_x else r.size.y
	var span := r.size.y if long_x else r.size.x
	var field := _hall
	var along := STADIUM_BEAMS * 0.5
	while along < length:
		var x := r.position.x + along if long_x else middle.x
		var z := middle.y if long_x else r.position.y + along
		var beam := Vector3(0.8, 1.4, span) if long_x else Vector3(span, 1.4, 0.8)
		_kit.box(Vector3(x, y - 1.4, z), beam, Props.DARK_GREY, SceneryKit.SMOOTH, false)
		var across := LIGHT_EVERY * 0.5
		while across < span:
			var at := Vector3(x, y - 1.8, r.position.y + across) if long_x else Vector3(r.position.x + across, y - 1.8, z)
			if field.has_point(Vector2(at.x, at.z)):
				var size := Vector3(0.6, 0.3, 3.0) if long_x else Vector3(3.0, 0.3, 0.6)
				_kit.box(at, size, light, SceneryKit.GLOW, false)
			across += LIGHT_EVERY * 1.5
		along += STADIUM_BEAMS
	# A screen on each side of a box hung over the middle.
	var hang := Vector3(middle.x, y - 12.0, middle.y)
	_kit.box(hang, Vector3(10.0, 6.0, 10.0), Props.DARK_GREY, SceneryKit.SMOOTH, false)
	for side in 4:
		var out := Vector3.FORWARD.rotated(Vector3.UP, side * PI * 0.5)
		var size := Vector3(9.0, 4.6, 0.1) if side % 2 == 0 else Vector3(0.1, 4.6, 9.0)
		_kit.box(hang + out * 5.05 + Vector3.UP * 0.7, size, Props.BLACK, SceneryKit.SMOOTH, false)
		for k in 3:
			var bar := Vector3(6.0 - k * 1.2, 0.5, 0.05) if side % 2 == 0 else Vector3(0.05, 0.5, 6.0 - k * 1.2)
			_kit.box(hang + out * 5.12 + Vector3.UP * (3.9 - k * 1.2), bar, [Props.YELLOW, Props.WHITE, Props.WHITE][k], SceneryKit.GLOW, false)
	for c in [Vector2(-4.0, -4.0), Vector2(4.0, -4.0), Vector2(-4.0, 4.0), Vector2(4.0, 4.0)]:
		_kit.box(hang + Vector3(c.x, 6.0, c.y), Vector3(0.1, 10.6, 0.1), Props.DARK_GREY, SceneryKit.SMOOTH, false)


## What stands on the field: the goals at the ends of a football pitch, each
## left out if the road's in the way. The rest of each field is drawn on the
## ground (see field_lines()).
func _field_props() -> void:
	if theme.get("stadium", "") != "football":
		return
	var area := field_area(track)
	var long_x := area.size.x >= area.size.y
	var half := area.size * 0.5 - Vector2.ONE * 6.0
	var wide := clampf((half.y if long_x else half.x) * 0.22, 7.0, 14.0)
	var high := minf(wide * 0.33, 4.5)
	for end in [-1.0, 1.0]:
		var line := area.get_center() + (Vector2(end * half.x, 0.0) if long_x else Vector2(0.0, end * half.y))
		var back := Vector2(end, 0.0) if long_x else Vector2(0.0, end)
		var along := Vector2(back.y, back.x)
		var clear := true
		for a in [-0.5, 0.0, 0.5]:
			for o in [0.0, 2.5]:
				var spot: Vector2 = line + along * wide * a + back * o
				if _distance_at(Vector3(spot.x, 0.0, spot.y)) < _road_clear - RUNOFF + 2.0:
					clear = false
		if not clear:
			continue
		var y: float = ground.call(line.x, line.y)
		_goal(Vector3(line.x, y, line.y), along, back, wide, high)


## A football goal: posts and a crossbar, with a net back from them.
func _goal(at: Vector3, along: Vector2, back: Vector2, wide: float, high: float) -> void:
	var a3 := Vector3(along.x, 0.0, along.y)
	var b3 := Vector3(back.x, 0.0, back.y)
	var basis := Basis(a3, Vector3.UP, a3.cross(Vector3.UP))
	var net := Props.LIGHT_GREY.lightened(0.3)
	for side in [-0.5, 0.5]:
		_kit.turned_box(at + a3 * wide * side + Vector3.UP * high * 0.5, Vector3(0.3, high, 0.3), basis, Props.WHITE, SceneryKit.SMOOTH)
		_kit.turned_box(at + a3 * wide * side + b3 * 1.25 + Vector3.UP * high * 0.5, Vector3(0.05, high, 2.5), basis, net, SceneryKit.SMOOTH)
	_kit.turned_box(at + Vector3.UP * (high - 0.15), Vector3(wide + 0.3, 0.3, 0.3), basis, Props.WHITE, SceneryKit.SMOOTH)
	_kit.turned_box(at + b3 * 1.25 + Vector3.UP * (high - 0.05), Vector3(wide, 0.05, 2.5), basis, net, SceneryKit.SMOOTH)
	for k in 9:
		_kit.turned_box(at + a3 * wide * (k / 8.0 - 0.5) + b3 * 2.5 + Vector3.UP * high * 0.5, Vector3(0.05, high, 0.05), basis, net, SceneryKit.SMOOTH)
	for k in 4:
		_kit.turned_box(at + b3 * 2.5 + Vector3.UP * high * (k + 1) / 4.0, Vector3(wide, 0.05, 0.05), basis, net, SceneryKit.SMOOTH)


## Where a stadium's field is drawn: inside the stands, all round the course.
static func field_area(path: TrackPath) -> Rect2:
	return hall_floor(path).grow(-FIELD_GAP)


## Draws a stadium theme's field on the ground under `material`: the
## pitch's lines, the oval, the diamond, the rink or the running track (see
## "field" in BrickShaders.BASEPLATE). The road covers whatever's under it.
static func field_lines(material: ShaderMaterial, path: TrackPath) -> void:
	var kind: String = theme_named(path.theme).get("stadium", "")
	if kind == "" or path.points.is_empty():
		return
	var area := field_area(path)
	var centre := area.get_center()
	TrackBuilder.make_fancy(material)
	material.set_shader_parameter("field", float(FIELDS.get(kind, 0)))
	material.set_shader_parameter("field_area", Color(centre.x, centre.y, area.size.x * 0.5, area.size.y * 0.5))


## The spot halfway across the grass between the road at sample `k` and other
## road out to one side (-1 left, 1 right), or INF if there's none close.
func _between(k: int, side: float, edge: float) -> Vector3:
	var p := track.points[k]
	# A split's branches reach further out than the road.
	var wider := 0.0 if not track.has_splits else track.outer_half(k) - track.width * 0.5
	edge += wider
	if not track.solids[k] or track.stickies[k] or p.y > TrackBuilder.RAISED or track.ups[k].y < 0.985:
		return Vector3.INF
	var fwd := Vector3(track.forwards[k].x, 0.0, track.forwards[k].z).normalized()
	var right := Vector3(track.rights[k].x, 0.0, track.rights[k].z).normalized() * side
	var nearest := INF
	var partner := -1
	var looked := {}
	var reach := 0.0
	while reach <= BARRIER_REACH:
		var probe := p + right * reach
		var key := Vector2i(floori(probe.x / 16.0), floori(probe.z / 16.0))
		reach += 8.0
		if looked.has(key):
			continue
		looked[key] = true
		for j in _hash.get(key, []):
			var along := absf(track.distances[j] - track.distances[k])
			if minf(along, track.length - along) < BARRIER_REACH * 1.5:
				continue
			var v := track.points[j] - p
			if absf(v.y) > 2.0 or absf(v.dot(fwd)) > 6.0:
				continue
			var across := v.dot(right)
			if across > edge and across < nearest:
				nearest = across
				partner = j
	if partner < 0 or nearest > BARRIER_REACH or track.distances[partner] < track.distances[k]:
		return Vector3.INF
	# Walls all along both bits of road already keep karts from cutting across.
	# A cut bend's inside is open, so it still needs the tire line.
	var here: TrackPiece = track.pieces[track.piece_of[k]]
	var there: TrackPiece = track.pieces[track.piece_of[partner]]
	if here.forced_walls() and not here.cut and there.forced_walls() and not there.cut:
		return Vector3.INF
	var there_wider := 0.0 if not track.has_splits else track.outer_half(partner) - track.width * 0.5
	var at := p + right * (nearest + wider - there_wider) * 0.5
	at = _grounded(at)
	# Not on any road (a crossing, say), or on a cut bend's dirt.
	if _near_other_road(at, edge - wider + 1.0, k, 0.0):
		return Vector3.INF
	for spot in keep_clear:
		if Vector2(spot[0].x - at.x, spot[0].z - at.z).length() < spot[1]:
			return Vector3.INF
	return at


## A small island for something beside the road to stand on, up in the sky.
## It isn't solid, so they're kept back far enough that a kart running wide
## is put back before it gets there.
func _pad(top: Vector3, radius: float) -> void:
	if _floating:
		_island(top, radius, 0, false)


## A floating island, with nothing solid in it (see Props.floating_island()).
func _island(top: Vector3, radius: float, trees: int, waterfall: bool) -> void:
	var solid := _kit.solids.size()
	Props.floating_island(_kit, top, radius, _rng, trees, waterfall)
	_kit.solids.resize(solid)


## Floating islands for a theme with no ground: big ones well below the road
## every so often, more all around at all heights, and clouds below it all.
## Near the road they sit well down, so a kart that goes off is put back
## before it could land on one. Ones well away from the road drop out in the
## distance and on lower graphics like the trees do.
func _sky_islands() -> void:
	var lowest := INF
	# How high the road is at each point seen from above, the lowest where it
	# passes over itself, to look up from the distance map.
	var heights := {}
	for p in track.points:
		lowest = minf(lowest, p.y)
		var flat := Vector2(p.x, p.z)
		heights[flat] = minf(heights.get(flat, INF), p.y)
	var islands: Array = [] # [top, radius]
	var room := func(top: Vector3, radius: float) -> bool:
		for other in islands:
			if Vector2(other[0].x - top.x, other[0].z - top.z).length() < other[1] + radius + 6.0 and absf(other[0].y - top.y) < radius + other[1]:
				return false
		for spot in _placed:
			var depth: float = spot[2] if spot.size() > 2 else 25.0
			if Vector2(spot[0].x - top.x, spot[0].z - top.z).length() < spot[1] + radius + 2.0 and top.y > spot[0].y - depth:
				return false
		return true
	# Under the road.
	var next := 0.0
	for k in track.points.size():
		if track.distances[k] < next or track.stickies[k] or track.ups[k].y < 0.9:
			continue
		var p := track.points[k]
		var radius := _rng.randf_range(10.0, 16.0)
		var top := p + track.rights[k] * _rng.randf_range(-8.0, 8.0) + Vector3.DOWN * _rng.randf_range(18.0, 30.0)
		if room.call(top, radius):
			islands.append([top, radius])
			_island(top, radius, 1 + _rng.randi() % 3, _rng.randf() < 0.4)
		next = track.distances[k] + _rng.randf_range(80.0, 120.0)
	# All around, nearer ones lower down.
	var cells := []
	for i in _dist.size():
		if _dist[i] > _road_clear and _dist[i] < REACH:
			cells.append(i)
	for i in range(cells.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var t = cells[i]
		cells[i] = cells[j]
		cells[j] = t
	var around := 0
	for i in cells:
		if around >= SKY_ISLANDS:
			break
		var d := _dist[i]
		var radius := _rng.randf_range(5.0, 9.0) + d * 0.08
		var c := _centre(i % _cols, i / _cols)
		var road: float = heights.get(_near[i], lowest)
		var gap := d - radius - track.width * 0.5
		var top := Vector3(c.x, road - _rng.randf_range(12.0, 24.0), c.y)
		if gap > 30.0:
			top.y = road + _rng.randf_range(-24.0, 10.0)
		if gap < 0.0 or not room.call(top, radius):
			continue
		islands.append([top, radius])
		around += 1
		_kit.far = gap > 30.0
		var trees := 0 if radius < 6.5 else 1 + _rng.randi() % 3
		var waterfall := radius > 8.0 and _rng.randf() < 0.35
		if _kit.far and not Graphics.draws_far(top):
			var kept := _kit
			_kit = SceneryKit.new()
			_island(top, radius, trees, waterfall)
			_kit = kept
		else:
			_island(top, radius, trees, waterfall)
	# Clouds below, spread across the whole course. They stay in the
	# distance, since you look down on them from all over.
	_kit.far = false
	var span := Vector2(_cols, _rows) * CELL
	var count := clampi(int(span.x * span.y / 5000.0), 12, SKY_CLOUDS)
	for n in count:
		var at := Vector3(_origin.x + _rng.randf() * span.x, lowest - _rng.randf_range(40.0, 60.0), _origin.y + _rng.randf() * span.y)
		Props.cloud(_kit, at, _rng.randf_range(18.0, 36.0), _rng)


## What lies in the gap of every jump on a course with this theme: "lava"
## by the volcano, "ice" on a ski jump in the snowy mountains, "hay" on the
## farm, "" for bare dust on the Moon and "water" everywhere else.
static func under_jump(id: String) -> String:
	var looks := theme_named(id)
	if looks.get("space_sky", false):
		return ""
	if looks.get("jump_hay", false):
		return "hay"
	if looks.get("peaks", false) and looks.get("floor", "") == "snow" or looks.get("floor", "") == "ice":
		return "ice"
	return "lava" if id.begins_with("volcano") else "water"


## Something nasty in the gap of every jump, as under_jump() says.
func _under_jumps() -> void:
	var under := under_jump(track.theme)
	var lava := under == "lava"
	var ice := under == "ice"
	var hay := under == "hay"
	if under == "":
		return
	for k in range(0, track.points.size(), 1):
		if track.solids[k]:
			continue
		var p := track.points[k]
		var flat_forward := Vector3(track.forwards[k].x, 0.0, track.forwards[k].z).normalized()
		var basis := Basis.looking_at(flat_forward, Vector3.UP)
		var size := Vector3(track.width + 6.0, 0.08, 1.2)
		var at := _grounded(p) + Vector3.UP * 0.04
		_placed.append([at, 3.0])
		if _covers_road(at, basis.x, size.x * 0.5 + 0.5, k):
			continue
		if hay:
			_kit.turned_box(at, size + Vector3(1.0, 0.0, 0.0), basis, Props.HAY.darkened(0.25), SceneryKit.SMOOTH)
			_kit.turned_box(at + Vector3.UP * 0.02, size, basis, Props.HAY, SceneryKit.BRICK)
		elif ice:
			_kit.turned_box(at, size + Vector3(1.0, 0.0, 0.0), basis, Props.WHITE, SceneryKit.SMOOTH)
			_kit.turned_box(at + Vector3.UP * 0.02, size - Vector3(4.0, 0.0, 0.0), basis, Color("#bfe3f2"), SceneryKit.WATER)
		else:
			_kit.turned_box(at, size + Vector3(1.0, 0.0, 0.0), basis, Props.BLACK if lava else Props.TAN, SceneryKit.SMOOTH)
			_kit.turned_box(at + Vector3.UP * 0.02, size, basis, Props.LAVA if lava else Props.WATER, SceneryKit.GLOW if lava else SceneryKit.WATER)
	if terrain != null:
		_lava_pits()
	if hay:
		_hay_jump()


## Whether something on the ground at `at`, reaching `half` metres each way
## along `across`, is on another stretch of road than the one at sample `own`.
## Road high enough to pass over it doesn't count.
func _covers_road(at: Vector3, across: Vector3, half: float, own: int) -> bool:
	var reach := half + TrackPath.KERB + 2.0
	for k in track.points.size():
		var p := track.points[k]
		if not track.solids[k] or p.y > at.y + JUMP_CLEAR:
			continue
		if Vector2(p.x - at.x, p.z - at.z).length() > reach + track.outer_half(k):
			continue
		var along := absf(track.distances[k] - track.distances[own])
		if minf(along, track.length - along) < TrackPiece.LANDING_END:
			continue
		var steps := ceili(half)
		for n in range(-steps, steps + 1):
			var spot := at + across * (half * n / steps)
			if track.lane_gap(k, Vector2(spot.x, spot.z)) < TrackPath.KERB + 1.0:
				return true
	return false


## Lava on the floor of each pit under a jump split's gap (see
## Terrain._dig_pits()), with a glow every few metres for the night.
func _lava_pits() -> void:
	for n in terrain.pits.size():
		var pit: Array = terrain.pits[n]
		var basis := Basis.looking_at(pit[1], Vector3.UP)
		var at: Vector3 = pit[0] + Vector3.UP * 0.1
		_kit.turned_box(at, Vector3(pit[2] + 5.0, 0.08, 1.4), basis, Props.BLACK, SceneryKit.SMOOTH)
		_kit.turned_box(at + Vector3.UP * 0.02, Vector3(pit[2] + 3.0, 0.08, 1.4), basis, Props.LAVA, SceneryKit.GLOW)
		# A jet of lava at one edge, to be seen from the road.
		if n % 3 == 0:
			var edge: Vector3 = basis.x * (pit[2] * 0.5 + 1.5) * (1.0 if n % 6 == 0 else -1.0)
			_kit.box(pit[0] + edge, Vector3(0.8, 12.0, 0.8), Props.LAVA, SceneryKit.GLOW, false)
		if n % 4 == 0:
			lamp_colours[lamps.size()] = GLOW_LIGHT.lava
			lamps.append(at + Vector3.UP * PAINT_LAMP_HEIGHT)


## A hay bale ramp: a row of round bales, two high at the lip, along each side
## of every jump from the start of its kicker to the end of its landing, with
## straw on the floor of the gap (see _under_jumps()). Nothing here is solid.
func _hay_jump() -> void:
	var count := track.points.size()
	var k := 1
	while k < count:
		if track.solids[k] or not track.solids[k - 1]:
			k += 1
			continue
		var first := k
		var last := k
		while last + 1 < count and not track.solids[last + 1]:
			last += 1
		var from := first - 1
		var travelled := 0.0
		while from > 0 and travelled < TrackPiece.KICKER_END:
			travelled += track.points[from].distance_to(track.points[from - 1])
			from -= 1
		var to := last + 1
		travelled = 0.0
		while to < count - 1 and travelled < TrackPiece.LANDING_END - TrackPiece.LANDING_START:
			travelled += track.points[to].distance_to(track.points[to + 1])
			to += 1
		var since := BALE_EVERY
		for j in range(from, to + 1):
			if j > from:
				since += track.points[j].distance_to(track.points[j - 1])
			if since < BALE_EVERY:
				continue
			since = 0.0
			var forward := Vector3(track.forwards[j].x, 0.0, track.forwards[j].z).normalized()
			var right := forward.cross(Vector3.UP)
			var lie := Basis.looking_at(forward, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			var out := track.width * 0.5 + TrackPath.KERB + 1.0
			for side in [-1.0, 1.0]:
				var spot: Vector3 = track.points[j] + right * side * out
				var low: float = ground.call(spot.x, spot.z)
				if _covers_road(Vector3(spot.x, low, spot.z), right, 1.0, j):
					continue
				var top: float = maxf(track.points[j].y, low)
				_kit.turned_cylinder(Vector3(spot.x, low + 0.6, spot.z), 0.6, 1.4, lie, Props.HAY, SceneryKit.BRICK)
				if top > low + 0.8:
					_kit.turned_cylinder(Vector3(spot.x, low + 1.6, spot.z), 0.6, 1.4, lie, Props.HAY.darkened(0.06), SceneryKit.BRICK)
		_placed.append([track.points[(first + last) / 2], 3.0])
		k = last + 1


## Big snowy peaks in a ring far out round the course, their feet past the
## edge of the ground so the view goes all the way to the mountains. None of
## them is solid and none of them breaks.
func _far_peaks() -> void:
	var low := Vector2(INF, INF)
	var high := -Vector2(INF, INF)
	for p in track.points:
		low = low.min(Vector2(p.x, p.z))
		high = high.max(Vector2(p.x, p.z))
	var middle := (low + high) * 0.5
	var half := (high - low) * 0.5 + Vector2.ONE * (REACH + 45.0 + 70.0)
	var half_out := half
	var level := _far_level(middle, (high - low) * 0.5 + Vector2.ONE * (REACH + 45.0))
	var count := 18
	for k in count:
		var a := TAU * (k + _rng.randf_range(-0.25, 0.25)) / count
		var dir := Vector2(cos(a), sin(a))
		# Out to the edge of a box round the course, then further out.
		var reach := minf(half.x / maxf(absf(dir.x), 0.01), half.y / maxf(absf(dir.y), 0.01))
		var spot := middle + dir * (reach + _rng.randf_range(0.0, 140.0))
		var at := Vector3(spot.x, level - 5.0, spot.y)
		half_out = half_out.max((spot - middle).abs())
		# A lower graphics setting leaves some out, like far fillers. Marking
		# them far would hide them all, as they're always out of a far cell's range.
		if Graphics.draws_far(at):
			Props.snowy_peak(_kit, at, _rng, _rng.randf_range(1.6, 2.8), false)
		else:
			Props.snowy_peak(SceneryKit.new(), at, _rng, _rng.randf_range(1.6, 2.8), false)
	_far_floor(middle, half_out + Vector2.ONE * 150.0, level)


## Red mesas and buttes in a ring far out round the course, like
## _far_peaks(). None of them is solid and none of them breaks.
func _far_mesas() -> void:
	var low := Vector2(INF, INF)
	var high := -Vector2(INF, INF)
	for p in track.points:
		low = low.min(Vector2(p.x, p.z))
		high = high.max(Vector2(p.x, p.z))
	var middle := (low + high) * 0.5
	# A theme can bring them in closer, past the scenery but still clear of
	# everything else.
	var out: float = theme.get("mesas_out", 70.0)
	var half := (high - low) * 0.5 + Vector2.ONE * (REACH + 45.0 + out)
	var half_out := half
	var level := _far_level(middle, (high - low) * 0.5 + Vector2.ONE * (REACH + 45.0))
	var count := 16
	for k in count:
		var a := TAU * (k + _rng.randf_range(-0.25, 0.25)) / count
		var dir := Vector2(cos(a), sin(a))
		var reach := minf(half.x / maxf(absf(dir.x), 0.01), half.y / maxf(absf(dir.y), 0.01))
		var spot := middle + dir * (reach + _rng.randf_range(0.0, 160.0))
		var at := Vector3(spot.x, level - 1.0, spot.y)
		half_out = half_out.max((spot - middle).abs())
		var kit := _kit if Graphics.draws_far(at) else SceneryKit.new()
		if k % 3 == 1:
			Props.butte(kit, at, _rng, _rng.randf_range(1.4, 2.0), false)
		else:
			Props.mesa(kit, at, _rng, _rng.randf_range(1.6, 2.6), false)
	_far_floor(middle, half_out + Vector2.ONE * 150.0, level)


## Tall rock towers with jungle on top in a ring far out round the course,
## like _far_peaks(). None of them is solid and none of them breaks.
func _far_karsts() -> void:
	var low := Vector2(INF, INF)
	var high := -Vector2(INF, INF)
	for p in track.points:
		low = low.min(Vector2(p.x, p.z))
		high = high.max(Vector2(p.x, p.z))
	var middle := (low + high) * 0.5
	var half := (high - low) * 0.5 + Vector2.ONE * (REACH + 45.0 + 90.0)
	var half_out := half
	var level := _far_level(middle, (high - low) * 0.5 + Vector2.ONE * (REACH + 45.0))
	var count := 16
	for k in count:
		var a := TAU * (k + _rng.randf_range(-0.3, 0.3)) / count
		var dir := Vector2(cos(a), sin(a))
		var reach := minf(half.x / maxf(absf(dir.x), 0.01), half.y / maxf(absf(dir.y), 0.01))
		var spot := middle + dir * (reach + _rng.randf_range(0.0, 180.0))
		var at := Vector3(spot.x, level - 1.0, spot.y)
		half_out = half_out.max((spot - middle).abs())
		var kit := _kit if Graphics.draws_far(at) else SceneryKit.new()
		Props.karst(kit, at, _rng, _rng.randf_range(1.3, 2.4), false)
	_far_floor(middle, half_out + Vector2.ONE * 150.0, level)


## Tall towers with lit windows in a ring far out round the course, like
## _far_peaks(). None of them is solid and none of them breaks.
func _far_skyline() -> void:
	var low := Vector2(INF, INF)
	var high := -Vector2(INF, INF)
	for p in track.points:
		low = low.min(Vector2(p.x, p.z))
		high = high.max(Vector2(p.x, p.z))
	var middle := (low + high) * 0.5
	var half := (high - low) * 0.5 + Vector2.ONE * (REACH + 30.0)
	var half_out := half
	var level := _far_level(middle, (high - low) * 0.5 + Vector2.ONE * (REACH + 30.0))
	var count := 30
	for k in count:
		var a := TAU * (k + _rng.randf_range(-0.35, 0.35)) / count
		var dir := Vector2(cos(a), sin(a))
		var reach := minf(half.x / maxf(absf(dir.x), 0.01), half.y / maxf(absf(dir.y), 0.01))
		var spot := middle + dir * (reach + _rng.randf_range(0.0, 120.0))
		var at := Vector3(spot.x, level - 1.0, spot.y)
		half_out = half_out.max((spot - middle).abs())
		var kit := _kit if Graphics.draws_far(at) else SceneryKit.new()
		var w := _rng.randf_range(14.0, 26.0)
		var h := _rng.randf_range(40.0, 110.0)
		var colour: Color = Props.CITY_WALLS[_rng.randi() % Props.CITY_WALLS.size()].darkened(0.15)
		kit.box(at, Vector3(w, h, w * _rng.randf_range(0.7, 1.0)), colour, SceneryKit.WINDOWS, false)
		if _rng.randf() < 0.5:
			kit.box(at + Vector3.UP * h, Vector3(w * 0.6, h * 0.25, w * 0.6), colour, SceneryKit.WINDOWS, false)
	_far_floor(middle, half_out + Vector2.ONE * 150.0, level)


## How high the far ring and the ground under it go: a metre below the lowest
## ground on the baseplate, which is the whole box of `half` round `middle`,
## or the road. On a map it's a metre below the edge of the ground, which
## eases down to its lowest edge point (see Terrain.rim).
func _far_level(middle: Vector2, half: Vector2) -> float:
	if _mapped():
		return terrain.rim - 1.0
	var lowest := 0.0
	for p in track.points:
		lowest = minf(lowest, p.y - 1.0)
	var x := middle.x - half.x
	while x <= middle.x + half.x:
		var z := middle.y - half.y
		while z <= middle.y + half.y:
			lowest = minf(lowest, ground.call(x, z))
			z += 8.0
		x += 8.0
	return lowest - 1.0


## Plain ground in the theme's colour from the edge of the baseplate out past
## the far ring, with its top at `level`, so the far peaks or mesas stand on
## something. A jungle floor's is darker and browner, about as the leaves and
## dirt look from far off (see BrickShaders.BASEPLATE).
func _far_floor(middle: Vector2, half: Vector2, level: float) -> void:
	var colour := Color(theme.get("ground", "#4b9f4a"))
	if theme.get("litter", false):
		colour = (colour.srgb_to_linear() * 0.78).lerp(Color(0.34, 0.25, 0.15).srgb_to_linear(), 0.3).linear_to_srgb()
	if not _mapped():
		_kit.box(Vector3(middle.x, level - 1.0, middle.y), Vector3(half.x * 2.0, 1.0, half.y * 2.0), colour, SceneryKit.PLAIN, false)
		return
	# On a map the ground inside can dip below the far floor, so it's a frame
	# round the ground's grid instead of one slab under everything.
	var lo := terrain.origin
	var hi := terrain.origin + Vector2(terrain.cols - 1, terrain.rows - 1) * Terrain.CELL
	var outer_lo := middle - half
	var outer_hi := middle + half
	for part: Rect2 in [
		Rect2(outer_lo, Vector2(outer_hi.x - outer_lo.x, lo.y - outer_lo.y)),
		Rect2(Vector2(outer_lo.x, hi.y), Vector2(outer_hi.x - outer_lo.x, outer_hi.y - hi.y)),
		Rect2(Vector2(outer_lo.x, lo.y), Vector2(lo.x - outer_lo.x, hi.y - lo.y)),
		Rect2(Vector2(hi.x, lo.y), Vector2(outer_hi.x - hi.x, hi.y - lo.y)),
	]:
		if part.size.x > 0.0 and part.size.y > 0.0:
			var centre := part.get_center()
			_kit.box(Vector3(centre.x, level - 1.0, centre.y), Vector3(part.size.x, 1.0, part.size.y), colour, SceneryKit.PLAIN, false)


## Whether the ground comes from the course's own map.
func _mapped() -> bool:
	return terrain != null and track.ground != null


## What the pit building looks like on this theme (see Props.pit_building()).
func _pit_style() -> String:
	if theme.get("peaks", false):
		return "alpine"
	if theme.get("mesas", false):
		return "western"
	if theme.get("karsts", false):
		return "jungle"
	if theme.get("skyline", false):
		return "city"
	return ""


## The grandstand and the pit building face each other across the start
## straight, with flags along it. The grandstand goes on the side with more
## room. On some courses other road comes back right beside the start
## straight, so each one is only built where it's clear of all of it, and
## left out if there's no room either side.
func _start_area(edge: float) -> void:
	var frame := track.frame_at(8.0)
	var fwd := -frame.basis.z
	var right := frame.basis.x
	var start_k := track._index_before(8.0)
	var sides: Array[float] = [1.0, -1.0]
	if _distance_at(frame.origin - right * (edge + 12.0)) > _distance_at(frame.origin + right * (edge + 12.0)):
		sides = [-1.0, 1.0]
	var built := 0
	for side in sides:
		if built == 2:
			break
		var front: Vector3 = frame.origin + right * side * (edge + 3.0) - fwd * 4.0
		front = _grounded(front)
		# The building goes back away from the road, so that's the way to look.
		if not _clear_of_other_road(front, fwd, right * side, 32.0, 8.0, start_k):
			continue
		var middle := front + right * side * 7.0
		if _painted(middle, 7.0) or _painted(middle + fwd * 12.0, 7.0) or _painted(middle - fwd * 12.0, 7.0):
			continue
		_kit.begin("grandstand" if built == 0 else "pit_building", false)
		if built == 0:
			Props.grandstand(_kit, front, 30.0, _facing_for(-right * side), _rng)
		else:
			Props.pit_building(_kit, front, 30.0, _facing_for(-right * side), _pit_style())
		_kit.done()
		# Two islands side by side under it, kept well back from the road.
		for along: float in [-8.0, 8.0]:
			_pad(front + right * side * 7.0 + fwd * along + Vector3.DOWN * 0.1, 11.0)
		_placed.append([front + right * side * 3.5, 17.0])
		built += 1
	if _floating:
		return
	for k in 4:
		for side in [-1.0, 1.0]:
			var at: Vector3 = frame.origin + fwd * (18.0 + k * 6.0) + right * side * (edge + 1.5)
			at = _grounded(at)
			# The start straight can bend soon after the line, so check all the
			# road, not just other bits of it.
			if not _near_other_road(at, edge + 1.0, start_k, 0.0) and not _on_strip(at, 1.0) and not _painted(at, 1.0):
				_kit.begin("flag", true)
				Props.flag(_kit, at, [Props.RED, Props.YELLOW, Props.BLUE, Props.GREEN][k])
				_kit.done()


## Whether a building `length` long and `depth` deep, with its front middle at
## `front` running along `along` and going back along `back`, stays clear of
## every bit of road, including the start straight it faces (which isn't
## always straight all the way along).
func _clear_of_other_road(front: Vector3, along: Vector3, back: Vector3, length: float, depth: float, own: int) -> bool:
	var edge := track.width * 0.5 + TrackPath.KERB + RUNOFF
	var x := -length * 0.5
	while x <= length * 0.5:
		for d in [0.0, depth * 0.5, depth]:
			if _near_other_road(front + along * x + back * d, edge, own, 0.0) or _on_strip(front + along * x + back * d, 3.0):
				return false
		x += 4.0
	return true


# The theme.

func _place_landmark(prop: String) -> void:
	var room: float = Props.ROOM.get(prop, 3.0)
	var best := Vector3.INF
	var best_score := -INF
	for y in _rows:
		for x in _cols:
			var d := _dist[y * _cols + x]
			if d < _road_clear + room or d > _road_clear + room + 45.0:
				continue
			var c := _centre(x, y)
			var at := Vector3(c.x, 0.0, c.y)
			if not _free(at, room) or not _inside_hall(at, room):
				continue
			# Close enough to the road to be seen, with a little randomness so
			# they don't all line up the same way.
			var score := -absf(d - (_road_clear + room + 8.0)) + _rng.randf() * 10.0
			if score > best_score:
				best_score = score
				best = at
	if best != Vector3.INF:
		_add(prop, best)


## Ferns, saplings and the like packed along the road on both sides, after
## the fillers, in whatever room they left.
func _undergrowth() -> void:
	var plants: Dictionary = theme.get("undergrowth", {})
	var total := 0
	for w in plants.values():
		total += w
	if total == 0:
		return
	var cells := []
	# Plants that aren't solid can stand closer than the runoff.
	var runoff: float = theme.get("undergrowth_from", RUNOFF)
	var first := _road_clear - RUNOFF + runoff + (0.0 if theme.has("undergrowth_from") else 1.0)
	for i in _dist.size():
		if _dist[i] > first and _dist[i] < _road_clear + UNDERGROWTH_REACH:
			cells.append(i)
	for i in range(cells.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var t = cells[i]
		cells[i] = cells[j]
		cells[j] = t
	# Where there's a cap, plants nearest the road go first, so they line it.
	if theme.has("undergrowth_from"):
		var keyed := {}
		for i in cells:
			keyed[i] = _dist[i] + _rng.randf() * 3.0
		cells.sort_custom(func(a, b): return keyed[a] < keyed[b])
	_kit.far = true
	var count := 0
	var most: int = theme.get("undergrowth_max", MAX_UNDERGROWTH)
	for i in cells:
		if count >= most:
			break
		var pick := _rng.randi() % total
		var prop := ""
		for name in plants:
			pick -= plants[name]
			if pick < 0:
				prop = name
				break
		var c := _centre(i % _cols, i / _cols)
		var at := Vector3(c.x + _rng.randf_range(-1.5, 1.5), 0.0, c.y + _rng.randf_range(-1.5, 1.5))
		if _free(at, Props.ROOM.get(prop, 3.0), runoff) and _inside_hall(at, Props.ROOM.get(prop, 3.0)):
			_add(prop, at)
			count += 1
	_kit.far = false


func _fill() -> void:
	var fillers: Dictionary = theme.get("fillers", {})
	var total := 0
	for w in fillers.values():
		total += w
	if total == 0:
		return
	var cells := []
	var reach: float = theme.get("filler_reach", REACH * 0.8)
	for i in _dist.size():
		if _dist[i] > _road_clear + 1.5 and _dist[i] < _road_clear + reach:
			cells.append(i)
	# Shuffle with our own seed, so it's the same every time.
	for i in range(cells.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var t = cells[i]
		cells[i] = cells[j]
		cells[j] = t
	_kit.far = true
	var count := 0
	var most: int = theme.get("filler_max", MAX_FILLERS)
	for i in cells:
		if count >= most:
			break
		# Denser near the road, where you can see it.
		var d := _dist[i] - _road_clear
		if _rng.randf() > 0.75 - d / (REACH * 1.5):
			continue
		var pick := _rng.randi() % total
		var prop := ""
		for name in fillers:
			pick -= fillers[name]
			if pick < 0:
				prop = name
				break
		var c := _centre(i % _cols, i / _cols)
		var at := Vector3(c.x + _rng.randf_range(-1.0, 1.0), 0.0, c.y + _rng.randf_range(-1.0, 1.0))
		if _free(at, Props.ROOM.get(prop, 3.0)) and _inside_hall(at, Props.ROOM.get(prop, 3.0)):
			# Far off, where nothing can hit it, a lower graphics setting
			# leaves some out (see Graphics). It's still made, into a kit
			# that's thrown away, so everything after it comes out the same.
			if _dist[i] > SOLID_REACH + Props.ROOM.get(prop, 3.0) and not Graphics.draws_far(at):
				var kept := _kit
				_kit = SceneryKit.new()
				_add(prop, at)
				_kit = kept
			else:
				_add(prop, at)
			count += 1
	_kit.far = false
