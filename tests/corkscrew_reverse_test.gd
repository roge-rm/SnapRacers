extends SceneTree

## Drives karts through the corkscrews on the real courses, forward, reversed
## and mirrored. The AI drives, as it does a player's kart on autopilot. Each
## one should stay on near the middle, keep most of its speed and come out the
## right way up. By default it does the first two Corkscrew Cup courses
## reversed, and with "all" every corkscrew every way round.
## With "sweep" it also finds the slowest a kart can go round at, holding its
## speed.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/corkscrew_reverse_test.gd [-- all] [-- sweep]

const LAYOUTS := [[false, false], [false, true], [true, false], [true, true]]


class Ride:
	extends Node

	signal done(result: Dictionary)

	var course := ""
	var mirrored := false
	var reversed := false
	## Speed going in, or 0 to drive up to it from well back.
	var entry := 0.0
	var track: TrackPath
	var kart: Kart
	var ai: AIDriver
	var offset := 0.0
	var tick := 0
	var cork_start := -1.0
	var cork_end := -1.0
	var speed_in := -1.0
	var slowest := INF
	var lowest_up := 1.0
	var stuck := 0
	var widest := 0.0
	var speed_out := 0.0
	var off_road := false

	func _ready() -> void:
		track = TrackPath.load_file(Tracks.path_of(course))
		track.apply_layout(mirrored, reversed)
		add_child(TrackBuilder.new(track))
		for k in track.points.size():
			if track.pieces[track.piece_of[k]].type == "corkscrew":
				if cork_start < 0.0:
					cork_start = track.distances[k]
				cork_end = track.distances[k]
		offset = cork_start - (80.0 if entry <= 0.0 else 4.0)
		kart = Kart.new()
		kart.build(KartDesign.load_file("res://tests/data/legacy/starter.json"))
		kart.transform = track.place_at(offset, 0.05)
		add_child(kart)
		if entry > 0.0:
			kart.linear_velocity = track.forward_at(offset) * entry
		ai = AIDriver.new()
		ai.kart = kart
		ai.track = track
		# Set going, it holds that speed and the AI only steers.
		if entry <= 0.0:
			kart.controls = ai.controls
		add_child(ai)

	func _physics_process(_delta: float) -> void:
		tick += 1
		offset = track.offset_of(kart.global_position, offset, 30.0)
		ai.offset = offset
		if entry > 0.0:
			kart.controls.steer = ai.controls.steer
			var going := kart.linear_velocity.length()
			kart.controls.throttle = clampf((entry - going) * 0.5, 0.0, 1.0)
			kart.controls.brake = clampf((going - entry - 1.0) * 0.3, 0.0, 1.0)
		var speed := kart.linear_velocity.length()
		if speed_in < 0.0 and offset >= cork_start:
			speed_in = speed
		if offset >= cork_start and offset <= cork_end:
			slowest = minf(slowest, speed)
			lowest_up = minf(lowest_up, kart.global_basis.y.y)
			if kart.sticking:
				stuck += 1
			widest = maxf(widest, absf((kart.global_position - track.point_at(offset)).dot(track.right_at(offset))))
			if kart.global_position.distance_to(track.point_at(offset)) > 5.0:
				off_road = true
		if offset <= cork_end:
			speed_out = speed
		var out := offset > cork_end + 20.0
		if out or off_road or tick > 60 * 30:
			done.emit({
				"course": course, "mirrored": mirrored, "reversed": reversed, "entry": entry,
				"through": out and not off_road and kart.global_basis.y.y > 0.8,
				"along": offset - cork_start, "off_road": off_road, "up_end": kart.global_basis.y.y, "in": speed_in, "slowest": slowest, "out": speed_out, "lowest_up": lowest_up, "stuck": stuck, "widest": widest,
			})
			set_physics_process(false)


class Runner:
	extends Node

	var rides: Array[Dictionary] = []
	var failures := 0
	var sweep_low := {}

	func _ready() -> void:
		var args := OS.get_cmdline_user_args()
		var courses := ["serpent_summit", "lakeshore_plunge"]
		for course in courses:
			for layout in LAYOUTS:
				if args.has("all") or layout[1]:
					rides.append({"course": course, "mirrored": layout[0], "reversed": layout[1], "entry": 0.0})
		if args.has("sweep"):
			for course in courses:
				for layout in LAYOUTS:
					for entry in [7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 16.0]:
						rides.append({"course": course, "mirrored": layout[0], "reversed": layout[1], "entry": entry})
		_next()

	func _next() -> void:
		for child in get_children():
			child.queue_free()
		if rides.is_empty():
			for key in sweep_low:
				print("  slowest that gets round, %s: %s" % [key, sweep_low[key]])
			print("All corkscrew ride checks passed." if failures == 0 else "%d corkscrew ride checks failed." % failures)
			get_tree().quit(1 if failures > 0 else 0)
			return
		var ride := Ride.new()
		var spec: Dictionary = rides.pop_front()
		ride.course = spec.course
		ride.mirrored = spec.mirrored
		ride.reversed = spec.reversed
		ride.entry = spec.entry
		ride.done.connect(_finished, CONNECT_DEFERRED)
		add_child(ride)

	func _finished(r: Dictionary) -> void:
		var name := "%s%s%s" % [r.course, " mirrored" if r.mirrored else "", " reversed" if r.reversed else ""]
		var line := "%s: in %.1f m/s, slowest %.1f, out %.1f, up.y %.2f at most upside down, stuck %d frames, %.1f m from the middle at most, ended %.0f m in, off road %s, up.y %.2f at the end" % [name, r["in"], r.slowest, r.out, r.lowest_up, r.stuck, r.widest, r.along, r.off_road, r.up_end]
		if r.entry > 0.0:
			print("    set going in at %.0f: %s, %s" % [r.entry, "round" if r.through else "falls off", line])
			if r.through:
				sweep_low[name] = minf(sweep_low.get(name, INF), r.entry)
		else:
			var ok: bool = r.through and r.lowest_up < -0.8 and r.out > r["in"] * 0.6 and r.widest < 2.0
			# Coming in slow out of a hairpin reversed, it speeds up through it
			# on full throttle, and isn't carried round at the speed it got on.
			if r.reversed and r["in"] < 18.0:
				ok = ok and r.out > r["in"] + 2.0
			print(("  ok    " if ok else "  FAIL  ") + line)
			if not ok:
				failures += 1
		_next()


func _initialize() -> void:
	root.add_child(Runner.new())
