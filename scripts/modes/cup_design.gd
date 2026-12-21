class_name CupDesign
extends RefCounted

## A Grand Prix cup of your own, with a name and 2 to 8 races in order on the
## game's courses and ones you've built.
##
## It's saved as one file in user://cups with every course in it, so it can be
## sent to other players as it is. The game's own courses are raced from the
## game, and yours from the copy in the cup, so changing a course later doesn't
## change a cup you've already made with it.

const FOLDER := "user://cups"
## Where the courses in a cup are put to be raced.
const PLAYING := "user://cups/playing"
const FEWEST := 2
const MOST := 8
## What problem() found for each cup, kept between runs as "version md5" of
## the cup's file -> the problem, or "" when it's ready. Checking builds every
## course of yours in it, so it's slow. Only the newest MOST_KNOWN are kept.
const KNOWN := "user://pictures/cup_problems.json"
const MOST_KNOWN := 500

static var _known := {}
static var _known_loaded := false
## Cups being checked on other threads, by key: [task id, what it gives back in].
static var _checking := {}

var name := "My cup"
var made_by := ""
## The id of the game's cup whose trophy this cup awards, an extra trophy's
## id (TrophyModel.EXTRAS), or "" for the one picked from its name. An id
## that's neither counts as "".
var trophy := ""
## The races in order, each { "from": where the course came from, "course":
## the course itself }.
var races: Array = []
## The power-ups its races have, or null for every one. Empty is no items.
var items: Variant = null


static func from_dict(data: Dictionary) -> CupDesign:
	var c := CupDesign.new()
	c.name = str(data.get("name", "My cup"))
	c.made_by = str(data.get("made_by", ""))
	c.trophy = data.trophy if data.get("trophy") is String else ""
	c.set_items(data.get("items"))
	for race in data.get("races", []):
		if race is Dictionary and race.get("course") is Dictionary:
			c.races.append({"from": str(race.get("from", "")), "course": race.course.duplicate(true)})
	return c


func to_dict() -> Dictionary:
	var out := {"name": name, "made_by": made_by, "races": races.duplicate(true)}
	if trophy != "":
		out["trophy"] = trophy
	if items != null:
		out["items"] = items.duplicate()
	return out


## Sets the power-ups from a list, where every one or anything not a list
## is all items.
func set_items(list: Variant) -> void:
	items = null
	if list is Array and Powerups.choice_of(list) != Powerups.ALL_ITEMS:
		items = Array(Powerups.clean(list))


## The power-ups its races have. Empty is no items.
func items_on() -> Array[String]:
	return Powerups.clean(items)


## The trophy's top, like { "top": "gear" }, and its colour: the picked game
## cup's, or the ones picked from the cup's name.
func trophy_spec() -> Dictionary:
	return trophy_of(trophy, name).spec


func trophy_colour() -> Color:
	return trophy_of(trophy, name).colour


## { "spec", "colour" } for a cup's trophy pick, falling back to the one from
## its name when there's no pick or it isn't one of the game's cups.
static func trophy_of(pick: String, cup_name: String) -> Dictionary:
	var found := award(pick)
	if not found.is_empty():
		return {"spec": found.trophy, "colour": Color(found.colour)}
	return {"spec": TrophyModel.spec_for(cup_name), "colour": TrophyModel.colour_for(cup_name)}


static func load_file(path: String) -> CupDesign:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_dict(data) if data is Dictionary else null


## Where a cup with this name is kept.
static func path_for(cup_name: String) -> String:
	return CourseDesign.path_for(cup_name).replace(CourseDesign.FOLDER, FOLDER)


func save(path := "") -> String:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var to := path if path != "" else path_for(name)
	var file := FileAccess.open(to, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(to_dict(), "\t"))
	file.close()
	CreationPictures.later(Sharing.CUP, to)
	return to


## Every cup you've saved, by path, in name order.
static func saved() -> Array[String]:
	var out: Array[String] = []
	# Nothing's been saved yet, so there's no folder.
	if not DirAccess.dir_exists_absolute(FOLDER):
		return out
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".json"):
			out.append("%s/%s" % [FOLDER, file])
	out.sort()
	return out


## Adds a race on the course in this file, if there's room.
func add(path: String) -> bool:
	if races.size() >= MOST:
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return false
	races.append({"from": path, "course": data})
	return true


## What's wrong with it, or "" if it's ready to race.
func problem() -> String:
	if races.size() < FEWEST:
		return "A cup needs at least %d races." % FEWEST
	for race in races:
		# The game's own courses are raced as they are, so only yours get checked.
		if str(race.from).begins_with(Tracks.FOLDER):
			continue
		if not CourseDesign.from_dict(race.course).problems().is_empty():
			return "%s isn't finished." % str(race.course.get("name", "A course"))
	return ""


## The key problem_soon() keeps a cup's problem under, from its file's text.
static func problem_key(text: String) -> String:
	return "%s %s" % [ProjectSettings.get_setting("application/config/version", ""), text.md5_text()]


## problem() for the cup in this file text if it's known, or null while it's
## checked on another thread. With no threads it's checked here.
static func problem_soon(text: String, key: String) -> Variant:
	_load_known()
	if _known.has(key):
		return _known[key]
	if _checking.has(key):
		return problem_now(text, key) if WorkerThreadPool.is_task_completed(_checking[key][0]) else null
	if not CourseOutline.threaded():
		return problem_now(text, key)
	# Loops and corkscrews are shaped once, before any thread builds a course.
	CourseOutline.ready_for_threads()
	var into := []
	var id := WorkerThreadPool.add_task(func() -> void: into.append(_problem_of(text)), false, "cup check")
	_checking[key] = [id, into]
	return null


## problem() for the cup in this file text, waiting for it if it's being
## checked on another thread.
static func problem_now(text: String, key: String) -> String:
	_load_known()
	if _known.has(key):
		return _known[key]
	var found := ""
	if _checking.has(key):
		var job: Array = _checking[key]
		_checking.erase(key)
		WorkerThreadPool.wait_for_task_completion(job[0])
		found = job[1][0] if not job[1].is_empty() else _problem_of(text)
	else:
		found = _problem_of(text)
	_known[key] = found
	_write_known()
	return found


## Waits for every cup being checked, for when the game quits.
static func finish_checks() -> void:
	for key: String in _checking.keys():
		WorkerThreadPool.wait_for_task_completion(_checking[key][0])
	_checking.clear()


## Only touches data, so it's safe on another thread.
static func _problem_of(text: String) -> String:
	var data = JSON.parse_string(text)
	return from_dict(data).problem() if data is Dictionary else "That isn't a cup."


static func _load_known() -> void:
	if _known_loaded:
		return
	_known_loaded = true
	var saved = JSON.parse_string(FileAccess.get_file_as_string(KNOWN)) if FileAccess.file_exists(KNOWN) else null
	if saved is Dictionary:
		for key in saved:
			if saved[key] is String:
				_known[key] = saved[key]


static func _write_known() -> void:
	var keys := _known.keys()
	for key in keys.slice(0, maxi(0, keys.size() - MOST_KNOWN)):
		_known.erase(key)
	DirAccess.make_dir_recursive_absolute(KNOWN.get_base_dir())
	var file := FileAccess.open(KNOWN, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_known, "", false))


func course_names() -> Array:
	return races.map(func(r): return str(r.course.get("name", "Course")))


## The cup the way a Grand Prix wants it, as { "id", "name", "paths" }. The
## game's courses are raced from the game, and yours are written out from the
## cup to be raced.
func to_cup(id: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(PLAYING)
	var paths := []
	for i in races.size():
		var from: String = races[i].from
		if from.begins_with(Tracks.FOLDER):
			paths.append(from)
			continue
		var to := "%s/%s_%d.json" % [PLAYING, id, i + 1]
		var file := FileAccess.open(to, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(races[i].course))
		paths.append(to)
	var out := {"id": id, "name": name, "paths": paths}
	# Only a cup made with No or Some items brings them, the rest follow
	# Race options.
	if items != null:
		out["items"] = items.duplicate()
	out.merge(award(trophy))
	return out


## The "trophy" and "colour" entries a Grand Prix cup takes for a pick, or
## nothing if it isn't one of the game's cups or an extra trophy, so the
## podium falls back to the trophy from the cup's name.
static func award(pick: String) -> Dictionary:
	if pick == "":
		return {}
	for game_cup in GrandPrix.cups():
		if game_cup.id == pick:
			return {"trophy": game_cup.get("trophy", {}), "colour": game_cup.get("colour", "#a3a2a4")}
	return TrophyModel.extra(pick)


## A cup's id for its trophies, which is "mine_" and its file name.
static func id_of(path: String) -> String:
	return "mine_" + path.get_file().get_basename()
