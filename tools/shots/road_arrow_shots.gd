extends Node

## Pictures of the soft arrows for a kart facing backwards, at a few steps of
## their fade on a dark road, a grey one, a light one, at night and on a bend,
## then from higher up. It needs a screen, and saves in OUT_DIR, or
## build/shots.
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/road_arrow_shots.tscn

## Name, course, time of day, and the kind of spot: "straight", "bend" or "ice".
const PLACES := [
	["dark", "castle_keep", "day", "straight"],
	["grey", "peach_pit", "day", "straight"],
	["light", "glacier_glide", "day", "ice"],
	["night", "peach_pit", "night", "straight"],
	["bend", "peach_pit", "day", "bend"],
]
const FADES := [0.0, 0.5, 1.0]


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
	await _arrows()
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


## Near the start of the longest run of road that's straight, or that bends,
## or that's ice.
func _spot(track: TrackPath, kind := "straight") -> float:
	var best := 60.0
	var most := 0.0
	var run := 0.0
	var at := 60.0
	while at < track.length - 60.0:
		var curve := absf(track.bend_at(at))
		var fits := curve < 0.004
		if kind == "bend":
			fits = curve > 0.02 and curve < 0.08
		elif kind == "ice":
			fits = track.pieces[track.piece_of[track._index_before(at)]].surface == "ice"
		run = run + 2.0 if fits and track.solid_at(at) and track.up_at(at).y > 0.97 and track.lanes_at(at).size() == 1 else 0.0
		if run > most:
			most = run
			best = at if kind != "straight" else at - run * 0.25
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


func _arrows() -> void:
	for place in PLACES:
		var race := await _start(Game.MODE_RACE, place[1], place[2])
		var arrows: RoadArrows = race.get_children().filter(func(n): return n is RoadArrows)[0]
		arrows.set_physics_process(false)
		_put(race, _spot(race.track, place[3]) + (30.0 if place[3] == "straight" else -4.0 if place[3] == "ice" else 0.0), PI)
		race.player.camera.snap()
		for fade: float in FADES:
			arrows.shown = fade
			arrows._backwards = RoadArrows.WAIT
			for i in 12:
				arrows._place()
			await _snap("%s_%03d" % [place[0], roundi(fade * 100.0)])
		# From higher up, to see their shape.
		var high := Camera3D.new()
		race.add_child(high)
		var at := race.track.place_at(race.player.offset + 6.0, 9.0)
		high.look_at_from_position(at.origin, race.track.point_at(race.player.offset - 16.0))
		high.make_current()
		await _snap("%s_high" % place[0])
