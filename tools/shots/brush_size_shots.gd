extends Node

## The Ground tab's Brush tile at 9 and the brush ring on the ground. Run with
## its own XDG_DATA_HOME:
##   XDG_DATA_HOME=$PWD/build/creations/bs DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . --windowed --resolution 1280x591 res://tools/shots/brush_size_shots.tscn

const OUT := "/srv/downloads/temp/debug/snapracers/ground-speed"
var host: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	Game.show_track_editor()
	var editor: TrackEditor = null
	while editor == null:
		await get_tree().process_frame
		for child in host.get_children():
			if child is TrackEditor:
				editor = child
	editor.load_course(Tracks.path_of("trulli_turns"))
	await _frames(30)
	var ui := editor.ui
	ui._show_category(TrackEditorUI.CATEGORIES.size() + 2)
	editor.fit_view()
	editor._zoom(0.7)
	ui.ground_tool = "raise"
	ui.ground_brush = 7
	ui._show_category(ui._category)
	await _frames(30)
	await _save("brush-sizes-7")
	ui.cycle_ground_brush()
	ui._show_category(ui._category)
	var at := get_viewport().get_visible_rect().size * Vector2(0.62, 0.45)
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	await _frames(60)
	await _save("brush-sizes")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
