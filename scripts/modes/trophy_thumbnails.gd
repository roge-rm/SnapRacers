class_name TrophyThumbnails
extends Node

## Takes the pictures of the cups' trophies for the cup screen, in whichever
## finish each one's won in. Only the game's cups have pictures on disk.

signal ready_for(key: String, picture: Texture2D)

const SIZE := Vector2i(240, 300)
const AT_ONCE := 4
const SAVED := "user://pictures/trophies"
## Raise this when the model, lighting or camera changes.
const LOOK := 1

static var _pictures := {}

var _views: Array[PictureStudio] = []
var _queue: Array = []
var _paths := {}


## The key for a trophy's picture, which says what it looks like.
static func key_of(spec: Dictionary, colour: Color, finish: String) -> String:
	return "%s %s %s" % [spec.get("top", "cup"), colour.to_html(false), finish]


static func picture(key: String) -> Texture2D:
	return _pictures.get(key)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(SAVED) != OK:
		return
	var stamp := "%d %s" % [LOOK, ProjectSettings.get_setting("application/config/version", "")]
	for cup in GrandPrix.cups():
		var colour := Color(cup.get("colour", "#a3a2a4"))
		for finish in TrophyModel.FINISHES:
			var key := key_of(cup.get("trophy", {}), colour, finish)
			_paths[key] = SAVED + "/" + (stamp + " " + key).md5_text() + ".png"
	var paths := _paths.values()
	for file in DirAccess.get_files_at(SAVED):
		var path := SAVED + "/" + file
		if file.ends_with(".png") and not paths.has(path):
			DirAccess.remove_absolute(path)


## Asks for a trophy's picture, which comes back through ready_for.
func take(spec: Dictionary, colour: Color, finish: String) -> void:
	var key := key_of(spec, colour, finish)
	if DisplayServer.get_name() == "headless" or _pictures.has(key):
		return
	if _queue.any(func(job: Array) -> bool: return job[0] == key):
		return
	for studio in _views:
		if studio.key == key:
			return
	if _paths.has(key) and FileAccess.file_exists(_paths[key]):
		var image := Image.load_from_file(_paths[key])
		if image != null and image.get_size() == SIZE and image.get_used_rect().has_area():
			_pictures[key] = ImageTexture.create_from_image(image)
			ready_for.emit(key, _pictures[key])
			return
	_queue.append([key, spec, colour, finish])
	set_process(true)


func _process(_delta: float) -> void:
	if PictureStudio.paused(self):
		return
	while _views.size() < mini(AT_ONCE, _queue.size()):
		var studio := PictureStudio.new(SIZE, true)
		add_child(studio)
		_views.append(studio)
	var busy := false
	for studio in _views:
		var done := studio.taken()
		if done != null:
			if _paths.has(studio.key) and done.get_used_rect().has_area():
				done.save_png(_paths[studio.key])
			_pictures[studio.key] = ImageTexture.create_from_image(done)
			ready_for.emit(studio.key, _pictures[studio.key])
			studio.key = ""
		if studio.key == "" and not _queue.is_empty():
			var job: Array = _queue.pop_front()
			studio.take(job[0], TrophyModel.make(job[1], job[2], job[3]), Vector3(0.9, 0.55, -1.6), 0.94)
		busy = busy or studio.key != ""
	if not busy:
		set_process(false)
		for studio in _views:
			studio.queue_free()
		_views.clear()
