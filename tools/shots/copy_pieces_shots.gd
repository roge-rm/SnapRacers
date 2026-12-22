extends Node

## Pictures of copying pieces in the track editor: the piece popup, picking a
## run, and picking where it goes, where it fits and where it doesn't. Run it
## with its own XDG_DATA_HOME, once for each size:
##   XDG_DATA_HOME=$PWD/build/t/shots DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . --resolution 1600x720 res://tools/shots/copy_pieces_shots.tscn -- /some/folder

var _out := "res://build/shots"
var _size := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	DirAccess.remove_absolute(TrackEditor.CURRENT)
	_size = str(get_window().size.x)
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	Game.show_track_editor()
	await get_tree().create_timer(1.0).timeout
	var editor: TrackEditor = host.find_children("*", "TrackEditor", true, false)[0]
	var corner := {"type": "curve", "turn": "right", "size": 2}
	var made := CourseDesign.new()
	made.name = "Copy shots"
	made.pieces = [{"type": "straight", "length": 3}, {"type": "straight", "length": 2}, corner, corner,
		{"type": "split", "length": 3}, {"type": "straight", "length": 2, "surface": "dirt"}, corner, corner]
	editor.course = made
	editor._refresh(true)
	editor.fit_view()
	await _shot(editor, "1_closed_piece", 2)
	editor.start_copy()
	editor.tap_copy(5)
	await _shot(editor, "2_closed_run")
	editor.choose_copy_spot()
	await _shot(editor, "3_closed_spot")
	editor.tap_copy(0)
	await _shot(editor, "4_closed_no_room")
	editor.cancel_copy()
	made.pieces.resize(6)
	editor._select(-1)
	editor._refresh(true)
	editor.fit_view()
	await _shot(editor, "5_open_piece", 3)
	editor.start_copy()
	editor.tap_copy(5)
	editor.choose_copy_spot()
	await get_tree().create_timer(1.0).timeout
	await _shot(editor, "6_open_end")
	editor.place_copy()
	await get_tree().create_timer(1.5).timeout
	await _shot(editor, "7_open_placed")
	DirAccess.remove_absolute(TrackEditor.CURRENT)
	get_tree().quit()


func _shot(editor: TrackEditor, title: String, select := -1) -> void:
	if select >= 0:
		editor._select(select)
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/copy_%s_%s.png" % [_out, _size, title])
