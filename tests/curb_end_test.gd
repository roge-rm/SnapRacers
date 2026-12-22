extends SceneTree

## Curbs start and finish with a ramp, so a kart that meets the end of one
## square on drives up it and keeps its speed. It drives stock karts at the
## ends of a course's curbs and compares each with the same run with the curbs
## taken away.
##
## Run it with:
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/curb_end_test.gd
## With "table" after a -- it prints every run too, and "rays" or "body" lets
## only the karts' wheel rays or only their bodies meet the curbs. "ridges"
## leaves the curbs' ridges on.

const KARTS := ["quarter_mile", "tuk_tuk", "tiddler", "redline", "pip"]
const SPEEDS := [10.0, 20.0, 30.0]
## Where the middle of the kart goes, in metres out from the road's edge. The
## curb is 1.5 m wide.
const OFFSETS := [-0.3, 0.3, 0.75, 1.2]
const RUN_UP := 5.0
const PAST := 5.0
## A layer nothing else uses.
const LAYER_ALONE := 1 << 20
const HIGHEST := 0.35
## The most a curb may rise from one metre to the next, in metres.
const STEEPEST := 0.06
## Courses whose curbs are measured all over, in all four layouts: hills, old
## narrow road, every kind of split, banks and a cut bend.
const MEASURED := ["res://data/tracks/peach_pit.json", "res://data/tracks/hairpin_hall.json",
	"res://data/tracks/windmill_ridge.json", "res://data/tracks/bohemian_bends.json",
	"res://data/tracks/devils_dust.json", "res://data/tracks/pine_hill_leap.json",
	"res://data/tracks/muddy_meadow.json", "res://tests/data/split_course.json",
	"res://tests/data/split_jump_both_course.json", "res://tests/data/split_uneven_course.json",
	"res://tests/data/raised_split_course.json", "res://tests/data/castle_course.json",
	"res://tests/data/cut_bend_oval.json", "res://tests/data/ground_course.json"]

var failures := 0
var args := PackedStringArray()
var karts := KARTS
var speeds := SPEEDS


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("karts="):
			karts = Array(arg.get_slice("=", 1).split(","))
		if arg.begins_with("speed="):
			speeds = [float(arg.get_slice("=", 1))]
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func lay(track: TrackPath) -> TrackBuilder:
	var builder := TrackBuilder.new(track)
	builder.scenery = "none"
	builder.sky = false
	root.add_child(builder)
	return builder


func kerbs_of(builder: TrackBuilder) -> Array[StaticBody3D]:
	var found: Array[StaticBody3D] = []
	for child in builder.get_children():
		if child is StaticBody3D and child.get_meta("kerb", false):
			found.append(child)
	return found


## How high a curb stands above the road at each sample it covers, and where
## its middle is across the road, from what karts hit.
func heights(kerb: StaticBody3D, track: TrackPath) -> Dictionary:
	var faces: PackedVector3Array
	for child in kerb.get_children():
		if child is CollisionShape3D:
			faces = child.shape.get_faces()
	var looks := PackedVector3Array()
	var uvs := PackedVector2Array()
	for child in kerb.get_children():
		if child is MeshInstance3D:
			var arrays: Array = child.mesh.surface_get_arrays(0)
			looks = arrays[Mesh.ARRAY_VERTEX]
			uvs = arrays[Mesh.ARRAY_TEX_UV]
	# The picture and what karts hit are the same shape.
	if looks.size() != faces.size():
		return {}
	for i in faces.size():
		if looks[i].distance_squared_to(faces[i]) > 0.000001:
			return {}
	var found := {}
	for i in faces.size():
		var k := track.distances.bsearch(uvs[i].x - 0.01) % track.points.size()
		var up := (faces[i] - track.points[k]).dot(track.ups[k]) - TrackBuilder.LIFT
		var across := (faces[i] - track.points[k]).dot(track.rights[k])
		var was: Array = found.get(k, [0.0, INF, -INF])
		found[k] = [maxf(was[0], up), minf(was[1], across), maxf(was[2], across)]
	return found


## The most any curb of a course rises in a metre, ends included.
func steepest(builder: TrackBuilder) -> float:
	var worst := 0.0
	var count := builder.track.points.size()
	for kerb in kerbs_of(builder):
		var found := heights(kerb, builder.track)
		if found.is_empty():
			return INF
		for k: int in found:
			for next: int in [(k + 1) % count, (k - 1 + count) % count]:
				var apart := builder.track.points[k].distance_to(builder.track.points[next])
				worst = maxf(worst, (found[k][0] - (found[next][0] if found.has(next) else 0.0)) / maxf(apart, 0.1))
	return worst


## Each end of each curb, with the way onto it, and x out over it.
func ends_of(builder: TrackBuilder) -> Array:
	var track := builder.track
	var count := track.points.size()
	var ends: Array = []
	for kerb in kerbs_of(builder):
		var found := heights(kerb, track)
		for k: int in found:
			var first := not found.has((k - 1 + count) % count)
			if not first and found.has((k + 1) % count):
				continue
			var side := signf(found[k][1] + found[k][2])
			ends.append({"at": track.points[k] + track.rights[k] * side * track.width * 0.5,
				"way": track.forwards[k] if first else -track.forwards[k], "up": track.ups[k], "out": track.rights[k] * side})
	return ends


## Drives a kart at a curb's end, and says how fast it's going PAST metres on
## and how high it got.
func drive(end: Dictionary, name: String, speed: float, offset: float) -> Dictionary:
	var kart := Kart.new()
	kart.build(KartDesign.load_file("res://data/karts/stock/%s.json" % name))
	var from: Vector3 = end.at + end.out * offset - end.way * RUN_UP
	kart.transform = Transform3D(Basis.looking_at(end.way, end.up), from + end.up * 0.4)
	if args.has("body"):
		kart.collision_mask |= LAYER_ALONE
	root.add_child(kart)
	if args.has("rays"):
		for child in get_nodes_in_group("curb_end_kerbs"):
			kart.add_collision_exception_with(child)
	# Settled onto its springs first.
	kart.locked = true
	await frames(30)
	kart.locked = false
	kart.global_position = Vector3(from.x, kart.global_position.y, from.z)
	kart.linear_velocity = end.way * speed
	kart.angular_velocity = Vector3.ZERO
	kart.controls.throttle = 1.0
	var low := kart.global_position.y
	var top := low
	var speed_there := 0.0
	var least := speed
	var touched := 0
	for i in 150:
		await physics_frame
		top = maxf(top, kart.global_position.y)
		least = minf(least, kart.linear_velocity.dot(end.way))
		for body in kart.get_colliding_bodies():
			if body.get_meta("kerb", false):
				touched += 1
		if (kart.global_position - from).dot(end.way) > RUN_UP + PAST:
			speed_there = kart.linear_velocity.dot(end.way)
			break
	# Up a bit longer to see how high it goes.
	for i in 40:
		await physics_frame
		top = maxf(top, kart.global_position.y)
	kart.queue_free()
	await frames(1)
	return {"speed": speed_there, "rise": top - low, "least": least, "touched": touched}


func _run() -> void:
	# Two straights joined by hairpins.
	var track := TrackPath.from_dict({"theme": "orchard", "pieces": [
		{"type": "straight", "length": 3},
		{"type": "curve", "turn": "right", "size": 1},
		{"type": "curve", "turn": "right", "size": 1},
		{"type": "straight", "length": 3},
		{"type": "curve", "turn": "right", "size": 1},
		{"type": "curve", "turn": "right", "size": 1},
	]})
	var builder := lay(track)
	await frames(2)
	var ends := ends_of(builder)
	check(ends.size() >= 8, "the course has curb ends to drive at (%d)" % ends.size())
	# Away from the gantry's posts.
	ends = ends.filter(func(end: Dictionary) -> bool: return track.points[0].distance_to(end.at) > 60.0)
	ends = [ends[0], ends[-1]]
	var kerbs := kerbs_of(builder)
	if args.has("body"):
		for kerb in kerbs:
			kerb.collision_layer = LAYER_ALONE
	elif args.has("rays"):
		for kerb in kerbs:
			kerb.add_to_group("curb_end_kerbs")
	# Without its ridges, which bounce karts on purpose, so only the end shows.
	if not args.has("ridges"):
		for kerb in kerbs:
			kerb.set_meta("kerb", false)
	var with := await runs(ends)
	for kerb in kerbs:
		kerb.queue_free()
	await frames(2)
	var without := await runs(ends)
	for speed: float in speeds:
		var worst := INF
		var total := 0.0
		var count := 0
		var highest := 0.0
		var what := ""
		var slowest := INF
		for key in with:
			if key[2] != speed:
				continue
			var kept: float = with[key].speed / maxf(without[key].speed, 0.1)
			if args.has("table"):
				print("end %d %-10s %2d m/s offset %5.2f: %5.1f against %5.1f m/s, kept %3d%%, least %5.1f, rise %.2f against %.2f, touched %d" % [key[0], key[1], key[2], key[3], with[key].speed, without[key].speed, kept * 100.0, with[key].least, with[key].rise, without[key].rise, with[key].touched])
			total += kept
			slowest = minf(slowest, with[key].least / minf(without[key].least, speed))
			count += 1
			highest = maxf(highest, with[key].rise - without[key].rise)
			if kept < worst:
				worst = kept
				what = str(key)
		if speed >= 20.0:
			check(worst > 0.9, "square on at %d m/s a kart keeps its speed (%.0f%% at worst %s, %.0f%% on average)" % [speed, worst * 100.0, what, total / count * 100.0])
		else:
			check(slowest > 0.95, "at %d m/s the end doesn't slow it down (%.0f%% at worst)" % [speed, slowest * 100.0])
		check(highest < HIGHEST, "and it isn't thrown up (%.2f m higher at most)" % highest)
	builder.queue_free()
	await frames(2)
	if speeds == SPEEDS:
		measure()
	print("All curb end checks passed." if failures == 0 else "%d curb end checks failed." % failures)
	quit(1 if failures > 0 else 0)


## Every curb on a mix of courses, whatever cuts it off.
func measure() -> void:
	for path: String in MEASURED:
		var worst := 0.0
		var count := 0
		for layout in [[false, false], [true, false], [false, true], [true, true]]:
			var track := TrackPath.load_file(path)
			track.apply_layout(layout[0], layout[1])
			var builder := lay(track)
			worst = maxf(worst, steepest(builder))
			count += kerbs_of(builder).size()
			builder.free()
		check(count > 0 and worst < STEEPEST, "%s: no curb has a step at its end or along it, any way round (%d curbs, %.3f m in a metre at most)" % [path.get_file().get_basename(), count, worst])
	# Old courses can have narrower road.
	var narrow := lay(TrackPath.from_dict({"theme": "orchard", "width": 8.0, "pieces": [
		{"type": "curve", "turn": "right", "size": 1}, {"type": "straight", "length": 1},
		{"type": "curve", "turn": "left", "size": 1}, {"type": "straight", "length": 1}]}))
	var step := steepest(narrow)
	check(kerbs_of(narrow).size() > 0 and step < STEEPEST, "nor on narrow road (%.3f m)" % step)


func runs(ends: Array) -> Dictionary:
	var found := {}
	for e in ends.size():
		for name: String in karts:
			for speed: float in speeds:
				for offset: float in OFFSETS:
					found[[e, name, speed, offset]] = await drive(ends[e], name, speed, offset)
	return found
