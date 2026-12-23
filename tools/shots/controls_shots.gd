extends Node

## Pictures of the screens with controls on them: Settings > Controls from top
## to bottom, the other tabs with options, About, the cup builder, the driver
## and kart pickers, the race with automatic GO and its menu, into FOLDER in a
## window WIDTH x HEIGHT. SNAPRACERS_CUTOUT tries a camera hole, drawn in
## black. Run it with its own XDG_DATA_HOME:
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --windowed --path . res://tools/shots/controls_shots.tscn -- FOLDER WIDTH HEIGHT

var _folder := "res://build/shots"
var _end := ""


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_folder = args[0]
	var size := Vector2i(int(args[1]), int(args[2])) if args.size() > 2 else Vector2i(1280, 720)
	_end = "-%dx%d%s" % [size.x, size.y, "-hole" if OS.get_environment("SNAPRACERS_CUTOUT") != "" else ""]
	DirAccess.make_dir_recursive_absolute(_folder)
	get_window().mode = Window.MODE_WINDOWED
	await frames(5)
	get_window().size = size
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	await frames(10)
	Game.set_auto_go(0, true)
	Game.show_settings()
	Game._screen._show_tab(1)
	await _shoot("settings_controls_1")
	for page in [2, 3]:
		_scroll(560 * (page - 1))
		await _shoot("settings_controls_%d" % page)
	Game._screen._show_tab(3)
	await _shoot("settings_display")
	Game.show_about()
	await _shoot("about")
	Game.show_cup_builder()
	await _shoot("cup_builder")
	_scroll(5000)
	await _shoot("cup_builder_end")
	Game._swap(DriverPicker.new(func(_k): pass, Game.show_menu))
	await _shoot("driver_picker")
	for setup in [[true, 0], [true, 1], [false, 2]]:
		Game._swap(KartPicker.new(Game.show_menu, Game.show_menu, setup[0], setup[1]))
		await _shoot("kart_picker_p%d" % setup[1])
	_scroll(5000)
	await _shoot("kart_picker_end")
	Game.set_auto_go(1, false)
	for split in [Game.SOLO, Game.SIDE_BY_SIDE]:
		Game.settings.set_value("race", "split", split)
		Game.racing_alone = split == Game.SOLO
		var before := Game._screen
		Game.start_race(Game.TRACKS + "/peach_pit.json")
		while not Game._screen is Race or Game._screen == before:
			await frames(1)
		var race: Race = Game._screen
		while not race.started:
			await frames(5)
		for racer in race.humans:
			racer.kart.held = ["triple_turbo", "shield"]
			racer.kart.held_uses = [3, 1]
			racer.hud.touch.visible = true
		await frames(60)
		await _shoot("race_auto_go_" + split if split != "" else "race_auto_go_solo", 0.0)
		race.open_menu(race.humans[0])
		await _shoot("race_menu_" + split if split != "" else "race_menu_solo", 0.2)
		race.close_menu(race.humans[0])
	Game.settings.set_value("race", "split", Game.SOLO)
	get_tree().quit()


func _scroll(to: int) -> void:
	for scroll: ScrollContainer in Game._screen.find_children("*", "ScrollContainer", true, false):
		if scroll.is_visible_in_tree():
			scroll.scroll_vertical = to
			return


func _shoot(which: String, wait := 1.0) -> void:
	await get_tree().create_timer(wait).timeout
	for i in 3:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	for hole in SafeArea.pretend:
		picture.fill_rect(Rect2i(hole), Color.BLACK)
	picture.save_png("%s/%s%s.png" % [_folder, which, _end])
	print("saved ", which)
