extends Node

## Drops a kart slowly into the gap of a jump on a course on the ground and
## checks that it sinks in the water or burns in the lava there and is then
## put back past the gap. A kart beside the jump, one flying over the gap and
## one on the landing are left alone. It runs as a scene because the race
## uses the Game autoload. The course is the first argument, and the kind of
## splash it should make the second:
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/gap_sink_test.tscn -- strawberry_straight water

var failures := 0
var resets := 0
var splashes: Array[String] = []
var race: Race
var kart: Kart


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var course: String = args[0] if args.size() > 0 else "strawberry_straight"
	var expect: String = args[1] if args.size() > 1 else "water"
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.show_race(Game.TRACKS + "/%s.json" % course)
	while race == null:
		await get_tree().process_frame
		for child in host.get_children():
			if child is Race:
				race = child
	while not race.started:
		await get_tree().physics_frame
	kart = race.player.kart
	kart.was_reset.connect(func() -> void: resets += 1)
	kart.splashed.connect(func(kind: String) -> void: splashes.append(kind))
	var track := race.track

	# The middle of the first jump's gap, and where the gap ends.
	var count := track.points.size()
	var first := -1
	for k in range(1, count):
		if not track.solids[k] and track.solids[k - 1]:
			first = k
			break
	check(first >= 0, "%s has a jump" % course)
	if first < 0:
		_finish()
		return
	var last := first
	while not track.solids[(last + 1) % count]:
		last += 1
	var middle_k := (first + last) / 2
	var gap_at := track.offset_of(track.points[middle_k])
	var gap_end := track.offset_of(track.points[(last + 1) % count])
	var floor_y := race.builder.ground_at(track.points[middle_k].x, track.points[middle_k].z)
	var raised := track.points[first - 1].y - floor_y > TrackBuilder.RAISED + TrackPiece.KICKER_HEIGHT
	print("  the jump's lip is %.1f m up" % (track.points[first - 1].y - floor_y))

	# Beside a jump on the ground, on the grass, nothing happens. Beside a
	# raised one it's well below the road and put back like anywhere else.
	if not raised:
		var beside := track.point_at(gap_at) + track.right_at(gap_at) * (track.width * 0.5 + Race.GAP_MARGIN + 3.0)
		await _place(Vector3(beside.x, race.builder.ground_at(beside.x, beside.z) + 0.6, beside.z), Vector3.ZERO, track.forward_at(gap_at))
		await _frames(90)
		check(resets == 0 and splashes.is_empty(), "a kart beside the jump is left alone")

	# Flying over the gap from the lip, it lands on the road past it.
	var lip := track.offset_of(track.points[first - 1])
	var from := track.point_at(lip) + track.up_at(lip) * 0.7
	await _place(from, track.forward_at(lip) * 26.0 + Vector3.UP * 3.0, track.forward_at(lip))
	await _frames(120)
	check(resets == 0 and splashes.is_empty(), "a kart that clears the jump is left alone (now %.0f m past the gap)" % _ahead(gap_end, race.player.offset))

	# On the landing just past the gap, nothing happens.
	var landing := track.point_at(gap_end + Race.LANDING) + track.up_at(gap_end + Race.LANDING) * 0.6
	await _place(landing, Vector3.ZERO, track.forward_at(gap_end + Race.LANDING))
	await _frames(90)
	check(resets == 0 and splashes.is_empty(), "a kart on the landing is left alone")

	# Dropped slowly into the gap, from just under the road, it sinks or
	# burns and is put back past it.
	var drop := track.point_at(gap_at)
	await _place(Vector3(drop.x, maxf(floor_y + 2.0, drop.y - 1.0), drop.z), Vector3.DOWN * 1.0, track.forward_at(gap_at))
	var frames := 0
	while resets == 0 and frames < 600:
		await get_tree().physics_frame
		frames += 1
	if expect == "":
		check(splashes.is_empty(), "nothing to splash in")
	else:
		check(splashes == [expect], "it goes into the %s (%s)" % [expect, ", ".join(splashes)])
	check(resets == 1, "and it is reset (%d frames)" % frames)
	await _frames(60)
	var past := _ahead(gap_end, race.player.offset)
	check(track.solid_at(race.player.offset) and past >= 0.0 and past < 40.0, "past the gap, %.1f m on from its end" % past)
	var road := track.point_at(race.player.offset)
	check(kart.global_position.distance_to(road) < 8.0, "on the road (%.1f m from its middle)" % kart.global_position.distance_to(road))
	_finish()


func _ahead(from: float, to: float) -> float:
	var length := race.track.length
	return fposmod(to - from + length * 0.5, length) - length * 0.5


func _place(at: Vector3, velocity: Vector3, facing: Vector3) -> void:
	var flat := Vector3(facing.x, 0.0, facing.z).normalized()
	kart.global_transform = Transform3D(Basis.looking_at(flat, Vector3.UP), at)
	kart.linear_velocity = velocity
	kart.angular_velocity = Vector3.ZERO
	race.player.offset = race.track.offset_of(at)
	race.player.road_offset = race.player.offset
	resets = 0
	splashes.clear()
	await get_tree().physics_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _finish() -> void:
	print("gap sink test: %s" % ("passed" if failures == 0 else "%d failed" % failures))
	get_tree().quit()
