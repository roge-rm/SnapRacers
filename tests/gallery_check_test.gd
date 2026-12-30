extends SceneTree

## The gallery bot's checker. A good file of each kind passes and comes out
## clean, a code inside other text is found, a cup says how many courses it
## has, and junk, a file that's too big or a course with something wrong in
## it are turned away with nothing written.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . -s tests/gallery_check_test.gd

const FOLDER := "user://gallery_check_test"

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var course := CourseDesign.from_dict(JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of("peach_pit"))))
	course.name = "Gallery course"
	course.about = "A fast one."
	var course_dict := course.to_dict()
	var cup := CupDesign.new()
	cup.name = "Gallery cup"
	cup.add(Tracks.path_of("lemon_lake"))
	cup.races.append({"from": "", "course": course_dict})
	var driver := CharacterDesign.from_dict({}).to_dict()
	driver.name = "Gallery racer"
	var kart := {"name": "Gallery kart", "about": "Quick.", "parts": []}
	for path in DirAccess.get_files_at("res://data/karts/stock"):
		if path.ends_with(".json"):
			var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/karts/stock/" + path))
			if raw is Dictionary and raw.has("parts"):
				kart.parts = KartDesign.from_dict(raw).to_dict().parts
				break

	print("-- Good files")
	var cases := [
		[Sharing.COURSE, course_dict, "Gallery course"],
		[Sharing.CUP, cup.to_dict(), "Gallery cup"],
		[Sharing.DRIVER, driver, "Gallery racer"],
		[Sharing.KART, kart, "Gallery kart"],
	]
	for item in cases:
		var kind: String = item[0]
		var text := Sharing.file_for(item[1])
		var result := _run(text, kind)
		check(result.ok and result.kind == kind and result.name == item[2], "a %s passes" % kind)
		check(result.get("game", "") == GalleryCheck.game_version() and result.game != "", "the %s check says the game's version (%s)" % [kind, result.get("game")])
		var clean := FileAccess.get_file_as_string(FOLDER + "/out_" + kind)
		check(result.signature == Sharing._signature_of(kind, Sharing.read(clean, true).data), "the %s signature matches the clean file" % kind)
		check(Sharing.read(clean).get("kind") == kind, "the clean %s file reads back" % kind)
	check(_run(Sharing.file_for(course_dict), "about").about == "A fast one.", "a course's about is reported")

	print("-- Cup with its courses")
	var cup_result := _run(Sharing.file_for(cup.to_dict()), "cup2")
	check(cup_result.get("courses") == 2, "a cup counts its courses (%s)" % str(cup_result.get("courses")))
	check(not _run(Sharing.file_for(course_dict), "c3").has("courses"), "a course has no course count")

	print("-- A code inside other text")
	var message := "Look at my course!\n" + Sharing.code_for(course_dict) + "\nthanks"
	var coded := _run(message, "code")
	check(coded.ok and coded.kind == Sharing.COURSE and coded.name == "Gallery course", "the code is found in the text")

	print("-- Turned away")
	for bad in [["junk", "hello there, not a design"], ["empty", ""], ["json", "{\"a\": 1}"], ["too_big", "{\"x\": \"" + "a".repeat(Sharing.MOST_BYTES) + "\"}"]]:
		var result := _run(bad[1], bad[0])
		check(not result.ok and str(result.get("why", "")) != "" and result.game == GalleryCheck.game_version(), "%s is turned away (%s)" % [bad[0], result.get("why")])
		check(not FileAccess.file_exists(FOLDER + "/out_" + bad[0]), "nothing is written for %s" % bad[0])
	var broken := course_dict.duplicate(true)
	broken.pieces = []
	broken.erase("start")
	var result := _run(JSON.stringify(broken), "broken")
	check(not result.ok and not FileAccess.file_exists(FOLDER + "/out_broken"), "a course that fails validation is turned away")
	result = GalleryCheck.check(FOLDER + "/missing", FOLDER + "/out_missing")
	check(not result.ok and not FileAccess.file_exists(FOLDER + "/out_missing"), "a missing file is turned away")

	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + "/" + file)
	DirAccess.remove_absolute(FOLDER)
	print("%s" % ("passed" if failures == 0 else "%d failed" % failures))
	quit(1 if failures > 0 else 0)


## Checks `text` as a file and returns what the checker says.
func _run(text: String, tag: String) -> Dictionary:
	var file := FileAccess.open(FOLDER + "/in_" + tag, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return GalleryCheck.check(FOLDER + "/in_" + tag, FOLDER + "/out_" + tag)
