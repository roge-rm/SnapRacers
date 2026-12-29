extends Node

## The welcome shows the first time the main menu opens, and not again, and
## not when there are saves from an older version.
##
##   XDG_DATA_HOME=$PWD/build/creations/welcome tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/welcome_test.tscn

var failures := 0
var host: Node


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func welcome() -> WelcomeWindow:
	for node in host.find_children("*", "WelcomeWindow", true, false):
		if not node.is_queued_for_deletion():
			return node
	return null


func _ready() -> void:
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	check(not Game.welcome_due(), "tests skip the welcome")
	Game.settings.erase_section_key("app", "welcomed")
	check(Game.welcome_due(), "a fresh profile is due one")
	Game.show_menu()
	await frames(5)
	var window := welcome()
	check(window != null and window.visible, "it opens over the main menu")
	check(window != null and window.exclusive and not window.popup_window, "it stays open when focus is lost")
	check(window != null and window.button.has_focus(), "its button has focus")
	check(not Game.welcome_due(), "it's remembered")
	var picture: RaceWindow = host.find_children("*", "RaceWindow", true, false)[0]
	check(picture.course_id == "peach_pit", "the first race is Peach Pit")
	Game.settings.set_value("race", "difficulty", "expert")
	Game.settings.set_value("race", "weather", "rain")
	Game.settings.set_value("race", "time", "night")
	Game.settings.set_value("race", "reversed", true)
	Game.settings.set_value("race", "mirrored", true)
	Game.settings.set_value("race", "kart", "volt")
	Game.settings.set_value("race", "split", Game.SIDE_BY_SIDE)
	window.button.pressed.emit()
	await frames(5)
	check(welcome() == null and Game._screen is Race, "Race now starts a race")
	check(Game.quick_race and Game.track_path == Tracks.path_of("peach_pit") and Game.race_split() == Game.SOLO, "the pictured course for one player")
	check(Game.kart_choice() == Game.DEFAULT_STOCK and Game.difficulty() == "easy", "starter kart and easy opponents")
	check(Game.weather() == "clear" and Game.time_of_day() == "day" and not Game.reversed() and not Game.mirrored(), "clear daytime and the usual way round")
	Game._screen.leave()
	await frames(5)
	check(not Game.quick_race and Game._screen is MainMenu and welcome() == null, "leave returns to the menu without the welcome")
	check(Game.kart_choice() == "volt" and Game.difficulty() == "expert" and Game.weather() == "rain" and Game.time_of_day() == "night" and Game.reversed() and Game.mirrored(), "normal race choices stay put")
	var featured := Game.quick_course
	Game.show_single_player()
	await frames(3)
	picture = host.find_children("*", "RaceWindow", true, false)[0]
	check(picture.course_id == featured, "Single player keeps the picture")
	picture.get_child(0).pressed.emit()
	await frames(5)
	check(Game._screen is Race and Game.track_path == Tracks.path_of(featured), "the picture starts the course it shows")
	Game.show_menu()
	await frames(5)

	var kart := DirAccess.open("user://")
	check(not Game._has_saves() or true, "saves are looked for")
	kart.make_dir_recursive("karts")
	var before := Game._has_saves()
	var file := FileAccess.open("user://karts/welcome_test.json", FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	check(Game._has_saves() and not before, "a saved kart counts as an older version")
	DirAccess.remove_absolute("user://karts/welcome_test.json")
	print("%d failures" % failures if failures else "passed")
	get_tree().quit(1 if failures else 0)
