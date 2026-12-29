class_name DriverPortraits
extends Node

## Takes a picture of a whole driver, head to feet, standing and turned a
## little to one side, for the driver picker. Pictures are taken a few at a
## time in small views off the screen. They're kept while the game runs, and
## saved too, so after the first time they load straight away.
##
## They're kept under the driver's look, so a driver changed on the driver
## screen gets a new picture and going back to an old look finds it taken.

signal ready_for(key: String, picture: Texture2D)

## Three wide by four high, about the shape of a standing figure.
const SIZE := Vector2i(240, 320)
const FILL := 0.97
## How many metres tall each picture is, so every driver's at the same scale.
## The tallest hats just fit.
const TALL := 1.37
## In front of them (they face -Z), a little to their right and above.
const FROM := Vector3(-0.5, 0.25, -1.0)
const AT_ONCE := 4
const SAVED := "user://pictures/drivers"
## Goes up when the pictures are taken differently, so the saved ones go.
const LOOK := 2
## How many are saved, about 30 KB each, and kept in memory, 300 KB each.
const KEEP_SAVED := 300
const KEEP_HERE := 120

static var _pictures := {}
static var _saved: SavedFiles

var _views: Array[PictureStudio] = []
var _queue: Array = []
var _headless := false


## What a picture of this driver is kept under: their look, without the name.
static func key_of(design: CharacterDesign) -> String:
	var look := design.to_dict()
	look.erase("name")
	return JSON.stringify(look, "", true).md5_text()


## The picture of this driver, from memory or from the saved ones, or null
## if it hasn't been taken yet.
static func picture(design: CharacterDesign) -> Texture2D:
	return picture_of(key_of(design))


## Whether there's a picture of this driver, without loading it.
static func has_picture(design: CharacterDesign) -> bool:
	var key := key_of(design)
	return _pictures.has(key) or saved().has(key)


static func picture_of(key: String) -> Texture2D:
	if _pictures.has(key):
		return _pictures[key]
	if DisplayServer.get_name() == "headless":
		return null
	var image := saved().load_image(key, SIZE)
	if image == null:
		return null
	_keep(key, ImageTexture.create_from_image(image))
	return _pictures[key]


static func saved() -> SavedFiles:
	if _saved == null:
		_saved = SavedFiles.at(SAVED, LOOK, KEEP_SAVED, ".pic")
	return _saved


static func _keep(key: String, texture: Texture2D) -> void:
	_pictures.erase(key)
	_pictures[key] = texture
	while _pictures.size() > KEEP_HERE:
		_pictures.erase(_pictures.keys()[0])


## Takes this driver's picture, if there isn't one already, and says when
## it's ready through ready_for, under key_of(design).
func take(design: CharacterDesign) -> void:
	var key := key_of(design)
	if _headless:
		return
	var ready := picture_of(key)
	if ready != null:
		ready_for.emit.call_deferred(key, ready)
		return
	if _queue.any(func(job): return job[0] == key):
		return
	if _views.any(func(studio): return studio.key == key):
		return
	_queue.append([key, design.duplicate_design()])
	set_process(true)


func _ready() -> void:
	# With no screen (the headless tests) there's nothing to take pictures with.
	_headless = DisplayServer.get_name() == "headless"
	set_process(false)
	if _headless:
		return
	for i in AT_ONCE:
		var studio := PictureStudio.new(SIZE)
		# The toy plastic's own lights, without the sky, which turns flat
		# plastic pale blue.
		CharacterRig.add_toy_lights(studio)
		add_child(studio)
		_views.append(studio)


func _process(_delta: float) -> void:
	if PictureStudio.paused(self):
		return
	var busy := false
	for studio in _views:
		var done := studio.taken()
		if done != null:
			var texture := ImageTexture.create_from_image(done)
			_keep(studio.key, texture)
			saved().save_image(studio.key, done)
			ready_for.emit(studio.key, texture)
			studio.key = ""
		if studio.key == "" and not _queue.is_empty():
			var job: Array = _queue.pop_front()
			studio.take(job[0], CharacterRig.new(job[1], false), FROM, FILL, TALL)
		busy = busy or studio.key != ""
	if not busy:
		set_process(false)
