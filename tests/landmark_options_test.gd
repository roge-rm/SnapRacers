extends Node

## Landmark turning in 15 degree steps, sizes, landmarks over the road, picking
## one up by pad, and a course's about text and fixed time, saved and loaded.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var course := CourseDesign.new()
	course.name = "Landmark options"
	course.pieces = [{"type": "straight", "length": 3}, {"type": "straight", "length": 3}]
	course.about = "A short test."
	course.inspired_by = "Somewhere"
	course.fixed_time = true
	course.time = "dusk"
	var path := "user://courses/landmark_options_test.json"
	course.save(path)
	var editor := TrackEditor.new(path)
	add_child(editor)
	await get_tree().process_frame
	check(editor.course.about == "A short test." and editor.course.inspired_by == "Somewhere", "about and inspired by load")
	var saved := editor.course.to_dict()
	check(saved.about == "A short test." and saved.inspired_by == "Somewhere" and saved.fixed_time, "and save")
	check(CourseDesign.from_dict({"name": "Old", "pieces": []}).about == "", "old courses without them load")

	# On the road: only the spanning props are allowed.
	var on_road: Vector3 = editor.track.points[editor.track.points.size() / 2]
	for prop in ["house", "canopy_walk", "bridge"]:
		var mark := {"prop": prop, "at": [on_road.x, on_road.z], "facing": 0, "angle": 0}
		check(not editor._clear_of_road(mark), "%s on the road: refused, its solid parts are in the way" % prop)
	var wide := {"prop": "canopy_walk", "at": [on_road.x, on_road.z], "facing": 0, "angle": 0, "scale": 2.0}
	check(editor._clear_of_road(wide), "a canopy walk at double size spans the road on its trunks")
	wide.angle = 90
	wide.facing = 1
	check(not editor._clear_of_road(wide), "but not turned along the road")
	var cable := {"prop": "cable_car", "at": [on_road.x, on_road.z], "facing": 0, "angle": 0}
	check(editor._clear_of_road(cable), "a cable car spans the road between its pylons")
	cable.angle = 90
	cable.facing = 1
	check(not editor._clear_of_road(cable), "but not turned along the road")
	var rope := {"prop": "rope_bridge", "at": [on_road.x, on_road.z], "facing": 0, "angle": 0}
	check(editor._clear_of_road(rope), "a rope bridge spans the road between its banks")
	rope.angle = 90
	rope.facing = 1
	check(not editor._clear_of_road(rope), "but not turned along the road")
	for prop in ["lantern_gate", "overpass"]:
		var span := {"prop": prop, "at": [on_road.x, on_road.z], "facing": 0, "angle": 0}
		check(editor._clear_of_road(span), "%s spans the road between its posts" % prop)
		span.angle = 90
		span.facing = 1
		check(not editor._clear_of_road(span), "but not turned along the road")

	# Older courses: a lantern gate and rope bridge put beside the road, as
	# close as the editor allowed when they were narrow, crossways to it.
	var kerb := editor.course.width * 0.5 + TrackPath.KERB
	var old_marks := [
		{"prop": "lantern_gate", "at": [on_road.x + 16.5, on_road.z], "facing": 0},
		{"prop": "rope_bridge", "at": [on_road.x + 22.5, on_road.z], "facing": 0},
	]
	var beside := editor.course.track()
	beside.landmarks = old_marks
	var drawn_kit := SceneryKit.new()
	for mark: Dictionary in old_marks:
		check(Props.solid_near(mark, beside.points, kerb), "an old %s at full width would stand on the road" % mark.prop)
		var drawn := Props.fitted(mark, beside.points, kerb + TrackBuilder.WALL_THICKNESS + TrackEditor.LANDMARK_GAP)
		check(not drawn.is_empty() and not Props.solid_near(drawn, beside.points, kerb), "so it's drawn clear of the road and kerb (%s)" % str(drawn))
		Props.add_mark(drawn_kit, drawn, Vector3(float(mark.at[0]), 0.0, float(mark.at[1])), RandomNumberGenerator.new())
	var scenery := Scenery.new(beside, "jungle_falls")
	scenery.only_landmarks = true
	add_child(scenery)
	var on_kerb := 0
	for solid: Array in scenery._kit.solids:
		var back: Transform3D = solid[0].affine_inverse()
		var half: Vector3 = solid[1] * 0.5
		for p in beside.points:
			var local := back * Vector3(p.x, solid[0].origin.y, p.z)
			if Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.z) - half.z, 0.0)).length() < kerb:
				on_kerb += 1
				break
	check(on_kerb == 0 and scenery._kit.solids.size() == drawn_kit.solids.size(), "the race draws them so, with nothing solid on the road or kerb (%d of %d solids)" % [on_kerb, scenery._kit.solids.size()])
	scenery.queue_free()

	# Turning and size in hand.
	editor.pick_up_landmark("house")
	for k in 3:
		editor.turn_landmark(1)
	check(editor._holding.angle == 45, "three turns make 45 degrees")
	editor.turn_landmark(1)
	check(editor._holding.angle == 60 and editor._holding.facing == 1, "60 degrees is nearest to a quarter turn")
	editor.turn_landmark(-1)
	editor.turn_landmark(-1)
	editor.turn_landmark(-1)
	editor.turn_landmark(-1)
	check(editor._holding.angle == 0, "turning back to 0")
	editor.turn_landmark(-1)
	check(editor._holding.angle == 345, "and on round")
	editor.size_landmark()
	check(editor._holding.scale == 1.5, "Size goes to the next size (%s)" % editor._holding.scale)
	var spot := Vector3(400.0, 0.0, 400.0)
	editor._holding.at = [spot.x, spot.z]
	editor.drop_landmark()
	check(editor.course.landmarks.size() == 1 and editor.course.landmarks[0].angle == 345 and editor.course.landmarks[0].scale == 1.5, "it's kept with its angle and size")
	var round_trip := CourseDesign.from_dict(editor.course.to_dict())
	check(round_trip.landmarks[0].angle == 345 and round_trip.landmarks[0].scale == 1.5, "and survives saving and loading")
	var shared := Sharing.validate_course(editor.course.to_dict())
	check(not shared.has("why") and shared.data.landmarks[0].angle == 345, "and sharing accepts it (%s)" % shared.get("why", ""))
	# Built-in courses have angles between the editor's 15 degree steps.
	var between := editor.course.to_dict()
	between.landmarks[0].angle = 20
	var kept := Sharing.validate_course(between)
	check(not kept.has("why") and kept.data.landmarks[0].angle == 20, "and an angle between the 15 degree steps, kept as it is (%s)" % kept.get("why", ""))
	for bad in [-15, 360, 22.5, "45"]:
		between.landmarks[0].angle = bad
		check(Sharing.validate_course(between).has("why"), "but not an angle of %s" % [bad])
	check(is_equal_approx(Props.room_of(round_trip.landmarks[0]), Props.ROOM.house * 1.5), "its room grows with its size")
	check(Props.angle_of({"facing": 3}) == 270, "an old landmark's quarter turns count as degrees")

	# Built, turned and bigger.
	var kit_plain := SceneryKit.new()
	var kit_big := SceneryKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	Props.add_mark(kit_plain, {"prop": "windmill", "at": [0, 0], "facing": 0}, Vector3.ZERO, rng)
	rng.seed = 5
	Props.add_mark(kit_big, {"prop": "windmill", "at": [0, 0], "facing": 0, "angle": 45, "scale": 2.0}, Vector3.ZERO, rng)
	check(kit_plain.boxes.size() == kit_big.boxes.size() and kit_big.bounds().size.y > kit_plain.bounds().size.y * 1.9, "a double size landmark is twice as tall")

	# Every landmark in the drawer has its room and builds something.
	var empty: Array = []
	for entry: Array in TrackEditorUI.LANDMARKS:
		var built := SceneryKit.new()
		Props.add(built, entry[1], Vector3.ZERO, rng, 0)
		if not Props.ROOM.has(entry[1]) or built.boxes.size() + built.cylinders.size() + built.cones.size() + built.balls.size() + built.movers.size() == 0:
			empty.append(entry[1])
	check(empty.is_empty(), "every landmark has a room and builds bricks %s" % [empty])
	var road := PackedVector3Array()
	for z in range(-30, 31, 2):
		road.append(Vector3(0.0, 0.0, z))
	var clear := TrackPath.WIDTH * 0.5 + TrackPath.KERB + TrackBuilder.WALL_THICKNESS + Props.LANDMARK_GAP
	check(not Props.solid_near({"prop": "start_lights", "at": [0, 0], "facing": 0}, road, clear), "start lights stand over the road at their usual size")

	# Castles you drive through: clear of the road and kerb, with headroom.
	check(Props.GATE_CLEAR >= 2.0 * KartDesign.BUILD_SIZE.y * Grid.PLATE, "castle gates are twice as high as the tallest kart")
	var lane := TrackPath.WIDTH * 0.5 + TrackPath.KERB
	for prop in ["castle_gate", "drive_through_castle"]:
		check(not Props.solid_near({"prop": prop, "at": [0, 0], "facing": 0}, road, clear), "%s stands over a straight road at its usual size" % prop)
		var castle := SceneryKit.new()
		Props.add(castle, prop, Vector3.ZERO, RandomNumberGenerator.new(), 0)
		var low := INF
		for list: Array in [castle.boxes, castle.cylinders, castle.cones, castle.balls]:
			for shape: Array in list:
				var box: AABB = shape[0] * AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
				if box.position.x < lane and box.end.x > -lane:
					low = minf(low, box.position.y)
		for mover: Dictionary in castle.movers:
			for list: String in ["boxes", "cylinders", "cones", "balls"]:
				for shape: Array in mover[list]:
					var box: AABB = (mover.pivot * shape[0]) * AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
					if box.position.x < lane and box.end.x > -lane:
						low = minf(low, box.position.y)
		check(low >= Props.GATE_CLEAR - 0.01, "and nothing over the road and kerb is under %.1f m (%.2f)" % [Props.GATE_CLEAR, low])
		var across := {"prop": prop, "at": [on_road.x, on_road.z], "facing": 0, "angle": 0}
		check(editor._clear_of_road(across), "the editor takes %s across the road" % prop)
		across.angle = 90
		across.facing = 1
		check(not editor._clear_of_road(across), "but not turned along it")
	var bent := CourseDesign.new()
	bent.name = "Bent"
	bent.pieces = [{"type": "straight", "length": 3}, {"type": "curve", "turn": "right", "size": 2}, {"type": "straight", "length": 3}]
	var bent_path := "user://courses/landmark_bent_test.json"
	bent.save(bent_path)
	var bent_editor := TrackEditor.new(bent_path)
	add_child(bent_editor)
	await get_tree().process_frame
	# Halfway round the bend, a normal curve being 48 m in radius.
	var curve := 96.0 + PI * 48.0 * 0.25
	var middle := bent_editor.track.point_at(curve)
	var tangent := bent_editor.track.point_at(curve + 1.0) - bent_editor.track.point_at(curve - 1.0)
	var turned := posmod(roundi(rad_to_deg(atan2(tangent.x, tangent.z)) / 15.0) * 15, 360)
	var taken := 0
	for tried in range(turned - 30, turned + 31, 15):
		var on_bend := {"prop": "drive_through_castle", "at": [middle.x, middle.z], "facing": posmod(roundi(tried / 90.0), 4), "angle": posmod(tried, 360)}
		if bent_editor._clear_of_road(on_bend):
			taken += 1
	check(taken == 0, "the castle is refused on a bend, even turned to match it (%d degrees)" % turned)
	var before := bent_editor.track.point_at(48.0)
	var ahead := bent_editor.track.point_at(49.0) - bent_editor.track.point_at(47.0)
	var straight_angle := posmod(roundi(rad_to_deg(atan2(ahead.x, ahead.z)) / 15.0) * 15, 360)
	var on_straight := {"prop": "drive_through_castle", "at": [before.x, before.z], "facing": posmod(roundi(straight_angle / 90.0), 4), "angle": straight_angle}
	check(bent_editor._clear_of_road(on_straight), "but taken on that course's straight (%d degrees)" % straight_angle)
	bent_editor.queue_free()
	DirAccess.remove_absolute(bent_path)

	# The pad picks one up.
	editor._select(-1)
	check(editor.pick_next_landmark() and editor._holding.index == 0 and editor._holding.angle == 345 and editor._holding.scale == 1.5, "the pad picks up a placed landmark with its angle and size")
	editor._drop_holding()
	check(editor._holding.is_empty(), "and puts it back")

	print("All landmark option checks passed." if failures == 0 else "%d landmark option checks failed." % failures)
	DirAccess.remove_absolute(path)
	get_tree().quit(1 if failures > 0 else 0)
