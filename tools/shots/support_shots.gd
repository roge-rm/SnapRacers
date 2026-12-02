extends Node

## Takes pictures of the supports under raised road where it crosses or runs
## over other road on Twister Pines. It needs a screen, and saves in
## build/shots, each picture named with the tag given.
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/support_shots.tscn -- after

const OUT := "res://build/shots"
## [name, camera, looking at].
const SPOTS := [
	["crossing", Vector3(36.0, 3.0, 128.0), Vector3(14.0, 5.0, 146.0)],
	["banked", Vector3(-14.0, 17.0, 146.0), Vector3(5.0, 9.0, 162.0)],
	["overlap", Vector3(-38.0, 1.5, 52.0), Vector3(-62.0, 2.0, 88.0)],
	["crossing_two", Vector3(14.0, 3.0, 204.0), Vector3(-8.0, 4.0, 226.0)],
]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var args := OS.get_cmdline_user_args()
	var tag: String = args[0] if args.size() > 0 else "shot"
	var track := TrackPath.load_file("res://data/tracks/twister_pines.json")
	var builder := TrackBuilder.new(track, Conditions.resolve(track.theme, "clear", "day", 7))
	builder.scenery = "none"
	add_child(builder)
	var camera := Camera3D.new()
	camera.far = 900.0
	camera.fov = 70.0
	add_child(camera)
	camera.make_current()
	for spot: Array in SPOTS:
		camera.global_position = spot[1]
		camera.look_at(spot[2], Vector3.UP)
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/supports_%s_%s.png" % [OUT, spot[0], tag])
		print("saved ", spot[0])
	get_tree().quit()
