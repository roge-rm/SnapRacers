extends Node

## Starts the game the way it really starts, splash and all, and walks
## through the menus.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/menu_test.tscn

var failures := 0
var host: Node


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func screen() -> Node:
	for i in range(host.get_child_count() - 1, -1, -1):
		var child := host.get_child(i)
		if not child.is_queued_for_deletion():
			return child
	return null


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	host = Node.new()
	add_child(host)
	var saved_name = Game.settings.get_value("player", "name", "")
	var saved_split = Game.settings.get_value("race", "split", Game.SOLO)
	var saved_second = Game.settings.get_value("race", "player_two", "brickley")
	var saved_drivers := [Game.settings.get_value("race", "driver", ""), Game.settings.get_value("race", "player_two_driver", "")]
	Game.settings.set_value("app", "welcomed", true)
	Game.start(host)
	check(screen() is SplashScreen, "the game opens on the splash")
	await frames(3)
	var splash := screen() as SplashScreen
	check(splash._scene is Garage, "the garage opens behind the splash")
	var garage_progress := splash._bar.value
	var driver_progress := 0.0
	var saw_race := false
	var waited := 0
	var give_up := Time.get_ticks_msec() + 90000
	while not (screen() is MainMenu) and (waited < 600 or Time.get_ticks_msec() < give_up):
		if screen() is SplashScreen:
			saw_race = saw_race or splash._scene is Race
			if splash._scene is DriverBuilder:
				driver_progress = splash._bar.value
		await frames(1)
		waited += 1
		# Some of the warm-up is worked out on other threads in real time.
		OS.delay_msec(5)
	check(not saw_race and garage_progress > 0 and driver_progress > garage_progress, "the splash prepares the editors without building a race")
	check(screen() is MainMenu, "then it moves on to the menu (%d frames)" % waited)

	var buttons := screen().find_children("*", "Button", true, false)
	var labels := buttons.map(func(b): return b.text.get_slice("\n", 0) if b.text != "" else b.accessibility_name)
	check(labels == ["Single player", "Multiplayer", "Editors", "Creations", "Settings", "About", "Quit", "Race now"], "the menu has its buttons %s" % [labels])
	# The garage, the driver screen and the track editor are all under Editors.
	buttons.filter(func(b): return b.text.begins_with("Editors"))[0].pressed.emit()
	await frames(2)
	check(screen() is EditorsMenu, "Editors opens its own menu")
	labels = screen().find_children("*", "Button", true, false).map(func(b): return b.text.get_slice("\n", 0) if b.text != "" else b.accessibility_name)
	check(labels == ["Garage", "Driver", "Track editor", "Back"], "with the editors in it %s" % [labels])
	Game._go_back()
	await frames(2)
	check(screen() is MainMenu, "and back goes to the menu")

	Game.show_settings()
	await frames(2)
	check(screen() is SettingsScreen, "settings opens")
	# One slider each for Music, Effects and the groups under Effects.
	var volume_sliders := screen().find_children("*", "HSlider", true, false).filter(func(x): return x.max_value == 1.0 and x.step == 0.1)
	check(volume_sliders.size() == 2 + Sounds.SUB_BUSES.size(), "the sound page has a slider for each group (%d)" % volume_sliders.size())
	var group := 2
	for bus in Sounds.SUB_BUSES:
		var saved_volume := Game.volume(bus)
		var slider: HSlider = volume_sliders[group]
		slider.value = 0.4
		var index := AudioServer.get_bus_index(bus)
		check(is_equal_approx(Game.volume(bus), 0.4) and index != -1 and AudioServer.get_bus_send(index) == Sounds.EFFECTS_BUS, "the %s slider sets and saves its bus under Effects" % bus)
		slider.value = saved_volume
		group += 1
	var back := screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Back" and not b is ScrollButton)
	check(back.size() == 1, "settings has one Back button (%d)" % back.size())
	# Steering with buttons instead of the stick, picked in Settings.
	var saved_steering := Game.steering(0)
	var buttons_pill := screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Buttons")
	check(buttons_pill.size() == 2, "settings has a steering choice for each player")
	buttons_pill[0].pressed.emit()
	check(Game.steering(0) == "buttons", "picking Buttons for player 1 keeps it")
	await _controls_page()
	var touch := TouchControls.new()
	touch.steering = Game.steering(0)
	add_child(touch)
	touch.size = Vector2(2340, 1080)
	var spots := touch._buttons()
	check(spots.has("left") and spots.has("right"), "then there are left and right buttons")
	touch._input(_touch(0, spots.left[0], true))
	check(touch.steer == -1.0, "holding left steers all the way left")
	touch._input(_drag(0, spots.right[0]))
	check(touch.steer == 1.0, "sliding across to right steers all the way right")
	touch._input(_touch(0, spots.right[0], false))
	check(touch.steer == 0.0, "and letting go straightens up")
	# GO and brake halfway up the right side, with the brake right under GO,
	# and a slide from GO onto a gadget uses it without letting go of GO.
	touch.gadget_names = ["Turbo", ""]
	spots = touch._buttons()
	check(spots.gas[0].y < touch.size.y * 0.7 and spots.gas[0].y > touch.size.y * 0.5, "GO sits two fifths of the way up (%d of %d)" % [spots.gas[0].y, touch.size.y])
	check(is_equal_approx(spots.brake[0].x, spots.gas[0].x) and spots.brake[0].y > spots.gas[0].y, "with the brake right under it")
	check(spots.gadget0[0].y < spots.gas[0].y and spots.gadget0[0].x < spots.gas[0].x, "and the gadget up and to its left")
	touch._input(_touch(1, spots.gas[0], true))
	touch._input(_drag(1, spots.gadget0[0]))
	check(touch.take_gadget_tap(0), "sliding from GO onto the gadget uses it")
	check(touch.throttle == 1.0, "while GO stays held")
	touch._input(_drag(1, spots.gadget0[0] + Vector2(3, 3)))
	check(not touch.take_gadget_tap(0), "and only once while the thumb stays on it")
	touch._input(_touch(1, spots.gadget0[0], false))
	check(touch.throttle == 0.0, "letting go lets go of GO")
	# On a whole phone screen, half of one side by side, and half of one face
	# to face (which is portrait), nothing overlaps or runs off the edge.
	touch.gadget_names = ["Turbo", "Shield"]
	for how in ["buttons", "stick"]:
		touch.steering = how
		for layout in [[Vector2(2340, 1080), TouchControls.HEIGHT], [Vector2(1170, 1080), TouchControls.HEIGHT_SPLIT], [Vector2(1080, 1170), TouchControls.HEIGHT_SPLIT]]:
			touch.size = layout[0]
			touch.height = layout[1]
			var all := touch._buttons()
			if touch.steering == "stick":
				all.stick = touch._stick()
			var clashes := []
			for a in all:
				var c: Vector2 = all[a][0]
				var r: float = all[a][1]
				if c.x - r < 0.0 or c.y - r < 0.0 or c.x + r > touch.size.x or c.y + r > touch.size.y:
					clashes.append("%s off the edge" % a)
				for b in all:
					if str(a) < str(b) and c.distance_to(all[b][0]) < r + all[b][1]:
						clashes.append("%s on %s" % [a, b])
			check(clashes.is_empty(), "the controls fit on a %dx%d screen, steering with %s %s" % [touch.size.x, touch.size.y, how, clashes])
	touch.size = Vector2(2340, 1080)
	touch.height = TouchControls.HEIGHT
	touch.gadget_names = ["", ""]
	touch.steering = "stick"
	check(not touch._buttons().has("left"), "with the stick there are no steering buttons")
	await _touch_sizes(touch)
	touch.queue_free()
	Game.set_steering(0, saved_steering)
	await _camera_holes()

	Game.set_setting("player", "name", "Tester")
	Game._go_back()
	await frames(2)
	check(screen() is MainMenu, "back from settings goes to the menu")

	Game.show_garage()
	await frames(2)
	var garage: Garage = screen()
	garage.start_placing("brick_2x2")
	Game._go_back()
	await frames(1)
	check(screen() is Garage and garage._holding == "", "back in the garage puts the part down first")
	Game._go_back()
	await frames(2)
	check(screen() is EditorsMenu, "and then goes to the editors")

	await _driver()

	# The track editor's test race skips the drivers.
	Game.show_race_setup(Game.show_menu, Game.show_editors, true, false, true)
	await frames(2)
	check(screen() is KartPicker and screen().player == 0, "skipping the drivers goes straight to the karts")
	Game._go_back()
	await frames(2)
	check(screen() is EditorsMenu, "and back from there goes back where it came from")

	Game.show_single_player()
	await frames(2)
	check(screen() is SinglePlayerMenu, "single player opens")
	var picks := screen().find_children("*", "Button", true, false).filter(func(b): return b.text != "Back")
	var labels2 := picks.map(func(b): return b.text.get_slice("\n", 0) if b.text != "" else b.accessibility_name)
	check(labels2 == ["Grand Prix", "Single race", "Time trial", "Practice", "Race now"], "with a Grand Prix, a single race, time trials and practice %s" % [labels2])
	picks[3].pressed.emit()
	await frames(2)
	check(screen() is CupGrid and screen().mode == Game.MODE_PRACTICE, "practice opens the cups")
	var cup_cards := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("cup"))
	check(cup_cards.size() == GrandPrix.cups_on(CupGrid.CLASSIC).size(), "with the classic cups on its first page (%d)" % cup_cards.size())
	cup_cards.filter(func(b): return b.get_meta("cup") == "keystone")[0].pressed.emit()
	await frames(2)
	check(screen() is CourseGrid and screen().cup == "keystone", "a cup opens its courses")
	var tracks := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("track"))
	check(tracks.size() == 4, "all four of them (%d)" % tracks.size())
	tracks.filter(func(b): return b.get_meta("track") == Tracks.path_of("launchpad_loop"))[0].pressed.emit()
	await frames(2)
	check(screen() is DriverPicker and screen().player == 0, "picking one asks who drives")
	var driver_cards := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("driver"))
	var order := CharacterDesign.pick_keys()
	var own_look := Game.character.to_dict()
	order = order.filter(func(k): return not k.begins_with(CharacterDesign.STOCK_KEY) or CharacterDesign.for_key(k).to_dict() != own_look)
	order.insert(order.find_custom(func(k): return k.begins_with(CharacterDesign.STOCK_KEY)), "new")
	check(driver_cards.map(func(b): return b.get_meta("driver")) == order, "own, saved, new and stock drivers in order, with no duplicate of your own")
	var own_before: Dictionary = Game.character.to_dict()
	driver_cards.filter(func(b): return b.get_meta("driver") == "new")[0].pressed.emit()
	await frames(2)
	check(screen() is DriverBuilder and screen().design.name.begins_with("Driver "), "New driver opens the driver screen on a new driver (%s)" % screen().design.name)
	screen().randomise()
	await frames(2)
	Game._go_back()
	await frames(2)
	check(screen() is DriverPicker, "and coming back from it goes back to picking")
	var made_key := Game.driver_choice()
	check(made_key.begins_with(CharacterDesign.SAVED_KEY) and screen().grid.marked_card() != null and screen().grid.marked_card().get_meta("driver") == made_key, "with the new driver saved and picked (%s)" % made_key)
	check(Game.character.to_dict() == own_before, "and your own driver left as it was")
	DirAccess.remove_absolute("%s/%s.json" % [CharacterDesign.SAVE_DIR, made_key.trim_prefix(CharacterDesign.SAVED_KEY)])
	screen().find_children("*", "Button", true, false).filter(func(b): return b.get_meta("driver", "") == "stock:nova")[0].pressed.emit()
	await frames(2)
	check(Game.driver_choice() == "stock:nova", "tapping a driver picks them")
	check(screen() is KartPicker, "then it asks which kart to race in")
	Game._go_back()
	await frames(2)
	check(screen() is DriverPicker and screen().grid.marked_card().get_meta("driver") == "stock:nova", "back from the karts goes back to the drivers, with the pick marked")
	screen().grid.marked_card().pressed.emit()
	await frames(2)
	var karts_screen: KartPicker = screen()
	check((karts_screen.driver_card.find_child("Name", true, false) as Label).text == "Nova", "the kart picker shows who's driving")
	karts_screen.driver_card.pressed.emit()
	await frames(2)
	var windows := karts_screen.find_children("*", "DriverWindow", true, false)
	check(windows.size() == 1 and windows[0].visible and windows[0].grid.marked_card().get_meta("driver") == "stock:nova", "tapping it opens the drivers with theirs marked")
	if not windows.is_empty():
		windows[0].grid.cards["stock:wren"].pressed.emit()
	await frames(2)
	var wren := CharacterDesign.for_key("stock:wren").name
	check(Game.driver_choice() == "stock:wren" and (karts_screen.driver_card.find_child("Name", true, false) as Label).text == wren, "picking one there changes who drives (%s)" % Game.driver_choice())
	check(karts_screen.find_children("*", "DriverWindow", true, false).is_empty(), "and closes the drivers")
	karts_screen.pick_driver("stock:nova")
	var cards := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("kart"))
	check(cards.size() == Game.stock_keys().size() + 1, "your own and all the stock karts (%d)" % cards.size())
	var was_choice := Game.kart_choice()
	cards.filter(func(b): return b.get_meta("kart") == "quarter_mile")[0].pressed.emit()
	check(Game.kart_choice() == "quarter_mile", "tapping one picks it")
	var lists := screen().find_children("*", "ScrollContainer", true, false)
	if not lists.is_empty():
		lists[0].scroll_vertical = 180
	cards.filter(func(b): return b.get_meta("kart") == "scrambler")[0].pressed.emit()
	check(Game.kart_choice() == "scrambler", "A on a card picks it after the list has scrolled")
	cards.filter(func(b): return b.get_meta("kart") == "quarter_mile")[0].pressed.emit()
	screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Race")[0].pressed.emit()
	await frames(4)
	check(screen() is Race, "Race starts a practice session")
	var race: Race = screen()
	check(race.player.kart.design.name == "Quarter Mile", "in the kart you picked (%s)" % race.player.kart.design.name)
	check(race.player.kart.driver.name == "Nova", "driven by who you picked (%s)" % race.player.kart.driver.name)
	Game.set_kart_choice(was_choice)
	check(race.mode == Game.MODE_PRACTICE and race.racers.size() == 1, "on your own (%d karts)" % race.racers.size())
	check(race.track.name == "Launchpad Loop", "on that course (%s)" % race.track.name)
	check(race.player.name == "Tester", "and uses the name from settings (%s)" % race.player.name)
	await frames(12)
	check(Game._loading == null, "the loading screen goes once the race is drawing")
	Game._go_back()
	await frames(2)
	check(screen() is Race and race.menu_open(race.player) and get_tree().paused, "back in a race opens the menu and pauses")
	race._menus[race.player].quit_pressed.emit()
	await frames(2)
	check(screen() is CourseGrid and screen().cup == "keystone" and not get_tree().paused, "and quitting from it goes back to that cup's courses")
	Game._go_back()
	await frames(2)
	check(screen() is CupGrid, "and then back to the cups")
	Game._go_back()
	await frames(2)
	check(screen() is SinglePlayerMenu, "and then back to single player")
	screen().find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Grand Prix"))[0].pressed.emit()
	await frames(2)
	check(screen() is CupGrid and screen().mode == Game.MODE_GRAND_PRIX, "Grand Prix opens the cups")
	var cups := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("cup"))
	check(cups.size() == GrandPrix.cups_on(CupGrid.CLASSIC).size(), "and the classic ones are there (%s)" % [cups.map(func(b): return b.get_meta("cup"))])
	var was_level := Game.difficulty()
	cups[0].pressed.emit()
	await frames(2)
	check(screen() is DriverPicker, "a cup asks who drives first")
	screen().grid.marked_card().pressed.emit()
	await frames(2)
	var levels := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("level"))
	check(screen() is KartPicker and levels.size() == 4, "a cup asks for a kart and how good the AI should be")
	levels.filter(func(b): return b.get_meta("level") == "hard")[0].pressed.emit()
	check(Game.difficulty() == "hard", "tapping a level picks it")
	Game.set_difficulty(was_level)
	for i in 4:
		Game._go_back()
		await frames(2)
	check(screen() is MainMenu, "back through the drivers and cups goes to the menu")

	Game.show_multiplayer()
	await frames(2)
	check(screen() is MultiplayerMenu, "multiplayer opens")
	var layouts := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("mode"))
	check(layouts.size() == 2, "with side by side and face to face")
	layouts[1].pressed.emit()
	check(Game.split() == Game.FACE_TO_FACE, "picking face to face remembers it")
	check(screen()._window.split == Game.FACE_TO_FACE, "and draws it in the window")
	var chips := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("player"))
	check(chips.size() == 2, "with a controller chip for each player")
	chips[1].pressed.emit()
	check(screen()._waiting == 1, "tapping a chip waits for a button on player 2's controller")
	chips[1].pressed.emit()
	check(screen()._waiting == -1, "and tapping it again stops waiting")
	var boxes := screen().find_children("*", "LineEdit", true, false)
	check(boxes.size() == 2 and boxes[0].placeholder_text == "Player 1's name" and boxes[1].placeholder_text == "Player 2's name" and boxes[0].max_length == 16, "with a name box for each player")
	var names_were := [Game.settings.get_value("player", "name", ""), Game.settings.get_value("player", "name_two", "")]
	boxes[0].text_changed.emit(" Ada ")
	boxes[1].text_changed.emit("Gina")
	check(Game.settings.get_value("player", "name", "") == "Ada" and Game.player_two_name() == "Gina", "which save to player 1's and player 2's names")
	Game.set_setting("player", "name", names_were[0])
	Game.set_setting("player", "name_two", names_were[1])
	var backs := screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Back")
	check(backs.size() == 1, "with one Back")
	check(screen().find_children("*", "Button", true, false).any(func(b): return b.text.begins_with("Online")), "Online is on the multiplayer menu")
	check(screen().find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Grand Prix")).size() == 1, "which has the Grand Prix")
	screen().find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Single race"))[0].pressed.emit()
	await frames(2)
	# The players set themselves up first, player 1 first.
	check(screen() is DriverPicker and screen().player == 1, "single race asks player 1 who drives first")
	screen().find_children("*", "Button", true, false).filter(func(b): return b.get_meta("driver", "") == "stock:brickley")[0].pressed.emit()
	await frames(2)
	var picker := screen() as KartPicker
	check(picker != null and picker.player == 1, "then player 1 for a kart")
	check(picker._difficulty_row == null, "with no difficulty row on it")
	var tagged := picker.find_children("*", "Label", true, false).any(func(l): return l.text == "PLAYER 1")
	check(tagged, "with a tag saying it's player 1")
	check(picker.find_children("*", "LineEdit", true, false).is_empty(), "and no name box, the names are on the multiplayer menu")
	var was_one := Game.kart_choice()
	picker.find_children("*", "Button", true, false).filter(func(b): return b.get_meta("kart", "") == "quarter_mile")[0].pressed.emit()
	picker.find_children("*", "Button", true, false).filter(func(b): return b.text == "Next")[0].pressed.emit()
	await frames(2)
	check(screen() is DriverPicker and screen().player == 2, "then player 2 who drives")
	var p1_card: Control = screen().grid.cards.get("stock:brickley")
	check(p1_card != null and p1_card.find_children("*", "Label", true, false).any(func(l): return l.text == "P1"), "with player 1's driver tagged P1")
	screen().find_children("*", "Button", true, false).filter(func(b): return b.get_meta("driver", "") == "stock:wren")[0].pressed.emit()
	await frames(2)
	check(Game.driver_choice() == "stock:brickley" and Game.driver_choice(true) == "stock:wren", "and each keeps their own driver")
	picker = screen() as KartPicker
	check(picker != null and picker.player == 2, "then player 2 for a kart")
	check(picker.find_children("*", "Label", true, false).any(func(l): return l.text == "PLAYER 2"), "with a tag saying it's player 2")
	picker.find_children("*", "Button", true, false).filter(func(b): return b.get_meta("kart", "") == "scrambler")[0].pressed.emit()
	check(Game.player_two_kart() == "scrambler" and Game.kart_choice() == "quarter_mile", "and each keeps their own kart (%s and %s)" % [Game.kart_choice(), Game.player_two_kart()])
	check(picker.find_children("*", "LineEdit", true, false).is_empty(), "player 2's page has no name box either")
	picker.find_children("*", "Button", true, false).filter(func(b): return b.text == "Next")[0].pressed.emit()
	await frames(2)
	check(screen() is CupGrid and screen().mode == Game.MODE_RACE and not screen().alone, "after player 2's kart come the cups for a race")
	var options: RaceOptionsWindow = screen().open_options()
	await frames(2)
	check(options._difficulty != null and options._difficulty.text == Difficulty.name_of(Game.difficulty()), "with the difficulty in its Race options")
	var level_two := Game.difficulty()
	var difficulty: Button = options._difficulty
	var held := difficulty.size.x
	difficulty.pressed.emit()
	await frames(1)
	check(Game.difficulty() != level_two and difficulty.text == Difficulty.name_of(Game.difficulty()), "tapping it goes to the next level")
	check(difficulty.size.x == held, "at a fixed width")
	Game.set_difficulty(level_two)
	options.hide()
	await frames(1)
	Game._go_back()
	await frames(2)
	check(screen() is KartPicker and screen().player == 2, "back from the cups goes to player 2's kart")
	Game._go_back()
	await frames(2)
	check(screen() is DriverPicker and screen().player == 2, "back from player 2's kart goes to their driver")
	Game._go_back()
	await frames(2)
	check(screen() is KartPicker and screen().player == 1, "and back again to player 1's kart")
	Game._go_back()
	await frames(2)
	check(screen() is DriverPicker and screen().player == 1, "then to player 1's driver")
	Game._go_back()
	await frames(2)
	check(screen() is MultiplayerMenu, "and back from the first page goes to multiplayer")
	var versus_buttons := screen().find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Versus"))
	check(versus_buttons.size() == 1, "which has Versus")
	versus_buttons[0].pressed.emit()
	await frames(2)
	check(Game.versus and screen() is DriverPicker and screen().player == 1, "Versus asks player 1 who drives first too")
	# Player 2's kart page, whose Next shows the cups.
	Game.two_setup_end.call()
	await frames(2)
	screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Next")[0].pressed.emit()
	await frames(2)
	check(screen() is CupGrid and screen().mode == Game.MODE_RACE and not screen().alone, "then the cups for a race")
	check(not screen().with_difficulty() and screen()._options != null and screen()._mirrored != null, "with Race options and the rest but no difficulty")
	Game.show_multiplayer()
	await frames(2)
	screen().find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Single race"))[0].pressed.emit()
	await frames(2)
	check(not Game.versus, "Single race for two afterwards isn't Versus")
	Game.show_tracks(Game.MODE_RACE)
	await frames(2)
	check(screen() is CupGrid and screen().with_difficulty(), "and its cups have the difficulty again")
	Game.show_multiplayer()
	await frames(2)
	Game.set_kart_choice(was_one)
	Game.show_multiplayer()
	await frames(2)
	Game._go_back()
	await frames(2)
	check(screen() is MainMenu, "and back again to the menu")
	check(not screen().find_children("*", "Button", true, false).any(func(b): return b.text.begins_with("Online")), "which has no Online")
	var was_two := Game.online_two
	Game.online_two = false
	Game.show_online()
	await frames(2)
	check(screen() is OnlineMenu, "online opens")
	var two_pill: Button = screen()._two
	two_pill.pressed.emit()
	check(Game.online_two and two_pill.text.ends_with("2"), "two local players")
	two_pill.pressed.emit()
	check(not Game.online_two and two_pill.text.ends_with("1"), "one local player")
	var host_card := screen().find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Host a game"))
	check(host_card.size() == 1, "with a Host a game card")
	screen()._finder.found["10.0.0.9"] = {"name": "Tab", "players": 1, "port": NetSession.PORT, "heard": screen()._finder._clock + 600.0}
	screen()._finder.found["10.0.0.7"] = {"name": "Dan's phone", "players": 2, "port": NetSession.PORT, "heard": screen()._finder._clock + 600.0}
	screen()._show_found()
	await frames(2)
	var games := screen().find_children("*", "Button", true, false).filter(func(b): return b.has_meta("address"))
	check(games.size() == 2, "and a card for each game found")
	var finder: GameFinder = screen()._finder
	var live: BigButton = games[0]
	live.grab_focus()
	var advert := {"name": "Dan's phone", "players": 3, "port": NetSession.PORT, "version": NetSession.VERSION}
	check(finder._heard("10.0.0.7", advert.duplicate()), "an existing host gained a player")
	finder.found_changed.emit()
	await frames(2)
	check(live.has_focus() and live.text.contains("3 of"), "player count updates in place with focus")
	check(not finder._heard("10.0.0.7", advert.duplicate()), "same advert only refreshes its timer")
	advert.version -= 1
	check(finder._heard("10.0.0.7", advert), "a changed protocol also updates")
	finder.found_changed.emit()
	check(live.text.contains("Different game version"), "a version mismatch shows on the card")
	live.pressed.emit()
	check(screen() is OnlineMenu and screen()._problem.visible, "the mismatch is explained before joining")
	check(not OnlineMenu._different_version({"nsd": "Test"}), "NSD alone doesn't tell us the host's version")
	check(screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Back").size() == 1, "with one Back")
	Game.online_two = was_two
	Game._go_back()
	await frames(2)
	check(screen() is MultiplayerMenu, "back from online goes to the multiplayer menu")

	await _driver_extras()

	Game.set_setting("player", "name", saved_name)
	Game.set_setting("race", "split", saved_split)
	Game.set_setting("race", "player_two", saved_second)
	Game.set_setting("race", "driver", saved_drivers[0])
	Game.set_setting("race", "player_two_driver", saved_drivers[1])
	_check_picture_cache()
	print("All menu checks passed." if failures == 0 else "%d menu checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


## A new driver named like a saved one gets a name of its own, the two
## player kart picker's header fits, and the lobby's driver card changes who
## you race as for everyone.
func _driver_extras() -> void:
	var nova := CharacterDesign.for_key("stock:nova")
	nova.name = "Twin"
	var first := nova.save()
	Game.show_new_driver(false, Game.show_menu)
	await frames(2)
	screen().randomise()
	screen().design.name = "Twin"
	Game._go_back()
	await frames(2)
	var made := Game.driver_choice()
	check(made == CharacterDesign.SAVED_KEY + "twin_2" and CharacterDesign.for_key(made).name == "Twin 2", "a new driver named like a saved one is saved as Twin 2 (%s)" % made)
	check(CharacterDesign.load_file(first).to_dict() == nova.to_dict(), "and the saved one is left as it was")
	DirAccess.remove_absolute(first)
	DirAccess.remove_absolute("%s/%s.json" % [CharacterDesign.SAVE_DIR, made.trim_prefix(CharacterDesign.SAVED_KEY)])

	# Save then Done keeps one file and picks it, changed since or not.
	for change in [true, false]:
		var before := CharacterDesign.saved_paths().size()
		Game.show_new_driver(false, Game.show_menu)
		await frames(2)
		screen()._save()
		var saved: String = screen().made_path
		if change:
			screen().randomise()
		Game._go_back()
		await frames(2)
		var picked := Game.driver_choice()
		check(saved != "" and picked == CharacterDesign.SAVED_KEY + saved.get_file().get_basename() and CharacterDesign.saved_paths().size() == before + 1,
				"a new driver saved then done is one file, picked (%s, %s)" % [picked, "changed" if change else "unchanged"])
		DirAccess.remove_absolute(saved)

	# Player 1 of two against the AI has the longest header.
	for holes in [[], [Rect2(0, 320, 70, 80)]]:
		SafeArea.pretend.assign(holes)
		Game._swap(KartPicker.new(Game.show_menu, Game.show_menu, true, 1))
		await frames(4)
		var wide := get_viewport().get_visible_rect().size.x
		var back: Control = screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Back")[0]
		check(back.get_global_rect().end.x <= wide and screen()._race.get_global_rect().end.x <= wide, "Back and Next fit on player 1's kart picker against the AI, %d holes (%d, %d of %d)" % [holes.size(), back.get_global_rect().end.x, screen()._race.get_global_rect().end.x, wide])
	SafeArea.pretend.assign([])

	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(27295, NetSession.MOST_KARTS) != OK:
		check(false, "the lobby test can host")
		return
	Game.net.host(peer)
	Game.show_lobby()
	await frames(3)
	var lobby: Lobby = screen()
	check(lobby.driver_cards.size() == 1 and lobby.driver_cards[0] == lobby._places[0] and lobby.driver_cards[0].focus_mode == Control.FOCUS_ALL, "the lobby has a card for you, first")
	check(lobby._places.slice(1).all(func(c): return c.focus_mode == Control.FOCUS_NONE and c.words().begins_with("AI")), "and AI drivers in the other places")
	var window := lobby.open_drivers(0)
	await frames(2)
	check(not window.grid.cards.is_empty() and window.grid.find_children("*", "Button", true, false).all(func(b): return b.get_meta("driver", "") != "new"), "its drivers have no New driver card")
	window.grid.cards["stock:wren"].pressed.emit()
	await frames(2)
	var wren := CharacterDesign.for_key("stock:wren").name
	check(Game.driver_choice() == "stock:wren" and Game.net.members[1].players[0].driver.name == wren, "picking one there changes who you race as in the lobby")
	check(lobby.driver_cards[0].words().contains(wren), "and your card says so")
	Game.net.setup = {"locked": true}
	lobby.pick_driver("stock:nova")
	check(Game.net.members[1].players[0].driver.name == wren, "a race under way locks it")
	Game.net.setup = {}
	Game.net.set_settings({"ai": false})
	await frames(2)
	check(lobby._places.slice(1).all(func(c): return c.words().begins_with("Open")), "with no AI drivers the other places are open")
	check(not lobby._difficulty.visible, "and there's no difficulty to pick")
	lobby._ai.tapped.emit()
	await frames(2)
	check(Game.net.settings.ai and lobby._difficulty.visible, "the AI switch turns them back on")
	lobby._difficulty.tapped.emit()
	check(Game.net.settings.difficulty == Difficulty.LEVELS[(Difficulty.LEVELS.find(Difficulty.DEFAULT) + 1) % Difficulty.LEVELS.size()], "the difficulty pill goes to the next level")
	Game.net.set_settings({"weather": Conditions.RANDOM, "time": Conditions.RANDOM, "difficulty": Difficulty.DEFAULT})
	await frames(3)
	check(not lobby.folded and not lobby._options.visible and lobby._race_options.is_visible_in_tree(), "the race's options fit in the header at 1280 wide")
	var race_options := lobby.open_race_options()
	await frames(2)
	race_options._weather.tapped.emit()
	race_options._time.tapped.emit()
	race_options._items.tapped.emit()
	await frames(3)
	check(Game.net.settings.weather == Conditions.RANDOM_ANY and Game.net.settings.time == Conditions.RANDOM_ANY, "the host can cycle from the course settings to Random in Race options")
	check(race_options._weather.text == "Random weather" and race_options._time.text == "Random time" and race_options._items.text == "No items" and Game.net.settings.items.is_empty(),
		"which says so (%s, %s and %s)" % [race_options._weather.text, race_options._time.text, race_options._items.text])
	race_options.hide()
	await frames(2)
	check(not lobby.folded, "and the header still fits")
	Game.net.set_settings({"weather": Conditions.RANDOM, "time": Conditions.RANDOM, "items": Array(Powerups.kinds())})
	await frames(3)
	var safe: SafeArea = lobby.find_children("*", "SafeArea", false, false)[0]
	# Partway down the left, wherever the middle is, and wide enough to fold
	# the header.
	SafeArea.pretend.assign([Rect2(0, get_viewport().get_visible_rect().size.y * 0.5 - 60.0, 360, 120)])
	safe.refit()
	for i in 120:
		await frames(1)
		if lobby.folded:
			break
	check(lobby.folded and lobby._options.is_visible_in_tree() and lobby._options_list.get_child_count() == 4, "beside a camera hole they fold into Options")
	var top_end := lobby._leave.get_global_rect().end.x
	check(top_end <= get_viewport().get_visible_rect().size.x, "and Leave still fits (%d)" % top_end)
	lobby._options.tapped.emit()
	await frames(2)
	check(lobby.options_open(), "Options opens its window")
	Game.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(not lobby.options_open() and screen() == lobby and Game.net.role == NetSession.Role.HOST, "the phone's Back closes Options and stays in the lobby")
	window = lobby.open_drivers(0)
	await frames(2)
	Game.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(not is_instance_valid(window) and screen() == lobby, "and closes the driver window the same way")
	SafeArea.pretend.assign([])
	safe.refit()
	for i in 120:
		await frames(1)
		if not lobby.folded:
			break
	check(not lobby.folded and lobby._options_list.get_child_count() == 0, "and they go back in the header without the hole")
	Game.net.leave()
	Game.show_menu()
	await frames(2)


## The touch controls are no bigger than a big phone's on a tablet, the
## same as ever on a phone, and Small, Medium and Large and any height still
## fit. Picked in Settings and kept.
func _touch_sizes(touch: TouchControls) -> void:
	var saved_size := Game.touch_size()
	var saved_height := Game.touch_height()
	var pills := screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Large")
	check(pills.size() == 1, "settings has a touch controls size")
	pills[0].pressed.emit()
	check(Game.touch_size() == "large", "picking Large keeps it")
	var sliders := screen().find_children("*", "HSlider", true, false).filter(func(sl): return is_equal_approx(sl.max_value, TouchControls.HEIGHT_HIGHEST))
	check(sliders.size() == 1, "and a touch controls height")
	sliders[0].value = 0.55
	check(is_equal_approx(Game.touch_height(), 0.55), "moving it keeps it")
	touch.gadget_names = ["Turbo", "Shield"]
	# A Galaxy Tab (1920x1200 at 206 dpi) is 1280x800 in canvas units, and a
	# Pixel 5 (2340x1080 at 432 dpi) 1560x720, both stretched 1.5 times.
	var tab := 206.0 / 2.54 / 1.5
	var phone := 432.0 / 2.54 / 1.5
	touch.steering = "stick"
	touch.height = TouchControls.HEIGHT
	touch.size = Vector2(1560, 720)
	touch.per_cm = 0.0
	var uncapped := [touch._buttons().gas[1], touch._stick()[1]]
	touch.per_cm = phone
	touch.control_size = "medium"
	check(is_equal_approx(touch._buttons().gas[1], uncapped[0]) and is_equal_approx(touch._stick()[1], uncapped[1]), "on a phone Medium is the same size as ever (GO %.2f cm across)" % [touch._buttons().gas[1] * 2.0 / phone])
	var bigger := func(label: String) -> void:
		touch.control_size = "medium"
		var medium: float = touch._buttons().gas[1]
		var medium_stick: float = touch._stick()[1]
		touch.control_size = "large"
		check(touch._buttons().gas[1] > medium and touch._stick()[1] > medium_stick, "%s Large is bigger than Medium" % label)
		check(_clashes(touch).is_empty(), "%s Large controls fit %s" % [label, _clashes(touch)])
	touch.per_cm = phone
	bigger.call("on a phone")
	touch.per_cm = 0.0
	bigger.call("with no dpi")
	touch.size = Vector2(1280, 800)
	touch.per_cm = tab
	var go := {}
	for pick in TouchControls.SIZES:
		touch.control_size = pick
		var scale: float = TouchControls.SIZE_SCALES[pick]
		var gas_cm: float = touch._buttons().gas[1] / tab
		var stick_cm: float = touch._stick()[1] / tab
		go[pick] = gas_cm
		check(gas_cm <= TouchControls.GO_MOST_CM * scale + 0.001 and stick_cm <= TouchControls.STICK_MOST_CM * scale + 0.001, "on a tablet %s GO is %.2f cm across and the stick %.2f cm" % [pick, gas_cm * 2.0, stick_cm * 2.0])
	check(go.small < go.medium and go.medium < go.large, "Small, Medium and Large get bigger")
	for pick in TouchControls.SIZES:
		touch.control_size = pick
		for how in ["buttons", "stick"]:
			touch.steering = how
			for shape in [[Vector2(1280, 800), false], [Vector2(640, 800), true], [Vector2(1280, 400), true]]:
				touch.size = shape[0]
				for picked in [TouchControls.HEIGHT_LOWEST, TouchControls.HEIGHT, TouchControls.HEIGHT_HIGHEST]:
					touch.height = TouchControls.height_for(picked, shape[1])
					var trouble := _clashes(touch)
					if not trouble.is_empty():
						check(false, "%s %s controls fit at %.2f up a %dx%d screen %s" % [pick, how, picked, touch.size.x, touch.size.y, trouble])
	touch.size = Vector2(1280, 800)
	touch.control_size = "medium"
	touch.steering = "stick"
	touch.height = TouchControls.height_for(TouchControls.HEIGHT_LOWEST, false)
	var low := touch._buttons()
	check(low.brake[0].y + low.brake[1] <= 800.0, "at the lowest the brake is still on the screen")
	touch.height = TouchControls.height_for(TouchControls.HEIGHT_HIGHEST, false)
	check(touch._buttons().gas[0].y < low.gas[0].y, "and higher up they go up")
	touch.height = TouchControls.HEIGHT
	touch.per_cm = -1.0
	Game.set_touch_size(saved_size)
	Game.set_touch_height(saved_height)


## Controls that run off the edge or sit on each other.
func _clashes(touch: TouchControls) -> Array:
	var all := touch._buttons(true)
	if touch.steering == "stick":
		all.stick = touch._stick()
	var out := []
	for a in all:
		var c: Vector2 = all[a][0]
		var r: float = all[a][1]
		if c.x - r < -0.5 or c.y - r < -0.5 or c.x + r > touch.size.x + 0.5 or c.y + r > touch.size.y + 0.5:
			out.append("%s off the edge" % a)
		for b in all:
			if str(a) < str(b) and c.distance_to(all[b][0]) < r + all[b][1] - 0.5:
				out.append("%s on %s" % [a, b])
	return out


## Nothing on a menu page or the driving controls sits under a camera hole,
## wherever it is, and the driving controls don't end up on top of each other
## getting out of its way.
func _camera_holes() -> void:
	var window := SafeArea.screen_size(get_viewport())
	var across := window.y * 0.1
	var spots := {
		"top left": Vector2(0.0, 0.0), "bottom left": Vector2(0.0, window.y - across),
		"top right": Vector2(window.x - across, 0.0), "bottom right": Vector2(window.x - across, window.y - across),
		"partway down the left": Vector2(0.0, window.y * 0.45), "partway down the right": Vector2(window.x - across, window.y * 0.45),
	}
	var page: Control = screen()
	var safe: SafeArea = page.find_children("SafeArea", "SafeArea", false, false)[0]
	var title: Label = page.find_children("*", "Label", true, false).filter(func(l): return l.text == "Settings")[0]
	var back: Button = page.find_children("*", "Button", true, false).filter(func(b): return b.text == "Back")[0]
	var touch := TouchControls.new()
	add_child(touch)
	touch.gadget_names = ["Turbo", "Shield"]
	await frames(2)
	for spot in spots:
		SafeArea.pretend = [Rect2(spots[spot], Vector2(across, across))]
		safe.refit()
		await frames(4)
		var hole: Rect2 = SafeArea.holes_in(get_viewport())[0]
		check(not title.get_global_rect().intersects(hole) and not back.get_global_rect().intersects(hole), "with a camera hole %s, a menu page's title and Back are clear of it" % spot)
		touch._holes = SafeArea.holes_in(get_viewport())
		for how in TouchControls.STEERING:
			touch.steering = how
			var circles := touch._buttons()
			if how == "stick":
				circles["stick"] = touch._stick()
			var trouble := []
			for n in circles:
				var c: Vector2 = circles[n][0]
				var r: float = circles[n][1]
				if c.distance_to(c.clamp(hole.position, hole.end)) < r - 0.5:
					trouble.append("%s under it" % n)
				if c.x - r < -0.5 or c.y - r < -0.5 or c.x + r > touch.size.x + 0.5 or c.y + r > touch.size.y + 0.5:
					trouble.append("%s off the screen" % n)
				for m in circles:
					if m > n and c.distance_to(circles[m][0]) < r + circles[m][1] - 0.5:
						trouble.append("%s on %s" % [n, m])
			check(trouble.is_empty(), "and steering with the %s, the driving controls are clear of it too %s" % [how, trouble])
	SafeArea.pretend = []
	safe.refit()
	touch.queue_free()
	await frames(4)


func _touch(finger: int, at: Vector2, down: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	return event


func _drag(finger: int, at: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at
	return event


## The driver screen: picking styles and colours, undo and redo, and leaving.
func _driver() -> void:
	var kept := Game.character.duplicate_design()
	Game.show_driver()
	await frames(2)
	var builder: DriverBuilder = screen()
	check(builder is DriverBuilder, "the driver screen opens")
	var ui := builder.ui
	var turntable: Node3D = builder._turntable
	var spun := turntable.rotation.y
	ui.spin.pressed.emit()
	builder._last_touch = 5.0
	await frames(3)
	check(not ui.spin.on and not Game.settings.get_value("driver", "spin", true) and is_equal_approx(turntable.rotation.y, spun), "the turning button stops the driver turning, and it's kept")
	ui.spin.pressed.emit()
	builder._last_touch = 5.0
	await frames(3)
	check(ui.spin.on and Game.settings.get_value("driver", "spin", false) and turntable.rotation.y != spun, "and pressing it again starts them turning")
	var tiles := ui.find_children("*", "Button", true, false).filter(func(b): return b is DriverUI.DriverTile)
	check(tiles.size() == CharacterDesign.styles("head").size(), "the drawer starts on the heads, one tile each (%d)" % tiles.size())
	ui.show_slot("headgear")
	await frames(1)
	var hat := "top_hat" if builder.design.style_of("headgear") != "top_hat" else "cap"
	var before := builder.design.style_of("headgear")
	# Pressed the way a tap presses it, so the tile's own wiring is checked
	# too.
	var hat_tile: Button = ui.find_children("*", "Button", true, false).filter(func(b): return b is DriverUI.DriverTile and b.style == hat and not b.is_queued_for_deletion())[0]
	check(hat_tile.mouse_filter == Control.MOUSE_FILTER_PASS, "a tile lets a drag through to scroll the list")
	hat_tile.pressed.emit()
	check(builder.design.style_of("headgear") == hat and Game.character.style_of("headgear") == hat, "tapping a tile puts it on, and it's kept")
	var blue := Color(CharacterDesign.palette()[3])
	ui.colour_chosen.emit("headgear", blue)
	check(builder.design.color_of("headgear").is_equal_approx(blue), "tapping a colour paints it")
	ui.undo_pressed.emit()
	ui.undo_pressed.emit()
	check(builder.design.style_of("headgear") == before, "undo takes both back")
	ui.redo_pressed.emit()
	check(builder.design.style_of("headgear") == hat, "and redo puts the hat back")
	var twin_path := "%s/twin_check.json" % CharacterDesign.SAVE_DIR
	DirAccess.make_dir_recursive_absolute(CharacterDesign.SAVE_DIR)
	var twin_file := FileAccess.open(twin_path, FileAccess.WRITE)
	twin_file.store_string(JSON.stringify(Game.character.to_dict(), "\t"))
	twin_file.close()
	var twin_keys := CharacterDesign.pick_keys()
	check(twin_keys.has(CharacterDesign.OWN_KEY) and not twin_keys.has(CharacterDesign.SAVED_KEY + "twin_check"), "your own driver isn't shown twice when a saved one is the same")
	var twins := DriverGrid.new(CharacterDesign.SAVED_KEY + "twin_check")
	check(twins._current == CharacterDesign.OWN_KEY, "and picking the saved one marks your own")
	twins.free()
	DirAccess.remove_absolute(twin_path)
	check(CharacterDesign.pick_keys().has(CharacterDesign.OWN_KEY), "once they differ it's back")
	await frames(1)
	var standing := builder._turntable.get_child_count()
	builder._driving = true
	builder._rebuild()
	builder._rebuild()
	await frames(2)
	builder._driving = false
	builder._rebuild()
	await frames(2)
	check(builder._turntable.get_child_count() == standing, "standing up takes the seat away, even after a piece changed while sitting (%s)" % [builder._turntable.get_children().map(func(n): return n.name)])
	# With long hair, the back pieces that leave its length off are greyed.
	ui.style_chosen.emit("hair", "long_straight")
	ui.show_slot("back")
	await frames(1)
	var back_tiles := ui.find_children("*", "Button", true, false).filter(func(b): return b is DriverUI.DriverTile and not b.is_queued_for_deletion())
	var greyed := back_tiles.filter(func(b): return b.modulate.a < 1.0).map(func(b): return b.style)
	check(greyed.has("cape") and not greyed.has("none"), "with long hair, the back pieces it doesn't fit with are greyed %s" % [greyed])
	ui.name_changed.emit("Tester")
	ui.random_pressed.emit()
	check(builder.design.name == "Tester", "a random driver keeps their name")
	# Saving, changing and loading a driver.
	ui.name_changed.emit("Menu Test Zq")
	var saved_pieces := builder.design.to_dict()
	var path := "%s/%s.json" % [CharacterDesign.SAVE_DIR, CharacterDesign.file_name_for("Menu Test Zq")]
	var existed := FileAccess.file_exists(path)
	ui.save_pressed.emit()
	check(FileAccess.file_exists(path) and CharacterDesign.saved_paths().has(path), "Save writes the driver to the drivers folder")
	ui.random_pressed.emit()
	ui.name_changed.emit("Other")
	ui.load_chosen.emit(path)
	await frames(2)
	var loaded := builder.design.to_dict()
	check(loaded == saved_pieces, "loading brings back the same pieces and name (%s)" % builder.design.name)
	check(Game.character.name == "Menu Test Zq", "and it's kept as the current driver")
	ui.undo_pressed.emit()
	check(builder.design.name == "Other", "undo takes the load back, name and all")
	ui.redo_pressed.emit()
	check(builder.design.to_dict() == saved_pieces, "and redo loads it again")
	ui._open_load()
	await frames(2)
	var grids := ui._load_popup.find_children("*", "GridContainer", true, false)
	var cards := ui._load_popup.find_children("*", "Button", true, false).filter(func(c): return c is MenuCard)
	var texts := cards.map(func(c): return c.tooltip_text)
	var stock_ok := true
	for key in Game.stock_driver_keys():
		stock_ok = stock_ok and texts.has(CharacterDesign.load_file("%s/%s.json" % [Game.ROSTER, key]).name)
	check(grids.size() == 2 and grids[0].columns > 1 and not cards.is_empty()
		and cards[0].tooltip_text == "Menu Test Zq" and cards[0].content.get_child(0) is TextureRect,
		"the saved driver has a picture card first in the grid under Your drivers")
	check(stock_ok, "and every stock driver's name is listed, racer included")
	check(Game.stock_driver_keys()[0] == "racer" and Game.stock_driver_keys().size() == Game.ai_driver_keys().size() + 1, "stock drivers are the roster with racer first")
	if not existed:
		DirAccess.remove_absolute(path)
	ui._load_popup.hide()
	ui.new_pressed.emit()
	await frames(2)
	var racer := CharacterDesign.load_file("%s/racer.json" % Game.ROSTER)
	check(builder.design.to_dict() == racer.to_dict(), "New driver starts from the starting driver")
	ui.pose_toggled.emit(true)
	await frames(2)
	check(builder._wheel != null, "sitting shows them at a steering wheel")
	ui.done_pressed.emit()
	await frames(2)
	check(screen() is EditorsMenu, "Done goes back to the editors")
	Game.keep_character(kept)


## Settings > Controls has whose controller is whose and every player's
## keys and buttons, which can be changed.
func _controls_page() -> void:
	var pages := screen().find_children("*", "ControlsPage", true, false)
	check(pages.size() == 1, "settings has the controllers and buttons")
	if pages.is_empty():
		return
	var page: ControlsPage = pages[0]
	var settings := Game.settings
	var had: Variant = settings.get_value("bindings", "player_2") if settings.has_section_key("bindings", "player_2") else null
	page._person = 1
	page._wait(["key", "reset", 0])
	var key := InputEventKey.new()
	key.physical_keycode = KEY_G
	key.pressed = true
	page._input(key)
	check(InputBindings.key(settings, 1, "reset") == KEY_G and page._waiting.is_empty(), "tapping player 2's reset and pressing G changes it")
	page._wait(["pad", "gadget_1", 0])
	var shoulder := InputEventJoypadButton.new()
	shoulder.button_index = JOY_BUTTON_LEFT_SHOULDER
	shoulder.pressed = true
	page._input(shoulder)
	check(InputBindings.pad(settings, 1, "gadget_1")[0] == [InputBindings.BUTTON, JOY_BUTTON_LEFT_SHOULDER, 1], "and power-up 1 can go on LB")
	check(InputBindings.pad(settings, 1, "gadget_2")[0] == [InputBindings.BUTTON, JOY_BUTTON_RIGHT_SHOULDER, 1], "which gives power-up 2 the RB it had, so nothing's lost")
	page._wait(["owner", "", 1])
	var press := InputEventJoypadButton.new()
	press.device = 30
	press.button_index = JOY_BUTTON_A
	press.pressed = true
	page._input(press)
	check(Game.controllers.device_of(1) == 30, "pressing a button on a controller gives it to player 2")
	Game.controllers._on_connection(30, false)
	var reset := screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Put back how they were")
	check(reset.size() == 1, "and there's a way to put them back")
	if not reset.is_empty():
		reset[0].pressed.emit()
	check(InputBindings.key(settings, 1, "reset") == KEY_ENTER, "which puts player 2 back how they were")
	if had == null:
		InputBindings.reset(settings, 1)
	else:
		settings.set_value("bindings", "player_2", had)
	Game.save_settings()


## The course layout pictures (see CourseOutlineView) past their limit: the
## ones being drawn stay, and the oldest others go with their sheet.
func _check_picture_cache() -> void:
	var picture := func(wide: int, high: int) -> AtlasTexture:
		var made := AtlasTexture.new()
		made.region = Rect2(0, 0, wide, high)
		return made
	var first := SubViewport.new()
	var second := SubViewport.new()
	CourseOutlineView._on_sheet[first] = 0
	CourseOutlineView._on_sheet[second] = 0
	var each := 1000 * 1000
	var count := CourseOutlineView.MOST_PIXELS / each
	for i in count:
		CourseOutlineView._keep("cache test %d" % i, picture.call(1000, 1000), first)
	# One in use and one not.
	CourseOutlineView._users["cache test 0"] = 1
	CourseOutlineView._keep("cache test new", picture.call(1000, 1000), second)
	var kept := CourseOutlineView._pictures
	check(kept.has("cache test 0") and not kept.has("cache test 1") and kept.has("cache test new"), "past the picture limit the oldest goes, but not one in use")
	check(is_instance_valid(first) and not first.is_queued_for_deletion(), "and its sheet stays while it holds pictures")
	CourseOutlineView._users.clear()
	for i in count:
		CourseOutlineView._keep("cache test more %d" % i, picture.call(1000, 1000), second)
	check(not CourseOutlineView._on_sheet.has(first), "a sheet goes when none of its pictures are kept")
	check(kept.has("cache test new"), "but not the pictures on the sheet being drawn")
	second.free()
