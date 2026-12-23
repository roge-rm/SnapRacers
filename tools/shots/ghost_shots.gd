extends Node

## Pictures of the time trial ghost ahead, beside, close to the camera and on
## top of your kart, by day and at night. It needs a screen, and saves in
## OUT_DIR, or build/shots.
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/ghost_shots.tscn

var host: Node
var out := ""


func _ready() -> void:
	out = OS.get_environment("OUT_DIR") if OS.has_environment("OUT_DIR") else "res://build/shots"
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	seed(1)
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.settings.set_value("race", "kart", "kart_kid")
	Game.settings.set_value("race", "weather", "clear")
	await _ghost()
	get_tree().quit()


func _start(mode: String, course: String, time: String) -> Race:
	Game.settings.set_value("race", "time", time)
	var before := Game._screen
	Game.start_course(mode, Tracks.path_of(course))
	while not (Game._screen is Race and Game._screen != before):
		await get_tree().process_frame
	var race := Game._screen as Race
	for i in 14:
		await get_tree().process_frame
	race.set_physics_process(false)
	race.started = true
	for racer in race.racers:
		racer.kart.freeze = true
		racer.kart.visible = racer.player
	return race


## The start of the longest straight.
func _spot(track: TrackPath) -> float:
	var best := 60.0
	var most := 0.0
	var run := 0.0
	var at := 60.0
	while at < track.length - 60.0:
		run = run + 2.0 if absf(track.bend_at(at)) < 0.004 else 0.0
		if run > most:
			most = run
			best = at - run * 0.25
		at += 2.0
	return best


func _put(race: Race, offset: float, turned: float, across := 0.0) -> void:
	var kart := race.player.kart
	var at := race.track.place_at(offset, -kart._ground_y)
	at.origin += at.basis.x * across
	at.basis = at.basis * Basis(Vector3.UP, turned)
	kart.global_transform = at
	race.player.offset = offset
	for w in kart.wheels:
		w.grounded = true


func _snap(path: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, path])
	print("saved ", path)


func _ghost() -> void:
	for time in ["day", "night"]:
		var race := await _start(Game.MODE_TIME_TRIAL, "peach_pit", time)
		var run := race.ghost_run
		if run == null:
			run = GhostRun.new(race)
			race.add_child(run)
		run.set_physics_process(false)
		race.player.progress.laps = 0
		var offset := _spot(race.track)
		_put(race, offset, 0.0)
		race.player.camera.snap()
		for spot in [["ahead", 9.0, 2.5], ["beside", 1.5, 2.6], ["close", -3.0, 1.2], ["on_top", 0.0, 0.0]]:
			var where := race.track.place_at(offset + spot[1], -race.player.kart._ground_y)
			where.origin += where.basis.x * spot[2]
			var lap := LapGhost.new()
			lap.time = 60.0
			lap.first = 0.0
			var q := where.basis.get_rotation_quaternion()
			for i in 902:
				lap.points.append(where.origin)
				lap.turns.append(Vector4(q.x, q.y, q.z, q.w))
			var who := "scrambler" if spot[0] == "ahead" and time == "night" else "volt"
			lap.kart = Game.stock_kart(who).to_dict()
			lap.driver = Game.roster_driver("brickley").to_dict()
			run.ghost = lap
			run._show(5.0)
			await _snap("%s_%s" % [spot[0], time])
