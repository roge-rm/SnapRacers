class_name CreationPictures
extends Node

## Makes the pictures for creations' cards ahead of time, in the background,
## so Your creations and Browse online have them saved when they open. Saving,
## adding or downloading a creation asks for its picture, the title screen asks
## for every one of yours (later_all()), and Browse online asks for the things
## in its posts.
##
## One job every GAP frames, never during a race or a test drive or while a
## finger or the mouse is down. Outlines are worked out and saved (see
## CourseOutline), drivers have their picture taken and saved (see
## DriverPortraits), and karts go to KartThumbnails.take_later().

const GAP := 10
## A course's outline built from scratch takes a while, so after one the next
## job waits this many frames instead.
const SLOW_GAP := 30
const SLOW_MS := 20
## How many of a cup's courses its card shows (CupPicture.SHOWN).
const CUP_SHOWN := 4
## The screens nothing's done during.
const RACING := ["Race", "TestDrive"]

## Jobs as [kind, path, data], path "" for data only.
static var _jobs: Array = []
static var _node: CreationPictures

var _wait := 0
var _portraits: DriverPortraits


## Asks for the picture of the creation saved at `path`.
static func later(kind: String, path: String) -> void:
	_add([kind, path, null])


## Asks for the picture of a creation that's only data, like a gallery thing.
static func later_data(kind: String, data: Dictionary) -> void:
	_add([kind, "", data])


## Asks for the pictures of all your creations.
static func later_all() -> void:
	for kind in Sharing.KINDS:
		for path in Sharing.saved_paths(kind):
			later(kind, path)


static func _add(job: Array) -> void:
	if DisplayServer.get_name() == "headless" or not job[0] in Sharing.KINDS:
		return
	for old in _jobs:
		if old[0] == job[0] and old[1] == job[1] and (job[1] != "" or old[2] == job[2]):
			return
	_jobs.append(job)
	if is_instance_valid(_node):
		_node.set_process(true)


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


func _process(_delta: float) -> void:
	if _jobs.is_empty():
		set_process(false)
		return
	var game := get_node_or_null("/root/Game")
	var screen: Variant = game.get("_screen") if game != null else null
	var script: Variant = screen.get_script() if screen is Node else null
	if (script is Script and script.get_global_name() in RACING) or Input.is_anything_pressed():
		return
	_wait -= 1
	if _wait > 0:
		return
	# Jobs whose pictures are there already cost next to nothing, so they're
	# skipped through until one does some work.
	var from := Time.get_ticks_msec()
	while not _jobs.is_empty():
		var job: Array = _jobs.pop_front()
		if _do(job, game):
			break
	_wait = SLOW_GAP if Time.get_ticks_msec() - from > SLOW_MS else GAP


## Does one job; gives back whether it made anything.
func _do(job: Array, game: Node) -> bool:
	var kind: String = job[0]
	var path: String = job[1]
	var data: Variant = job[2]
	if path != "" and not FileAccess.file_exists(path):
		return false
	# Your creations' files are read and checked ahead too, which for a cup
	# means checking each course.
	if path.get_base_dir() == CreationLibrary._folder(kind) and not CreationLibrary.is_read(kind, path):
		CreationLibrary.read(kind, path)
		_jobs.push_front(job)
		return true
	# And what Browse online checks a download against (Sharing.yours_already()).
	if path.get_base_dir() == CreationLibrary._folder(kind) and not Sharing.knows(kind, path):
		Sharing._signature(kind, path)
		_jobs.push_front(job)
		return true
	match kind:
		Sharing.COURSE:
			if path != "":
				if CourseOutline.is_ready(path):
					return false
				CourseOutline.of(path)
				return true
			return _outline_of(data)
		Sharing.CUP:
			var cup := CupDesign.from_dict(data) if data is Dictionary else CupDesign.load_file(path)
			# Its courses go first, one job each, as CupPicture shows them.
			var courses := []
			for race in cup.races.slice(0, CUP_SHOWN):
				var from := str(race.from)
				if from.begins_with(Tracks.FOLDER) and FileAccess.file_exists(from):
					courses.append([Sharing.COURSE, from, null])
				else:
					courses.append([Sharing.COURSE, "", race.course])
			_jobs = courses + _jobs
			return false
		Sharing.DRIVER:
			var driver := CharacterDesign.from_dict(data) if data is Dictionary else CharacterDesign.load_file(path)
			if DriverPortraits.has_picture(driver):
				return false
			if _portraits == null:
				_portraits = DriverPortraits.new()
				add_child(_portraits)
			_portraits.take(driver)
			return true
		Sharing.KART:
			if game == null:
				return false
			var design := KartDesign.from_dict(data) if data is Dictionary else KartDesign.load_file(path)
			var driver := CharacterDesign.for_key(game.driver_choice())
			game.kart_pictures().take_later(kart_key(path, data, driver), design, driver)
			return false
	return false


func _outline_of(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var text := JSON.stringify(data)
	var key := CourseOutline.data_key(text)
	if CourseOutline.is_kept(key):
		return false
	CourseOutline.of_text(text, key)
	return true
