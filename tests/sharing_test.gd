extends Node

## Sharing courses, cups, racers and karts. A design goes to a share code and
## back the same, the code's found in a chat message even split over lines,
## a file's JSON works as well, and nonsense or a course that's been tampered
## with is turned away. Adding one puts it with your own, never twice, and a
## different one with the same name gets a number. A cup brings its own
## courses with it, the game's courses in it are raced from the game, and one
## sent online can be kept the same way.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . res://tests/sharing_test.tscn

var failures := 0
var made: Array[String] = []
var before := {}
var checks := 0
var tag := str(Time.get_ticks_usec())


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


## Whether two courses or cups are the same once they've been through JSON,
## which reads every number back as a float.
static func same(a, b) -> bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a))) == JSON.stringify(JSON.parse_string(JSON.stringify(b)))


func _ready() -> void:
	for kind in Sharing.KINDS:
		for path in Sharing.saved_paths(kind):
			before[path] = true
	var course := CourseDesign.from_dict(JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of("peach_pit"))))
	course.name = "Sharing test course " + tag
	course.made_by = "Tester " + tag
	course.theme = "sakura"
	var data := course.to_dict()

	print("-- Codes")
	var code := Sharing.code_for(data)
	# A course without a ground map.
	var plain := CourseDesign.from_dict(JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of("hairpin_hall")))).to_dict()
	var plain_code := Sharing.code_for(plain)
	check(plain_code.begins_with(Sharing.CODE_START) and plain_code.length() < 1000, "a course's code is short (%d characters)" % plain_code.length())
	check(code.begins_with(Sharing.CODE_START) and code.length() < 12000, "and one with a ground map isn't too long (%d characters)" % code.length())
	var back := Sharing.read(code)
	check(back.get("kind") == Sharing.COURSE and same(back.data, data), "and reads back as the same course")
	var message := Sharing.message_for(data)
	check(message.contains("Sharing test course") and message.contains("by Tester"), "the message says what it is and who made it")
	var outgoing := Sharing.outgoing(data)
	check(outgoing.file == Sharing.file_for(data) and outgoing.message == message, "sharing offers both forms for a small course")
	var padded := {"pieces": [], "name": ""}
	var room := Sharing.MOST_BYTES - JSON.stringify(padded).to_utf8_buffer().size()
	padded.name = "é".repeat((room - 256) >> 1)
	outgoing = Sharing.outgoing(padded)
	check(outgoing.message == "" and outgoing.file != "", "the whole message must fit even when its file does")
	padded.name = ""
	padded.extra = "é".repeat((Sharing.MOST_BYTES - JSON.stringify({"pieces": [], "name": "", "extra": ""}).to_utf8_buffer().size()) >> 1)
	outgoing = Sharing.outgoing(padded)
	check(outgoing.message != "" and outgoing.file == "", "indentation can put just the file over the limit")
	padded.extra += "é"
	outgoing = Sharing.outgoing(padded)
	check(outgoing.message == "" and outgoing.file == "", "a short code cannot expand past the limit")
	var cut := message.find(Sharing.CODE_START) + Sharing.CODE_START.length() + 40
	var wrapped := "Try this one!\n" + message.substr(0, cut) + "\n" + message.substr(cut, 50) + " \n" + message.substr(cut + 50) + "\nsee you"
	check(same(Sharing.read(wrapped).get("data"), data), "a code's found in a chat message, even split over lines")
	check(same(Sharing.read(Sharing.file_for(data)).get("data"), data), "and the file's JSON works too")
	var refused := []
	for file in DirAccess.get_files_at("res://data/tracks"):
		if file.ends_with(".json"):
			var built_in := CourseDesign.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/tracks/" + file))).to_dict()
			if Sharing.read(Sharing.code_for(built_in)).has("why"):
				refused.append(file)
	check(refused.is_empty(), "every built-in course can be shared (%s)" % ", ".join(refused))
	check(Sharing.read("hello there").has("why"), "nonsense is turned away")
	check(Sharing.read(code.substr(0, code.length() / 2)).has("why"), "and so is half a code")
	var huge := data.duplicate(true)
	huge.pieces[0]["length"] = 100000
	check(Sharing.read(Sharing.code_for(huge)).has("why"), "and a course with a piece the editor couldn't make")
	var odd := data.duplicate(true)
	odd.pieces[0]["type"] = "teleporter"
	check(Sharing.read(Sharing.code_for(odd)).has("why"), "or a piece that doesn't exist")
	var game_course = JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of("lemon_lake")))
	check(Sharing.game_path_of(game_course) == Tracks.path_of("lemon_lake"), "one of the game's courses is known for what it is")
	check(Sharing._course_key({"a": 0, "b": [1, {"c": 2}]}) == Sharing._course_key({"b": [1.0, {"c": 2.0}], "a": 0.0}), "a course's key is the same for 0 and 0.0")
	check(Sharing.game_path_of(CourseDesign.from_dict(game_course).to_dict()) == Tracks.path_of("lemon_lake"), "and so is the game's course as the editor has it")
	var unbuildable: Array = Tracks.all().filter(func(id): return not Sharing.buildable(CourseDesign.from_dict(JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of(id))))))
	check(unbuildable.is_empty(), "every one of the game's courses passes the check a host's course gets online %s" % str(unbuildable))

	_splits()
	_ground(data)

	print("-- Road colour")
	check(not data.has("road_colour") and CourseDesign.from_dict(data).road_colour == "grey", "a course with no road colour is grey and saves no field")
	var painted := course.duplicate_design()
	painted.road_colour = "teal"
	var painted_data := painted.to_dict()
	check(painted_data.get("road_colour") == "teal", "a coloured course saves its road colour")
	check(Sharing.read(Sharing.code_for(painted_data)).get("data", {}).get("road_colour") == "teal", "the road colour survives a share code")
	check(Sharing.read(Sharing.file_for(painted_data)).get("data", {}).get("road_colour") == "teal", "and a shared file")
	check(TrackPath.from_dict(painted_data).road_colour == "teal", "and reaches the track")
	check(Sharing.read(Sharing.code_for(data)).get("data", {}).get("road_colour", "grey") == "grey", "an old code loads with grey")
	var plaid := painted_data.duplicate(true)
	plaid.road_colour = "plaid"
	check(Sharing.read(JSON.stringify(plaid)).get("data", {}).get("road_colour", "grey") == "grey", "an unknown road colour loads as grey")
	var painted_path := painted.save(CourseDesign.FOLDER + "/road_colour_" + tag + ".json")
	check(CourseDesign.load_file(painted_path).road_colour == "teal", "the course file keeps its road colour")
	DirAccess.remove_absolute(painted_path)

	print("-- Adding")
	var first := Sharing.add(back)
	made.append(first.path)
	check(first.path.begins_with(CourseDesign.FOLDER) and FileAccess.file_exists(first.path), "a course is added to yours (%s)" % first.said)
	var again := Sharing.add(Sharing.read(code))
	check(again.path == first.path and again.said.begins_with("You've already got"), "adding it again doesn't make a second one")
	var other := data.duplicate(true)
	other.theme = "orchard"
	var second := Sharing.add(Sharing.read(Sharing.code_for(other)))
	made.append(second.path)
	check(second.path != first.path and CourseDesign.load_file(second.path).name == course.name + " 2", "a different one with the same name gets a number (%s)" % CourseDesign.load_file(second.path).name)
	check(Sharing.add(Sharing.read(Sharing.code_for(game_course))).said.contains("one of the game's"), "one of the game's courses isn't added")

	print("-- Cups")
	var cup := CupDesign.new()
	cup.name = "Sharing test cup " + tag
	cup.made_by = "Tester " + tag
	cup.add(Tracks.path_of("lemon_lake"))
	cup.races.append({"from": "user://courses/somewhere_else.json", "course": other})
	var cup_code := Sharing.code_for(cup.to_dict())
	var cup_back := Sharing.read(cup_code)
	check(cup_back.get("kind") == Sharing.CUP, "a cup reads back as a cup (%d characters)" % cup_code.length())
	check(cup_back.data.races[0].from == Tracks.path_of("lemon_lake") and cup_back.data.races[1].from == "", "the game's course in it is raced from the game, and the other from the cup")
	var sneaky := cup.to_dict()
	sneaky.races[1].from = "res://data/tracks/../../project.godot"
	check(Sharing.read(Sharing.code_for(sneaky)).data.races[1].from == "", "a race can't say it's from somewhere it isn't")
	# The course in the cup is one of yours already, so only the cup is new.
	var kept := Sharing.add(cup_back)
	made.append(kept.path)
	check(kept.path.begins_with(CupDesign.FOLDER) and CupDesign.load_file(kept.path).races.size() == 2, "a cup is added to yours (%s)" % kept.said)
	check(CourseDesign.saved().filter(func(p): return CourseDesign.load_file(p).name.begins_with(course.name)).size() == 2, "and a course in it you've already got isn't added twice")
	var fresh := data.duplicate(true)
	fresh.name = "Sharing test cup course " + tag
	fresh.theme = "windmill"
	var cup_two := CupDesign.new()
	cup_two.name = "Sharing test cup two " + tag
	cup_two.add(Tracks.path_of("peach_pit"))
	cup_two.races.append({"from": "", "course": fresh})
	var added_two := Sharing.add(Sharing.read(Sharing.code_for(cup_two.to_dict())))
	made.append(added_two.path)
	var brought := CourseDesign.saved().filter(func(p): return CourseDesign.load_file(p).name == "Sharing test cup course " + tag)
	made.append_array(brought)
	check(brought.size() == 1, "a cup brings a course of its own with it, to race on its own")

	print("-- Online")
	var online := {"name": "Sharing test online", "made_by": "Host", "courses": [game_course, fresh]}
	var from_online := Sharing.read(JSON.stringify(Sharing.cup_from_online(online)))
	check(from_online.get("kind") == Sharing.CUP and from_online.data.races[0].from == Tracks.path_of("lemon_lake") and from_online.data.made_by == "Host", "a cup sent online can be kept, crediting whoever made it")

	_more_designs(data, game_course)
	_bad_inputs(data)
	_atomic_save(data)
	for path in made:
		if path != "" and not before.has(path):
			DirAccess.remove_absolute(path)
	print("All %d sharing checks passed." % checks if failures == 0 else "%d of %d sharing checks failed." % [failures, checks])
	get_tree().quit(1 if failures > 0 else 0)


## Courses with splits go through codes and files, and broken splits don't.
## A course with a ground map shares it, and a map that's too big, the
## wrong grid or bad data is turned away.
func _ground(data: Dictionary) -> void:
	print("-- Ground map")
	var map := GroundMap.blank(Vector2(-400.0, -400.0), 101, 101)
	for z in map.rows:
		for x in map.cols:
			map.heights[z * map.cols + x] = 12.0 * sin(x * 0.11) * cos(z * 0.07)
	var mapped := data.duplicate(true)
	mapped.hills = 10.0
	mapped.ground = map.to_dict()
	var code := Sharing.code_for(mapped)
	var back := Sharing.read(code)
	check(back.get("kind") == Sharing.COURSE and back.data.get("ground", {}).get("data") == mapped.ground.data and not back.data.has("hills"), "a ground map survives a share code and drops the hills (code %d characters)" % code.length())
	var limits := {
		"too many points": func(g): g["size"] = [257, 256],
		"a size that isn't what's in it": func(g): g["size"] = [100, 101],
		"another cell size": func(g): g.cell = 4.0,
		"another step": func(g): g.step = 0.1,
		"an origin out of reach": func(g): g.origin = [1e9, 0.0],
		"data that isn't base64": func(g): g.data = "not a map at all!",
		"data that isn't deflated": func(g): g.data = Marshalls.raw_to_base64("hello there".to_utf8_buffer()),
		"a size that isn't a whole number": func(g): g["size"] = [100.5, 101],
		"no data": func(g): g.erase("data"),
	}
	for what in limits:
		var bad := mapped.duplicate(true)
		limits[what].call(bad.ground)
		check(Sharing.read(Sharing.code_for(bad)).has("why"), "a ground map with %s is turned away" % what)
	# 4001 steps up is past GroundMap.HIGHEST: zigzag 8002 as a varint.
	var high := PackedByteArray([8002 & 0x7f | 0x80, 8002 >> 7])
	var too_high := mapped.duplicate(true)
	too_high.ground["size"] = [1, 1]
	too_high.ground.data = Marshalls.raw_to_base64(high.compress(FileAccess.COMPRESSION_DEFLATE))
	check(Sharing.read(Sharing.code_for(too_high)).has("why"), "and so is a point over %d m" % GroundMap.HIGHEST)
	var just := PackedByteArray([8000 & 0x7f | 0x80, 8000 >> 7])
	too_high.ground.data = Marshalls.raw_to_base64(just.compress(FileAccess.COMPRESSION_DEFLATE))
	check(not Sharing.read(Sharing.code_for(too_high)).has("why"), "but one at %d m is fine" % GroundMap.HIGHEST)
	var longer := PackedByteArray()
	longer.resize(101 * 101 * 3 + 1)
	longer.fill(0x80)
	var bomb := mapped.duplicate(true)
	bomb.ground.data = Marshalls.raw_to_base64(longer.compress(FileAccess.COMPRESSION_DEFLATE))
	check(Sharing.read(Sharing.code_for(bomb)).has("why"), "and data that unpacks bigger than the map could be")
	var biggest := GroundMap.blank(Vector2.ZERO, 256, 256)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in biggest.heights.size():
		biggest.heights[i] = rng.randi_range(-4000, 4000) * GroundMap.STEP
	var worst := mapped.duplicate(true)
	worst.ground = biggest.to_dict()
	var worst_code := Sharing.code_for(worst)
	check(worst_code.length() < Sharing.MOST_BYTES and Sharing.read(worst_code).get("kind") == Sharing.COURSE, "the biggest, roughest map still fits in a code (%d KB)" % (worst_code.length() / 1024))
	# With the most painted squares on it, none side by side, so each is a run.
	var types := PaintedAreas.TYPES.keys()
	var runs := []
	for k in PaintedAreas.MOST_SQUARES:
		runs.append([4000 - k / 40, 4000 - (k % 40) * 2, 1, types[k * 7 % types.size()]])
	worst.paint = {"cell": PaintedAreas.CELL, "runs": runs, "keep_water": true}
	worst_code = Sharing.code_for(worst)
	var file_size := Sharing.file_for(worst).length()
	var read := Sharing.read(worst_code)
	check(worst_code.length() < Sharing.MOST_BYTES and file_size < Sharing.MOST_BYTES and read.get("kind") == Sharing.COURSE and TrackPath.from_dict(read.data).paint.count() == PaintedAreas.MOST_SQUARES, "with the most paint on it too (%d KB as a code, %d KB as a file)" % [worst_code.length() / 1024, file_size / 1024])
	# Net play sends a race's course, or a cup's courses, as one message.
	var sent := var_to_bytes([worst]).size() * CupDesign.MOST
	print("     a cup of %d of those is %d KB sent, %d KB of it paint" % [CupDesign.MOST, sent / 1024, var_to_bytes(worst.paint).size() * CupDesign.MOST / 1024])
	check(sent < Sharing.MOST_BYTES, "a cup of the biggest courses fits in one message online")
	var painted: Dictionary = mapped.duplicate(true)
	painted.paint = worst.paint
	var cup_size := Sharing.file_for(painted).length() * CupDesign.MOST
	check(cup_size < Sharing.MOST_BYTES, "a cup of eight courses with the most paint fits in a file (%d KB)" % (cup_size / 1024))


func _splits() -> void:
	print("-- Splits")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/split_course.json"))
	data.name = "Sharing split " + tag
	var course := CourseDesign.from_dict(data).to_dict()
	var back := Sharing.read(Sharing.code_for(course))
	check(back.get("kind") == Sharing.COURSE and same(back.data, course) and same(back.data.pieces[1], {"type": "split", "length": 2}), "a course with a split goes through a code")
	check(same(Sharing.read(Sharing.file_for(course)).get("data"), course), "and through a file")
	var adjustable := course.duplicate(true)
	adjustable.pieces[1] = {"type": "adjustable_split", "metres": 64.0, "island": 14.5}
	back = Sharing.read(Sharing.code_for(adjustable))
	check(back.get("kind") == Sharing.COURSE and same(back.data, adjustable), "and so does one with an adjustable split")
	var island := course.duplicate(true)
	island.pieces[1] = {"type": "split", "length": 3, "island": 8.0}
	check(same(Sharing.read(Sharing.code_for(island)).get("data"), island), "a split's own island width comes through")
	var more_ok := true
	for spec in [{"type": "split_bend", "turn": "left", "size": 3}, {"type": "split_bend", "turn": "right", "size": 4, "surface": "dirt"}, {"type": "rough_split", "side": "right"}, {"type": "jump_split", "side": "left", "edges": "open"}, {"type": "jump_split", "side": "both"}]:
		var other := course.duplicate(true)
		other.pieces[1] = spec
		more_ok = more_ok and same(Sharing.read(Sharing.code_for(other)).get("data"), other)
	check(more_ok, "split bends, rough splits and jump splits come through")
	var bad := {
		"a split bend too small": {"type": "split_bend", "turn": "left", "size": 2},
		"a jump split to the middle": {"type": "jump_split", "side": "middle"},
		"a rough split on both": {"type": "rough_split", "side": "both"},
		"a jump split with a length": {"type": "jump_split", "side": "left", "length": 2},
		"an island too narrow": {"type": "split", "length": 2, "island": 6.0},
		"an island too wide": {"type": "adjustable_split", "metres": 256.0, "island": 80.0},
		"an island too wide for its length": {"type": "adjustable_split", "metres": 64.0, "island": 40.0},
		"a split too short": {"type": "split", "length": 1},
		"an adjustable split too short": {"type": "adjustable_split", "metres": 32.0, "island": 12.0},
		"an adjustable split too long": {"type": "adjustable_split", "metres": 300.0, "island": 12.0},
		"an adjustable split with no island": {"type": "adjustable_split", "metres": 64.0},
		"an island that isn't a number": {"type": "split", "length": 2, "island": "wide"},
		"a split with something it can't have": {"type": "split", "length": 2, "rise": 1},
	}
	for what in bad:
		var broken := course.duplicate(true)
		broken.pieces[1] = bad[what]
		check(Sharing.read(Sharing.code_for(broken)).has("why"), "a course with %s is turned away" % what)


func _keep(found: Dictionary) -> Dictionary:
	var result := Sharing.add(found)
	if result.get("path", "") != "":
		made.append(result.path)
	return result


func _library() -> Array[String]:
	var paths: Array[String] = []
	for kind in Sharing.KINDS:
		paths.append_array(Sharing.saved_paths(kind))
	return paths


func _more_designs(course: Dictionary, stock: Dictionary) -> void:
	print("-- Racers and karts")
	var driver := CharacterDesign.from_dict({}).to_dict()
	driver.name = "Sharing racer " + tag
	driver.head.color = "#%06x" % (hash(tag) & 0xffffff)
	for slot in CharacterDesign.SLOTS:
		driver[slot].style = CharacterDesign.styles(slot).back()
	var driver_file := Sharing.file_for(driver)
	var wrapped = JSON.parse_string(driver_file)
	check(wrapped.format == Sharing.FORMAT and wrapped.version == Sharing.VERSION and wrapped.kind == Sharing.DRIVER, "racer files have a version and explicit kind")
	check(same(Sharing.read(driver_file).get("data"), driver), "all nine racer styles and colours survive file sharing")
	check(same(Sharing.read(Sharing.code_for(driver)).get("data"), driver), "racers survive a share code")
	check(same(Sharing.read(JSON.stringify(driver)).get("data"), driver), "raw saved racer JSON is accepted")
	check(Sharing.message_for(driver).contains("racer") and Sharing.file_name_for(driver).ends_with(".json"), "racer messages and file names say what they share")
	var explicit := Sharing.envelope_for(Sharing.DRIVER, driver)
	check(Sharing.kind_of(explicit) == Sharing.DRIVER and Sharing.data_of(explicit).name == driver.name and same(Sharing.read(Sharing.code_for(explicit)).get("data"), driver), "explicit envelopes use the same dictionary sharing API")
	_later_driver(driver)
	var saved := _keep(Sharing.read(driver_file))
	check(saved.path.begins_with(CharacterDesign.SAVE_DIR) and FileAccess.file_exists(saved.path), "racers go into the driver library")
	var renamed := driver.duplicate(true)
	renamed.name += " renamed"
	check(Sharing.add(Sharing.read(JSON.stringify(renamed))).path == saved.path, "a racer under another name is kept once")
	var changed := driver.duplicate(true)
	changed.head.color = "#010203" if driver.head.color != "#010203" else "#040506"
	var second := _keep(Sharing.read(JSON.stringify(changed)))
	check(second.path != saved.path and CharacterDesign.load_file(saved.path).to_dict().head.color == driver.head.color, "different racers with the same name keep both files")
	for alias in CharacterDesign.HAIR_THAT_WAS_HEADGEAR:
		var old := driver.duplicate(true)
		old.erase("hair")
		old.headgear = {"style": alias, "color": "#aabbcc"}
		var retired := Sharing.read(JSON.stringify(old))
		check(retired.get("kind") == Sharing.DRIVER and retired.data.hair.style == CharacterDesign.HAIR_THAT_WAS_HEADGEAR[alias] and retired.data.hair.color == "#aabbcc", "retired headgear %s migrates to hair" % alias)

	var kart := {"name": "Sharing kart " + tag, "about": "Draft " + tag, "parts": []}
	for path in DirAccess.get_files_at("res://data/karts/stock"):
		if path.ends_with(".json"):
			var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/karts/stock/" + path))
			if raw is Dictionary and not raw.get("parts", []).is_empty():
				kart.parts = KartDesign.from_dict(raw).to_dict().parts
				break
	check(not kart.parts.is_empty(), "the kart fixture comes from the part catalogue")
	kart.parts[0].color = "#a1b2c3"
	for part in kart.parts:
		if KartDesign.is_wheel(part.id):
			part.suspension = "hard"
	var stock_failures: Array[String] = []
	for path in DirAccess.get_files_at("res://data/karts/stock"):
		if path.ends_with(".json") and Sharing.read(FileAccess.get_file_as_string("res://data/karts/stock/" + path)).has("why"):
			stock_failures.append(path)
	check(stock_failures.is_empty(), "every stock kart passes import validation %s" % str(stock_failures))
	var kart_file := Sharing.file_for(kart)
	check(JSON.parse_string(kart_file).kind == Sharing.KART, "kart files have an explicit kind")
	check(same(Sharing.read(kart_file).get("data"), kart), "kart parts, turns, paint, suspension and description survive sharing")
	check(same(Sharing.read(Sharing.code_for(kart)).get("data"), kart) and same(Sharing.read(JSON.stringify(kart)).get("data"), kart), "kart codes and raw saved JSON work")
	check(Sharing.message_for(kart).contains("kart") and Sharing.file_name_for(kart).ends_with(".json"), "kart messages and file names work")
	var kept := _keep(Sharing.read(kart_file))
	check(kept.path.begins_with(KartDesign.SAVE_DIR) and FileAccess.file_exists(kept.path), "karts go into the kart library")
	var renamed_kart := kart.duplicate(true)
	renamed_kart.name += " another name"
	check(Sharing.add(Sharing.read(JSON.stringify(renamed_kart))).path == kept.path, "a kart under another name is kept once")
	var legacy := {"name": "Legacy kart " + tag, "parts": [{"id": kart.parts[0].id, "at": [2, 3, 4], "rot": 3, "color": "#abcdef"}]}
	var legacy_back := Sharing.read(JSON.stringify(legacy))
	check(legacy_back.get("kind") == Sharing.KART and same(legacy_back.data, KartDesign.from_dict(legacy).to_dict()), "old at/rot kart saves keep placement and paint")
	var empty := {"name": "Unfinished " + tag, "about": "Empty " + tag, "parts": []}
	var draft := _keep(Sharing.read(Sharing.code_for(empty)))
	check(draft.path != "" and KartDesign.load_file(draft.path).parts.is_empty(), "an unfinished empty kart can be shared and kept")
	var one := _keep(legacy_back)
	check(one.path != "" and KartDesign.load_file(one.path).parts.size() == 1, "a disconnected or undriveable draft is allowed")
	var collide := empty.duplicate(true)
	collide.name = "Sharing / collision " + tag
	collide.about = "First " + tag
	var collision_a := _keep(Sharing.read(JSON.stringify(collide)))
	collide.name = "Sharing ? collision " + tag
	collide.about = "Second " + tag
	var collision_b := _keep(Sharing.read(JSON.stringify(collide)))
	check(collision_a.path != collision_b.path and KartDesign.load_file(collision_a.path).about == "First " + tag, "names that sanitise to one kart filename never overwrite")
	var hostile_name := empty.duplicate(true)
	hostile_name.name = "../../Sharing escape " + tag
	hostile_name.about = "Path " + tag
	var safe := _keep(Sharing.read(JSON.stringify(hostile_name)))
	check(safe.path.begins_with(KartDesign.SAVE_DIR + "/") and not safe.path.trim_prefix(KartDesign.SAVE_DIR + "/").contains("/"), "a name cannot escape its library folder")

	print("-- Cup snapshots")
	var custom := course.duplicate(true)
	custom.name = "Sharing repeated course " + tag
	custom.made_by = "Snapshot " + tag
	custom.laps = 7
	custom.weather = "rain"
	custom.time = "night"
	custom.fixed_time = true
	# Peach Pit has a ground map, so no hills.
	custom.erase("hills")
	var cup := {"name": "Sharing mixed cup " + tag, "made_by": "Cup " + tag, "races": [
		{"from": Tracks.path_of("lemon_lake"), "course": stock},
		{"from": "/home/sender/private/track.json", "course": custom},
		{"from": "user://courses/private.json", "course": custom},
		{"from": Tracks.path_of("lemon_lake"), "course": custom}]}
	var cup_file := Sharing.file_for(cup)
	var cup_code := Sharing.code_for(cup)
	check(not cup_file.contains("/home/sender") and not cup_file.contains("user://"), "cup files strip sender library and absolute paths")
	var cup_back := Sharing.read(cup_code)
	check(cup_back.get("kind") == Sharing.CUP and cup_back.data.races.size() == 4, "mixed stock and custom cups retain repeated races")
	check(cup_back.data.races[0].from == Tracks.path_of("lemon_lake") and cup_back.data.races[3].from == "" and same(cup_back.data.races[3].course, custom), "a forged stock path uses its actual inline snapshot")
	check(cup_back.data.races[1].course.laps == 7 and cup_back.data.races[1].course.weather == "rain" and cup_back.data.races[1].course.time == "night" and cup_back.data.races[1].course.fixed_time, "cup snapshots retain laps, weather and time")
	var legacy_code := Sharing.CODE_START + Marshalls.raw_to_base64(JSON.stringify(cup).to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE)) + "."
	check(same(Sharing.read(legacy_code).get("data"), cup_back.data), "old unwrapped cup codes with sender paths import safely")
	var old_cup := Sharing.read(JSON.stringify(cup))
	check(same(old_cup.data, cup_back.data), "old cup files with sender paths import safely")
	var kept_cup := _keep(cup_back)
	var brought: Array[String] = CourseDesign.saved().filter(func(p): return not before.has(p) and CourseDesign.load_file(p).name.begins_with(custom.name))
	made.append_array(brought)
	check(kept_cup.path != "" and brought.size() == 1 and same(CupDesign.load_file(kept_cup.path).races, cup_back.data.races), "a whole cup is kept in order and repeated dependencies are saved once")
	var renamed_cup := cup.duplicate(true)
	renamed_cup.name += " renamed"
	for race in renamed_cup.races:
		race.from = "user://other/sender.json"
	check(Sharing.add(Sharing.read(JSON.stringify(renamed_cup))).path == kept_cup.path, "cup duplicates ignore display names and sender paths")


## A driver from a later version, with pieces and colours this one doesn't know.
func _later_driver(driver: Dictionary) -> void:
	var later := driver.duplicate(true)
	for slot in CharacterDesign.SLOTS:
		later[slot] = {"style": "future_" + slot, "color": "later:" + slot}
	later.head["face"] = {"eyes": "future_eyes", "brows": "future_brows", "mouth": "future_mouth", "extras": ["future_extra"]}
	var defaults := CharacterDesign.from_dict({}).to_dict()
	for form in [Sharing.file_for(later), Sharing.code_for(later), JSON.stringify(later)]:
		var got: Dictionary = Sharing.read(form).get("data", {})
		var ok := not got.is_empty()
		for slot in CharacterDesign.SLOTS:
			ok = ok and got.get(slot, {}).get("style") == defaults[slot].style and CharacterDesign.piece(slot, got[slot].style) != {}
		check(ok, "a racer with pieces and colours from a later version loads with defaults")
		check(same(Sharing.read(Sharing.code_for(got)).get("data"), got), "that racer round trips")
	check(CharacterDesign.well_formed(later), "the lobby accepts a racer with unknown pieces")
	check(CharacterDesign.from_dict(later).to_dict().hair.style == defaults.hair.style, "the lobby swaps unknown pieces for defaults")
	check(same(CharacterDesign.from_dict(driver).to_dict(), driver), "a normal racer is unchanged")


func _bad_inputs(course: Dictionary) -> void:
	print("-- Invalid input")
	var paths := _library()
	var driver := CharacterDesign.from_dict({}).to_dict()
	var invalid: Array = [
		Sharing.envelope_for("spaceship", driver),
		{"format": Sharing.FORMAT, "version": 2, "kind": Sharing.DRIVER, "data": driver},
		{"format": "Other", "version": 1, "kind": Sharing.COURSE, "data": course, "pieces": course.pieces},
		Sharing.envelope_for(Sharing.DRIVER, {}),
		{"name": "Ambiguous", "parts": [], "pieces": course.pieces},
		{"name": [], "parts": []},
		{"name": "Long", "about": "a".repeat(Sharing.MOST_ABOUT + 1), "parts": []},
	]
	var wrong := driver.duplicate(true)
	wrong.torso = []
	invalid.append(wrong)
	wrong = driver.duplicate(true)
	wrong.hair = {"style": 5, "color": "#123456"}
	invalid.append(wrong)
	wrong = driver.duplicate(true)
	wrong.head.color = []
	invalid.append(wrong)
	var id := ""
	for path in DirAccess.get_files_at("res://data/karts/stock"):
		if path.ends_with(".json"):
			var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/karts/stock/" + path))
			if raw is Dictionary and not raw.get("parts", []).is_empty():
				id = raw.parts[0].id
				break
	for bad_part in [
		{"id": "res://project.godot", "pos": [0, 0, 0]},
		{"id": id, "pos": [0, 0]}, {"id": id, "pos": [0, 0, 0, 0]},
		{"id": id, "pos": ["0", 0, 0]}, {"id": id, "pos": [1000000, 0, 0]},
		{"id": id, "pos": [-401, 0, 0]}, {"id": id, "pos": [0, 0, 0], "turn": 24},
		{"id": id, "pos": [0, 0, 0], "turn": 0.5}, {"id": id, "at": [0, 0, 0], "rot": -1},
		{"id": id, "at": [0, 0.5, 0]}, {"id": id, "at": []},
		{"id": id, "pos": [0, 0, 0], "color": []},
		{"id": id, "pos": [0, 0, 0], "suspension": "extreme"}, [],
	]:
		invalid.append({"name": "Bad kart", "parts": [bad_part]})
	for key in ["pieces", "landmarks", "start"]:
		var bad_course := course.duplicate(true)
		bad_course[key] = {}
		invalid.append(bad_course)
	for key in ["length", "size", "rise"]:
		var bad_course := course.duplicate(true)
		bad_course.pieces[0][key] = []
		invalid.append(bad_course)
	var bad_grid := course.duplicate(true)
	bad_grid.grid = 0
	invalid.append(bad_grid)
	var bad_cup := {"name": "Bad cup", "races": [{"course": course}, {"course": {"pieces": []}}]}
	invalid.append(bad_cup)
	for i in invalid.size():
		var back := Sharing.read(JSON.stringify(invalid[i]))
		check(back.has("why"), "invalid shape %d returns a clear error" % i)
	check(Sharing.read(" ".repeat(Sharing.MOST_BYTES + 1)).has("why"), "oversized raw input is rejected")
	check(Sharing.read(Sharing.CODE_START + "A".repeat(Sharing.MOST_BYTES) + ".").has("why"), "oversized encoded input is rejected")
	var too_many_parts := {"name": "Too many parts", "parts": []}
	for i in Sharing.MOST_PARTS + 1:
		too_many_parts.parts.append({"id": id, "pos": [0, 0, 0]})
	check(Sharing.read(JSON.stringify(too_many_parts)).has("why"), "oversized kart models are rejected before opening the editor")
	check(Sharing.add({"kind": Sharing.KART, "data": too_many_parts}).has("why"), "oversized kart models cannot be saved by bypassing read")
	var crowded := {"name": "Overlapping connections", "parts": []}
	for i in 28:
		crowded.parts.append({"id": "p_plate_6x12", "pos": [0, 0, 0]})
	check(Sharing.read(JSON.stringify(crowded)).has("why"), "small files cannot request excessive connector comparisons")
	var rounded_crowd := {"name": "Rounded connections", "parts": []}
	for x in [0.499, 0.501]:
		for y in [0.499, 0.501]:
			for z in [0.499, 0.501]:
				for i in 28:
					rounded_crowd.parts.append({"id": "p_plate_2x4", "pos": [x, y, z]})
	check(Sharing.read(JSON.stringify(rounded_crowd)).has("why"), "connection budgets use the positions that will be saved and loaded")
	var bomb := Sharing.CODE_START + Marshalls.raw_to_base64(" ".repeat(Sharing.MOST_BYTES + 1).to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE)) + "."
	var printed_errors := Engine.print_error_messages
	Engine.print_error_messages = false
	var too_large := Sharing.read(bomb)
	var infinite := Sharing.read('{"name":"Infinite","parts":[{"id":"%s","pos":[1e999,0,0]}]}' % id)
	Engine.print_error_messages = printed_errors
	check(too_large.has("why"), "decompressed data cannot exceed the size limit")
	check(infinite.has("why"), "non-finite JSON coordinates are rejected")
	var bad_add := Sharing.add({"kind": Sharing.KART, "data": {"parts": [{"id": id, "pos": []}]}})
	check(bad_add.has("why") and bad_add.path == "", "add revalidates data and reports a save failure without writing")
	check(Sharing.add({"why": "bad input"}).has("why"), "add accepts a failed read without an exception")
	check(_library() == paths, "invalid input leaves every library unchanged")


func _atomic_save(course: Dictionary) -> void:
	print("-- Save rollback")
	var base := CourseDesign.FOLDER + "/sharing_atomic_" + tag
	var dependency := base + "_dependency.json"
	var blocker := base + "_blocker"
	var file := FileAccess.open(blocker, FileAccess.WRITE)
	file.store_string("Keep this fixture unchanged")
	file.close()
	var plan: Array[Dictionary] = [{"path": dependency, "data": course}, {"path": blocker + "/cup.json", "data": {"name": "Cup"}}]
	check(not Sharing._write_plan(plan) and not FileAccess.file_exists(dependency), "a later save failure removes earlier new dependencies")
	check(FileAccess.get_file_as_string(blocker) == "Keep this fixture unchanged", "save rollback leaves pre-existing files untouched")
	plan = [{"path": blocker, "data": course}]
	check(not Sharing._write_plan(plan) and FileAccess.get_file_as_string(blocker) == "Keep this fixture unchanged", "a planned write refuses an existing file")
	DirAccess.remove_absolute(blocker)
