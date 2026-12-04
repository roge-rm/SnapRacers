class_name GrandPrix
extends RefCounted

## A Grand Prix, the races of one cup in a row. That's four for the game's cups
## and 2 to 8 for a cup of your own (see CupDesign).
##
## Everyone scores points for where they finish each race, and whoever has the
## most after the last race wins the cup. From the second race on the grid
## starts in reverse order of the points, so the leader starts at the back.

const CUPS := "res://data/grand_prix.json"
## Points for first place, second place and so on down to eighth.
const POINTS := [15, 12, 10, 8, 6, 4, 2, 1]

## The cup: { "id", "name", "paths": [each race's course file] }.
var cup: Dictionary
## Which race of the cup is next, counting from 0.
var round := 0
## Points so far, by racer name.
var points := {}
## Stable unique race labels for the whole cup.
var race_names := RaceNames.new()
## Each race's finishing order so far, as lists of names.
var results: Array = []
## The AI drivers for the whole cup, by roster key or pick key for your own
## (see Game.ai_field()), drawn at the start.
var drivers: Array[String] = []
## The stock kart each AI driver races the whole cup in, as { driver: kart }.
var karts := {}
## The kart you started the cup in (see Game.kart_choice()).
var player_kart := ""
## For two on this phone in split screen, and the kart player 2 started in.
var two := false
var player_two_kart := ""
## Who each player drives as for the whole cup, as pick keys (see
## CharacterDesign.for_key()).
var player_driver := ""
var player_two_driver := ""
## The names of the people racing, player 1 first, as the races know them.
var people: Array = []
## Online, the kart and driver each racer last raced in, as
## { name: [kart dict, driver dict] }, kept for anyone who leaves mid-cup.
var designs := {}
## The AI drivers' pecking order for the whole cup, as { driver: rank }.
var ranks := {}
## How good the AI drivers are, for the whole cup (see Difficulty).
var difficulty := Difficulty.DEFAULT
## The weather and time of day picked for the cup. Left to chance, each race
## gets its own (see Conditions).
var weather := Conditions.RANDOM
var time := Conditions.RANDOM
## The power-ups the cup's races have. Empty is no items.
var items: Array[String] = Powerups.kinds()
## Reverse and mirrored, for every race of the cup.
var reversed := false
var mirrored := false

static var _cups: Array = []


## Every cup, as { "id", "name", "tracks": [track ids] }, easiest first.
static func cups() -> Array:
	if _cups.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string(CUPS))
		if typeof(data) == TYPE_DICTIONARY:
			_cups = data.get("cups", [])
	return _cups


## The game's cups on one page of the cup screen, "classic" or "world", in
## their order in the file. A cup with no page is a classic one.
static func cups_on(page: String) -> Array:
	return cups().filter(func(c): return str(c.get("page", "classic")) == page)


## One of the game's cups, with its courses' files.
static func cup_by_id(id: String) -> Dictionary:
	for c in cups():
		if c.id == id:
			var out: Dictionary = c.duplicate()
			out["paths"] = c.tracks.map(func(t): return Tracks.path_of(t))
			return out
	return {}


## A Grand Prix of one of the game's cups by its id, or of a cup like
## CupDesign.to_cup() makes.
func _init(which: Variant = "") -> void:
	cup = which if which is Dictionary else cup_by_id(str(which))


## Each race's course id, in order.
func track_ids() -> Array:
	return cup.get("paths", []).map(func(p): return Tracks.id_of(p))


func track_path() -> String:
	var paths: Array = cup.get("paths", [])
	return paths[mini(round, paths.size() - 1)]


func finished() -> bool:
	return round >= track_ids().size()


## Adds a race's finishing order (names, winner first) and moves on to the
## next race.
func add_results(order: Array) -> void:
	results.append(order.duplicate())
	for i in order.size():
		points[order[i]] = points.get(order[i], 0) + (POINTS[i] if i < POINTS.size() else 0)
	round += 1


## Everyone and their points, most points first. Ties go to whoever did
## better in the last race.
func standings() -> Array:
	var names := points.keys()
	var last: Array = results[-1] if not results.is_empty() else []
	names.sort_custom(func(a, b) -> bool:
		if points[a] != points[b]:
			return points[a] > points[b]
		return last.find(a) < last.find(b))
	return names.map(func(n): return [n, points[n]])


## Where each racer starts the next race, front of the grid first. The first
## race keeps the usual order, with the player at the back.
func grid_order() -> Array:
	var order := standings().map(func(s): return s[0])
	order.reverse()
	return order


## The best place any of the people has in the standings, or 0.
func best_place() -> int:
	var names := standings().map(func(s): return s[0])
	var best := 0
	for name in people:
		var place: int = names.find(name) + 1
		if place > 0 and (best == 0 or place < best):
			best = place
	return best
