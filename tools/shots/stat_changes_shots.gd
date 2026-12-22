extends Node

## Pictures of the stat changes for a part in hand: a new one, with Mirror on,
## with the card open, and where it can't go. Run it with its own
## XDG_DATA_HOME, once for each size:
##   XDG_DATA_HOME=$PWD/build/t/shots DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . --resolution 1600x720 res://tools/shots/stat_changes_shots.tscn -- /some/folder

const SPOT := Vector3i(7, 3, 11)

var _out := "res://build/shots"
var _size := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_size = str(get_window().size.x)
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	Game.design = KartDesign.load_file("res://tests/data/old_starter.json")
	Game.show_garage()
	await get_tree().create_timer(2.0).timeout
	var garage: Garage = host.find_children("*", "Garage", true, false)[0]
	garage.start_placing("engine_small", Basis.IDENTITY, null, SPOT)
	await _shot("1_engine")
	garage.set_mirror(true)
	await _shot("2_mirror")
	garage.ui._stats_chip.pressed.emit()
	await _shot("3_card")
	garage.ui._stats_card.find_children("*", "IconButton", true, false)[0].pressed.emit()
	garage.set_mirror(false)
	garage.start_placing("ballast", Basis.IDENTITY, null, SPOT)
	await _shot("4_ballast")
	garage.place()
	await _shot("5_no_room")
	get_tree().quit()


func _shot(title: String) -> void:
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/stats_%s_%s.png" % [_out, _size, title])
