class_name Sharing
extends RefCounted

## Courses, cups, drivers and karts as files or compressed codes to send.
## read() validates data before the design classes see it. add() keeps it in
## the player's library and rolls back a cup's new files if a save fails.

const CODE_START := "SNAPRACERS:"
const CODE_END := "."
## The most a code or file can unpack to, and the biggest message sent online.
## A cup of eight courses, each with the biggest ground map and the most
## paint, is about 2.2 MB.
const MOST_BYTES := 3 << 20
const FORMAT := "SnapRacers"
const VERSION := 1
const COURSE := "course"
const CUP := "cup"
const DRIVER := "driver"
const KART := "kart"
const KINDS := [COURSE, CUP, DRIVER, KART]
const MOST_PIECES := 200
const MOST_LANDMARKS := 300
## Bound model creation and connector comparisons before opening an import.
const MOST_PARTS := 256
const MOST_CONNECTORS := 4096
const MOST_CONNECTOR_PAIRS := 50000
const MOST_NAME := 120
const MOST_ABOUT := 2000
## The most points a course's ground map can have, 256 x 256 (2 km square).
const MOST_GROUND_POINTS := GroundMap.MOST_POINTS
const PIECE_TYPES := ["straight", "half_straight", "quarter_straight", "adjustable_straight", "adjustable_offset", "connector", "curve", "arc", "slant", "crest", "ramp", "jump", "loop", "corkscrew", "crossing", "split", "adjustable_split", "split_bend", "rough_split", "jump_split"]
const LIMITS := {"length": 12.0, "size": 4.0, "rise": 8.0, "across": 6.0, "height": 10.0, "bank": 90.0}

## The game's courses, as _course_key() -> path.
static var _game_courses := {}
## Reading the game's courses on another thread (see warm_game_courses()):
## whether it is, the task, and what it gives back in.
static var _game_courses_reading := false
static var _game_courses_task := 0
static var _game_courses_into := []
const GAME_COURSES := "user://pictures/game_courses.json"
## Saved files' designs without their names, hashed, as path -> [stamp,
## hash], kept between runs in SIGNATURES.
static var _signatures := {}
static var _signatures_loaded := false
static var _signatures_changed := false
const SIGNATURES := "user://pictures/signatures.json"


## Explicitly tags a design for sharing. Export helpers also recognise raw
## saved designs, so ShareWindow.open(design.to_dict(), parent) works.
static func envelope_for(kind: String, data: Dictionary) -> Dictionary:
	return {"format": FORMAT, "version": VERSION, "kind": kind, "data": data.duplicate(true)}


## The design inside an envelope, or the raw saved design itself.
static func data_of(data: Dictionary) -> Dictionary:
	return data.data if _is_envelope(data) and data.get("data") is Dictionary else data


static func code_for(data: Dictionary) -> String:
	return _code(JSON.stringify(_export_data(data)).to_utf8_buffer())


static func _code(raw: PackedByteArray) -> String:
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	return CODE_START + Marshalls.raw_to_base64(packed) + CODE_END


static func message_for(data: Dictionary) -> String:
	return _message(data, code_for(data))


static func _message(data: Dictionary, code: String) -> String:
	var payload := data_of(data)
	var by := str(payload.get("made_by", "")).strip_edges()
	var noun: String = {COURSE: "course", CUP: "cup", DRIVER: "racer", KART: "kart"}.get(kind_of(data), "design")
	return "%s, a SnapRacers %s%s\n%s" % [str(payload.get("name", "")), noun, (" by " + by) if by != "" else "", code]


## A code must fit both as sent and after unpacking. The file includes indentation.
static func outgoing(data: Dictionary) -> Dictionary:
	var design := _export_data(data)
	var raw := JSON.stringify(design).to_utf8_buffer()
	var message := ""
	var file := ""
	if raw.size() <= MOST_BYTES:
		message = _message(data, _code(raw))
		if message.to_utf8_buffer().size() > MOST_BYTES:
			message = ""
		file = JSON.stringify(design, "\t")
		if file.to_utf8_buffer().size() > MOST_BYTES:
			file = ""
	return {"message": message, "file": file}


static func file_name_for(data: Dictionary) -> String:
	return path_for(kind_of(data), str(data_of(data).get("name", "Shared"))).get_file()


static func file_for(data: Dictionary) -> String:
	return JSON.stringify(_export_data(data), "\t")


static func _export_data(data: Dictionary) -> Dictionary:
	var kind := kind_of(data)
	var payload := data_of(data).duplicate(true)
	if kind == CUP:
		# Only a matching stock snapshot can carry a path to another player.
		var found := _validate(CUP, payload)
		if not found.has("why"):
			payload = found.data
		else:
			for race in payload.get("races", []):
				if race is Dictionary:
					race["from"] = ""
	if kind in [DRIVER, KART] or _is_envelope(data):
		return envelope_for(kind, payload)
	return payload


static func _is_envelope(data: Dictionary) -> bool:
	return data.has("format") or data.has("version") or data.has("kind") or data.has("data")


## A kind constant, or "" when the shape or envelope isn't recognised.
static func kind_of(data: Dictionary) -> String:
	if _is_envelope(data):
		if data.get("format") == FORMAT and data.get("version") == VERSION and data.get("kind") in KINDS and data.get("data") is Dictionary:
			return data.kind
		return ""
	var kinds := []
	if data.get("races") is Array:
		kinds.append(CUP)
	if data.get("pieces") is Array:
		kinds.append(COURSE)
	if data.get("parts") is Array:
		kinds.append(KART)
	if data.get("head") is Dictionary and data.get("torso") is Dictionary:
		kinds.append(DRIVER)
	return kinds[0] if kinds.size() == 1 else ""


## Returns {kind, data}, or {why}. Raw library JSON and old course/cup codes
## remain valid; unknown envelope kinds and versions never fall back to raw.
## `light` leaves out building each course to check it, which can take a
## second for a cup, and finding which of a cup's courses are the game's, for
## files already checked, like the gallery's. Adding one checks it in full.
static func read(text: String, light := false) -> Dictionary:
	if text.to_utf8_buffer().size() > MOST_BYTES:
		return {"why": "That file or code is too large."}
	var data = null
	var json := JSON.new()
	var at := text.find(CODE_START)
	if at >= 0:
		var inside := _base64_after(text, at + CODE_START.length())
		var packed := Marshalls.base64_to_raw(inside) if inside != "" else PackedByteArray()
		if packed.is_empty():
			return {"why": "That code isn't all there."}
		var unpacked := packed.decompress_dynamic(MOST_BYTES, FileAccess.COMPRESSION_DEFLATE)
		if unpacked.is_empty() or unpacked.size() > MOST_BYTES:
			return {"why": "That code is incomplete or too large."}
		if json.parse(unpacked.get_string_from_utf8()) == OK:
			data = json.data
	elif text.strip_edges().begins_with("{"):
		if json.parse(text.strip_edges()) == OK:
			data = json.data
	if not data is Dictionary:
		return {"why": "That isn't a SnapRacers course, cup, racer or kart."}
	if _is_envelope(data):
		if data.get("format") != FORMAT or not _integer(data.get("version"), VERSION, VERSION):
			return {"why": "That sharing format or version isn't supported."}
		if not data.get("kind") in KINDS or not data.get("data") is Dictionary:
			return {"why": "That sharing kind isn't supported."}
		return _validate(data.kind, data.data, false, light)
	var kind := kind_of(data)
	if kind == "":
		return {"why": "That isn't a SnapRacers course, cup, racer or kart."}
	return _validate(kind, data, false, light)


## Checks saved editor data without sharing size limits or race readiness.
static func validate_saved(kind: String, data: Dictionary) -> Dictionary:
	return _validate(kind, data, true)


## Checks raw host data before start parsing or geometry can discard bad fields.
static func validate_course(data: Dictionary) -> Dictionary:
	return _validate(COURSE, data)


static func _validate(kind: String, data: Dictionary, saved := false, light := false) -> Dictionary:
	if not data.get("name", "") is String or not data.get("made_by", "") is String or (not saved and (not _text(data.get("name", ""), MOST_NAME) or not _text(data.get("made_by", ""), MOST_NAME))):
		return {"why": "That design has an invalid name or author."}
	match kind:
		COURSE:
			return _read_course(data, saved, light)
		CUP:
			if not data.get("races") is Array or data.races.size() < (0 if saved else CupDesign.FEWEST) or data.races.size() > CupDesign.MOST:
				return {"why": "A cup needs 2 to 8 races."}
			var cup := {"name": data.get("name", "My cup"), "made_by": data.get("made_by", ""), "races": []}
			if data.get("trophy") is String and _text(data.trophy, MOST_NAME):
				cup["trophy"] = data.trophy
			if data.get("items") is Array and Powerups.choice_of(data.items) != Powerups.ALL_ITEMS:
				cup["items"] = Array(Powerups.clean(data.items))
			for race in data.races:
				if not race is Dictionary or not race.get("course") is Dictionary or not _text(race.get("from", ""), 4096):
					return {"why": "That cup has an invalid race."}
				var found := _validate(COURSE, race.course, saved, light)
				if found.has("why"):
					return found
				var stock := game_path_of(found.data) if not light else ""
				if not saved and not light and stock == "" and not CourseDesign.from_dict(found.data).problems().is_empty():
					return {"why": "%s isn't finished." % found.data.get("name", "A course")}
				cup.races.append({"from": stock, "course": found.data})
			return {"kind": CUP, "data": cup}
		DRIVER:
			if not data.get("head") is Dictionary or not data.get("torso") is Dictionary:
				return {"why": "That racer needs a head and torso."}
			for slot in CharacterDesign.SLOTS:
				if not data.has(slot):
					continue
				var entry = data[slot]
				# Pieces and colours it doesn't know (from a later version) are swapped for the slot's default.
				if not entry is Dictionary or not entry.get("style") is String or not entry.get("color", "#f2cd37") is String or entry.get("color", "").length() > 32:
					return {"why": "That racer has an invalid piece or colour."}
				# Face parts it doesn't know are swapped for the named face's own.
				if slot == "head" and entry.has("face") and not CharacterDesign.face_well_formed(entry.face):
					return {"why": "That racer has an invalid piece or colour."}
				if entry.style.length() > 64:
					return {"why": "That racer has an invalid piece or colour."}
			return {"kind": DRIVER, "data": CharacterDesign.from_dict(data).to_dict()}
		KART:
			if not data.get("about", "") is String or (not saved and not _text(data.get("about", ""), MOST_ABOUT)) or not data.get("parts") is Array:
				return {"why": "That kart has invalid parts or description."}
			if not saved and data.parts.size() > MOST_PARTS:
				return {"why": "A shared kart can have up to %d parts." % MOST_PARTS}
			for entry in data.parts:
				if not entry is Dictionary or not entry.get("id") is String or PartCatalog.get_part(entry.id).is_empty():
					return {"why": "That kart has a part the game doesn't have."}
				if entry.has("pos"):
					if not _coordinates(entry.pos, [KartDesign.BUILD_SIZE.x * Grid.STUD_FINE, KartDesign.BUILD_SIZE.y * Grid.PLATE_FINE, KartDesign.BUILD_SIZE.z * Grid.STUD_FINE], false) or not _integer(entry.get("turn", 0), 0, 23):
						return {"why": "That kart has an invalid position or turn."}
				elif not _coordinates(entry.get("at", [0, 0, 0]), [KartDesign.BUILD_SIZE.x, KartDesign.BUILD_SIZE.y, KartDesign.BUILD_SIZE.z], true) or not _integer(entry.get("rot", 0), 0, 3):
					return {"why": "That kart has an invalid position or turn."}
				if entry.has("color") and not _colour(entry.color):
					return {"why": "That kart has an invalid colour."}
				if entry.has("suspension") and (not entry.suspension is String or not entry.suspension in KartDesign.SUSPENSION):
					return {"why": "That kart has invalid suspension."}
			var canonical := KartDesign.from_dict(data).to_dict()
			if not saved and not _kart_work_bounded(KartDesign.from_dict(canonical)):
				return {"why": "That kart has too many overlapping connections to import."}
			return {"kind": KART, "data": canonical}
	return {"why": "That sharing kind isn't supported."}


static func _kart_work_bounded(design: KartDesign) -> bool:
	var spots := {}
	var connectors := 0
	var pairs := 0
	for part in design.parts:
		for connector in Connectors.placed(part.id, design.place_of(part)):
			connectors += 1
			if connectors > MOST_CONNECTORS:
				return false
			var key := Connectors.key_of(connector.at)
			var count: int = spots.get(key, 0)
			pairs += count
			if pairs > MOST_CONNECTOR_PAIRS:
				return false
			spots[key] = count + 1
	return true


static func _read_course(data: Dictionary, saved := false, light := false) -> Dictionary:
	if not data.get("pieces") is Array or (not saved and data.pieces.is_empty()) or (not saved and data.pieces.size() > MOST_PIECES):
		return {"why": "That course needs 1 to %d road pieces." % MOST_PIECES}
	for key in ["theme", "weather", "time", "road_colour"]:
		if not _text(data.get(key, ""), MOST_NAME):
			return {"why": "That course has an invalid setting."}
	for key in ["width", "hills", "grid", "laps"]:
		if data.has(key) and not _number(data[key]):
			return {"why": "That course has an invalid size."}
	if data.has("map_rotation") and (not _number(data.map_rotation) or float(data.map_rotation) < 0.0 or float(data.map_rotation) >= 360.0):
		return {"why": "That course has an invalid map rotation."}
	if data.has("grid") and not data.grid in [TrackPiece.OLD_TILE, TrackPiece.TILE]:
		return {"why": "That course has an invalid grid."}
	if data.has("laps") and not _integer(data.laps, 1, 9):
		return {"why": "That course has an invalid lap count."}
	for key in ["about", "inspired_by"]:
		if data.has(key) and not _text(data[key], MOST_ABOUT):
			return {"why": "That course has an invalid description."}
	if data.has("fixed_time") and not data.fixed_time is bool:
		return {"why": "That course has an invalid time setting."}
	if data.has("start_picked") and not data.start_picked is bool:
		return {"why": "That course has an invalid start."}
	if not _start(data.get("start", [])):
		return {"why": "That course has an invalid start."}
	for spec in data.pieces:
		if not _piece(spec):
			return {"why": "That course has pieces the game can't build."}
	if not data.get("landmarks", []) is Array or (not saved and data.get("landmarks", []).size() > MOST_LANDMARKS):
		return {"why": "That course has invalid landmarks."}
	for mark in data.get("landmarks", []):
		if not mark is Dictionary or not mark.get("prop") is String or not Props.ROOM.has(mark.prop) or not _vector(mark.get("at", [0, 0]), 100000.0, 2) or not _integer(mark.get("facing", 0), 0, 3) or not _mark_turn_and_size(mark):
			return {"why": "That course has an invalid landmark."}
	if data.has("paint") and not _paint(data.paint):
		return {"why": "That course has invalid painted ground."}
	if data.has("ground") and not _ground(data.ground):
		return {"why": "That course has an invalid ground map."}
	if data.has("water") and not Waters.valid(data.water):
		return {"why": "That course has invalid lakes or rivers."}
	var canonical := data.duplicate(true)
	if not canonical.get("start", []).is_empty():
		canonical.start[3] = roundf(float(canonical.start[3]) * 6.0) / 6.0
	var course := CourseDesign.from_dict(canonical)
	if not light and not buildable(course, saved):
		return {"why": "That course has pieces the game can't build."}
	return {"kind": COURSE, "data": course.to_dict()}


## A landmark's turn, in 15 degree steps, and its size, one of the set ones.
static func _mark_turn_and_size(mark: Dictionary) -> bool:
	# Any whole angle and size in the editor's range, as built-in courses use
	# angles and sizes between the editor's steps.
	if mark.has("angle") and not _integer(mark.angle, 0, 359):
		return false
	return not mark.has("scale") or (_number(mark.scale) and float(mark.scale) >= Props.SCALES.front() and float(mark.scale) <= Props.SCALES.back())


## Painted ground: runs of squares on the current grid, inside MOST_SPAN, with
## no more than MOST_SQUARES in all. An old course's are counted before they
## grow, and PaintedAreas.from_dict() keeps the grown ones to the same limits.
static func _paint(value: Variant) -> bool:
	if not value is Dictionary or not value.get("runs") is Array:
		return false
	if value.has("cell") and (not _number(value.cell) or not is_equal_approx(float(value.cell), PaintedAreas.CELL)):
		return false
	var span := PaintedAreas.MOST_SPAN
	var squares := 0
	for run in value.runs:
		if not run is Array or run.size() != 4 or not run[3] is String:
			return false
		if not _integer(run[0], -span, span) or not _integer(run[1], -span, span) or not _integer(run[2], 1, span) or int(run[1]) + int(run[2]) - 1 > span:
			return false
		squares += int(run[2])
		if squares > PaintedAreas.MOST_SQUARES:
			return false
	return true


## A ground map: 8 m cells (16 m once an old course's has grown), 0.05 m
## steps, up to MOST_GROUND_POINTS, and data that decodes to exactly that many
## points within GroundMap.HIGHEST.
static func _ground(value: Variant) -> bool:
	if not value is Dictionary or not value.get("data") is String:
		return false
	if not _number(value.get("cell")) or not float(value.cell) in [GroundMap.CELL, GroundMap.CELL * 2.0]:
		return false
	if not _number(value.get("step")) or float(value.step) != GroundMap.STEP:
		return false
	var size = value.get("size")
	if not _vector(value.get("origin"), 100000.0, 2) or not size is Array or size.size() != 2:
		return false
	if not _integer(size[0], 1, MOST_GROUND_POINTS) or not _integer(size[1], 1, MOST_GROUND_POINTS) or int(size[0]) * int(size[1]) > MOST_GROUND_POINTS:
		return false
	return GroundMap.decode(value.data, int(size[0]), int(size[1])) != null


static func _start(value: Variant) -> bool:
	if not value is Array:
		return false
	if value.is_empty():
		return true
	if value.size() != 4 or not _vector(value.slice(0, 3), 100000.0) or not _number(value[3]):
		return false
	var turns := float(value[3])
	var heading := roundf(turns * 6.0)
	# Accept decimal starts such as 0.166667, then store the canonical heading.
	return turns >= 0.0 and turns < 4.0 and heading >= 0.0 and heading < 24.0 and absf(turns * 6.0 - heading) <= 0.00001


static func _piece(spec: Variant) -> bool:
	if not spec is Dictionary or not spec.get("type", "straight") in PIECE_TYPES:
		return false
	if spec.get("type") in TrackPiece.ADJUSTABLE_TYPES:
		var kind: String = spec.type
		var allowed := ["type", "surface", "edges"]
		if kind == "connector":
			allowed.append_array(["end", "heading", "handles"])
			if not _vector(spec.get("end"), TrackPiece.MAX_METRES, 2) or not _integer(spec.get("heading"), -12, 11):
				return false
			if not _vector(spec.get("handles"), TrackPiece.MAX_METRES, 2) or spec.handles.any(func(n): return n < 0.05):
				return false
			var span := Vector2(spec.end[0], spec.end[1]).length()
			if span < 0.25 or span > TrackPiece.MAX_METRES:
				return false
		elif kind == "adjustable_split":
			allowed.append_array(["metres", "island"])
			if not _number(spec.get("metres")) or spec.metres < TrackPiece.SPLIT_LEAST_METRES or spec.metres > TrackPiece.SPLIT_MOST_METRES:
				return false
			if not _island(spec.get("island")):
				return false
		else:
			allowed.append("metres")
			var least := 2.0 if kind == "adjustable_offset" else 0.25
			if not _number(spec.get("metres")) or spec.metres < least or spec.metres > TrackPiece.MAX_METRES:
				return false
			if kind == "adjustable_offset":
				allowed.append_array(["shift", "rise"])
				if not _number(spec.get("shift")) or absf(spec.shift) > TrackPiece.MAX_SHIFT:
					return false
				if spec.has("rise") and (not _number(spec.rise) or absf(spec.rise * 2.0 - roundf(spec.rise * 2.0)) > 0.0001):
					return false
		for key in spec:
			if key not in allowed:
				return false
	if spec.get("type") == "split":
		for key in spec:
			if key not in ["type", "length", "island", "surface", "edges"]:
				return false
		if not _integer(spec.get("length", 2), 2, 8) or (spec.has("island") and not _island(spec.island)):
			return false
	if spec.get("type") == "split_bend":
		for key in spec:
			if key not in ["type", "turn", "size", "surface", "edges"]:
				return false
		if not _integer(spec.get("size", 3), 3, 4) or not spec.get("turn", "right") in ["left", "right"]:
			return false
	if spec.get("type") in ["rough_split", "jump_split"]:
		for key in spec:
			if key not in ["type", "side", "surface", "edges"]:
				return false
		var sides := ["left", "right", "both"] if spec.get("type") == "jump_split" else ["left", "right"]
		if not spec.get("side", "right") in sides:
			return false
	if spec.get("type") in ["half_straight", "quarter_straight"]:
		for key in spec:
			if key not in ["type", "surface", "edges"]:
				return false
	for key in LIMITS:
		if spec.has(key) and (not _number(spec[key]) or absf(spec[key]) > LIMITS[key] or (key in ["length", "size"] and spec[key] < 1)):
			return false
	for key in ["turn", "side", "surface", "edges"]:
		if spec.has(key) and not _text(spec[key], MOST_NAME):
			return false
	for key in ["cut", "sticky", "inverted"]:
		if spec.has(key) and not spec[key] is bool:
			return false
	if spec.get("type") == "arc":
		if not _integer(spec.get("angle", 90), 15, 90) or not int(spec.get("angle", 90)) in TrackPiece.ARC_ANGLES:
			return false
		if not _integer(spec.get("size", 2), 1, 4) or spec.get("cut", false):
			return false
	return true


static func _island(value: Variant) -> bool:
	return _number(value) and value >= TrackPiece.SPLIT_LEAST_ISLAND and value <= TrackPiece.SPLIT_MOST_ISLAND


static func _text(value: Variant, most: int) -> bool:
	return value is String and value.length() <= most


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _integer(value: Variant, least: int, most: int) -> bool:
	return _number(value) and value >= least and value <= most and floorf(value) == float(value)


static func _colour(value: Variant) -> bool:
	return value is String and value.length() <= 32 and Color.html_is_valid(value)


static func _vector(value: Variant, bound: float, count := 3) -> bool:
	if not value is Array or value.size() != count:
		return false
	return value.all(func(n): return _number(n) and absf(n) <= bound)


static func _coordinates(value: Variant, bounds: Array, integral: bool) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for i in 3:
		if not _number(value[i]) or absf(value[i]) > bounds[i] or (integral and floorf(value[i]) != float(value[i])):
			return false
	return true


## Checks a design. Raw payloads must pass validate_course before parsing.
static func buildable(course: CourseDesign, saved := false) -> bool:
	if not saved and (course.pieces.size() > MOST_PIECES or course.landmarks.size() > MOST_LANDMARKS):
		return false
	if not is_finite(course.map_rotation) or course.map_rotation < 0.0 or course.map_rotation >= 360.0:
		return false
	if not is_finite(course.width) or not is_finite(course.hills) or course.width < 4.0 or course.width > 30.0 or course.hills < 0.0 or course.hills > 100.0:
		return false
	if TrackPath.heading_of(course.start.basis) < 0 or not course.start.origin.is_finite() or maxf(maxf(absf(course.start.origin.x), absf(course.start.origin.y)), absf(course.start.origin.z)) > 200000.0:
		return false
	for spec in course.pieces:
		if not _piece(spec):
			return false
		if (spec.get("type") in TrackPiece.ADJUSTABLE_TYPES or spec.get("type") in TrackPiece.SPLIT_TYPES) and not TrackPiece.from_spec(spec).safe_dimensions(course.width):
			return false
	if not saved and course.pieces.any(func(spec): return str(spec.get("type", "")) == "crossing"):
		if LevelCrossing.problem(course.track()) != "":
			return false
	return true


static func _base64_after(text: String, from: int) -> String:
	var out := ""
	for i in range(from, text.length()):
		var c := text[i]
		if c == CODE_END:
			return out
		if c in " \t\r\n":
			continue
		if not ((c >= "A" and c <= "Z") or (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c in "+/="):
			return ""
		out += c
	return ""


## Exact normalised stock identity. A cup's inline snapshot is authoritative.
static func game_path_of(course: Dictionary) -> String:
	finish_game_courses()
	if _game_courses.is_empty():
		_game_courses = _game_course_keys()
	var checked := _read_course(course, true)
	if checked.has("why"):
		return ""
	return _game_courses.get(_course_key(checked.data), "")


## What a normalised course is looked up under. Numbers go through JSON
## first, so 0 and 0.0 are the same.
static func _course_key(course: Dictionary) -> String:
	return JSON.stringify(_as_json(course), "", true).md5_text()


## Starts reading the game's courses on another thread if they aren't
## saved, as it takes a second or more, so game_path_of() has them ready.
static func warm_game_courses() -> void:
	if not _game_courses.is_empty() or _game_courses_reading:
		return
	var paths: Array[String] = []
	var stamp := _game_courses_stamp(paths)
	var saved := _saved_game_courses(stamp)
	if not saved.is_empty():
		_game_courses = saved
	elif CourseOutline.threaded():
		CourseOutline.ready_for_threads()
		_game_courses_into = []
		_game_courses_reading = true
		_game_courses_task = WorkerThreadPool.add_task(_reading_game_courses(paths, stamp, _game_courses_into), false, "game courses")


## Waits for the game's courses being read on another thread, if they are.
static func finish_game_courses() -> void:
	if not _game_courses_reading:
		return
	WorkerThreadPool.wait_for_task_completion(_game_courses_task)
	_game_courses_reading = false
	_game_courses = _game_courses_into[0] if not _game_courses_into.is_empty() else {}


## What reads the game's courses on another thread, with its own copies.
static func _reading_game_courses(paths: Array[String], stamp: String, into: Array) -> Callable:
	return func() -> void: into.append(_read_game_courses(paths, stamp))


## What the saved game course keys are kept under, filling `paths` with the
## game's courses.
static func _game_courses_stamp(paths: Array[String]) -> String:
	# The number after the version goes up when _course_key() changes.
	var stamp := str(ProjectSettings.get_setting("application/config/version", "")) + " 2"
	for id in Tracks.all():
		var path := Tracks.path_of(id)
		paths.append(path)
		# Exported games have no file times, so their version does.
		stamp += " %s %d" % [id, FileAccess.get_modified_time(path)]
	return stamp.md5_text()


static func _saved_game_courses(stamp: String) -> Dictionary:
	var saved = JSON.parse_string(FileAccess.get_file_as_string(GAME_COURSES)) if FileAccess.file_exists(GAME_COURSES) else null
	if saved is Dictionary and saved.get("stamp") == stamp and saved.get("keys") is Dictionary:
		return saved.keys
	return {}


## The game's courses as _course_key() -> path. Reading them all takes a
## while, so they're saved, and read again when the game or its files change.
static func _game_course_keys() -> Dictionary:
	var paths: Array[String] = []
	var stamp := _game_courses_stamp(paths)
	var saved := _saved_game_courses(stamp)
	if not saved.is_empty():
		return saved
	return _read_game_courses(paths, stamp)


## Reads the game's courses and saves their keys. It only touches data, so
## it's safe on another thread once CourseOutline.ready_for_threads() has run.
static func _read_game_courses(paths: Array[String], stamp: String) -> Dictionary:
	var keys := {}
	for path in paths:
		var theirs = JSON.parse_string(FileAccess.get_file_as_string(path))
		if theirs is Dictionary:
			keys[_course_key(CourseDesign.from_dict(theirs).to_dict())] = path
	DirAccess.make_dir_recursive_absolute(GAME_COURSES.get_base_dir())
	var file := FileAccess.open(GAME_COURSES, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"stamp": stamp, "keys": keys}))
	return keys


static func cup_from_online(cup: Dictionary) -> Dictionary:
	var races := []
	for course in cup.get("courses", []):
		if course is Dictionary:
			var found := _validate(COURSE, course)
			races.append({"from": game_path_of(found.data) if not found.has("why") else "", "course": course})
	var out := {"name": str(cup.get("name", "A cup")), "made_by": str(cup.get("made_by", "")), "races": races}
	if cup.get("trophy") is String and cup.trophy != "":
		out["trophy"] = cup.trophy
	if cup.get("items") is Array and Powerups.choice_of(cup.items) != Powerups.ALL_ITEMS:
		out["items"] = Array(Powerups.clean(cup.items))
	return out


static func saved_paths(kind: String) -> Array[String]:
	match kind:
		COURSE: return CourseDesign.saved()
		CUP: return CupDesign.saved()
		DRIVER: return CharacterDesign.saved_paths()
		KART: return KartDesign.saved_paths()
	return []


static func path_for(kind: String, name: String) -> String:
	match kind:
		COURSE: return CourseDesign.path_for(name)
		CUP: return CupDesign.path_for(name)
		DRIVER: return "%s/%s.json" % [CharacterDesign.SAVE_DIR, CharacterDesign.file_name_for(name)]
		KART: return "%s/%s.json" % [KartDesign.SAVE_DIR, KartDesign.file_name_for(name)]
	return ""


## Content duplicates ignore the display name, and a cup's source paths and
## its course names. Repeated races and every race setting still count.
static func _unnamed(kind: String, data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	out.erase("name")
	if kind == CUP:
		for race in out.races:
			race.erase("from")
			race.course.erase("name")
	return out


## The saved file with the same design as `data`, names aside, or "". Saved
## files are only read lightly for this (see _signature()), so a match isn't
## a sign the file passes the full check.
static func yours_already(kind: String, data: Dictionary) -> String:
	var wanted := _signature_of(kind, data)
	var have := ""
	for path in saved_paths(kind):
		if _signature(kind, path) == wanted:
			have = path
			break
	_write_signatures()
	return have


## The design as it comes back from JSON, with every number a float, so
## designs read different ways compare the same.
static func _as_json(design: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(design))


static func _signature_of(kind: String, data: Dictionary) -> String:
	return JSON.stringify(_as_json(_unnamed(kind, data)), "", true).md5_text()


## A hash of a saved file's design without its names (see _unnamed()), or ""
## if it can't be read. It's read lightly, without building its courses, and
## each one's kept until the file changes.
static func _signature(kind: String, path: String) -> String:
	_load_signatures()
	var text := FileAccess.get_file_as_string(path)
	var stamp := kind + " " + text.md5_text()
	if _signatures.get(path, [""])[0] == stamp:
		return _signatures[path][1]
	var mine := read(text, true)
	var signature := _signature_of(kind, mine.data) if mine.get("kind") == kind else ""
	_signatures[path] = [stamp, signature]
	_signatures_changed = true
	return signature


static func _load_signatures() -> void:
	if _signatures_loaded:
		return
	_signatures_loaded = true
	var saved = JSON.parse_string(FileAccess.get_file_as_string(SIGNATURES)) if FileAccess.file_exists(SIGNATURES) else null
	if not saved is Dictionary or saved.get("version") != str(ProjectSettings.get_setting("application/config/version", "")) or not saved.get("files") is Dictionary:
		return
	for path in saved.files:
		var kept = saved.files[path]
		if kept is Array and kept.size() == 2 and kept[0] is String and kept[1] is String:
			_signatures[path] = kept


## Saves the signatures of files that are still there.
static func _write_signatures() -> void:
	if not _signatures_changed:
		return
	_signatures_changed = false
	var files := {}
	for path in _signatures:
		if FileAccess.file_exists(path):
			files[path] = _signatures[path]
	DirAccess.make_dir_recursive_absolute(SIGNATURES.get_base_dir())
	var file := FileAccess.open(SIGNATURES, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version": str(ProjectSettings.get_setting("application/config/version", "")), "files": files}))


static func is_the_games(kind: String, data: Dictionary) -> bool:
	return kind == COURSE and game_path_of(data) != ""


## Returns {path, said}, or {path: "", said, why}. Revalidates callers' data,
## plans all names before writing and never replaces an existing file.
static func add(found: Dictionary) -> Dictionary:
	if not found.get("kind") in KINDS or not found.get("data") is Dictionary:
		return _save_error(str(found.get("why", "That design isn't valid.")))
	var checked := _validate(found.kind, found.data)
	if checked.has("why"):
		return _save_error(checked.why)
	var kind: String = checked.kind
	var data: Dictionary = checked.data
	if is_the_games(kind, data):
		return {"path": game_path_of(data), "said": "%s is one of the game's courses already." % data.get("name", "That")}
	var have := yours_already(kind, data)
	if have != "":
		return {"path": have, "said": "You've already got %s." % data.get("name", "that")}
	var plan: Array[Dictionary] = []
	var reserved := {}
	if kind == CUP:
		var courses := []
		for race in data.races:
			if race.from != "" or yours_already(COURSE, race.course) != "":
				continue
			var signature := _unnamed(COURSE, race.course)
			if signature in courses:
				continue
			courses.append(signature)
			_plan_file(COURSE, race.course.duplicate(true), reserved, plan)
	var path := _plan_file(kind, data, reserved, plan)
	if not _write_plan(plan):
		return _save_error("I couldn't save it. No new designs were kept.")
	var folder: String = {COURSE: "courses", CUP: "cups", DRIVER: "racers", KART: "karts"}[kind]
	return {"path": path, "said": "%s is with your %s now." % [data.get("name", "That"), folder]}


static func _save_error(why: String) -> Dictionary:
	return {"path": "", "said": why, "why": why}


static func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


static func _plan_file(kind: String, data: Dictionary, reserved: Dictionary, plan: Array[Dictionary]) -> String:
	var name: String = str(data.get("name", "Shared")).strip_edges()
	if name == "":
		name = "Shared"
	var chosen := name
	var path := path_for(kind, chosen)
	var tries := 1
	while _exists(path) or reserved.has(path):
		tries += 1
		var suffix := " %d" % tries
		chosen = name.left(MOST_NAME - suffix.length()) + suffix
		path = path_for(kind, chosen)
	data.name = chosen
	reserved[path] = true
	plan.append({"path": path, "data": data})
	return path


static func _write_plan(plan: Array[Dictionary]) -> bool:
	var written: Array[String] = []
	for item in plan:
		var path: String = item.path
		if _exists(path) or DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
			_rollback(written)
			return false
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			_rollback(written)
			return false
		written.append(path)
		file.store_string(JSON.stringify(item.data, "\t"))
		file.flush()
		var error := file.get_error()
		file.close()
		if error != OK:
			_rollback(written)
			return false
	for item in plan:
		CreationPictures.later(kind_of(item.data), item.path)
	return true


static func _rollback(paths: Array[String]) -> void:
	for path in paths:
		DirAccess.remove_absolute(path)
