class_name KeptChecks
extends RefCounted

## Slow checks of saved files, like whether a cup or course is ready to race,
## kept between runs and worked out on other threads. Each answer is kept in
## a JSON file as "version md5" of the file's text -> the problem, or "" when
## it's fine. Only the newest `most` are kept.
##
## soon() gives null while one's still being checked, so a screen can show it
## straight away and drop it later. With no threads (the web) it's checked
## there and then.

var file := ""
var most := 500
## Gives the problem for a file's text, or "". It runs on other threads, so it
## can only touch data.
var check: Callable
var task_name := ""

var _known := {}
var _loaded := false
## Being checked on other threads, by key: [task id, what it gives back in].
var _checking := {}


func _init(kept_in: String, keep_most: int, checker: Callable, what: String) -> void:
	file = kept_in
	most = keep_most
	check = checker
	task_name = what


## The key an answer is kept under, from the file's text.
static func key_of(text: String) -> String:
	return "%s %s" % [ProjectSettings.get_setting("application/config/version", ""), text.md5_text()]


## The problem for this file text if it's known, or null while it's checked
## on another thread.
func soon(text: String, key: String) -> Variant:
	_load()
	if _known.has(key):
		return _known[key]
	if _checking.has(key):
		return now(text, key) if WorkerThreadPool.is_task_completed(_checking[key][0]) else null
	if not CourseOutline.threaded():
		return now(text, key)
	# Loops and corkscrews are shaped once, before any thread builds a course.
	CourseOutline.ready_for_threads()
	var into := []
	var checker := check
	var id := WorkerThreadPool.add_task(func() -> void: into.append(checker.call(text)), false, task_name)
	_checking[key] = [id, into]
	return null


## The problem for this file text, waiting for it if it's being checked on
## another thread.
func now(text: String, key: String) -> String:
	_load()
	if _known.has(key):
		return _known[key]
	var found := ""
	if _checking.has(key):
		var job: Array = _checking[key]
		_checking.erase(key)
		WorkerThreadPool.wait_for_task_completion(job[0])
		found = job[1][0] if not job[1].is_empty() else check.call(text)
	else:
		found = check.call(text)
	_known[key] = found
	_write()
	return found


## Waits for every check still running, for when the game quits.
func finish() -> void:
	for key: String in _checking.keys():
		WorkerThreadPool.wait_for_task_completion(_checking[key][0])
	_checking.clear()


## Forgets every answer, here and in the file.
func forget() -> void:
	finish()
	_known.clear()
	_loaded = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var saved = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if saved is Dictionary:
		for key in saved:
			if saved[key] is String:
				_known[key] = saved[key]


func _write() -> void:
	var keys := _known.keys()
	for key in keys.slice(0, maxi(0, keys.size() - most)):
		_known.erase(key)
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var out := FileAccess.open(file, FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(_known, "", false))
