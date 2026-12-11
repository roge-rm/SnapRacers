extends Node

## Water and lava on a course made in the track editor: tests/data/
## ground_course.json has a Ground tab lake, lava lake and river on its
## ground map, and gets old painted water and lava squares beside the road
## too. In a race a kart driven off the road into each, and one dropped in
## the middle, sinks or burns and is put back on the road.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . tests/editor_water_test.tscn

const COURSE := "res://tests/data/ground_course.json"
const RACE_COURSE := "user://editor_water_test.json"

var failures := 0
var host: Node
var race: Race
var human: Race.Racer
var splashed: Array[String] = []
## The middle of the painted slime.
var slime := Vector2.INF


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	var saved := Game.settings.encode_to_text()
	Game.settings.set_value("race", "kart", "kart_kid")
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.settings.set_value("race", "weather", "clear")
	Game.settings.set_value("race", "time", "day")
	await _run()
	Game.settings.clear()
	Game.settings.parse(saved)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RACE_COURSE))
	print("All editor water checks passed." if failures == 0 else "%d editor water checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


## The test course with more beside the road, as the Ground tab and the
## Paint tab make them: a lake and a lava lake in dips dug with Lower, a
## river and a lava river drawn along the road, and pools of three by three
## squares of painted water, lava and slime. Painted water and lava become
## lakes (see Waters.from_paint()), and slime stays painted.
func _write_course() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COURSE))
	var track := TrackPath.from_dict(data)
	var builder := TrackBuilder.new(track)
	builder.scenery = "none"
	builder.sky = false
	host.add_child(builder)
	var waters := track.waters
	var map := GroundMap.from_dict(data.ground)
	var bodies: Array = data.water
	var areas := PaintedAreas.new()
	var taken: Array[Vector2] = []
	var made := 0
	var wanted := ["dip", "lava dip", "river", "lava river", "paint water", "paint lava", "paint slime"]
	var n := track.points.size()
	for k in range(0, n, 6):
		if made == wanted.size():
			break
		var what: String = wanted[made]
		var out := 40.0 if what.begins_with("paint") else 28.0
		for side in [1.0, -1.0]:
			var p: Vector3 = track.points[k] + track.rights[k] * side * out
			var spot := Vector2(p.x, p.z)
			if what.begins_with("paint"):
				spot = PaintedAreas.middle_of(PaintedAreas.square_at(p.x, p.z))
			var clear := true
			for other in taken:
				clear = clear and spot.distance_to(other) > 110.0
			for q in track.points:
				clear = clear and Vector2(q.x - spot.x, q.z - spot.y).length() > out - 4.0
			for turn in 12:
				for r in [0.0, 25.0, 50.0]:
					var at: Vector2 = spot + Vector2.from_angle(turn * TAU / 12.0) * r
					clear = clear and is_nan(waters.surface_at(at.x, at.y))
			if not clear:
				continue
			taken.append(spot)
			match what:
				"dip", "lava dip":
					# Lowered 3 m in the middle, easing out to 20 m, and filled
					# to just under the lowest ground round it.
					var rim := INF
					for turn in 24:
						var at: Vector2 = spot + Vector2.from_angle(turn * TAU / 24.0) * 22.0
						rim = minf(rim, map.height_at(at.x, at.y))
					for i in map.heights.size():
						var at := map.origin + Vector2(i % map.cols, i / map.cols) * map.cell
						var far := at.distance_to(spot)
						if far < 20.0:
							map.heights[i] -= 3.0 * (1.0 - far / 20.0)
					bodies.append({"kind": "lake", "type": "lava" if what == "lava dip" else "water", "at": [spot.x, spot.y], "level": minf(rim - 0.3, map.height_at(spot.x, spot.y) + 2.0)})
				"river", "lava river":
					var points := []
					for j in range(-40, 41, 16):
						var q: Vector3 = track.point_at(track.distances[k] + j) + track.right_at(track.distances[k] + j) * side * out
						points.append([q.x, q.z, 12.0])
					bodies.append({"kind": "river", "type": "lava" if what == "lava river" else "water", "points": points})
				_:
					var middle := PaintedAreas.square_at(spot.x, spot.y)
					for dz in range(-1, 2):
						for dx in range(-1, 2):
							areas.set_square(middle + Vector2i(dx, dz), what.trim_prefix("paint "))
					if what == "paint slime":
						slime = spot
			made += 1
			break
	builder.free()
	check(made == wanted.size(), "there's room for everything beside the road (%d of %d)" % [made, wanted.size()])
	map.changed()
	data.ground = map.to_dict()
	data.water = bodies
	data.paint = areas.to_dict()
	return data


func _run() -> void:
	var data := _write_course()
	_kept(data)
	var file := FileAccess.open(RACE_COURSE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var previous := Game._screen
	Game.start_race(RACE_COURSE)
	for i in 300:
		await get_tree().process_frame
		if Game._screen is Race and Game._screen != previous:
			break
	race = Game._screen as Race
	check(race != null, "the race starts")
	if race == null:
		return
	await frames(5)
	race.started = true
	race.time = 10.0
	race.train_clock.now = race.time
	human = race.humans[0]
	human.input.set_physics_process(false)
	human.kart.splashed.connect(func(kind: String) -> void: splashed.append(kind))
	human.kart.locked = false
	var track := race.track
	var parked := 0
	for racer in race.racers:
		if racer == human:
			continue
		racer.kart.locked = true
		racer.kart.global_transform = track.place_at(track.length * 0.5 + parked * 8.0)
		racer.offset = track.length * 0.5 + parked * 8.0
		parked += 1
	var waters := track.waters
	check(waters.settled and waters.bodies.size() == 9, "the course has its lakes, rivers and painted pools (%d)" % waters.bodies.size())
	var spots := []
	for b in waters.bodies.size():
		var body: Dictionary = waters.bodies[b]
		var what := "the %s %s %d" % [body.type, body.kind, b] if b < 7 else "the painted %s" % body.type
		var at: Vector2
		if body.kind == "lake":
			at = _deepest(b)
		else:
			var line: Dictionary = waters.lines[b]
			at = line.at[line.at.size() / 3]
		spots.append([at, body.type, what])
	spots.append([slime, "slime", "the painted slime"])
	for spot: Array in spots:
		await _drop_in(spot[0], spot[1], spot[2])
	# The test course's own lakes and river are too far from the road to
	# drive into before the kart counts as lost.
	for spot: Array in spots.slice(3):
		await _drive_in(spot[0], spot[1], spot[2])


## Lakes from painted pools keep their squares through a save, and fill
## them on the course mirrored too.
func _kept(data: Dictionary) -> void:
	var track := TrackPath.from_dict(data)
	var saved := track.waters.to_dict()
	var again := Waters.from_dict(saved)
	var pools := again.bodies.filter(func(body: Dictionary) -> bool: return body.has("pool"))
	check(pools.size() == 2 and Waters.valid(saved), "the painted pools' lakes keep their squares when saved (%d)" % pools.size())
	var flipped := TrackPath.from_dict(data)
	flipped.apply_layout(true, false)
	var builder := TrackBuilder.new(flipped)
	builder.scenery = "none"
	builder.sky = false
	host.add_child(builder)
	var wet := []
	var waters := flipped.waters
	for b in waters.bodies.size():
		if waters.bodies[b].has("pool"):
			wet.append(Array(waters.wet).count(b + 1))
	check(wet.size() == 2 and wet.all(func(n: int) -> bool: return n > 20), "and fill them on the course mirrored (%s points)" % [wet])
	builder.free()


## The wet grid point of body `b` with the most water over it.
func _deepest(b: int) -> Vector2:
	var waters := race.track.waters
	var best := Vector2.INF
	var most := -INF
	for i in waters.wet.size():
		if waters.wet[i] == b + 1 and waters.tops[i] - waters.heights[i] > most:
			most = waters.tops[i] - waters.heights[i]
			best = waters.origin + Vector2(i % waters.cols, i / waters.cols) * Waters.CELL
	return best


## Drops the kart into the middle of a body and checks it sinks or burns.
func _drop_in(at: Vector2, kind: String, what: String) -> void:
	var kart := human.kart
	await frames(int(Kart.RESET_SLOWDOWN_TIME * 60.0) + 10)
	var level := race.builder.water.level_at(Vector3(at.x, -1000.0, at.y))
	check(is_finite(level) and race.builder.water.kind == kind, "the middle of %s is deep %s (%s)" % [what, kind, race.builder.water.kind])
	if not is_finite(level):
		return
	var had := splashed.size()
	kart.global_transform = Transform3D(Basis.IDENTITY, Vector3(at.x, level + 0.4, at.y))
	kart.linear_velocity = Vector3(0.0, -2.0, 6.0)
	kart.on_road = false
	var sank := false
	for i in 30:
		await frames(1)
		sank = sank or kart.sinking_left > 0.0
	check(sank and splashed.size() == had + 1 and splashed[-1] == kind, "dropped into %s it %s (%s)" % [what, "sinks" if kind == "water" else "burns", splashed.slice(had)])


## Puts the kart on dry ground beside a body, with nothing between it and
## the middle, and drives it straight in, then checks it sinks or burns and
## is put back on the road.
func _drive_in(at: Vector2, kind: String, what: String) -> void:
	var track := race.track
	var kart := human.kart
	var water := race.builder.water
	await frames(int(Kart.RESET_SLOWDOWN_TIME * 60.0) + 10)
	var from := _shore(at)
	check(from != Vector3.INF, "there's clear dry ground beside %s" % what)
	if from == Vector3.INF:
		return
	var offset := track.offset_of(from)
	var aim := Vector3(at.x - from.x, 0.0, at.y - from.z).normalized()
	kart.global_transform = Transform3D(Basis.looking_at(aim, Vector3.UP), from + Vector3.UP * 0.6)
	kart.linear_velocity = aim * 12.0
	kart.angular_velocity = Vector3.ZERO
	kart.on_road = false
	human.offset = offset
	human.road_offset = offset
	var had := splashed.size()
	human.input.controls.throttle = 1.0
	var sank := false
	var reset := false
	var once := func() -> void: reset = true
	kart.was_reset.connect(once)
	var nearest := INF
	for i in 60 * 6:
		await frames(1)
		var pos := kart.global_position
		nearest = minf(nearest, Vector2(pos.x, pos.z).distance_to(at))
		if kart.sinking_left > 0.0:
			sank = true
		elif sank or reset:
			break
	kart.was_reset.disconnect(once)
	var pos := kart.global_position
	human.input.controls.throttle = 0.0
	if not sank:
		print("    from %s, reset %s, speed %.1f, %.1f m from the middle at the nearest" % [from, reset, kart.linear_velocity.length(), nearest])
		print("    at %s, on road %s, level %.2f (%s), ground %.2f, surface %.2f" % [pos, kart.on_road, water.level_at(pos), water.kind, race.builder.ground_at(pos.x, pos.z), race.track.waters.surface_at(pos.x, pos.z)])
	check(sank and splashed.size() == had + 1 and splashed[-1] == kind, "driven into %s it %s (%s)" % [what, "sinks" if kind == "water" else "burns", splashed.slice(had)])
	await frames(3)
	var across := (kart.global_position - track.point_at(human.offset)).dot(track.right_at(human.offset))
	check(not sank or track.on_road_across(human.offset, across), "then it's put back on the road (%.1f m across)" % across)


## A spot on dry ground a few metres out from the edge of the water round
## `at`, near enough the road, with nothing between it and `at`, or INF.
## It looks towards the road first, so beside a river it's across it.
func _shore(at: Vector2) -> Vector3:
	var track := race.track
	var water := race.builder.water
	var space := human.kart.get_world_3d().direct_space_state
	var middle := Vector3(at.x, water.level_at(Vector3(at.x, -1000.0, at.y)), at.y)
	var road := track.point_at(track.offset_of(Vector3(at.x, 0.0, at.y)))
	var first := (Vector2(road.x, road.z) - at).angle()
	for n in 24:
		var way := Vector2.from_angle(first + n * TAU / 24.0)
		var edge := -1.0
		for r in range(2, 120, 2):
			var p: Vector2 = at + way * r
			if not is_finite(water.level_at(Vector3(p.x, -1000.0, p.y))):
				edge = r
				break
		if edge < 0.0:
			continue
		var flat: Vector2 = at + way * (edge + 8.0)
		var spot := Vector3(flat.x, race.builder.ground_at(flat.x, flat.y), flat.y)
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 30.0, spot + Vector3.DOWN * 5.0, ~0, [human.kart.get_rid()]))
		var across := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.8, middle + Vector3.UP * 0.8, ~0, [human.kart.get_rid()]))
		var near := track.point_at(track.offset_of(spot)).distance_to(spot) < Race.LOST - 5.0
		var room := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 2.5
		room.shape = ball
		room.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * 1.2)
		room.exclude = [human.kart.get_rid()]
		var props := space.intersect_shape(room).filter(func(hit: Dictionary) -> bool: return not hit.collider is Terrain)
		if near and props.is_empty() and not down.is_empty() and absf(down.position.y - spot.y) < 0.3 and across.is_empty() and not track.on_road_across(track.offset_of(spot), (spot - track.point_at(track.offset_of(spot))).dot(track.right_at(track.offset_of(spot))), TrackPath.KERB):
			return spot
	return Vector3.INF
