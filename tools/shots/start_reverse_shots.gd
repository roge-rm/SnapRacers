extends Node

## Pictures of Start here on a picked out piece, Reverse on the course card
## and a reversed course in the editor. Run it with its own XDG_DATA_HOME:
##   XDG_DATA_HOME=build/creations/shots DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . --resolution 1280x720 res://tools/shots/start_reverse_shots.tscn
## They're saved in /srv/downloads/temp/debug/snapracers/1.3.0.

const OUT := "/srv/downloads/temp/debug/snapracers/1.3.0"
var host: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DirAccess.remove_absolute(TrackEditor.CURRENT)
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
	editor.load_course(Tracks.path_of("drawbridge_dash"))
	await get_tree().process_frame
	await _shot("reverse_before")
	editor._select(editor.course.pieces.find_custom(func(spec): return spec.get("type") == "straight"))
	await _shot("start_here_panel")
	editor._select(-1)
	editor.ui._chip.pressed.emit()
	await _shot("reverse_card")
	editor.reverse()
	editor.fit_view()
	editor._build_full()
	await _shot("reverse_card_after")
	editor.ui._card.visible = false
	editor.ui._chip.visible = true
	await _shot("reverse_after")
	get_tree().quit()


func _shot(name: String) -> void:
	for i in 60:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("saved ", name)
