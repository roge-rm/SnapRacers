extends Node

## Boats on lakes and rivers and islands painted in them, on the test course
## (tests/data/ground_course.json) with its lake dug wider and two by two
## squares of sand painted in its middle. In the editor boats only go where
## water is under all of them and sit at its surface, and land props stay off
## the water but go on the island. In a race the island stands over the lake,
## a kart dropped on it stays dry and one dropped just off it sinks.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . tests/water_props_test.tscn

const COURSE := "res://tests/data/ground_course.json"
const EDITOR_COURSE := "user://courses/water_props_test.json"
const RACE_COURSE := "user://water_props_test.json"
## The middle of the lake, dug wider round it, and of the island.
const LAKE := Vector2(143.0, -281.0)
const ISLAND := Vector2(144.0, -280.0)

var failures := 0
var host: Node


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
	var data := course_data()
	await _editor(data)
	await _painted_boats()
	await _ships()
	_mirrored(data)
	await _race(data)
	Game.settings.clear()
	Game.settings.parse(saved)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(EDITOR_COURSE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RACE_COURSE))
	print("All water prop checks passed." if failures == 0 else "%d water prop checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


## The test course with its lake's hollow dug out to 40 m round and sand
## painted in the middle of it.
static func course_data() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COURSE))
	var map := GroundMap.from_dict(data.ground)
	for i in map.heights.size():
		var at := map.origin + Vector2(i % map.cols, i / map.cols) * map.cell
		var far := at.distance_to(LAKE)
		if far < 40.0:
			map.heights[i] = minf(map.heights[i], lerpf(-2.5, 3.0, smoothstep(20.0, 40.0, far)))
	map.changed()
	data.ground = map.to_dict()
	var paint := PaintedAreas.new()
	var corner := PaintedAreas.square_at(ISLAND.x - 4.0, ISLAND.y - 4.0)
	for dz in 2:
		for dx in 2:
			paint.set_square(corner + Vector2i(dx, dz), "sand")
	data.paint = paint.to_dict()
	return data


func _editor(data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://courses"))
	var file := FileAccess.open(EDITOR_COURSE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var editor := TrackEditor.new(EDITOR_COURSE)
	host.add_child(editor)
	await get_tree().process_frame
	var waters := editor.track.waters
	waters.ensure(editor.track)
	var level: float = waters.levels[0]
	var deep := ISLAND + Vector2(-20.0, 0.0)
	var pedalo := {"prop": "pedalo", "at": [deep.x, deep.y], "facing": 0, "angle": 0}
	check(editor._clear_of_road(pedalo), "a pedalo goes on the lake")
	check(absf(editor._mark_height(pedalo) - level) < 0.05, "and sits at its level (%.2f, the lake %.2f)" % [editor._mark_height(pedalo), level])
	var line: Dictionary = waters.lines[2]
	var on_river: Vector2 = line.at[line.at.size() / 3]
	var top: float = line.top[line.at.size() / 3]
	var boats := {"prop": "boats", "at": [on_river.x, on_river.y], "facing": 1, "angle": 90}
	check(editor._clear_of_road(boats), "boats go on the river along it")
	check(absf(editor._mark_height(boats) - (top + Props.AFLOAT.boats[0])) < 0.3, "and sit at its surface (%.2f, the river %.2f)" % [editor._mark_height(boats), top])
	var ferry := {"prop": "ferry", "at": [on_river.x, on_river.y], "facing": 0, "angle": 0}
	check(not editor._clear_of_road(ferry), "a ferry across the river with its ends on the banks is refused")
	var dry := _dry_spot(editor.track)
	var on_land := {"prop": "pedalo", "at": [dry.x, dry.y], "facing": 0, "angle": 0}
	check(dry != Vector2.INF and not editor._clear_of_road(on_land), "a pedalo on dry land is refused")
	var lava := waters.bodies[1].at as Vector2
	var on_lava := {"prop": "buoy", "at": [lava.x, lava.y], "facing": 0, "angle": 0}
	check(not editor._clear_of_road(on_lava), "a buoy on the lava lake is refused")
	var house := {"prop": "house", "at": [deep.x, deep.y], "facing": 0, "angle": 0}
	check(not editor._clear_of_road(house), "a house in the lake is refused")
	var palm := {"prop": "palm", "at": [ISLAND.x, ISLAND.y], "facing": 0, "angle": 0}
	check(editor._clear_of_road(palm), "a palm goes on the island")
	check(editor._mark_height(palm) > level + 0.4, "and stands on it over the water (%.2f, the lake %.2f)" % [editor._mark_height(palm), level])
	var on_island := {"prop": "pedalo", "at": [ISLAND.x, ISLAND.y], "facing": 0, "angle": 0}
	check(not editor._clear_of_road(on_island), "a pedalo on the island is refused")
	editor._holding = on_land.duplicate()
	editor._holding.index = -1
	editor.drop_landmark()
	check(editor.course.landmarks.size() == 1, "dropping the pedalo on land leaves it in hand")
	editor._holding = {}
	editor.queue_free()
	await get_tree().process_frame


## A straight on a land theme with a pool painted beside it.
static func _pool_course(type: String, wide: int, deep: int, theme := "orchard", hills := 0.0) -> Dictionary:
	var paint := PaintedAreas.new()
	paint.keep_water = true
	for z in deep:
		for x in wide:
			paint.set_square(Vector2i(4 + x, z - 16), type)
	return {"name": "Pool test", "grid": TrackPiece.TILE, "theme": theme, "hills": hills, "start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 10}], "paint": paint.to_dict()}


func _open(data: Dictionary) -> TrackEditor:
	var editor := TrackEditor.new(EDITOR_COURSE)
	host.add_child(editor)
	await get_tree().process_frame
	editor.course = CourseDesign.from_dict(data)
	editor._refresh()
	return editor


## Boats on painted water, flat and on hills: at its surface in the editor
## before and after the full build and in the race, and not on lava or land.
func _painted_boats() -> void:
	for hills in [0.0, 16.0]:
		var what: String = "on hills" if hills > 0.0 else "on the flat"
		var data := _pool_course("water", 12, 12, "orchard", hills)
		var editor: TrackEditor = await _open(data)
		var at := [80.0, -80.0]
		var ferry := {"prop": "ferry", "at": at, "facing": 0, "angle": 0}
		check(editor._clear_of_road(ferry), "%s: a ferry goes on painted water" % what)
		var quick := editor._mark_height(ferry)
		editor.course.landmarks.append(ferry)
		editor._build_full()
		var built := editor._mark_height(ferry)
		var race := TrackBuilder.new(TrackPath.from_dict(editor.course.to_dict()))
		race.sky = false
		host.add_child(race)
		var top := race.water.paint_top(at[0], at[1])
		var raced := Props.afloat_height(race.track.landmarks[0], race.track.waters, race.water)
		check(is_equal_approx(built, top) and is_equal_approx(raced, top) and absf(quick - top) < 0.5, "%s: at the painted surface in the editor and the race (%.2f, %.2f, %.2f, surface %.2f)" % [what, quick, built, raced, top])
		check(is_finite(race.water.level_at(Vector3(at[0], top, at[1]))), "%s: which is deep water there" % what)
		race.free()
		var turned := TrackPath.from_dict(editor.course.to_dict())
		turned.apply_layout(true, false)
		check(is_finite(Props.afloat_height(turned.landmarks[0], turned.waters, Scenery.float_water(turned))), "%s: and it floats with the course mirrored" % what)
		var edge := {"prop": "container_ship", "at": [128.0, -80.0], "facing": 1, "angle": 90}
		_refused(editor, edge, "Needs more water", "%s: a ship half on the bank" % what)
		_refused(editor, {"prop": "ferry", "at": [200.0, -80.0], "facing": 0, "angle": 0}, "Boats go on water", "%s: a ferry on land" % what)
		_refused(editor, {"prop": "ferry", "at": [0.0, -80.0], "facing": 0, "angle": 0}, "Boats go on water", "%s: a ferry on the road" % what)
		editor.queue_free()
		await get_tree().process_frame
	var hot: TrackEditor = await _open(_pool_course("lava", 12, 12))
	_refused(hot, {"prop": "buoy", "at": [80.0, -80.0], "facing": 0, "angle": 0}, "Boats go on water", "a buoy on painted lava")
	hot.queue_free()
	await get_tree().process_frame


func _refused(editor: TrackEditor, mark: Dictionary, why: String, what: String) -> void:
	var before := editor.course.landmarks.size()
	editor._holding = mark.duplicate()
	editor._holding.index = -1
	editor.drop_landmark()
	check(editor.course.landmarks.size() == before and editor.ui._status.text == why, "%s is refused: %s" % [what, editor.ui._status.text])
	editor._holding = {}


## Every boat at every size on a big enough lake from the Lake tool, on a
## land theme and on one with a sea along one side, and in that sea.
func _ships() -> void:
	for theme in ["orchard", "gran_canaria"]:
		var data := _pool_course("mud", 1, 1, theme)
		data.erase("paint")
		var map := GroundMap.blank(Vector2(-200.0, -448.0), 65, 75)
		for i in map.heights.size():
			var spot := map.origin + Vector2(i % map.cols, i / map.cols) * map.cell
			if absf(spot.x - 60.0) < 36.0 and absf(spot.y + 160.0) < 80.0:
				map.heights[i] = -4.0
		data.ground = map.to_dict()
		data.water = [{"kind": "lake", "type": "water", "at": [60.0, -160.0], "level": -1.0}]
		var editor: TrackEditor = await _open(data)
		var stuck := []
		for prop: String in Props.AFLOAT:
			for size: float in Props.SCALES:
				if not editor._clear_of_road({"prop": prop, "at": [60.0, -160.0], "facing": 0, "angle": 0, "scale": size}):
					stuck.append("%s x%s" % [prop, size])
		check(stuck.is_empty(), "%s: every boat goes on a big lake at every size %s" % [theme, stuck])
		if theme == "gran_canaria":
			var side := Scenery.sea_side(editor.track)
			var sea: Rect2 = side[0]
			var out: Vector2 = side[1]
			var spot := sea.get_center() - out * (Scenery.SEA_OUT * 0.5 - 70.0)
			var ship := {"prop": "container_ship", "at": [spot.x, spot.y], "facing": 0, "angle": 0}
			var quick := editor._mark_height(ship)
			editor._build_full()
			check(editor._clear_of_road(ship) and absf(editor._mark_height(ship) - (editor._full.water.sea_level + Props.AFLOAT.container_ship[0])) < 0.01 and absf(quick - editor._mark_height(ship)) < 0.5, "a container ship goes in the sea along one side (%.2f, %.2f)" % [quick, editor._mark_height(ship)])
		editor.queue_free()
		await get_tree().process_frame


## On the mirrored layout the island is at the island's mirrored spot, and
## a palm put down on it is mirrored onto it, over the water.
func _mirrored(data: Dictionary) -> void:
	var mirrored_data := data.duplicate()
	mirrored_data.landmarks = [{"prop": "palm", "at": [ISLAND.x, ISLAND.y], "facing": 0, "angle": 0}]
	var track := TrackPath.from_dict(mirrored_data)
	track.apply_layout(true, false)
	var waters := track.waters
	waters.ensure(track)
	var level: float = waters.levels[0]
	var at: Array = track.landmarks[0].at
	var palm := Vector2(float(at[0]), float(at[1]))
	var ground := waters.ground_at(palm.x, palm.y)
	check(palm.distance_to(ISLAND) > 20.0, "mirroring moves the palm (%.0f m)" % palm.distance_to(ISLAND))
	check(ground > level + 0.4 and is_nan(waters.level_at(palm.x, palm.y)), "on a mirrored race the palm stands on the island over the lake (%.2f, the lake %.2f)" % [ground, level])
	check(is_finite(waters.level_at(palm.x + 16.0, palm.y)) or is_finite(waters.level_at(palm.x - 16.0, palm.y)), "and there's water just off it")


## Somewhere well off the road and away from the water.
func _dry_spot(track: TrackPath) -> Vector2:
	var waters := track.waters
	for k in range(0, track.points.size(), 20):
		for side in [1.0, -1.0]:
			var p: Vector3 = track.points[k] + track.rights[k] * side * 40.0
			var clear := not waters.covered(p, 12.0)
			for q in track.points:
				clear = clear and Vector2(q.x - p.x, q.z - p.z).length() > 30.0
			if clear:
				return Vector2(p.x, p.z)
	return Vector2.INF


func _race(data: Dictionary) -> void:
	var race_data := data.duplicate()
	race_data.landmarks = [{"prop": "pedalo", "at": [ISLAND.x - 20.0, ISLAND.y], "facing": 0, "angle": 0}, {"prop": "palm", "at": [ISLAND.x, ISLAND.y], "facing": 0, "angle": 0}]
	var file := FileAccess.open(RACE_COURSE, FileAccess.WRITE)
	file.store_string(JSON.stringify(race_data))
	file.close()
	var previous := Game._screen
	Game.start_race(RACE_COURSE)
	for i in 300:
		await get_tree().process_frame
		if Game._screen is Race and Game._screen != previous:
			break
	var race := Game._screen as Race
	check(race != null, "the race starts")
	if race == null:
		return
	await frames(5)
	race.started = true
	race.time = 10.0
	race.train_clock.now = race.time
	var human: Race.Racer = race.humans[0]
	human.input.set_physics_process(false)
	human.kart.locked = false
	for racer in race.racers:
		if racer != human:
			racer.kart.locked = true
	var waters := race.track.waters
	var level: float = waters.levels[0]
	var ground := race.builder.ground_at(ISLAND.x, ISLAND.y)
	check(ground > level + 0.4, "the island stands over the lake (%.2f, the lake %.2f)" % [ground, level])
	var water := race.builder.water
	check(not is_finite(water.level_at(Vector3(ISLAND.x, ground + 0.5, ISLAND.y))), "there's no deep water on the island")
	var off := ISLAND + Vector2(-16.0, 0.0)
	check(is_finite(water.level_at(Vector3(off.x, -100.0, off.y))), "and there is just off it")
	check(absf(Props.afloat_height(race_data.landmarks[0], waters) - level) < 0.05, "the pedalo floats at the lake's level")
	var kart := human.kart
	await frames(int(Kart.RESET_SLOWDOWN_TIME * 60.0) + 10)
	kart.global_transform = Transform3D(Basis.IDENTITY, Vector3(ISLAND.x + 3.0, ground + 0.8, ISLAND.y + 3.0))
	kart.linear_velocity = Vector3.ZERO
	kart.on_road = false
	var sank := false
	for i in 90:
		# The island's further from the road than a kart can go before it's
		# put back, which a slowdown holds off.
		kart.slowdown_left = 1.0
		await frames(1)
		sank = sank or kart.sinking_left > 0.0
	check(not sank and kart.global_position.y > level, "a kart on the island stays dry (%.2f up)" % kart.global_position.y)
	await frames(int(Kart.RESET_SLOWDOWN_TIME * 60.0) + 10)
	kart.global_transform = Transform3D(Basis.IDENTITY, Vector3(off.x, level + 0.4, off.y))
	kart.linear_velocity = Vector3(0.0, -2.0, 0.0)
	kart.on_road = false
	sank = false
	for i in 30:
		await frames(1)
		sank = sank or kart.sinking_left > 0.0
	check(sank, "a kart dropped just off it sinks")
