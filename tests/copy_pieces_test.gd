extends Node

## Copying pieces in the track editor: one piece, a run, a split with its
## settings and a run over the start line, by touch and with a controller, one
## undo for the lot, refused where it won't fit, and saved and loaded. Run it
## with its own XDG_DATA_HOME:
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/copy_pieces_test.tscn

var failures := 0
var checks := 0
var editor: TrackEditor
var ui: TrackEditorUI
var pad: TrackEditorPad


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	DirAccess.remove_absolute(TrackEditor.CURRENT)
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	Game.show_track_editor()
	await frames(3)
	editor = host.find_children("*", "TrackEditor", true, false)[0]
	ui = editor.ui
	pad = editor.find_children("*", "TrackEditorPad", true, false)[0]
	_runs()
	await _one_piece()
	await _settings()
	await _over_the_start()
	await _refused()
	await _by_touch()
	await _controller()
	await _panel()
	await _saved()
	print("%d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)


func _open(pieces: Array) -> void:
	var made := CourseDesign.new()
	made.name = "Copy test"
	made.pieces = pieces.duplicate(true)
	editor.course = made
	editor._undo.clear()
	editor._redo.clear()
	editor._select(-1)
	editor._refresh()


func _button(text: String) -> Button:
	for button: Button in ui.find_children("*", "Button", true, false):
		if button.text == text.to_upper() and button.is_visible_in_tree():
			return button
	return null


## An oblong that closes: pieces 0 to 7, two corners at each end.
func _ring() -> Array:
	var corner := {"type": "curve", "turn": "right", "size": 2}
	return [{"type": "straight", "length": 3}, {"type": "straight", "length": 2}, corner, corner,
		{"type": "straight", "length": 3}, {"type": "straight", "length": 2}, corner, corner]


func _runs() -> void:
	var ring := _ring()
	check(PieceRun.spanning(2, 3, 8) == ([2, 3, 4, 5] as Array[int]) and PieceRun.spanning(5, -3, 8) == ([2, 3, 4, 5] as Array[int]), "a run is in driving order whichever end it's started from")
	check(PieceRun.spanning(6, 3, 8) == ([6, 7, 0, 1] as Array[int]), "and carries on over the start line")
	check(PieceRun.span_to(ring, 7, 0, true) == 1 and PieceRun.span_to(ring, 0, 7, true) == -1, "a course that closes takes the shorter way round")
	check(PieceRun.span_to(ring, 0, 7, false) == 7, "an open one can't")
	check(PieceRun.other_way(1, 8) == -7 and PieceRun.other_way(-7, 8) == 1, "and the other way round is the rest of it")


func _one_piece() -> void:
	var pieces := [{"type": "straight", "length": 2}, {"type": "curve", "turn": "left", "size": 2, "surface": "dirt", "edges": "walls"}, {"type": "straight", "length": 1}]
	_open(pieces)
	editor._select(1)
	_button("Copy").pressed.emit()
	check(editor.copying() and ui._copy_actions.visible and not ui._actions.visible and ui._copy_title.text == "Copy piece 2", "Copy starts with the piece that's picked out (%s)" % ui._copy_title.text)
	check(editor._undo.is_empty() and editor.course.pieces == pieces, "and hasn't changed anything")
	_button("Choose where").pressed.emit()
	check(ui._copy_title.text == "Put piece 2 at the end" and editor._end_marker.visible and editor._copy_preview.get_child_count() == 1, "it goes on the open end to begin with (%s)" % ui._copy_title.text)
	var before := editor.course.to_dict()
	_button("Place").pressed.emit()
	check(editor.course.pieces == pieces + [pieces[1]] and not editor.copying() and not ui._copy_actions.visible, "Place clicks a copy with its surface and walls onto the end")
	check(editor._undo.size() == 1, "as one undo step")
	editor.undo()
	check(editor.course.to_dict() == before, "that takes it back out")
	editor.redo()
	check(editor.course.pieces.size() == 4, "and redo puts it back")
	editor.course.pieces[3].surface = "mud"
	check(editor.course.pieces[1].surface == "dirt", "the copy's settings are its own")
	# After a piece instead, and Back and Cancel.
	_open(pieces)
	editor._select(0)
	editor.start_copy()
	editor.choose_copy_spot()
	editor.tap_copy(1)
	check(ui._copy_title.text == "Put piece 1 after piece 2", "a tap picks the piece it goes after (%s)" % ui._copy_title.text)
	ui._copy_back.pressed.emit()
	check(editor.copying() and editor._copy_after == -1 and editor._copy_preview == null and ui._copy_title.text == "Copy piece 1", "Back goes back to picking the pieces")
	editor.choose_copy_spot()
	editor.tap_copy(1)
	editor.place_copy()
	check(editor.course.pieces == [pieces[0], pieces[1], pieces[0], pieces[2]], "and it goes in there")
	editor._select(0)
	editor.start_copy()
	ui._copy_back.pressed.emit()
	check(not editor.copying() and editor.selected == 0 and ui._actions.visible, "Cancel goes back to the piece's own panel")
	editor.start_copy()
	editor.add_piece({"type": "straight", "length": 1})
	check(not editor.copying() and editor.course.pieces.size() == 5, "picking a new piece in the drawer stops copying")
	editor._select(0)
	editor.start_copy()
	editor.undo()
	check(not editor.copying() and editor.course.pieces.size() == 4, "and so does undo")
	await frames(2)


## Every kind of setting goes along, and a split is copied whole.
func _settings() -> void:
	var pieces := [
		{"type": "straight", "length": 1},
		{"type": "adjustable_straight", "metres": 21.5, "surface": "gravel"},
		{"type": "adjustable_split", "metres": 96.0, "island": 14.0, "edges": "open"},
		{"type": "arc", "angle": 45, "turn": "left", "size": 3, "rise": 0.5, "bank": 10.0},
		{"type": "adjustable_offset", "metres": 80.0, "shift": 12.0},
	]
	_open(pieces)
	editor._select(1)
	editor.start_copy()
	editor.tap_copy(4)
	check(ui._copy_title.text == "Copy pieces 2 to 5", "tapping another piece takes the run up to it (%s)" % ui._copy_title.text)
	editor.choose_copy_spot()
	editor.place_copy()
	check(editor.course.pieces == pieces + pieces.slice(1), "a run's copy keeps every length, rise, bank, island, surface and wall")
	check(editor.track.has_splits and editor.track.pieces.filter(func(p: TrackPiece) -> bool: return p.is_split()).size() == 2, "and has the whole split")
	check(editor._undo.size() == 1, "as one undo step")
	editor.undo()
	check(editor.course.pieces == pieces, "that takes the whole run out")
	for split in [{"type": "split", "length": 3}, {"type": "split_bend", "turn": "left", "size": 3}, {"type": "rough_split", "side": "left"}, {"type": "jump_split", "side": "right"}]:
		_open([{"type": "straight", "length": 1}, split])
		editor._select(1)
		editor.start_copy()
		editor.choose_copy_spot()
		editor.place_copy()
		check(editor.course.pieces.size() == 3 and editor.course.pieces[2] == split, "%s copies whole" % split.type)
	# Landmarks and painted ground belong to the ground.
	_open(pieces)
	editor.course.landmarks.append({"prop": "barn", "at": [300.0, 300.0], "facing": 0, "angle": 0})
	editor.course.paint.squares[Vector2i(40, 40)] = "mud"
	editor._refresh()
	var was := editor.course.to_dict()
	editor._select(1)
	editor.start_copy()
	editor.choose_copy_spot()
	editor.place_copy()
	var now := editor.course.to_dict()
	check(now.landmarks == was.landmarks and now.paint == was.paint and now.start == was.start and now.keys() == was.keys(), "landmarks, paint and the start stay where they were")
	await frames(2)


func _over_the_start() -> void:
	var ring := _ring()
	_open(ring)
	check(editor.track.closes, "the ring closes")
	editor._select(7)
	editor.start_copy()
	editor.tap_copy(1)
	check(editor._copy_run == ([7, 0, 1] as Array[int]) and ui._copy_title.text == "Copy pieces 8 to 2", "a run goes over the start line (%s)" % ui._copy_title.text)
	editor.tap_copy(1)
	check(editor._copy_run == ([1, 2, 3, 4, 5, 6, 7] as Array[int]), "tapping its end again goes the other way round")
	editor.tap_copy(1)
	check(editor._copy_run == ([7, 0, 1] as Array[int]), "and again goes back")
	editor.cancel_copy()
	# A copy on the far straight, then one on the near one, closes again.
	var closed_length := editor.track.length
	editor._select(5)
	editor.start_copy()
	editor.choose_copy_spot()
	check(editor._copy_after == 5 and ui._copy_title.text == "Put piece 6 after piece 6", "with no open end the copy starts after the run")
	editor.place_copy()
	check(editor.course.pieces.size() == 9 and not editor.track.closes, "a copy in a finished course opens it up")
	editor._select(1)
	editor.start_copy()
	editor.choose_copy_spot()
	editor.tap_copy(1)
	editor.place_copy()
	check(editor.track.closes and editor.track.length > closed_length + 120.0, "and one opposite closes it again")
	# Over the start line, put on the end of a course with one end.
	_open(ring)
	editor._select(0)
	editor.start_copy()
	editor.tap_copy(7)
	check(editor._copy_run == ([7, 0] as Array[int]), "tapping back over the start works from either end")
	check(PieceRun.with_copy(editor.course, PieceRun.specs(editor.course.pieces, editor._copy_run), 3).pieces == ring.slice(0, 4) + [ring[7], ring[0]] + ring.slice(4), "and goes in in driving order")
	editor.cancel_copy()
	await frames(2)


func _refused() -> void:
	var corner := {"type": "curve", "turn": "right", "size": 1, "bank": 10.0}
	_open([corner, corner, corner])
	editor._select(0)
	editor.start_copy()
	editor.tap_copy(2)
	editor.choose_copy_spot()
	await frames(12)
	check(editor._copy_trouble != "" and (editor._copy_preview.get_child(0) as MeshInstance3D).material_override.albedo_color == TrackEditor.PREVIEW_STUCK, "a copy that would run into the road shows red")
	check(editor.ui._copy_next.modulate.a < 1.0, "and Place is dimmed")
	editor.place_copy()
	check(editor.course.pieces.size() == 3 and editor._undo.is_empty() and editor.copying(), "and is refused, with nothing changed and the copy still there")
	check("run into itself" in ui._status.text, "with a message (%s)" % ui._status.text)
	editor.cancel_copy()
	_open([{"type": "ramp", "rise": 1, "length": 2}, {"type": "ramp", "rise": -1, "length": 2}])
	editor._select(1)
	editor.start_copy()
	editor.choose_copy_spot()
	editor.place_copy()
	check(editor.course.pieces.size() == 2 and "below the ground" in ui._status.text, "one that would go underground is refused (%s)" % ui._status.text)
	editor.tap_copy(0)
	editor.place_copy()
	check(editor.course.pieces.size() == 2, "wherever it goes")
	editor.cancel_copy()
	var long := CourseDesign.new()
	for i in Sharing.MOST_PIECES:
		long.pieces.append({"type": "straight", "length": 1})
	check("up to" in PieceRun.trouble(long, null, [long.pieces[0]], 0), "one past the most pieces a course can have is refused")
	# A course that already runs into itself can still have road added clear of it.
	_open([corner, corner, corner, corner, corner, {"type": "straight", "length": 3}, {"type": "straight", "length": 3}])
	check(not editor.track.clashes(5.0, true).is_empty(), "with a course that already runs into itself")
	editor._select(6)
	editor.start_copy()
	editor.choose_copy_spot()
	editor.place_copy()
	check(editor.course.pieces.size() == 8, "a copy that's clear of it still goes on")
	await frames(2)


## Real taps on the road.
func _tap_piece(index: int) -> void:
	var piece: TrackPiece = editor.track.pieces[index]
	var at := editor.track.piece_starts[index] * piece.point(0.5)
	editor._tap(editor._camera.unproject_position(at))


func _by_touch() -> void:
	_open(_ring())
	editor.fit_view()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_tap_piece(2)
	check(editor.selected == 2, "a tap picks out a piece")
	editor.start_copy()
	_tap_piece(4)
	check(editor._copy_run == ([2, 3, 4] as Array[int]), "while copying a tap takes the run there (%s)" % [editor._copy_run])
	var lit := []
	for body in editor._quick.get_children():
		if (body.get_child(0) as MeshInstance3D).material_overlay != null:
			lit.append(int(body.get_meta("piece")))
	check(lit == [2, 3, 4], "and the whole run's highlighted (%s)" % [lit])
	editor._tap(Vector2.ONE)
	check(editor._copy_run.size() == 3, "a tap off the road leaves it")
	editor.choose_copy_spot()
	_tap_piece(5)
	check(editor._copy_after == 5, "and picking where, a tap picks the spot")
	editor.cancel_copy()
	check(editor.selected == 2, "cancelling goes back to the first piece")
	await frames(2)


func _press(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)
	await frames(2)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await frames(2)


func _controller() -> void:
	_open([{"type": "straight", "length": 1}, {"type": "curve", "turn": "left", "size": 2}, {"type": "straight", "length": 2}])
	await _press(JOY_BUTTON_Y)
	await _press(JOY_BUTTON_DPAD_LEFT)
	check(pad.on_road and editor.selected == 1, "with a controller, piece 2's picked out")
	_button("Copy").grab_focus()
	await _press(JOY_BUTTON_A)
	check(editor.copying() and ui._copy_next.has_focus(), "A on Copy starts copying")
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	check(editor._copy_run == ([1, 2] as Array[int]), "right takes the run on, and stops at the end of the road")
	await _press(JOY_BUTTON_A)
	check(editor._copy_after == 2, "A goes on to where")
	await _press(JOY_BUTTON_B)
	check(editor.copying() and editor._copy_after == -1, "B goes back")
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_DPAD_LEFT)
	await _press(JOY_BUTTON_DPAD_LEFT)
	check(editor._copy_after == 0, "left and right move the spot")
	await _press(JOY_BUTTON_A)
	check(editor.course.pieces.size() == 5 and editor.course.pieces[1].type == "curve" and not editor.copying(), "and A places it")
	_open(_ring())
	editor._select(0)
	editor.start_copy()
	for i in 6:
		editor.step_copy(1)
	check(editor._copy_run.size() == 7 and editor._copy_run[0] == 0, "stepping on round a finished course keeps going the same way")
	editor.cancel_copy()
	await _press(JOY_BUTTON_B)


## The panel's off the race buttons at both sizes.
func _panel() -> void:
	var root := get_tree().root
	var was := root.size
	_open(_ring())
	for size in [Vector2i(1600, 720), Vector2i(1280, 720)]:
		root.size = size
		await frames(4)
		editor._select(2)
		await frames(4)
		check(not ui._actions.get_global_rect().intersects(ui._bottom.get_global_rect()) and ui.get_global_rect().encloses(ui._actions.get_global_rect()), "%s: the piece panel's on screen and off the race buttons" % size)
		var row := _button("Copy").get_parent().get_children().filter(func(b: Control) -> bool: return b is Button and b.visible)
		check(row.all(func(b: Button) -> bool: return b.get_minimum_size().x <= b.size.x + 0.5 and ui._actions.get_global_rect().encloses(b.get_global_rect())), "%s: and its four actions fit" % size)
		editor.start_copy()
		for step in 2:
			await frames(4)
			check(not ui._race.is_visible_in_tree(), "copying hides Race")
			var panel := ui._copy_actions.get_global_rect()
			check(not panel.intersects(ui._bottom.get_global_rect()) and ui.get_global_rect().encloses(panel) and panel.size.y < 130.0, "%s: the copy panel is too (%s)" % [size, panel])
			editor.choose_copy_spot()
			if step == 1:
				break
		editor.cancel_copy()
	root.size = was
	await frames(2)


func _saved() -> void:
	_open(_ring())
	editor._select(5)
	editor.start_copy()
	editor.choose_copy_spot()
	editor.place_copy()
	editor._select(1)
	editor.start_copy()
	editor.choose_copy_spot()
	editor.place_copy()
	var saved := editor.save()
	var loaded := CourseDesign.load_file(saved)
	check(loaded != null and JSON.stringify(loaded.to_dict()) == JSON.stringify(CourseDesign.from_dict(JSON.parse_string(JSON.stringify(editor.course.to_dict()))).to_dict()) and loaded.pieces.size() == 10, "it saves and loads the same")
	check(loaded.problems().is_empty(), "ready to race (%s)" % [loaded.problems()])
	DirAccess.remove_absolute(saved)
	await frames(2)
