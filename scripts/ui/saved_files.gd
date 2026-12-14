class_name SavedFiles
extends RefCounted

## A folder of pictures or files kept between runs, like the cards' pictures,
## each under a name made from what it shows. They all go when the game's
## version or `look` changes, and the ones not used for longest go first once
## there are more than `keep`.

var folder := ""
var keep := 0
var extension := ""
## When each file was last used, as name -> unix time.
var _used := {}
var _used_changed := false
var _used_written := 0
## One for each folder, so everything sees the same list.
static var _open := {}


static func at(where: String, look: int, most: int, ending: String) -> SavedFiles:
	if not _open.has(where):
		var saved := SavedFiles.new()
		saved.folder = where
		saved.keep = most
		saved.extension = ending
		saved._start(look)
		_open[where] = saved
	return _open[where]


func has(name: String) -> bool:
	return _used.has(name)


func path(name: String) -> String:
	return "%s/%s%s" % [folder, name, extension]


## Saves a picture as its pixels, packed, which is a lot quicker to save and
## load than a PNG and comes out about the same size.
func save_image(name: String, image: Image) -> void:
	image.convert(Image.FORMAT_RGBA8)
	var file := FileAccess.open_compressed(path(name), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return
	file.store_32(image.get_width())
	file.store_32(image.get_height())
	file.store_buffer(image.get_data())
	file.close()
	_added(name)


## The picture saved under `name` if it's `size`, or null.
func load_image(name: String, size: Vector2i) -> Image:
	if not _used.has(name):
		return null
	var file := FileAccess.open_compressed(path(name), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		_used.erase(name)
		return null
	var width := file.get_32()
	var height := file.get_32()
	if width != size.x or height != size.y or file.get_length() - file.get_position() < width * height * 4:
		forget(name)
		return null
	var data := file.get_buffer(width * height * 4)
	if data.size() != width * height * 4:
		forget(name)
		return null
	touch(name)
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, data)


func save_text(name: String, text: String) -> void:
	var file := FileAccess.open(path(name), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(text)
	file.close()
	_added(name)


## The text saved under `name`, or "".
func load_text(name: String) -> String:
	if not _used.has(name):
		return ""
	var text := FileAccess.get_file_as_string(path(name))
	if text == "":
		forget(name)
		return ""
	touch(name)
	return text


## Deletes a saved file, like one that couldn't be read.
func forget(name: String) -> void:
	DirAccess.remove_absolute(path(name))
	_used.erase(name)
	_used_changed = true


## Marks a file as just used, so it's among the last to go.
func touch(name: String) -> void:
	_used[name] = int(Time.get_unix_time_from_system())
	_used_changed = true
	# Written every few seconds, so a game that's closed midway keeps them.
	if Time.get_ticks_msec() - _used_written > 5000:
		write_used()


func write_used() -> void:
	if not _used_changed:
		return
	var file := FileAccess.open(folder + "/used.json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_used))
	_used_changed = false
	_used_written = Time.get_ticks_msec()


## Counts a file that was written to path(name) some other way.
func added(name: String) -> void:
	_added(name)


func _added(name: String) -> void:
	var fresh := not _used.has(name)
	touch(name)
	if fresh and _used.size() > keep:
		_trim()


## Clears out the files saved by another version, and reads when the rest
## were last used.
func _start(look: int) -> void:
	var stamp := "%d %s" % [look, ProjectSettings.get_setting("application/config/version", "")]
	DirAccess.make_dir_recursive_absolute(folder)
	var files := DirAccess.get_files_at(folder)
	var stamp_path := folder + "/stamp.txt"
	if not FileAccess.file_exists(stamp_path) or FileAccess.get_file_as_string(stamp_path) != stamp:
		for file in files:
			DirAccess.remove_absolute(folder + "/" + file)
		files = PackedStringArray()
		var file := FileAccess.open(stamp_path, FileAccess.WRITE)
		if file != null:
			file.store_string(stamp)
	var used: Variant = null
	if FileAccess.file_exists(folder + "/used.json"):
		used = JSON.parse_string(FileAccess.get_file_as_string(folder + "/used.json"))
	for file in files:
		if file.ends_with(extension):
			var name := file.trim_suffix(extension)
			_used[name] = int(used.get(name, 0)) if used is Dictionary else 0
	_used_written = Time.get_ticks_msec()
	if _used.size() > keep:
		_trim()


## Deletes the ones not used for longest, down to `keep`.
func _trim() -> void:
	var names := _used.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return _used[a] < _used[b])
	for name: String in names.slice(0, names.size() - keep):
		DirAccess.remove_absolute(path(name))
		_used.erase(name)
	_used_changed = true
	write_used()
