class_name CourseDesign
extends RefCounted

## A course you've built in the track editor, or are building. It's the same
## as a course that comes with the game (pieces clicked together one after
## another, see TrackPiece), plus the landmarks you've put down around it.
##
## Each one is saved as a file of its own in user://courses, with everything
## needed to race on it, so it can be sent to other players as it is.
##
## It knows what stops it being raced (problems()), how to finish the road
## off back to the start (close_up()), and where the start line should go
## (with_start_on_longest_straight(), or with_start_at() for one you pick).

const FOLDER := "user://courses"
## What problems() found for each course, kept between runs as "version md5"
## of the course's file -> the first problem, or "" when it's ready. Checking
## builds the track, so it's slow. Only the newest MOST_KNOWN are kept.
const KNOWN := "user://pictures/course_problems.json"
const MOST_KNOWN := 500
## The shortest lap worth racing, in metres.
const SHORTEST := 600.0
## Tiles of straight road the grid needs behind the start line.
const GRID_TILES := 2
## Road on the ground further than this from a ground map under it is too
## steep a climb for the road, in metres.
const STEEP_GAP := 4.0
## Painted water dug deeper than this into a slope is a problem, in metres.
const DUG_DEEP := 3.0
## Problem spots closer than this are marked once.
const SPOT_GAP := 24.0

static var _checks: KeptChecks

var name := "My course"
var theme := "orchard"
## The tarmac's colour (see TrackPath.ROAD_COLOURS).
var road_colour := TrackPath.STOCK_ROAD
var laps := 3
var width := TrackPath.WIDTH
## How much the ground rises and falls around it (see TrackPath.hills).
var hills := 0.0
## Its own ground heights, in place of the hills, or null (see GroundMap).
var ground: GroundMap
## Clockwise orientation of course maps, in degrees.
var map_rotation := 0.0
## The weather and time of day it's raced in, unless the player picks (see
## Conditions).
var weather := Conditions.RANDOM
var time := Conditions.RANDOM
## Whether `time` is the only time of day it's raced at.
var fixed_time := false
## Who made it, from Settings.
var made_by := ""
## The pieces in order, as their specs (see TrackPiece.from_spec()).
var pieces: Array = []
## Landmarks you've put down: { "prop": "windmill", "at": [x, z], "facing": 0 }.
var landmarks: Array = []
## A line about the course, and the real track it's drawn from.
var about := ""
var inspired_by := ""
## Painted ground: lakes, lava, mud (see PaintedAreas).
var paint := PaintedAreas.new()
## Lakes and rivers (see Waters).
var waters := Waters.new()
## Where the start line is. Moving it to another straight keeps the road
## where it was, so this is wherever that straight is.
var start := Transform3D.IDENTITY
## Whether the start was put on a piece by hand (see with_start_at()), so
## saving leaves it there.
var start_picked := false


static func from_dict(data: Dictionary) -> CourseDesign:
	var c := CourseDesign.new()
	c.name = str(data.get("name", "My course"))
	c.theme = str(data.get("theme", "orchard"))
	var road_pick := str(data.get("road_colour", TrackPath.STOCK_ROAD))
	c.road_colour = road_pick if TrackPath.ROAD_COLOURS.has(road_pick) else TrackPath.STOCK_ROAD
	c.laps = clampi(int(data.get("laps", 3)), 1, 9)
	c.width = float(data.get("width", TrackPath.WIDTH))
	c.hills = float(data.get("hills", 0.0))
	c.map_rotation = fposmod(float(data.get("map_rotation", 0.0)), 360.0)
	c.weather = str(data.get("weather", Conditions.RANDOM))
	c.time = str(data.get("time", Conditions.RANDOM))
	c.fixed_time = bool(data.get("fixed_time", false))
	c.made_by = str(data.get("made_by", ""))
	c.about = str(data.get("about", ""))
	c.inspired_by = str(data.get("inspired_by", ""))
	for spec in data.get("pieces", []):
		if spec is Dictionary:
			c.pieces.append(spec.duplicate())
	for mark in data.get("landmarks", []):
		if mark is Dictionary and Props.ROOM.has(str(mark.get("prop", ""))):
			c.landmarks.append(mark.duplicate())
	c.start = TrackPath.start_from(data.get("start", []))
	c.start_picked = bool(data.get("start_picked", false))
	c.paint = PaintedAreas.from_dict(data.get("paint"), TrackPath.growth(data))
	c.ground = GroundMap.from_dict(data.get("ground"), TrackPath.growth(data))
	c.waters = Waters.read_course(data, c.paint, c.ground)
	# One made before the tiles were kart sized comes out twice as big (see
	# TrackPath.from_dict()).
	var grow := TrackPath.growth(data)
	if grow != 1.0:
		c.width = TrackPath.WIDTH
		c.start.origin *= Vector3(grow, 1.0, grow)
		c.landmarks = TrackPath.grown_landmarks(c.landmarks, grow)
	return c


func to_dict() -> Dictionary:
	var heading := TrackPath.heading_of(start.basis)
	if heading < 0:
		push_error("Course starts must face a multiple of 15 degrees")
		return {}
	var turns: Variant = heading / 6 if heading % 6 == 0 else heading / 6.0
	var precise := heading % 6 != 0 or pieces.any(func(spec): return spec.get("type") == "arc" or spec.get("type") in TrackPiece.ADJUSTABLE_TYPES)
	var position := [start.origin.x, start.origin.y, start.origin.z] if precise else [snappedf(start.origin.x, 0.01), snappedf(start.origin.y, 0.01), snappedf(start.origin.z, 0.01)]
	var out := {
		"name": name, "made_by": made_by, "theme": theme, "laps": laps, "width": width, "grid": TrackPiece.TILE,
		"start": position + [turns],
		"pieces": pieces.duplicate(true), "landmarks": landmarks.duplicate(true),
	}
	if start_picked:
		out.start_picked = true
	if ground != null:
		out.ground = ground.to_dict()
	else:
		out.hills = hills
	if road_colour != TrackPath.STOCK_ROAD:
		out.road_colour = road_colour
	if map_rotation != 0.0:
		out.map_rotation = map_rotation
	if weather != Conditions.RANDOM:
		out.weather = weather
	if time != Conditions.RANDOM:
		out.time = time
	if fixed_time:
		out.fixed_time = true
	if about != "":
		out.about = about
	if inspired_by != "":
		out.inspired_by = inspired_by
	if not paint.is_empty():
		out.paint = paint.to_dict()
	if not waters.is_empty():
		out.water = waters.to_dict()
	return out


## The painted ground with the squares of old lakes that kept them (see
## Waters.old_squares()).
func all_paint() -> PaintedAreas:
	var all := paint.duplicate_areas()
	var old := waters.old_squares()
	for square: Vector2i in old.squares:
		if not all.squares.has(square):
			all.squares[square] = old.squares[square]
	return all


## Puts the squares of old lakes that kept them back in the painted ground,
## so the brush and eraser work on them. Left alone if they don't all fit.
func take_old_squares() -> void:
	if not waters.bodies.any(func(body: Dictionary) -> bool: return body.has("cells")):
		return
	var all := all_paint()
	if all.count() > PaintedAreas.MOST_SQUARES:
		return
	paint = all
	paint.keep_water = true
	waters.bodies = waters.bodies.filter(func(body: Dictionary) -> bool: return not body.has("cells"))
	waters.settled = false


func duplicate_design() -> CourseDesign:
	return from_dict(to_dict())


## A new course: a straight long enough for the grid, and the rest is yours.
static func starter() -> CourseDesign:
	var c := CourseDesign.new()
	c.pieces = [{"type": "straight", "length": 3}]
	return c


# Files.

static func load_file(path: String) -> CourseDesign:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		return null
	return from_dict(data)


## Where a course with this name is kept.
static func path_for(course_name: String) -> String:
	var safe := ""
	for c in course_name.to_lower():
		safe += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_"
	safe = safe.strip_edges().trim_prefix("_").trim_suffix("_")
	return "%s/%s.json" % [FOLDER, safe if safe != "" else "course"]


func save(path := "") -> String:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var to := path if path != "" else path_for(name)
	var file := FileAccess.open(to, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(to_dict(), "\t"))
	file.close()
	CreationPictures.later(Sharing.COURSE, to)
	return to


## Every course you've saved, by path, in name order.
static func saved() -> Array[String]:
	var out: Array[String] = []
	# Nothing's been saved yet, so there's no folder.
	if not DirAccess.dir_exists_absolute(FOLDER):
		return out
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".json"):
			out.append("%s/%s" % [FOLDER, file])
	out.sort()
	return out


# The course as a track.

## The course as a track to drive on, with the start line where it's been put.
func track() -> TrackPath:
	return TrackPath.from_dict(to_dict())


## What stops it being raced, as sentences. None means it's ready. `path` is
## its track() if that's been made already.
func problems(path: TrackPath = null) -> Array[String]:
	var out: Array[String] = []
	if path == null:
		path = track()
	if not path.closes:
		out.append("The road doesn't come back around to the start yet.")
	elif path.length < SHORTEST:
		out.append("A lap is only %d m. It needs to be at least %d m." % [roundi(path.length), roundi(SHORTEST)])
	if not path.clashes(5.0, true).is_empty():
		out.append("The road runs into itself.")
	if _below_ground(path):
		out.append("The road goes below the ground.")
	if _raised_split(path):
		out.append("Jump splits have to be on the ground.")
	var crossing := LevelCrossing.problem(path)
	if crossing != "":
		out.append(crossing)
	var units := _units()
	var found := _best_run(units)
	if path.closes and _grid_split(units, found) < 0:
		out.append("The starting grid needs a ground-level straight connector with %d m behind it and %d m ahead." % [GRID_TILES * TrackPiece.TILE, TrackPiece.TILE])
	return out


## The key problem_soon() keeps a course's first problem under, from its
## file's text.
static func problem_key(text: String) -> String:
	return KeptChecks.key_of(text)


## The first of problems() for the course in this file text if it's known, ""
## when it's ready, or null while it's checked on another thread. With no
## threads it's checked here.
static func problem_soon(text: String, key: String) -> Variant:
	return checks().soon(text, key)


## The first of problems() for the course in this file text, or "", waiting
## for it if it's being checked on another thread.
static func problem_now(text: String, key: String) -> String:
	return checks().now(text, key)


## Waits for every course being checked, for when the game quits.
static func finish_checks() -> void:
	checks().finish()


static func checks() -> KeptChecks:
	if _checks == null:
		_checks = KeptChecks.new(KNOWN, MOST_KNOWN, _problem_of, "course check")
	return _checks


## Only touches data, so it's safe on another thread.
static func _problem_of(text: String) -> String:
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return "That isn't a course."
	var found := from_dict(data).problems()
	return found[0] if not found.is_empty() else ""


func _below_ground(path: TrackPath) -> bool:
	# With hills, the ground under each point is the hill there, not the start.
	for k in path.points.size():
		var ground := path.grounds[k] if k < path.grounds.size() else 0.0
		if path.points[k].y < ground - 0.1:
			return true
	return false


## What looks wrong with the course's ground, as sentences. Unlike problems()
## these don't stop it being raced, since a cutting or embankment can be on
## purpose. `path` is the course's track, if it's made already.
func warnings(path: TrackPath = null) -> Array[String]:
	var out: Array[String] = []
	if path == null:
		path = track()
	if not steep_spots(path).is_empty():
		out.append("The road can't climb that steeply here.")
	if not dug_spots(path).is_empty():
		out.append("Water on a slope is dug more than 3 m into the ground.")
	return out


## Where the road on a ground map is more than STEEP_GAP off the map under
## it, because the map climbs faster than the road can follow, about one
## spot every SPOT_GAP metres.
func steep_spots(path: TrackPath) -> PackedVector3Array:
	var out := PackedVector3Array()
	if path.ground == null:
		return out
	var last := Vector3.INF
	for k in path.points.size():
		if k >= path.grounds.size() or path.stickies[k] or path.points[k].y - path.grounds[k] >= TrackBuilder.RAISED:
			continue
		var p := path.points[k]
		if absf(path.grounds[k] - path.ground_height(p.x, p.z)) > STEEP_GAP and p.distance_to(last) > SPOT_GAP:
			out.append(p)
			last = p
	return out


## Where painted water or lava sits more than DUG_DEEP under the ground at
## the middle of one of its squares, on a course whose ground rises and falls.
func dug_spots(path: TrackPath) -> PackedVector3Array:
	var out := PackedVector3Array()
	var paint := path.all_paint()
	if not path.has_relief() or not paint.has_deep():
		return out
	var levels := paint.surface_levels(path.ground_height)
	var last := Vector3.INF
	for square: Vector2i in levels:
		var middle := PaintedAreas.middle_of(square)
		var ground := path.ground_height(middle.x, middle.y)
		var spot := Vector3(middle.x, ground, middle.y)
		if ground - float(levels[square]) > DUG_DEEP and spot.distance_to(last) > SPOT_GAP:
			out.append(spot)
			last = spot
	return out


## Both of the above, for marking in red.
func ground_problem_spots(path: TrackPath) -> PackedVector3Array:
	var out := steep_spots(path)
	out.append_array(dug_spots(path))
	return out


## Whether any jump split sits above the ground. Other splits get walls up
## there, but a jump split's jump has a gap in its road.
func _raised_split(path: TrackPath) -> bool:
	if not path.has_splits:
		return false
	for k in path.points.size():
		var ground := path.grounds[k] if k < path.grounds.size() else 0.0
		if path.pieces[path.piece_of[k]].type == "jump_split" and path.points[k].y > ground + 0.1:
			return true
	return false


# Where the start line goes.

## Plain full and metre-sized straights split into grid-length sections.
## Every entry keeps its spec, level and the index of the piece it's from.
func _units() -> Array:
	var units := []
	var level := 0.0
	for index in pieces.size():
		var spec: Dictionary = pieces[index]
		if spec.get("type") == "straight" and not spec.has("surface") and not spec.has("edges"):
			for k in int(spec.get("length", 1)):
				units.append([{"type": "straight", "length": 1}, level, index])
		elif spec.get("type") == "adjustable_straight":
			var remaining := float(spec.metres)
			while remaining > TrackPiece.TILE + 0.249999:
				var chunk: Dictionary = spec.duplicate(true)
				chunk.metres = TrackPiece.TILE
				units.append([chunk, level, index])
				remaining -= TrackPiece.TILE
			var last: Dictionary = spec.duplicate(true)
			last.metres = remaining
			units.append([last, level, index])
		else:
			units.append([spec, level, index])
			if spec.get("type") in ["ramp", "curve", "arc", "slant", "adjustable_offset"]:
				level += float(spec.get("rise", 0))
	return units


## Plain ground-level road length in tiles, including half and quarter tiles.
func _grid_length(unit: Array) -> float:
	var spec: Dictionary = unit[0]
	if unit[1] != 0 or spec.has("surface") or spec.has("edges"):
		return 0.0
	if spec.get("type") == "adjustable_straight":
		return float(spec.metres) / TrackPiece.TILE
	if spec.get("type") == "straight":
		return 1.0
	if spec.get("type") == "half_straight":
		return 0.5
	if spec.get("type") == "quarter_straight":
		return 0.25
	return 0.0


## The most tiles of plain straight road in a row at ground level, going
## around past the start if it has to.
func _longest_straight() -> float:
	return _best_run(_units())[1]


func _best_run(units: Array) -> Array:
	var n := units.size()
	var best := [0, 0.0]
	for i in n:
		if _grid_length(units[i]) == 0.0 or (i > 0 and _grid_length(units[i - 1]) > 0.0):
			continue
		var j := i
		var length := 0.0
		while j - i < n and _grid_length(units[j % n]) > 0.0:
			length += _grid_length(units[j % n])
			j += 1
		if length > best[1] or (length == best[1] and _grid_split(units, best) < 0 and _grid_split(units, [i, length]) >= 0):
			best = [i, length]
	return best


## Pick a connector with room for the grid behind and one tile ahead.
## Short unfinished courses can still move their line to the nearest one.
func _grid_split(units: Array, found: Array, require_room := true) -> int:
	if units.is_empty() or found[1] == 0.0:
		return -1
	var ahead := clampf(found[1] - GRID_TILES - 1.0, 1.0, 4.0)
	var target: float = found[1] - ahead
	var distance := 0.0
	var best := -1
	var gap := INF
	for step in units.size():
		var index: int = (found[0] + step) % units.size()
		var length := _grid_length(units[index])
		if length == 0.0 or distance >= found[1]:
			break
		if not require_room or (distance >= GRID_TILES and found[1] - distance >= 1.0):
			var difference := absf(distance - target)
			if difference < gap:
				best = index
				gap = difference
		distance += length
	return best


## The same course with its start line moved onto its longest straight, with
## the grid behind it and up to four tiles in front, so the pack spreads out
## before the first corner. The lap is the same, it just starts somewhere
## else. The course has to close for it to make sense.
func with_start_on_longest_straight() -> CourseDesign:
	var units := _units()
	var found := _best_run(units)
	if units.is_empty() or found[1] == 0:
		return duplicate_design()
	var split := _grid_split(units, found)
	if split < 0:
		split = _grid_split(units, found, false)
	return _started_at(split, units)


## The same course with its start line at the beginning of piece `index`, or
## as far along it as leaves room for the grid behind, picked by hand so
## saving leaves it there. Null if the grid doesn't fit on that piece.
func with_start_at(index: int) -> CourseDesign:
	var units := _units()
	for k in units.size():
		if units[k][2] == index and _grid_fits(units, k):
			var copy := _started_at(k, units)
			copy.start_picked = true
			return copy
	return null


## Whether the grid fits behind the start line where it is now.
func grid_fits() -> bool:
	return _grid_fits(_units(), 0)


## Whether a start line at the beginning of unit `k` has the same room as
## _grid_split() asks for: GRID_TILES of plain straight behind it and a tile
## ahead.
func _grid_fits(units: Array, k: int) -> bool:
	var n := units.size()
	var ahead := 0.0
	for step in n:
		var length := _grid_length(units[(k + step) % n])
		if length == 0.0:
			break
		ahead += length
	var behind := 0.0
	for step in n:
		var length := _grid_length(units[posmod(k - 1 - step, n)])
		if length == 0.0:
			break
		behind += length
	return ahead >= 1.0 and behind >= GRID_TILES


## The course turned to start at unit `split`. The road stays where it is.
func _started_at(split: int, units: Array) -> CourseDesign:
	var copy := duplicate_design()
	var turned := units.slice(split) + units.slice(0, split)
	copy.pieces.clear()
	var run := 0
	for unit in turned + [[null, 0]]:
		if unit[0] != null and unit[0].get("type") == "straight" and not unit[0].has("surface") and not unit[0].has("edges"):
			run += 1
			continue
		while run > 0:
			var chunk := mini(3, run)
			copy.pieces.append({"type": "straight", "length": chunk})
			run -= chunk
		if unit[0] != null:
			copy.pieces.append(unit[0])
	# The road stays where it is, so the start line goes where that straight
	# already was.
	copy.start = _pose_before(split, units)
	return copy


## Where the road is at the start of this unit, flat on the ground.
func _pose_before(index: int, units: Array) -> Transform3D:
	var pose := start
	for i in index:
		var piece := TrackPiece.from_spec(units[i][0])
		pose = TrackPath.advance_pose(pose, piece)
	pose.origin.y = start.origin.y
	return pose


## The same course driven the other way round, like racing it reversed:
## the pieces in reverse order, each driven back from its end, and the start
## line in the same place with the karts facing the other way. A start you
## picked stays picked if the grid fits behind it that way round.
func reversed() -> CourseDesign:
	var copy := duplicate_design()
	copy.pieces.clear()
	for i in range(pieces.size() - 1, -1, -1):
		copy.pieces.append(TrackPiece.reversed_spec(pieces[i]))
	copy.start.basis = start.basis * TrackPath.heading_basis(TrackPath.HEADINGS / 2)
	copy.start_picked = start_picked and copy.grid_fits()
	return copy


# Closing it up.

## Pieces that would bring the end of the road back around to the start,
## facing the right way at the right height, without running into the road
## that's already there, or [] if nothing short enough will. Fewest pieces
## first, then the shortest road.
func close_up(most := 7, budget := 40000) -> Array:
	return CourseCloser.new(self).find(most, budget)
