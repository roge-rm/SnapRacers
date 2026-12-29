extends Node

## Three menu photo candidates per course, in a separate folder for picking.
##   DISPLAY=:0 godot --windowed --fixed-fps 60 --path . res://tools/shots/menu_candidates.tscn -- /absolute/output [course_id ...]
## With no ids, shoot everything after the Baseplate Cup.

const SIZE := Vector2i(1280, 720)
var folder: String


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Give an absolute output folder")
		get_tree().quit(1)
		return
	folder = args[0]
	var all := Tracks.all()
	var ids := all.slice(4) if args.size() == 1 else Array(args.slice(1))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	get_window().mode = Window.MODE_WINDOWED
	await get_tree().process_frame
	get_window().size = SIZE
	await get_tree().process_frame
	Sounds.hushed = true
	Graphics.level = "high"
	Graphics.apply_to(get_viewport())
	for id: String in ids:
		if id not in all or not await _shoot(id, all.find(id)):
			push_error("Could not photograph %s" % id)
			get_tree().quit(1)
			return
		print("saved ", id)
	get_tree().quit()


## Find a bend with continuous road under the pack and a clear approach.
func _spot(track: TrackPath, start: float, rear: bool) -> float:
	var best := start
	var score := -INF
	for i in 22:
		var at := start + track.length * i / 80.0
		var safe := true
		for d in range(-16, 17, 2):
			if not track.solid_at(at + d) or track.up_at(at + d).y < 0.88 or track.lanes_at(at + d).size() > 1:
				safe = false
				break
		if not safe:
			continue
		var bend := track.forward_at(at).angle_to(track.forward_at(at + (30.0 if rear else -30.0)))
		var value := -absf(bend - (0.85 if rear else 0.45)) - track.curvature_at(at) * 3.0
		if value > score:
			best = at
			score = value
	return best


func _shoot(id: String, index: int) -> bool:
	seed(id.hash())
	var track := TrackPath.load_file(Tracks.path_of(id))
	var weather := {"frostbite_forest": "snow", "monsoon_mire": "rain"}.get(id, "clear") as String
	var conditions := Conditions.for_race(track.theme, weather, "day", track.weather, track.time, track.fixed_time, id.hash(), false)
	var scene := TrackBuilder.new(track, conditions)
	add_child(scene)
	var keys := Game.stock_keys()
	var drivers := Game.stock_driver_keys()
	var pack: Array[Kart] = []
	for i in 3:
		var kart := Kart.new()
		kart.build(Game.stock_kart(keys[(index * 13 + i * 7) % keys.size()]), Game.roster_driver(drivers[(index + i) % drivers.size()]))
		kart.freeze = true
		kart.lights_on = conditions.dark()
		scene.add_child(kart)
		pack.append(kart)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.make_current()
	for i in 3:
		var rear := i == 2
		var side := 1.0 if (index + i) % 2 == 0 else -1.0
		var at := _spot(track, track.length * (i + randf_range(0.03, 0.18)) / 3.0, rear)
		var frame := track.place_at(at, 0.03)
		for j in 3:
			var kart := pack[j]
			var gap := (6.0 if rear else -6.0) * j
			var place := track.place_at(at + gap, 0.03)
			var spread := minf(2.1, (track.width - kart.width()) * 0.4)
			place.origin += place.basis.x * spread * side * (0 if j == 0 else (-1 if j == 1 else 1))
			kart.global_transform = place
			kart.reset_physics_interpolation()
		var scale_by := clampf(maxf(pack[0].width() / 2.0, pack[0].tail_length() / 1.85), 1.0, 1.45)
		var eye := Vector3(2.55 * side, 1.42 if i == 0 else 2.05, -3.55)
		if rear:
			eye = Vector3(2.35 * side, 2.4, 4.25)
		cam.fov = 57.0
		cam.global_position = frame * (eye * scale_by)
		cam.look_at(frame * Vector3(-0.5 * side, 0.93, -1.35 if rear else 1.1), frame.basis.y)
		cam.reset_physics_interpolation()
		for n in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		if picture.get_size() != SIZE or picture.save_jpg(folder.path_join("%s_%d.jpg" % [id, i]), 0.85) != OK:
			return false
	scene.queue_free()
	await get_tree().process_frame
	return true
