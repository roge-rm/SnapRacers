extends Node

## Course outlines worked out on another thread (see CourseOutline.soon()):
## they match ones worked out here, for game courses and courses that are
## only data, they're saved, a card that's gone before its outline comes back
## is fine, and with no threads they're worked out straight away.
##
## Run it with its own XDG_DATA_HOME:
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . res://tests/outline_thread_test.tscn

const STOCK := ["res://data/tracks/caldera_corkscrew.json", "res://data/tracks/launchpad_loop.json"]
const DATA := ["res://tests/data/split_course.json", "res://tests/data/ground_course.json"]
const GONE := "res://tests/data/raised_split_course.json"
const ALONE := "res://tests/data/castle_course.json"

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	_run.call_deferred()


## Waits for every outline being worked out, for up to a few seconds.
func _until_done() -> void:
	for i in 600:
		if not CourseOutline.busy():
			return
		CourseOutline.collect()
		await get_tree().process_frame
		OS.delay_msec(5)


func _here(path: String) -> Dictionary:
	return CourseOutline.of_track(TrackPath.load_file(path))


## The course with another name, so it's another outline.
func _variant(data: Dictionary, name: String) -> Dictionary:
	var copy := data.duplicate(true)
	copy["name"] = name
	return copy


func _run() -> void:
	check(CourseOutline.threaded(), "outlines go to another thread here")
	for path: String in STOCK:
		var first := CourseOutline.soon(path)
		check(first.is_empty() and CourseOutline.waiting(CourseOutline.key_of(path)), "%s is worked out on another thread" % path.get_file())
	for path: String in DATA:
		var text := FileAccess.get_file_as_string(path)
		check(CourseOutline.soon_text(text, CourseOutline.data_key(text)).is_empty(), "%s as data is too" % path.get_file())
	await _until_done()
	for path: String in STOCK:
		var key := CourseOutline.key_of(path)
		check(CourseOutline.is_kept(key) and CourseOutline._kept[key] == _here(path), "%s matches one worked out here" % path.get_file())
	for path: String in DATA:
		var text := FileAccess.get_file_as_string(path)
		var key := CourseOutline.data_key(text)
		check(CourseOutline.is_kept(key) and CourseOutline._kept[key] == _here(path), "%s as data matches one worked out here" % path.get_file())
	var corkscrew: Dictionary = CourseOutline._kept[CourseOutline.key_of(STOCK[0])]
	check(not corkscrew.loops.is_empty(), "the corkscrew is marked")
	var split: Dictionary = CourseOutline._kept[CourseOutline.data_key(FileAccess.get_file_as_string(DATA[0]))]
	check(not split.splits.is_empty(), "the split is drawn")

	# The next launch reads them from where they're saved.
	CourseOutline._kept.clear()
	var saved := CourseOutline.soon(STOCK[1])
	check(not saved.is_empty() and saved.name == _here(STOCK[1]).name and not CourseOutline.busy(), "a saved outline comes straight back")
	var text := FileAccess.get_file_as_string(DATA[1])
	check(not CourseOutline.soon_text(text, CourseOutline.data_key(text)).is_empty(), "so does a saved data one")

	# A card that's gone before its outline's back.
	var view := CourseOutlineView.of_data(JSON.parse_string(FileAccess.get_file_as_string(GONE)))
	var gone_key := view._text_key
	view.size = Vector2(200, 120)
	add_child(view)
	await get_tree().process_frame
	check(CourseOutline.waiting(gone_key) and view._asked == gone_key, "a card asks for its outline")
	view.queue_free()
	await get_tree().process_frame
	await _until_done()
	await get_tree().process_frame
	check(CourseOutline.is_kept(gone_key), "the outline's kept when its card's gone")

	# A job dropped before it starts never runs.
	var plain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ALONE))
	var slots := CourseOutline.at_once
	CourseOutline.at_once = 1
	var first_text := JSON.stringify(_variant(plain, "first"))
	var dropped_text := JSON.stringify(_variant(plain, "dropped"))
	var dropped_key := CourseOutline.data_key(dropped_text)
	check(CourseOutline.soon_text(first_text, CourseOutline.data_key(first_text)).is_empty(), "the only slot is taken")
	# Put straight in the queue, so the slot can't be free by then.
	CourseOutline._waiting[dropped_key] = [dropped_text, "", dropped_key.get_slice(" ", 1)]
	CourseOutline.drop(dropped_key)
	await _until_done()
	check(not CourseOutline.is_kept(dropped_key) and not CourseOutline.waiting(dropped_key), "a job dropped before it starts never runs")
	check(CourseOutline.is_kept(CourseOutline.data_key(first_text)), "the one in the slot carries on")
	CourseOutline.at_once = slots

	# A picture job whose outline was dropped is asked for again, once.
	var retry_text := JSON.stringify(_variant(plain, "retry"))
	var retry_key := CourseOutline.data_key(retry_text)
	var pictures := CreationPictures.new()
	CreationPictures._jobs.clear()
	CreationPictures._queued.clear()
	pictures._outline_key = retry_key
	pictures._outline_job = [Sharing.COURSE, "", _variant(plain, "retry"), "retry job", false]
	pictures.run_jobs(null)
	check(pictures._retried == retry_key and CourseOutline.waiting(retry_key), "a dropped outline is asked for again")
	await _until_done()
	pictures.run_jobs(null)
	check(CourseOutline.is_kept(retry_key) and pictures._outline_key == "" and CreationPictures._jobs.is_empty(), "and then it's done")
	pictures.free()

	# The same text in two courses is worked out and saved once.
	var twin := FileAccess.get_file_as_string(ALONE)
	var twin_saved := "%s/%d-%s.json" % [CourseOutline.SAVED, CourseOutline.LOOK, ("open outline\n" + twin).md5_text()]
	DirAccess.remove_absolute(twin_saved)
	CourseOutline._ask("a", twin, twin_saved, "")
	CourseOutline._ask("b", twin, twin_saved, "")
	check(CourseOutline._working.size() == 1 and CourseOutline._waiting.has("b"), "a second course with the same saved file waits")
	await _until_done()
	check(CourseOutline.is_kept("a") and CourseOutline.is_kept("b") and CourseOutline._kept["b"].line.size() == CourseOutline._kept["a"].line.size(), "both get the outline")

	# What decides whether it's on a thread.
	check(not CourseOutline.threaded(true, false), "a web page without threads works them out here")
	check(CourseOutline.threaded(true, true) and CourseOutline.threaded(false, false) and CourseOutline.threaded(false, true), "everywhere else uses threads")

	# Without threads it's worked out straight away, the way a web page does.
	CourseOutline.no_threads = true
	var alone := CourseOutline.soon(ALONE)
	check(not alone.is_empty() and alone == _here(ALONE) and not CourseOutline.busy(), "with no threads it's worked out straight away")
	CourseOutline.no_threads = false

	CourseOutline.finish_all()
	print("All outline thread checks passed." if failures == 0 else "%d outline thread checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)
