class_name CreationPictures
extends Node

## Makes the pictures for creations' cards ahead of time, in the background,
## so Your creations and Browse online have them saved when they open. Saving,
## adding or downloading a creation asks for its picture, the title screen asks
## for every one of yours (later_all()), and Browse online asks for the things
## in view in its posts.
##
## It only works while a menu screen's up and nothing's been touched for
## QUIET_MS, for up to BUDGET microseconds a frame. Files are only read as
## JSON, never checked in full. Outlines are worked out on another thread
## where there are threads, one at a time, with the next job waiting for it,
## and saved (see CourseOutline.soon()). One that comes back outside an idle
## menu is only taken in once it's idle again. Drivers have their picture
## taken and saved (see DriverPortraits), and karts go to
## KartThumbnails.take_later().
##
## What's been made for your saved files is kept in MADE, by file and its
## modified time, so the next launch only does the ones that changed.

## Microseconds a frame can spend on jobs.
const BUDGET := 3000
## A job that runs well past BUDGET, like an outline built from scratch,
## makes the next ones wait this many frames.
const SLOW_GAP := 30
## Milliseconds since the last touch, key or button before any work's done.
const QUIET_MS := 500
## How many of a cup's courses its card shows (CupPicture.SHOWN).
const CUP_SHOWN := 4
## The screens work's done on.
const MENUS := ["MainMenu", "EditorsMenu", "CreationsMenu", "GalleryMenu", "SinglePlayerMenu", "MultiplayerMenu", "SettingsScreen", "AboutScreen"]
const MADE := "user://pictures/made.json"
## Goes up when what's made for a file changes, so they're all made again.
const LOOK := 1

## Jobs as [kind, path, data, key, again], path "" for data only. `again`
## is set on a cup that's waiting on its courses.
static var _jobs: Array = []
## The keys of the jobs in _jobs.
static var _queued := {}
static var _node: CreationPictures
## Your saved files whose pictures are made, as path -> made_stamp().
static var _made := {}
static var _made_loaded := false
static var _made_changed := false
## Tests run the jobs with no screen.
static var run_headless := false

var _wait := 0
var _touched := 0
## The key of the outline being worked out on another thread, and the job
## it's for, to mark made once it's back.
var _outline_key := ""
var _outline_job: Array = []
var _retried := ""
var _portraits: DriverPortraits


## Asks for the picture of the creation saved at `path`.
static func later(kind: String, path: String) -> void:
	_add([kind, path, null])


## Asks for the picture of a creation that's only data, like a gallery thing.
static func later_data(kind: String, data: Dictionary) -> void:
	_add([kind, "", data])


## Asks for the pictures of all your creations that changed since they were
## last made.
static func later_all() -> void:
	_load_made()
	for kind in Sharing.KINDS:
		for path in Sharing.saved_paths(kind):
			if _made.get(path) != made_stamp(kind, path):
				later(kind, path)


static func _add(job: Array) -> void:
	if (DisplayServer.get_name() == "headless" and not run_headless) or not job[0] in Sharing.KINDS:
		return
	var key := _key_of(job[0], job[1], job[2])
	if _queued.has(key):
		return
	_queued[key] = true
	_jobs.append([job[0], job[1], job[2], key, false])
	if is_instance_valid(_node):
		_node.set_process(true)


static func _key_of(kind: String, path: String, data: Variant) -> String:
	if path != "":
		return kind + " " + path
	return kind + " data " + JSON.stringify(data).md5_text()


## Takes the next job off the list.
static func _next() -> Array:
	var job: Array = _jobs.pop_front()
	_queued.erase(job[3])
	return job


## What a saved file's pictures are made from: when it was changed, and for a
## kart the driver that's in its picture.
static func made_stamp(kind: String, path: String) -> String:
	var stamp := "%d %d" % [LOOK, FileAccess.get_modified_time(path)]
	if kind == Sharing.KART:
		var tree := Engine.get_main_loop() as SceneTree
		var game: Node = tree.root.get_node_or_null("Game") if tree != null else null
		if game != null:
			stamp += " " + str(game.driver_choice())
	return stamp


static func _load_made() -> void:
	if _made_loaded:
		return
	_made_loaded = true
	var saved = JSON.parse_string(FileAccess.get_file_as_string(MADE)) if FileAccess.file_exists(MADE) else null
	if saved is Dictionary and saved.get("version") == _version() and saved.get("files") is Dictionary:
		_made = saved.files


static func _version() -> String:
	return "%s %d %d" % [ProjectSettings.get_setting("application/config/version", ""), CourseOutline.LOOK, DriverPortraits.LOOK]


static func _mark_made(kind: String, path: String) -> void:
	_load_made()
	_made[path] = made_stamp(kind, path)
	_made_changed = true


## Saves MADE, with only the files still there.
static func write_made() -> void:
	if not _made_changed:
		return
	_made_changed = false
	var files := {}
	for path in _made:
		if FileAccess.file_exists(path):
			files[path] = _made[path]
	_made = files
	DirAccess.make_dir_recursive_absolute(MADE.get_base_dir())
	var file := FileAccess.open(MADE, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version": _version(), "files": files}))


## What a kart's card picture is kept under, with this driver in it: its pick
## key for a saved kart, or what's in it for data.
static func kart_key(path: String, data: Variant, driver: CharacterDesign) -> String:
	var which := path.get_file().get_basename()
	if path == "" and data is Dictionary:
		which = "data " + JSON.stringify(data).md5_text()
	elif path.begins_with(KartDesign.SAVE_DIR):
		which = KartDesign.key_for(path)
	return which + "@" + DriverPortraits.key_of(driver)


func _ready() -> void:
	_node = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(not _jobs.is_empty())


func _exit_tree() -> void:
	CourseOutline.finish_all()
	CupDesign.finish_checks()
	CourseDesign.finish_checks()
	Sharing.finish_game_courses()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask == 0:
		return
	if event is InputEventJoypadMotion and absf(event.axis_value) < 0.5:
		return
	_touched = Time.get_ticks_msec()


## Whether a menu's up with nothing going on, so work can be done.
func _idle(game: Node) -> bool:
	if game == null or game.get("_loading") != null:
		return false
	var screen: Variant = game.get("_screen")
	var script: Variant = screen.get_script() if screen is Node else null
	if not (script is Script and script.get_global_name() in MENUS):
		return false
	return not Input.is_anything_pressed() and Time.get_ticks_msec() - _touched > QUIET_MS


func _process(_delta: float) -> void:
	if _jobs.is_empty() and _outline_key == "":
		write_made()
		set_process(false)
		return
	var game := get_node_or_null("/root/Game")
	if not _idle(game):
		return
	if _wait > 0:
		_wait -= 1
		return
	run_jobs(game)


## Does jobs until this frame's BUDGET is spent.
func run_jobs(game: Node) -> void:
	if _outline_key != "":
		if CourseOutline.waiting(_outline_key):
			return
		var key := _outline_key
		_outline_key = ""
		# A card that went away can drop it before it starts, so it's asked
		# for again, once.
		if not CourseOutline.is_kept(key):
			if _retried != key:
				_retried = key
				_jobs.push_front(_outline_job)
		elif _outline_job[1] != "" and not _outline_job[1].begins_with("res://"):
			_mark_made(_outline_job[0], _outline_job[1])
	var from := Time.get_ticks_usec()
	while not _jobs.is_empty() and Time.get_ticks_usec() - from < BUDGET and _outline_key == "":
		_do(_next(), game)
	if Time.get_ticks_usec() - from > BUDGET * 3:
		_wait = SLOW_GAP


## Reads a file as JSON, or gives back null.
static func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else null


## Does one job.
func _do(job: Array, game: Node) -> void:
	var kind: String = job[0]
	var path: String = job[1]
	var data: Variant = job[2]
	# A course's outline reads its own file.
	if path != "" and not path.begins_with("res://") and kind != Sharing.COURSE:
		data = _read(path)
		# A file that can't be read is left as it is till it changes.
		if data == null:
			if FileAccess.file_exists(path):
				_mark_made(kind, path)
			return
	elif path == "" and not data is Dictionary:
		return
	elif path != "" and not FileAccess.file_exists(path):
		return
	match kind:
		Sharing.COURSE:
			if path != "":
				var key := CourseOutline.key_of(path)
				if CourseOutline.soon(path, key).is_empty():
					_outline_key = key
					_outline_job = job
					return
			else:
				_outline_of(job)
		Sharing.CUP:
			# Its courses go first, one job each, as CupPicture shows them,
			# and then the cup again to be marked made.
			var cup := CupDesign.from_dict(data)
			var courses := []
			for race in cup.races.slice(0, CUP_SHOWN):
				var from := str(race.from)
				var course: Array = [Sharing.COURSE, from, null] if from.begins_with(Tracks.FOLDER) and FileAccess.file_exists(from) else [Sharing.COURSE, "", race.course]
				var key := _key_of(course[0], course[1], course[2])
				var ready := CourseOutline.is_ready(course[1]) if course[1] != "" else CourseOutline.is_kept(CourseOutline.data_key(JSON.stringify(course[2])))
				if not ready and not _queued.has(key):
					_queued[key] = true
					courses.append([course[0], course[1], course[2], key, false])
			if not courses.is_empty() and not job[4]:
				_queued[job[3]] = true
				_jobs = courses + [[kind, path, job[2], job[3], true]] + _jobs
				return
		Sharing.DRIVER:
			var driver := CharacterDesign.from_dict(data)
			if not DriverPortraits.has_picture(driver):
				if _portraits == null:
					_portraits = DriverPortraits.new()
					add_child(_portraits)
				_portraits.take(driver)
		Sharing.KART:
			if game != null:
				var design := KartDesign.from_dict(data)
				var driver := CharacterDesign.for_key(game.driver_choice())
				game.kart_pictures().take_later(kart_key(path, job[2], driver), design, driver)
	if path != "" and not path.begins_with("res://"):
		_mark_made(kind, path)


func _outline_of(job: Array) -> void:
	var data: Variant = job[2]
	if not data is Dictionary:
		return
	var text := JSON.stringify(data)
	var key := CourseOutline.data_key(text)
	if CourseOutline.soon_text(text, key).is_empty():
		_outline_key = key
		_outline_job = job
