extends Node

## Takes a picture every few metres of an AI kart driving through a course's
## corkscrew, from behind and a little above, the way the road faces. It
## needs a screen, and saves in build/shots, or the folder after --, then the
## course and "reversed" or "mirrored".
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . --fixed-fps 60 res://tools/shots/corkscrew_ride_shots.tscn -- /some/folder serpent_summit reversed

var out := "res://build/shots"
var track: TrackPath
var kart: Kart
var ai: AIDriver
var camera: Camera3D
var offset := 0.0
var cork_start := -1.0
var cork_end := -1.0
var next_shot := 0.0
var shots := 0
var busy := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	var course: String = args[1] if args.size() > 1 else "serpent_summit"
	DirAccess.make_dir_recursive_absolute(out)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#9cc8e8")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	world.environment.ambient_light_energy = 0.6
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, 0.6, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	track = TrackPath.load_file(Tracks.path_of(course))
	track.apply_layout(args.has("mirrored"), args.has("reversed"))
	add_child(TrackBuilder.new(track))
	for k in track.points.size():
		if track.pieces[track.piece_of[k]].type == "corkscrew":
			if cork_start < 0.0:
				cork_start = track.distances[k]
			cork_end = track.distances[k]
	offset = cork_start - 80.0
	next_shot = cork_start - 10.0
	kart = Kart.new()
	kart.build(KartDesign.load_file("res://tests/data/legacy/starter.json"))
	kart.transform = track.place_at(offset, 0.05)
	add_child(kart)
	ai = AIDriver.new()
	ai.kart = kart
	ai.track = track
	kart.controls = ai.controls
	add_child(ai)
	camera = Camera3D.new()
	camera.fov = 65.0
	add_child(camera)
	camera.make_current()


func _physics_process(_delta: float) -> void:
	offset = track.offset_of(kart.global_position, offset, 30.0)
	ai.offset = offset
	var up := track.up_at(offset)
	var at := kart.global_position
	camera.look_at_from_position(at - track.forward_at(offset) * 7.0 + up * 2.5, at + up * 0.8, up)
	if offset >= next_shot and not busy:
		next_shot += 8.0
		_shoot()
	if offset > cork_end + 15.0 and not busy:
		get_tree().quit()


func _shoot() -> void:
	busy = true
	await RenderingServer.frame_post_draw
	shots += 1
	var name := "%s/%02d_%03dm_%.0fms.png" % [out, shots, int(offset - cork_start), kart.linear_velocity.length()]
	get_viewport().get_texture().get_image().save_png(name)
	busy = false
