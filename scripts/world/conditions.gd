class_name Conditions
extends RefCounted

## The weather and the time of day for a race. They're picked before it
## starts and stay the same all race. Left to chance, they suit the course:
## snowy courses mostly snow, the Alps often, deserts get dust storms and
## never rain, canyons are mostly clear with dust and hardly any rain, jungles
## often rain or fog and never snow or dust, cities are always at night with
## rain and fog now and then, up in the sky it's mostly clear with some fog
## and hardly ever snow, and beaches are mostly sunny. Halls are always the
## same, since they're indoors.
##
## A race's conditions travel online as a dictionary, worked out once by the
## host, so everyone races in the same weather with the same puddles.

const WEATHERS := ["clear", "rain", "snow", "fog", "storm", "dust"]
const TIMES := ["morning", "day", "evening", "dusk", "night"]
const RANDOM := "random"
## Race settings keep "random" for Course default so older saves and hosts agree.
const RANDOM_ANY := "random_any"
const WEATHER_PICKS := [RANDOM, RANDOM_ANY] + WEATHERS
const TIME_PICKS := [RANDOM, RANDOM_ANY] + TIMES

## What each kind is called on the screen.
const WEATHER_NAMES := {
	"random": "Random", "clear": "Clear", "rain": "Rain", "snow": "Snow",
	"fog": "Fog", "storm": "Storm", "dust": "Dust storm",
}
const TIME_NAMES := {
	"random": "Random", "morning": "Morning", "day": "Day", "evening": "Evening",
	"dusk": "Dusk", "night": "Night",
}

## Each course theme's climate. Any theme not here is temperate.
const CLIMATE_OF := {
	"frost": "snowy", "polar_plain": "snowy", "polar_glacier": "snowy", "polar_fjord": "snowy", "polar_night": "snowy",
	"alps_meadow": "alpine", "alps_snow": "alpine", "alps_lake": "alpine", "alps_pass": "alpine",
	"varmland": "nordic", "trondelag": "nordic",
	"desert": "desert", "park_desert": "desert",
	"canyon_cactus": "canyon", "canyon_ranch": "canyon", "canyon_mesa": "canyon", "canyon_mine": "canyon",
	"jungle_canopy": "jungle", "jungle_falls": "jungle", "jungle_temple": "jungle", "jungle_swamp": "jungle",
	"city_tokyo": "city", "city_dubai": "city", "city_london": "city", "city_bangkok": "city",
	"sky": "sky", "sky_isles": "sky", "sky_falls": "sky", "sky_port": "sky", "sky_balloons": "sky",
	"golden_hills": "dry", "mine": "dry",
	"gran_canaria": "beach", "sardinia": "beach", "malta": "beach", "trulli": "beach", "island": "beach",
	"brittany": "coastal", "phillip_island": "coastal", "delta": "coastal", "kent_downs": "coastal",
	"volcano": "volcanic", "volcano_ash": "volcanic", "volcano_bluffs": "volcanic", "volcano_caldera": "volcanic", "volcano_night": "volcanic",
	"space": "space",
	"moon_base": "lunar", "moon_leap": "lunar", "moon_rim": "lunar",
	"hall_red": "indoor", "hall_green": "indoor", "hall_blue": "indoor", "hall_neon": "indoor",
	"stadium_arena": "indoor", "stadium_ice": "indoor",
}

## Themes (or climates) always raced at one time of day, whatever the player
## picks. The weather's still left to chance.
const FIXED_TIMES := {"city": "night"}

## How likely each weather is in each climate, in the order of WEATHERS:
## clear, rain, snow, fog, storm, dust.
const WEATHER_ODDS := {
	"temperate": [55, 20, 5, 10, 10, 0],
	"coastal": [40, 30, 3, 15, 12, 0],
	"nordic": [40, 10, 35, 15, 0, 0],
	"snowy": [30, 0, 60, 10, 0, 0],
	"alpine": [35, 8, 40, 12, 5, 0],
	"beach": [82, 8, 0, 3, 7, 0],
	"desert": [65, 0, 0, 0, 0, 35],
	"canyon": [62, 3, 0, 3, 7, 25],
	"jungle": [36, 30, 0, 20, 14, 0],
	"city": [55, 22, 3, 12, 6, 2],
	"sky": [68, 8, 2, 16, 6, 0],
	"dry": [70, 0, 0, 5, 10, 15],
	"volcanic": [55, 0, 0, 25, 20, 0],
	"space": [85, 0, 0, 15, 0, 0],
	"lunar": [100, 0, 0, 0, 0, 0],
}
## And each time of day, in the order of TIMES.
const TIME_ODDS := [20, 35, 20, 13, 12]

## How much the road grips and drags in each weather, times what it would
## dry.
## How strong the lamps are when they're on by day (see lamp_strength()).
const DAY_LAMPS := 0.35
const GRIP := {"rain": 0.78, "storm": 0.72, "snow": 0.62, "dust": 0.9}
const DRAG := {"snow": 1.25, "dust": 1.1}

var weather := "clear"
var time := "day"
## For anything else left to chance in the race, like where the puddles are.
var seed := 0
## Whether it's a hall, where the weather and time never change anything.
var indoor := false
## Whether the course always has this time of day, so records still count.
var time_fixed := false


## A clear day, the way every race used to be.
static func clear_day() -> Conditions:
	return Conditions.new()


## Works out the conditions for a race on a course with this theme. A pick
## of RANDOM uses the usual odds. RANDOM_ANY gives every option equal odds.
static func resolve(theme: String, weather_pick: String, time_pick: String, chance_seed: int) -> Conditions:
	var c := Conditions.new()
	c.seed = chance_seed
	var climate: String = CLIMATE_OF.get(theme, "temperate")
	if climate == "indoor":
		c.indoor = true
		return c
	var rng := RandomNumberGenerator.new()
	rng.seed = chance_seed
	c.weather = _roll(weather_pick, WEATHERS, WEATHER_ODDS[climate], rng)
	c.time = _roll(time_pick, TIMES, TIME_ODDS, rng)
	return c


static func _roll(pick: String, choices: Array, odds: Array, rng: RandomNumberGenerator) -> String:
	if choices.has(pick):
		return pick
	if pick == RANDOM_ANY:
		return choices[rng.randi_range(0, choices.size() - 1)]
	return choices[rng.rand_weighted(PackedFloat32Array(odds))]


## Applies the course settings and time lock before rolling the race conditions.
static func for_race(theme: String, weather_pick: String, time_pick: String,
		course_weather: String, course_time: String, lock_time: bool, chance_seed: int,
		time_trial := false) -> Conditions:
	var fixed := fixed_time(theme, course_time, lock_time)
	var weather := picked(weather_pick, course_weather)
	var time := picked(time_pick, course_time, fixed)
	if time_trial:
		weather = "clear" if weather == RANDOM else weather
		time = "day" if time == RANDOM else time
	var conditions := resolve(theme, weather, time, chance_seed)
	conditions.time_fixed = fixed != ""
	return conditions


## The pick to use: a `fixed` one if the course has one (see fixed_time()),
## then the player's own if they made one, then the course's, then RANDOM.
static func picked(player_pick: String, course_pick: String, fixed := "") -> String:
	if fixed != "":
		return fixed
	if player_pick != RANDOM and player_pick != "":
		return player_pick
	if course_pick != RANDOM and course_pick != "":
		return course_pick
	return RANDOM


## The time of day a course always has, or "" if it's up to the player. Its
## theme can set one (FIXED_TIMES), or the course itself with `fixed` and a
## time picked.
static func fixed_time(theme: String, course_time: String, fixed: bool) -> String:
	if FIXED_TIMES.has(theme):
		return FIXED_TIMES[theme]
	if FIXED_TIMES.has(CLIMATE_OF.get(theme, "")):
		return FIXED_TIMES[CLIMATE_OF[theme]]
	if fixed and TIMES.has(course_time):
		return course_time
	return ""


## The pick after this one, for a button that goes through the race options.
static func next_pick(now: String, choices: Array) -> String:
	return choices[(choices.find(now) + 1) % choices.size()]


static func race_pick_label(pick: String, is_weather: bool) -> String:
	var kind := "weather" if is_weather else "time"
	if pick == RANDOM_ANY:
		return "Random " + kind
	var names := WEATHER_NAMES if is_weather else TIME_NAMES
	if pick == RANDOM or not names.has(pick):
		return "Course " + kind
	return names[pick]


## How a pair of picks reads, like "Rain, dusk".
static func pick_name(weather: String, time: String) -> String:
	return "%s, %s" % [WEATHER_NAMES.get(weather, "Random"), TIME_NAMES.get(time, "Random").to_lower()]


static func from_dict(data: Dictionary) -> Conditions:
	var c := Conditions.new()
	c.weather = str(data.get("weather", "clear"))
	c.time = str(data.get("time", "day"))
	c.seed = int(data.get("seed", 0))
	c.indoor = bool(data.get("indoor", false))
	c.time_fixed = bool(data.get("time_fixed", false))
	return c


func to_dict() -> Dictionary:
	var out := {"weather": weather, "time": time, "seed": seed, "indoor": indoor}
	if time_fixed:
		out.time_fixed = true
	return out


## Whether it's dark enough that lamps and kart lights come on.
func dark() -> bool:
	return not indoor and (time in ["dusk", "night"] or weather in ["storm", "fog", "dust"])


## Whether kart headlights light the road: only at dusk and at night. By day
## in a storm, fog or dust the lights are on but the beam isn't drawn.
func beams() -> bool:
	return dark() and time in ["dusk", "night"]


## How strong the course's lamps shine: fully at dusk and at night, and
## only a little in a storm, fog or dust by day, when there's daylight too.
func lamp_strength() -> float:
	if not dark():
		return 0.0
	return 1.0 if time in ["dusk", "night"] else DAY_LAMPS


## How much the road grips, and drags, times what it would in the dry.
func grip() -> float:
	return 1.0 if indoor else GRIP.get(weather, 1.0)


func drag() -> float:
	return 1.0 if indoor else DRAG.get(weather, 1.0)


## How wet the road is, from 0 to 1.
func wet() -> float:
	if indoor:
		return 0.0
	# A snowy road's been cleared, so it's wet too.
	return {"rain": 0.8, "storm": 1.0, "snow": 0.55}.get(weather, 0.0)


## How much snow lies about, from 0 to 1.
func snow() -> float:
	return 1.0 if weather == "snow" and not indoor else 0.0


## How it reads on the screen, like "Rain at dusk".
func describe() -> String:
	if indoor:
		return "Indoors"
	return "%s, %s" % [WEATHER_NAMES[weather], TIME_NAMES[time].to_lower()]


## Outdoor records use one set of conditions, a clear day or a clear spell at
## the course's own time. Halls are unaffected by weather.
func records_allowed() -> bool:
	return indoor or (weather == "clear" and (time == "day" or time_fixed))
