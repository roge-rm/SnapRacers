extends Node

## Start here and Reverse in the track editor. Start here puts the line on a
## picked out piece, keeps the road and landmarks where they are, survives
## saving and loading, and is refused where the grid won't fit. Reverse turns
## a course round the way the race's Reverse option does, twice gives the
## original back, and the race's Reverse on a reversed course gives back the
## original road.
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
	_reverse()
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


func _reverse() -> void:
	var courses := {
		"peach_pit": _stock("peach_pit"),
		"launchpad_loop": _stock("launchpad_loop"),
		"caldera_corkscrew": _stock("caldera_corkscrew"),
		"drawbridge_dash": _stock("drawbridge_dash"),
		"uneven splits": _file("res://tests/data/split_uneven_course.json"),
		"raised split": _file("res://tests/data/raised_split_course.json"),
	}
	for id in courses:
		var course: CourseDesign = courses[id]
		var turned := course.reversed()
		var raced := course.track()
		raced.apply_layout(false, true)
		var road := turned.track()
		check(road.closes and _same_road(road, raced), "%s reversed is the same road as racing it reversed" % id)
		var original := course.track()
		check(road.points[0].distance_to(original.points[0]) < 0.1 and road.forwards[1].dot(original.forwards[1]) < -0.99, "%s reversed starts in the same place facing the other way" % id)
		check(_flat(turned.reversed()) == _flat(course), "%s reversed twice is the original" % id)
		var kept := turned.to_dict()
		var had := course.to_dict()
		check(["landmarks", "water", "paint", "ground", "hills"].all(func(key): return JSON.stringify(kept.get(key)) == JSON.stringify(had.get(key))), "%s reversed keeps its landmarks, water and ground" % id)
		var back := turned.track()
		back.apply_layout(false, true)
		check(_same_road(back, original), "%s reversed and raced reversed is the original road" % id)
		var shared := Sharing.validate_course(turned.to_dict())
		var why_before := str(Sharing.validate_course(course.to_dict()).get("why", ""))
		check(str(shared.get("why", "")) == why_before, "%s reversed can be shared if it could before (%s)" % [id, shared.get("why", "yes")])
		var plain := turned.pieces.all(func(spec): return not spec.has("inverted") or spec.type in ["loop", "corkscrew"])
		check(plain, "%s reversed only marks loops and corkscrews inverted" % id)

	# A connector reversed is a plain connector.
	var connector := {"type": "connector", "end": [20.0, -60.0], "heading": -3, "handles": [18.0, 25.0]}
	var flipped := TrackPiece.reversed_spec(connector)
	var inverted := TrackPiece.from_spec(connector)
	inverted.invert()
	var plain_piece := TrackPiece.from_spec(flipped)
	var worst := 0.0
	for k in 17:
		worst = maxf(worst, plain_piece.point(k / 16.0).distance_to(inverted.point(k / 16.0)))
	check(not flipped.has("inverted") and worst < 0.01 and plain_piece.heading_delta() == inverted.heading_delta(), "a connector reversed is a plain connector (%.4f m off)" % worst)
	var again := TrackPiece.reversed_spec(flipped)
	check(Vector2(again.end[0], again.end[1]).distance_to(Vector2(20.0, -60.0)) < 0.001 and again.heading == -3 and again.handles == [18.0, 25.0], "and twice is the original")

	# An inverted loop saves as one, and the race's Reverse turns it back.
	var loop := TrackPiece.from_spec({"type": "loop", "side": "left", "inverted": true})
	check(loop.inverted and loop.to_spec().get("inverted") == true, "an inverted loop keeps it in its spec")
	loop.invert()
	check(not loop.inverted and not loop.to_spec().has("inverted"), "and inverting it again turns it back")

	# A picked start stays picked when the grid fits behind it reversed.
	var picked := _stock("peach_pit").with_start_on_longest_straight()
	picked.start_picked = true
	var turned_picked := picked.reversed()
	check(turned_picked.start_picked == turned_picked.grid_fits(), "reversing keeps a picked start only where the grid fits")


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
	check(editor.ui._reverse.visible, "Reverse is on the card of a finished course")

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

	# Reverse, and undo.
	var before := _flat(editor.course)
	editor.ui.reverse_pressed.emit()
	await frames(2)
	check(_flat(editor.course) == _flat(CourseDesign.from_dict(JSON.parse_string(before)).reversed()), "Reverse turns the course round")
	check(editor.track.closes and editor.course.problems().is_empty(), "and it's still ready to race %s" % [editor.course.problems()])
	editor.undo()
	check(_flat(editor.course) == before, "undo puts it back the way it was")

	# A course with a loop reversed works in the editor: picking out the loop
	# and saving it.
	editor.load_course(Tracks.path_of("launchpad_loop"))
	await frames(2)
	editor.reverse()
	await frames(2)
	var loop := editor.course.pieces.find_custom(func(spec): return spec.get("type") == "loop")
	check(loop >= 0 and editor.course.pieces[loop].get("inverted") == true, "a reversed loop is marked inverted")
	editor._select(loop)
	check(editor._quick.get_child_count() == editor.course.pieces.size(), "every piece is laid out")
	editor._select(-1)
	editor.course.name = "Start Reverse Loop Test"
	var loop_path := editor.save()
	var loop_back := CourseDesign.load_file(loop_path)
	check(loop_back != null and loop_back.problems().is_empty() and loop_back.pieces.any(func(spec): return spec.get("inverted") == true), "it saves finished with the loop inverted")
	DirAccess.remove_absolute(loop_path)
	DirAccess.remove_absolute(path)
