extends Node

## Start here in the track editor. It puts the line on a picked out piece,
## keeps the road and landmarks where they are, survives saving and loading,
## and is refused where the grid won't fit.
##
## It runs as a scene, because the editor uses the Game autoload:
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . res://tests/start_reverse_test.tscn

var failures := 0
var host: Node


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	DirAccess.remove_absolute(TrackEditor.CURRENT)
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	_start_here()
	await _editor()
	DirAccess.remove_absolute(TrackEditor.CURRENT)
	print("All start and reverse checks passed." if failures == 0 else "%d start and reverse checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


static func _stock(id: String) -> CourseDesign:
	return CourseDesign.from_dict(JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of(id))))


static func _file(path: String) -> CourseDesign:
	return CourseDesign.from_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))


static func _flat(c: CourseDesign) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(c.to_dict())), "", true)


## The first piece after the first where the start can go, that isn't where
## saving would put it anyway.
static func _other_start(course: CourseDesign) -> int:
	var auto := course.with_start_on_longest_straight()
	for i in range(1, course.pieces.size()):
		var moved := course.with_start_at(i)
		if moved != null and not moved.start.is_equal_approx(auto.start):
			return i
	return -1


## How far the furthest sample of `a` is from the road of `b`.
static func _off_road(a: TrackPath, b: TrackPath) -> float:
	var worst := 0.0
	for k in range(0, a.points.size(), 3):
		var at := b.offset_of(a.points[k])
		worst = maxf(worst, b.point_at(at).distance_to(a.points[k]))
	return worst


## Whether `a` and `b` are the same road driven the same way: every sample of
## each on the other, the same length and heading the same way at the start.
static func _same_road(a: TrackPath, b: TrackPath) -> bool:
	return absf(a.length - b.length) < 0.5 and _off_road(a, b) < 0.1 and _off_road(b, a) < 0.1 \
		and a.points[0].distance_to(b.points[0]) < 0.1 and a.forwards[1].dot(b.forwards[1]) > 0.99


func _start_here() -> void:
	var course := _stock("peach_pit")
	course.landmarks = [{"prop": "windmill", "at": [30.0, -20.0], "facing": 1}]
	var index := _other_start(course)
	check(index > 0, "peach_pit has a straight the start can go on that isn't the longest (%d)" % index)
	if index <= 0:
		return
	var before := course.track()
	var moved := course.with_start_at(index)
	var after := moved.track()
	check(moved.start_picked and after.closes, "Start here makes a finished course that remembers its start was picked")
	check(absf(after.length - before.length) < 0.5 and _off_road(after, before) < 0.1, "the road stays where it was (%.0f m, %.0f m)" % [before.length, after.length])
	check(JSON.stringify(moved.landmarks) == JSON.stringify(course.landmarks), "and so do the landmarks")
	var from := before.distances[before.piece_of.find(index)]
	var to := from + before.pieces[index].path_length()
	var at := before.offset_of(moved.start.origin)
	check(at >= from - 0.5 and at < to, "the line is on the piece that was picked (%.0f m, piece from %.0f m to %.0f m)" % [at, from, to])
	check(moved.grid_fits() and moved.problems().is_empty(), "the grid fits behind it %s" % [moved.problems()])
	var path := moved.save(CourseDesign.FOLDER + "/start_reverse_test.json")
	var back := CourseDesign.load_file(path)
	check(back != null and back.start_picked and back.start.is_equal_approx(moved.start), "it saves and loads with the start where it was picked")
	DirAccess.remove_absolute(path)
	var old := course.to_dict()
	check(not old.has("start_picked") and not CourseDesign.from_dict(old).start_picked, "old files have no picked start")

	# Not on a bend, or where there isn't the straight behind it for the grid.
	var bend := -1
	for i in course.pieces.size():
		if course.pieces[i].get("type") in ["curve", "arc"]:
			bend = i
			break
	check(bend >= 0 and course.with_start_at(bend) == null, "Start here is refused on a bend")
	var short := CourseDesign.from_dict(course.to_dict())
	var after_bend := -1
	for i in range(1, short.pieces.size()):
		if short.pieces[i].get("type") == "straight" and int(short.pieces[i].get("length", 1)) == 1 and short.pieces[i - 1].get("type") in ["curve", "arc"]:
			after_bend = i
			break
	if after_bend > 0:
		check(short.with_start_at(after_bend) == null, "and on a one tile straight just after a bend")


func _editor() -> void:
	Game.show_track_editor()
	await frames(3)
	var editor := host.get_child(host.get_child_count() - 1) as TrackEditor
	check(editor != null, "the track editor opens")
	if editor == null:
		return
	editor.load_course(Tracks.path_of("peach_pit"))
	await frames(2)
	var original := _flat(editor.course)
	check(not editor.ui._start_here.visible or editor.selected < 0, "Start here is with the picked out piece's actions")

	# Start here on a bend is refused and changes nothing.
	var bend := -1
	for i in editor.course.pieces.size():
		if editor.course.pieces[i].get("type") in ["curve", "arc"]:
			bend = i
			break
	editor._select(bend)
	var undo_steps := editor._undo.size()
	editor.ui.start_here_pressed.emit()
	check(_flat(editor.course) == original and editor._undo.size() == undo_steps, "Start here on a bend leaves the course alone")

	var index := _other_start(editor.course)
	editor._select(index)
	check(editor.ui._start_here.visible, "Start here shows for a piece of a finished course")
	editor.ui.start_here_pressed.emit()
	check(editor.course.start_picked and _flat(editor.course) != original, "Start here moves the start")
	var picked := _flat(editor.course)
	editor.course.name = "Start Reverse Test"
	picked = _flat(editor.course)
	var path := editor.save()
	check(path != "" and _flat(editor.course) == picked, "saving leaves a picked start where it is")
	var loaded := CourseDesign.load_file(path)
	check(loaded != null and _flat(loaded) == picked, "and it loads back the same")
	editor.undo()
	check(not editor.course.start_picked, "undo takes Start here back")
	editor.redo()
	check(editor.course.start_picked, "and redo puts it back")
	DirAccess.remove_absolute(path)
