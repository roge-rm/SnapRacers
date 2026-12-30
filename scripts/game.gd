extends Node

## Looks after what carries from one screen to the next (your kart and your
## settings) and swaps between the screens.
##
## The game opens on a splash screen, which gets the shaders ready, and then
## the main menu. The phone's back button (or Esc) asks the current screen to
## go back, and a screen that doesn't say otherwise goes back to the menu.

## The stock karts, which the AI drives and anyone can pick.
const STOCK := "res://data/karts/stock"
## The kart you start with, and the one player 2 starts with.
const DEFAULT_STOCK := "kart_kid"
const PLAYER_TWO_STOCK := "volt"
const STARTER := STOCK + "/" + DEFAULT_STOCK + ".json"
## The old stock karts, by id, and the new one each became, for settings
## saved before they went.
const OLD_STOCK := {
	"starter": "kart_kid", "classic": "kart_kid", "sparky": "volt", "featherlight": "volt",
	"downforce": "redline", "soapbox": "redline", "streamliner": "night_shift",
	"rocket": "quarter_mile", "slingshot": "quarter_mile", "hot_rod": "flathead",
	"brick_tank": "big_block", "bruiser": "long_haul", "monster": "crusher",
	"six_wheeler": "six_pack", "mudlark": "mudlark_quad", "trike": "tiddler",
	"tourer": "sunday_trike", "trikester": "twin_nose", "superbike": "streak",
	"dirt_bike": "scrambler", "chopper": "long_fork", "scooter": "zippy",
}
## The kart you were last working on, kept between launches.
const CURRENT_KART := "user://current_kart.json"
## The driver you last built, kept between launches too.
const CURRENT_DRIVER := "user://current_driver.json"
const ROSTER := "res://data/characters/roster"
const SETTINGS := "user://settings.cfg"
## Seconds the mouse sits still in a race before the pointer hides.
const MOUSE_HIDE_AFTER := 2.0
const TRACKS := "res://data/tracks"

var design: KartDesign
var character: CharacterDesign
## The theme for every screen, the HUD and the garage (UiKit.theme()).
var theme: Theme
var settings := ConfigFile.new()
## Fullscreen or a window, on computers.
var window_mode: WindowMode
## The track the next race is on. Race again keeps it.
var track_path := TRACKS + "/peach_pit.json"

## What kind of race the next one is.
const MODE_RACE := "race" # against the AI, one or two players (see split())
const MODE_GRAND_PRIX := "grand_prix"
const MODE_TIME_TRIAL := "time_trial"
const MODE_PRACTICE := "practice"
var mode := MODE_RACE
## The cup being raced, while there's a Grand Prix on.
var grand_prix: GrandPrix

## How the screen is shared in a race. SOLO is one player. SIDE_BY_SIDE is two
## players in landscape with half the screen each. FACE_TO_FACE is two players
## in portrait with the phone flat between them and the far player's half
## upside down.
const SOLO := ""
const SIDE_BY_SIDE := "side"
const FACE_TO_FACE := "face"
## What `kart_choice()` says when you're driving the kart from the garage.
const OWN_KART := "own"

var _host: Node
var _screen: Node
## Seconds since the mouse last moved or clicked, for hiding the pointer.
var _mouse_still := 0.0
## Whether the race going on was started from the track editor, which is
## where leaving it goes back to.
var came_from_editor := false
## Where a course returns when it was launched from a saved creation.
var course_back := Callable()
var weekly := preload("res://scripts/net/weekly.gd").new()
## Whether a race against the AI is just you (a single race), rather than
## the two of you from the Multiplayer menu.
var racing_alone := false
## Race now keeps its settings through a restart or rematch.
var quick_race := false
var quick_course := "peach_pit"
## The Grand Prix cups showing are for two on this phone (see show_cups).
var cups_for_two := false
## A single race for two on this phone is Versus, just the two of them with
## no AI. Race again, Restart and Other course keep it; the Multiplayer menu's
## other buttons, the single player menu and the main menu clear it.
var versus := false
## Player 2's kart page in the two-player setup (see show_two_setup), which
## Back from the cups or courses for two returns to.
var two_setup_end := Callable()
## Whether the perflog switch has started its race (see show_menu()).
var _perf_started := false
## Racing with people on other devices (see NetSession).
var net: NetSession
## Which controller is whose (see Controllers).
var controllers: Controllers
## The Android network plugin, when there is one (see NetPlugin).
var plugin: NetPlugin
## Whether two people on this phone join an online game together.
var online_two := false
## The cup whose courses were picked from last, to come back to.
var cup_shown := ""
var _part_pictures: PartThumbnails
var _trophy_pictures: TrophyThumbnails
var _kart_pictures: KartThumbnails
const LoadingScreen := preload("res://scripts/ui/loading_screen.gd")
var _loading: LoadingScreen
var _warm_effects := false
var _warmed_effects := {}
## The backdrop a new screen fades in over (see UiMotion), shown only while
## it does.
var _fade_back: CanvasLayer
var _loading_since := 0
var _portrait := false
var _creation_back := Callable()
## The saved kart being edited, kept through a test drive.
var creation_path := ""


func _ready() -> void:
	# The gallery checker needs none of this, and leaves saved data alone.
	if not GalleryCheck.wanted().is_empty():
		return
	# Esc and Back still work while a race is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var had_settings := FileAccess.file_exists(SETTINGS)
	settings.load(SETTINGS)
	if not settings.has_section_key("app", "welcomed") and (had_settings or _has_saves()):
		# Updating from an older version: no welcome.
		settings.set_value("app", "welcomed", true)
		save_settings()
	_move_old_stock()
	if FileAccess.file_exists(CURRENT_KART):
		design = KartDesign.load_file(CURRENT_KART)
	if design == null or design.parts.is_empty():
		design = KartDesign.load_file(STARTER)
	character = CharacterDesign.load_file(CURRENT_DRIVER if FileAccess.file_exists(CURRENT_DRIVER) else ROSTER + "/racer.json")
	theme = UiKit.theme()
	# Popups and anything else without a theme of its own get it too.
	get_tree().root.theme = theme
	var subs := {}
	for bus in Sounds.SUB_BUSES:
		subs[bus] = volume(bus)
	Sounds.setup(volume(Sounds.MUSIC_BUS), volume(Sounds.EFFECTS_BUS), subs)
	plugin = NetPlugin.new()
	add_child(plugin)
	# A on a controller presses buttons, like Enter, and B closes a popup or
	# dialog, like Esc. (Elsewhere B goes back, through PadFocus.)
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var press := InputEventJoypadButton.new()
		press.device = -1
		press.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], press):
			InputMap.action_add_event(pair[0], press)
	var focus := PadFocus.new()
	focus.screen = func() -> Node: return _screen
	focus.back = _go_back
	add_child(focus)
	controllers = Controllers.new()
	controllers.settings = settings
	controllers.changed.connect(save_settings)
	add_child(controllers)
	window_mode = WindowMode.new()
	add_child(window_mode)
	net = NetSession.new()
	add_child(net)
	# Wherever we are when an online game ends under us (the host left, say),
	# it's back to the online screen, which says why.
	net.ended.connect(func(_reason: String) -> void:
		grand_prix = null
		if not _screen is OnlineMenu:
			show_online())


## Starts as a dedicated server in `host`, with no screens of its own.
func start_server(host: Node) -> void:
	_host = host
	Sounds.hushed = true
	host.add_child(DedicatedServer.new())


## Starts the game in `host`. Tests skip the splash, and race on a clear day
## unless they pick otherwise, so they come out the same every time.
func start(host: Node, splash := true) -> void:
	_warm_effects = splash
	_host = host
	_start_motion()
	part_pictures()
	if not has_node("CreationPictures"):
		var pictures := CreationPictures.new()
		pictures.name = "CreationPictures"
		add_child(pictures)
	if not splash:
		settings.set_value("app", "welcomed", true)
		settings.set_value("race", "weather", "clear")
		settings.set_value("race", "time", "day")
		settings.set_value("race", "reversed", false)
		settings.set_value("race", "mirrored", false)
		settings.set_value("race", "items", Powerups.ALL_ITEMS)
		settings.set_value("display", "graphics", Graphics.DEFAULT)
	set_graphics(graphics())
	if splash:
		_swap(SplashScreen.new())
	else:
		show_menu()


## Sets up the menus' motion, unless there's no screen (the headless tests).
func _start_motion() -> void:
	if DisplayServer.get_name() == "headless" or _fade_back != null:
		return
	_fade_back = CanvasLayer.new()
	_fade_back.layer = -1
	_fade_back.visible = false
	var back := MenuStyle.backdrop()
	_fade_back.add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fade_back)
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	UiMotion.watch(node)


## The pictures of the parts for the garage, taken once for the whole game.
func part_pictures() -> PartThumbnails:
	if _part_pictures == null:
		_part_pictures = PartThumbnails.new()
		add_child(_part_pictures)
	return _part_pictures


## The pictures of the karts for the kart picker, kept for the whole game.
func kart_pictures() -> KartThumbnails:
	if _kart_pictures == null:
		_kart_pictures = KartThumbnails.new()
		add_child(_kart_pictures)
	return _kart_pictures


## The pictures of the cups' trophies, the same way.
func trophy_pictures() -> TrophyThumbnails:
	if _trophy_pictures == null:
		_trophy_pictures = TrophyThumbnails.new()
		add_child(_trophy_pictures)
	return _trophy_pictures


func show_menu() -> void:
	versus = false
	course_back = Callable()
	_creation_back = Callable()
	creation_path = ""
	# A switch for timing races on a device. If there's a file called perflog
	# in the app's data folder, the game goes straight into a race on the
	# course, in the weather and time and at the graphics level it names, like
	# "peach_pit rain night low", the AI drives, and the race logs its frame
	# rate (see Race). Only a debuggable build lets anyone put a file there.
	if FileAccess.file_exists("user://perflog") and not _perf_started:
		_perf_started = true
		var words := FileAccess.get_file_as_string("user://perflog").strip_edges().split(" ")
		settings.set_value("race", "split", SOLO)
		settings.set_value("race", "weather", words[1] if words.size() > 1 else Conditions.RANDOM)
		settings.set_value("race", "time", words[2] if words.size() > 2 else Conditions.RANDOM)
		if words.size() > 3 and Graphics.LEVELS.has(words[3]):
			set_graphics(words[3])
		racing_alone = true
		start_race(TRACKS + "/" + (words[0] if words.size() > 0 and words[0] != "" else "peach_pit") + ".json")
		return
	quick_course = RaceWindow.forced_id
	if quick_course == "":
		quick_course = "peach_pit" if welcome_due() else GrandPrix.cup_by_id("baseplate").tracks.pick_random()
	_swap(MainMenu.new())


func race_now() -> void:
	if quick_race or quick_course == "":
		return
	quick_race = true
	start_course(MODE_RACE, Tracks.path_of(quick_course), false, show_menu)


## The garage, the driver screen and the track editor.
func show_editors() -> void:
	_creation_back = Callable()
	creation_path = ""
	_swap(EditorsMenu.new())


func show_creations(kind := Sharing.COURSE, path := "") -> void:
	_creation_back = Callable()
	creation_path = ""
	_swap(CreationsMenu.new(kind, path))


func show_weekly() -> void:
	course_back = Callable()
	_swap(preload("res://scripts/menus/weekly_menu.gd").new())


## A weekly run gets its own race settings. An empty attempt is practice.
func start_weekly(event: Dictionary, attempt: Dictionary) -> void:
	if is_loading() or net.is_online() or not weekly.compatible(event):
		return
	get_tree().paused = false
	mode = MODE_TIME_TRIAL
	course_back = show_weekly
	track_path = Tracks.path_of(event.course)
	_load_course(track_path, false, event.duplicate(true), attempt.duplicate(true))


func show_gallery(kind := Sharing.COURSE, post := "", file := "", search := "") -> void:
	_swap(GalleryMenu.new(kind, post, file, search))


func edit_creation(kind: String, path: String) -> void:
	_creation_back = show_creations.bind(kind, path)
	creation_path = path
	match kind:
		Sharing.COURSE:
			_swap(TrackEditor.new(path, _creation_back))
		Sharing.CUP:
			_swap(CupBuilder.new(path, _creation_back))
		Sharing.KART:
			_swap(Garage.new(path, _creation_back))
		Sharing.DRIVER:
			_swap(DriverBuilder.new(path, _creation_back))


func show_garage() -> void:
	var garage := Garage.new("", _creation_back)
	if _creation_back.is_valid() and creation_path.begins_with(KartDesign.SAVE_DIR + "/"):
		garage.saved_path = creation_path
	_swap(garage)


## The test drive. Its course takes a moment to build, so "Loading" goes up
## first and the test drive takes it down once it's on screen.
func show_drive() -> void:
	await _load_course(TestDrive.COURSE, true)


func show_single_player() -> void:
	versus = false
	_swap(SinglePlayerMenu.new())


func show_multiplayer() -> void:
	_swap(MultiplayerMenu.new())


## The Grand Prix cups, for one, or with `two` for two on this phone (from the
## Multiplayer menu).
func show_cups(two := false) -> void:
	cups_for_two = two
	_swap(CupGrid.new(MODE_GRAND_PRIX))


## The cups you've made, for one or two as the cups were last shown.
func show_your_cups() -> void:
	_swap(CupGrid.new(MODE_GRAND_PRIX, false, true))


## Hosting or joining a game over the network.
func show_online() -> void:
	_swap(OnlineMenu.new())


## The lobby of the online game we're in.
func show_lobby() -> void:
	_swap(Lobby.new())


## The points between the races of a cup raced online. After the last race
## the podium comes first, with the standings over it once it's done.
func show_net_standings() -> void:
	if grand_prix.finished() and _screen is Race:
		(_screen as Race).show_podium(grand_prix)
		return
	_swap(GrandPrixStandings.new(grand_prix))


## A race with nobody to show it to, for the dedicated server.
func show_server_race(path: String) -> void:
	track_path = path
	_swap(Race.new(SOLO))


## Make a cup of your own, or change the one in this file.
func show_cup_builder(path := "") -> void:
	_swap(CupBuilder.new(path))


## The cups, to pick a course from for time trials, practice or a race against
## the AI, on your own or (from the Multiplayer menu) for two. Coming back
## from a race goes back to the cup it was in.
func show_tracks(for_mode := MODE_RACE, alone := false, back_to_cup := false) -> void:
	if back_to_cup and cup_shown != "":
		show_course_grid(for_mode, alone, cup_shown)
	else:
		_swap(CupGrid.new(for_mode, alone))


## A cup's courses, or the ones you've built (CourseGrid.YOURS).
func show_course_grid(for_mode: String, alone: bool, cup: String) -> void:
	_swap(CourseGrid.new(for_mode, alone, cup))


## Two on this phone set themselves up first: player 1's driver and kart,
## then player 2's. After that `go` shows the cups (or the courses, for a
## single race) and Back from them returns to player 2's kart page. Back from
## player 1's first page goes to the Multiplayer menu.
func show_two_setup(go: Callable) -> void:
	var skip := not driver_picker_step()
	var back := show_multiplayer
	two_setup_end = func() -> void: _setup_step(3, go, back, false, true, skip)
	_setup_step(1 if skip else 0, go, back, false, true, skip)


## Pick a driver, then a kart, then `go` starts the race. Back goes to
## `back`. With `ai` it's a race against the AI and the kart picker has the
## difficulty row. With `two` it's as show_kart_picker(). With `two`, it's
## player 1's driver and kart, then player 2's, and back goes back one step
## each time. With `skip_driver` it goes straight to the karts with the
## drivers picked last time, which the kart picker's driver card changes.
func show_race_setup(go: Callable, back: Callable, ai := false, two := false, skip_driver := false, destination := "") -> void:
	skip_driver = skip_driver or not driver_picker_step()
	_setup_step(1 if skip_driver else 0, go, back, ai, two, skip_driver, destination)


## One step of show_race_setup(): 0 is player 1's driver, 1 their kart, 2
## player 2's driver and 3 their kart. With `skip` the driver steps are left
## out both ways.
func _setup_step(step: int, go: Callable, back: Callable, ai: bool, two: bool, skip := false, destination := "") -> void:
	var to := func(n: int) -> Callable:
		return func() -> void: _setup_step(n, go, back, ai, two, skip, destination)
	match step:
		0, 2:
			var second := step == 2
			var next: Callable = to.call(step + 1)
			var pick := func(key: String) -> void:
				set_driver_choice(key, second)
				next.call()
			show_driver_picker(pick, back if step == 0 else to.call(step - 1), 2 if second else (1 if two else 0), to.call(step))
		1:
			var after: Callable = (to.call(3) if skip else to.call(2)) if two else go
			var picker := KartPicker.new(after, back if skip else to.call(0), ai, 1 if two else 0)
			picker.destination = destination
			picker.here = to.call(1)
			_swap(picker)
		_:
			var picker := KartPicker.new(go, to.call(1) if skip else to.call(2), false, 2)
			picker.here = to.call(3)
			_swap(picker)


## Pick a driver: `go` is called with the pick key, Back goes to `back`.
## `for_player` is 1 or 2 when two are picking, or 0. "New driver" makes one
## (see show_new_driver()) and comes back to `here`.
func show_driver_picker(go: Callable, back: Callable, for_player := 0, here := Callable()) -> void:
	var second := for_player == 2
	var taken := driver_choice() if second else ""
	var make_new := Callable()
	if here.is_valid():
		make_new = func() -> void: show_new_driver(second, here)
	_swap(DriverPicker.new(go, back, driver_choice(second), taken, for_player, make_new))


## Pick a kart, then `go` starts the race. Back goes to `back`. With `ai`,
## it's a race against the AI and you pick how good they are too. With `two`,
## it's two on this phone: player 1 picks, then player 2 does, and back from
## player 2 goes to player 1 again.
func show_kart_picker(go: Callable, back: Callable, ai := false, two := false) -> void:
	if not two:
		_swap(KartPicker.new(go, back, ai))
		return
	var again := show_kart_picker.bind(go, back, ai, true)
	var second := func() -> void: _swap(KartPicker.new(go, again, false, 2))
	_swap(KartPicker.new(second, back, ai, 1))


## Starts a Grand Prix, of one of the game's cups by its id, or of a cup of
## your own (as CupDesign.to_cup() makes it). With `two`, it's for two on this
## phone in split screen, and no AI driver gets either player's kart.
func start_grand_prix(which: Variant, two := false) -> void:
	mode = MODE_GRAND_PRIX
	versus = false
	came_from_editor = false
	course_back = Callable()
	racing_alone = false
	grand_prix = GrandPrix.new(which)
	grand_prix.two = two
	grand_prix.player_kart = kart_choice()
	grand_prix.player_driver = driver_choice()
	grand_prix.people = [player_name()]
	if two:
		grand_prix.player_two_kart = player_two_kart()
		grand_prix.player_two_driver = driver_choice(true)
		grand_prix.people = [player_one_name(), player_two_name()]
	# Everyone keeps the same kart for the whole cup.
	var leave_out := [grand_prix.player_kart]
	if two:
		leave_out.append(grand_prix.player_two_kart)
	var field := ai_field(2 if two else 1)
	grand_prix.drivers = field
	grand_prix.karts = draw_karts(field, leave_out)
	grand_prix.ranks = draw_ranks(field)
	grand_prix.difficulty = difficulty()
	grand_prix.weather = weather()
	grand_prix.time = time_of_day()
	# A cup of yours made with No or Some items keeps them, the rest follow
	# Race options.
	grand_prix.items = Powerups.clean(which.items) if which is Dictionary and which.get("items") is Array else items()
	grand_prix.reversed = reversed()
	grand_prix.mirrored = mirrored()
	show_race(grand_prix.track_path())


## Called when you move on from a Grand Prix race's results. `order` is
## everyone's names, winner first.
## After the cup's last race the podium comes first. Online the host's
## results come in through show_net_standings() instead.
func finish_grand_prix_race(order: Array) -> void:
	grand_prix.add_results(order)
	if grand_prix.finished() and _screen is Race and not net.is_online():
		(_screen as Race).show_podium(grand_prix)
		return
	show_grand_prix_standings()


func show_grand_prix_standings() -> void:
	_swap(GrandPrixStandings.new(grand_prix))


func next_grand_prix_race() -> void:
	show_race(grand_prix.track_path())


## Starts a time trial, practice or a race against the AI on this course.
## From the track editor, leaving the race goes back there.
func start_course(for_mode: String, path: String, from_editor := false, back := Callable()) -> void:
	course_back = back
	came_from_editor = from_editor
	if from_editor or back.is_valid():
		racing_alone = true
	match for_mode:
		MODE_TIME_TRIAL:
			start_time_trial(path)
		MODE_PRACTICE:
			start_practice(path)
		_:
			start_race(path)


func start_time_trial(path: String) -> void:
	mode = MODE_TIME_TRIAL
	show_race(path)


func start_practice(path: String) -> void:
	mode = MODE_PRACTICE
	show_race(path)


func start_race(path: String) -> void:
	mode = MODE_RACE
	show_race(path)


## The track editor, with the course you were last working on.
func show_track_editor() -> void:
	came_from_editor = false
	_swap(TrackEditor.new("", _creation_back))


## The driver screen. Done goes to `done`, or the Editors menu.
func show_driver(done := Callable()) -> void:
	var builder := DriverBuilder.new()
	builder.done = done
	_swap(builder)


## Makes a new driver on the driver screen, starting from the Racer with a
## name of its own, for player 1 or player 2 with `second`. Your own driver
## is left as it is. Done saves the new one with your drivers, picks it for
## that player and goes to `done`, under a name of its own if a saved one
## has its name. If Save was used, Done saves over that file and picks it.
## Done with nothing changed and nothing saved saves nothing.
func show_new_driver(second: bool, done: Callable) -> void:
	var fresh := roster_driver("racer")
	fresh.name = new_driver_name()
	var untouched := fresh.to_dict()
	var builder := DriverBuilder.new()
	builder.start = fresh
	builder.made = func(made: CharacterDesign) -> void:
		var path := ""
		if builder.made_path != "":
			path = made.save(builder.made_path)
		elif made.to_dict() != untouched:
			made.name = unique_driver_name(made.name)
			path = made.save()
		if path != "":
			set_driver_choice(CharacterDesign.SAVED_KEY + path.get_file().get_basename(), second)
		done.call()
	_swap(builder)


## "Driver 2", "Driver 3" and so on, the first with no saved driver's file.
func new_driver_name() -> String:
	return unique_driver_name("Driver", 2)


## `wanted` if no saved driver has its file, or else "<wanted> 2", "<wanted>
## 3" and so on, counting from `from`.
func unique_driver_name(wanted: String, from := 0) -> String:
	wanted = wanted.strip_edges()
	if wanted == "":
		wanted = "Driver"
	var taken := func(driver_name: String) -> bool:
		return FileAccess.file_exists("%s/%s.json" % [CharacterDesign.SAVE_DIR, CharacterDesign.file_name_for(driver_name)])
	if from == 0 and not taken.call(wanted):
		return wanted
	var n := maxi(from, 2)
	while taken.call("%s %d" % [wanted, n]):
		n += 1
	return "%s %d" % [wanted, n]


func show_settings() -> void:
	_swap(SettingsScreen.new())


func show_about() -> void:
	_swap(AboutScreen.new())


## The race can take a moment to appear (longer the first time, while shaders
## compile), so "Loading" goes up first and the race takes it down once it's
## on screen.
func show_race(path := "") -> void:
	if _loading != null:
		return
	if path != "":
		track_path = path
	# Online races use the host's roster. Offline, check the karts picked for
	# this race, including the cup's choices when carrying on a Grand Prix.
	if not net.is_online() or net.setup.is_empty():
		if not chosen_design().problems().is_empty() or (race_split() != SOLO and not player_two_design().problems().is_empty()):
			show_garage()
			return
	await _load_course(track_path, false)


## Read the course between the first two frames so the conditions are on
## screen while the scenery and karts are built. A screen change cancels either wait.
func _load_course(path: String, test: bool, event := {}, attempt := {}) -> void:
	if _loading != null:
		return
	show_loading(true, path)
	var loading := _loading
	await get_tree().process_frame
	if _loading == null or _loading != loading:
		return
	var track := TrackPath.load_file(path)
	var conditions := Conditions.clear_day() if test or not event.is_empty() else Race.conditions_for(track, mode)
	loading.show_course(track, conditions)
	await get_tree().process_frame
	if _loading == null or _loading != loading:
		return
	if test:
		var drive := TestDrive.new()
		drive.track = track
		_swap(drive)
	else:
		var race := Race.new()
		race.track = track
		race.conditions = conditions
		race.weekly_event = event
		race.weekly_attempt = attempt
		_swap(race)


## Keeps this as the kart you're working on, here and on disk.
func keep_design(new_design: KartDesign) -> void:
	design = new_design.duplicate_design()
	var file := FileAccess.open(CURRENT_KART, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(design.to_dict(), "\t"))


## Keeps this as your driver, here and on disk.
func keep_character(who: CharacterDesign) -> void:
	character = who.duplicate_design()
	var file := FileAccess.open(CURRENT_DRIVER, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(character.to_dict(), "\t"))


## The driver for one of the AI karts, by roster file name, or by pick key
## for one of your own drivers ("own" or "saved:<file>").
func roster_driver(key: String) -> CharacterDesign:
	if key == CharacterDesign.OWN_KEY or key.begins_with(CharacterDesign.SAVED_KEY):
		return CharacterDesign.for_key(key)
	var path := "%s/%s.json" % [ROSTER, key]
	return CharacterDesign.load_file(path) if FileAccess.file_exists(path) else Kart.default_driver()


## Every stock driver's file name, the starting driver first.
func stock_driver_keys() -> Array[String]:
	var keys: Array[String] = ["racer"]
	keys.append_array(ai_driver_keys())
	return keys


## Who player 1 races as, or player 2 with `second`, as a pick key (see
## CharacterDesign.for_key()). Player 1 starts as your own driver, player 2
## as the first stock driver player 1 hasn't got.
func driver_choice(second := false) -> String:
	var key := str(settings.get_value("race", "player_two_driver" if second else "driver", ""))
	if _driver_there(key):
		return key
	if not second:
		return CharacterDesign.OWN_KEY
	var first := driver_choice()
	for stock in stock_driver_keys():
		if CharacterDesign.STOCK_KEY + stock != first:
			return CharacterDesign.STOCK_KEY + stock
	return CharacterDesign.OWN_KEY


func set_driver_choice(key: String, second := false) -> void:
	set_setting("race", "player_two_driver" if second else "driver", key)


## Whether a pick key is for a driver that's still there.
func _driver_there(key: String) -> bool:
	if key == CharacterDesign.OWN_KEY:
		return true
	if key.begins_with(CharacterDesign.SAVED_KEY):
		return FileAccess.file_exists("%s/%s.json" % [CharacterDesign.SAVE_DIR, key.trim_prefix(CharacterDesign.SAVED_KEY)])
	if key.begins_with(CharacterDesign.STOCK_KEY):
		return stock_driver_keys().has(key.trim_prefix(CharacterDesign.STOCK_KEY))
	return false


## The pick key player 1 (0) or player 2 (1) races as. In a Grand Prix it's
## the one they started the cup with.
func race_driver_key(player: int) -> String:
	if mode == MODE_GRAND_PRIX and grand_prix != null:
		var kept := grand_prix.player_two_driver if player == 1 else grand_prix.player_driver
		if kept != "":
			return kept
	return driver_choice(player == 1)


## The driver player 1 (0) or player 2 (1) races as, a copy to race with.
func race_driver(player: int) -> CharacterDesign:
	return CharacterDesign.for_key(race_driver_key(player))


## The AI drivers for a race with `people` players, drawn at random to fill
## the rest of the grid. They're roster keys, plus pick keys for your own
## drivers when the AI can use them (Settings). Nobody's a driver a player
## picked or looks just like, and the Racer can be drawn in their place
## unless a player looks just like the Racer.
func ai_field(people: int) -> Array[String]:
	var taken: Array[String] = []
	var looks := []
	for player in people:
		var key := race_driver_key(player)
		taken.append(key.trim_prefix(CharacterDesign.STOCK_KEY))
		looks.append(race_driver(player).to_dict())
	var pool := ai_candidates(taken, looks)
	var roster := ai_driver_keys()
	var stock := pool.filter(func(key: String) -> bool: return roster.has(key))
	if stock.size() < roster.size() and not taken.has("racer") and not looks.has(roster_driver("racer").to_dict()):
		pool.append("racer")
	pool.shuffle()
	pool.resize(mini(pool.size(), maxi(Race.KARTS - people, 0)))
	return pool


## Whether the AI can race as your own and saved drivers (Settings).
func ai_own_drivers() -> bool:
	return settings.get_value("race", "ai_own_drivers", false)


## Whether the AI can race in your garage kart and saved karts (Settings).
func ai_own_karts() -> bool:
	return settings.get_value("race", "ai_own_karts", false)


## Every driver the AI can be, before the draw: the stock drivers, then with
## ai_own_drivers() the driver screen's one and the saved ones. Leaves out
## keys in `taken`, anyone who looks like one of `looks` (driver dicts) and
## any of your own that look like one already in.
func ai_candidates(taken: Array = [], looks: Array = []) -> Array[String]:
	var keys := ai_driver_keys()
	if ai_own_drivers():
		keys.append(CharacterDesign.OWN_KEY)
		for entry in CharacterDesign.saved_drivers():
			keys.append(entry.key)
	var seen := looks.duplicate()
	var out: Array[String] = []
	for key in keys:
		var look := roster_driver(key).to_dict()
		if taken.has(key) or seen.has(look):
			continue
		seen.append(look)
		out.append(key)
	return out


## Swaps any saved driver in the Grand Prix field that's been deleted since
## the cup started for a stock one nobody's using, keeping its kart and rank.
func refresh_grand_prix_field() -> void:
	if grand_prix == null:
		return
	var people := 2 if grand_prix.two else 1
	var taken: Array[String] = []
	var looks := []
	for player in people:
		taken.append(race_driver_key(player).trim_prefix(CharacterDesign.STOCK_KEY))
		looks.append(race_driver(player).to_dict())
	# A saved kart that's gone or can't race any more becomes a stock one.
	var used := [grand_prix.player_kart]
	if grand_prix.two:
		used.append(grand_prix.player_two_kart)
	used.append_array(grand_prix.karts.values())
	for driver in grand_prix.karts:
		var kart: String = grand_prix.karts[driver]
		if kart == OWN_KART and not design.problems().is_empty() or kart.begins_with(KartDesign.SAVED_KEY) and not _saved_kart_ok(kart):
			# A stock kart nobody has, or any stock one when they're all taken.
			var free := stock_keys().filter(func(k): return not used.has(k))
			grand_prix.karts[driver] = (free if not free.is_empty() else stock_keys()).pick_random()
			used.append(grand_prix.karts[driver])
	for i in grand_prix.drivers.size():
		var key := grand_prix.drivers[i]
		if not key.begins_with(CharacterDesign.SAVED_KEY) or _driver_there(key):
			continue
		var spare := ""
		var spares := ai_driver_keys()
		spares.append("racer")
		for stock in spares:
			if not grand_prix.drivers.has(stock) and not taken.has(stock) and not looks.has(roster_driver(stock).to_dict()):
				spare = stock
				break
		if spare == "":
			continue
		grand_prix.drivers[i] = spare
		grand_prix.karts[spare] = grand_prix.karts.get(key, DEFAULT_STOCK)
		grand_prix.ranks[spare] = grand_prix.ranks.get(key, i)
		grand_prix.karts.erase(key)
		grand_prix.ranks.erase(key)


func player_name() -> String:
	var name: String = settings.get_value("player", "name", "")
	return name if name.strip_edges() != "" else "You"


## The 8 colours to pick a player tag from, bright with white text on top.
## The first is player 1's, the second player 2's.
const TAG_COLOURS := [Color("#4fa8ff"), Color("#ffa63d"), Color("#e5484d"), Color("#3fb950"),
	Color("#a371f7"), Color("#e8559f"), Color("#17b8b0"), Color("#d4a017")]


## The saved tag colour pick, 0 to 7. A missing or bad one is the first.
func tag_pick() -> int:
	var pick: Variant = settings.get_value("player", "tag_colour", 0)
	if typeof(pick) == TYPE_FLOAT and pick == floorf(pick):
		pick = int(pick)
	if typeof(pick) != TYPE_INT or pick < 0 or pick >= TAG_COLOURS.size():
		return 0
	return pick


func set_tag_pick(pick: int) -> void:
	set_setting("player", "tag_colour", clampi(pick, 0, TAG_COLOURS.size() - 1))


## The tag colour of a player on this phone, 0 or 1. Player 2 keeps the second
## colour, or the next one along if player 1 picked it.
func tag_colour(person: int) -> Color:
	if person <= 0:
		return TAG_COLOURS[tag_pick()]
	return TAG_COLOURS[1 if tag_pick() != 1 else 0]


## A tag colour from someone's info, or `fallback` when they sent none or a bad one.
static func tag_from_info(info: Dictionary, fallback: Color) -> Color:
	var pick: Variant = info.get("tag", -1)
	if typeof(pick) == TYPE_FLOAT and pick == floorf(pick):
		pick = int(pick)
	if typeof(pick) != TYPE_INT or pick < 0 or pick >= TAG_COLOURS.size():
		return fallback
	return TAG_COLOURS[pick]


## Player 1's name with two on one phone, where "You" wouldn't say which.
func player_one_name() -> String:
	var name: String = str(settings.get_value("player", "name", "")).strip_edges()
	return name if name != "" else "Player 1"


## The name other people see online. "You" would only confuse them, so
## without a name set, it's the phone's.
func online_name() -> String:
	var name: String = settings.get_value("player", "name", "")
	if name.strip_edges() != "":
		return name
	var model := OS.get_model_name()
	return model if model != "" and model != "GenericDevice" else "A racer"


## What a game this phone hosts is called, in other people's lists.
func game_name() -> String:
	return "%s's game" % online_name()


## How the screen is shared in the next race (SOLO, SIDE_BY_SIDE or
## FACE_TO_FACE).
func split() -> String:
	var mode: String = settings.get_value("race", "split", SOLO)
	return mode if mode in [SOLO, SIDE_BY_SIDE, FACE_TO_FACE] else SOLO


func players() -> int:
	return 1 if split() == SOLO else 2


## How the screen is shared in the race about to start. Only single races and
## Grand Prix cups started for two can be for two. Everything else is
## for one player.
func race_split() -> String:
	if mode == MODE_GRAND_PRIX:
		return split() if grand_prix != null and grand_prix.two else SOLO
	return split() if mode == MODE_RACE and not racing_alone else SOLO

## Which kart player 2 drives: a stock kart by its file name, or the one in
## the garage (OWN_KART).
func player_two_kart() -> String:
	var key := stock_id(settings.get_value("race", "player_two", PLAYER_TWO_STOCK))
	if key == OWN_KART and design.problems().is_empty():
		return key
	if _saved_kart_ok(key):
		return key
	return key if stock_keys().has(key) else PLAYER_TWO_STOCK


## Player 2's kart. In a Grand Prix it's the one they started the cup with.
func player_two_design() -> KartDesign:
	var key := player_two_kart()
	if mode == MODE_GRAND_PRIX and grand_prix != null and grand_prix.player_two_kart != "":
		key = grand_prix.player_two_kart
	return kart_design(key)


## Player 2's name, for two on one phone. It's "Player 2" until they give
## one, or if it's the same as player 1's, and never the same as player 1's,
## since a Grand Prix keeps the points by name.
func player_two_name() -> String:
	var one := player_one_name()
	var name := str(settings.get_value("player", "name_two", "")).strip_edges()
	if name == "" or name == one:
		name = "Player 2"
	if name == one:
		name = "Player Two"
	return name


## A stock kart id, with an old one swapped for its new id.
func stock_id(key: String) -> String:
	return OLD_STOCK.get(key, key)


## The stock karts' file names, without .json, in order.
func stock_keys() -> Array[String]:
	var keys: Array[String] = []
	for file in DirAccess.get_files_at(STOCK):
		if file.ends_with(".json"):
			keys.append(file.get_basename())
	keys.sort()
	return keys


func stock_kart(key: String) -> KartDesign:
	return KartDesign.load_file("%s/%s.json" % [STOCK, stock_id(key)])


## Swaps old stock kart ids in the settings for the new ones and saves, once.
func _move_old_stock() -> void:
	var moved := false
	for key in ["kart", "player_two"]:
		var old: String = str(settings.get_value("race", key, ""))
		if OLD_STOCK.has(old):
			settings.set_value("race", key, OLD_STOCK[old])
			moved = true
	if moved:
		save_settings()


## The AI drivers, by their file names in the roster. The Racer is yours.
func ai_driver_keys() -> Array[String]:
	var keys: Array[String] = []
	for file in DirAccess.get_files_at(ROSTER):
		if file.ends_with(".json") and file != "racer.json":
			keys.append(file.get_basename())
	keys.sort()
	return keys


## Every kart the AI can be dealt: the stock ones, then with ai_own_karts()
## the garage kart and saved karts that can race (the kart picker's list).
func ai_kart_keys() -> Array[String]:
	var keys := stock_keys()
	if ai_own_karts():
		for entry in KartPicker.own_karts():
			if entry[1].problems().is_empty():
				keys.append(entry[0])
	return keys


## Deals a random kart (see ai_kart_keys()) to each of these drivers, as
## { driver: kart }. Nobody gets the same kart as anyone else while there are
## enough to go around, and nobody gets one in `leave_out` (like the kart a
## player picked).
func draw_karts(drivers: Array, leave_out: Array = []) -> Dictionary:
	var pool := ai_kart_keys()
	var deck: Array[String] = []
	var out := {}
	for driver in drivers:
		if deck.is_empty():
			deck = pool.filter(func(k): return not leave_out.has(k))
			if deck.is_empty():
				deck = stock_keys()
			deck.shuffle()
		out[driver] = deck.pop_back()
	return out


## Shuffles the AI drivers' pecking order, as { driver: rank }, with 0 the
## quickest (see Difficulty). It's drawn fresh for every race, or once for a
## Grand Prix, so it isn't always the same driver making life hard.
func draw_ranks(drivers: Array) -> Dictionary:
	var order := drivers.duplicate()
	order.shuffle()
	var out := {}
	for i in order.size():
		out[order[i]] = i
	return out


## Which kart you race in: OWN_KART for the one from the garage, or a stock
## kart's key.
func kart_choice() -> String:
	if quick_race:
		return DEFAULT_STOCK
	var key := stock_id(settings.get_value("race", "kart", OWN_KART))
	if key.begins_with(KartDesign.SAVED_KEY):
		# A saved kart that's since been deleted or can't race.
		if _saved_kart_ok(key):
			return key
		return OWN_KART if design.problems().is_empty() else DEFAULT_STOCK
	return key if key == OWN_KART or stock_keys().has(key) else OWN_KART


## The kart for a pick key: the garage kart, a saved one or a stock one. A
## saved one that's gone is the default stock kart.
func kart_design(key: String) -> KartDesign:
	if key == OWN_KART:
		return design
	var path := KartDesign.path_for_key(key)
	if path != "":
		return KartDesign.load_file(path) if FileAccess.file_exists(path) else stock_kart(DEFAULT_STOCK)
	return stock_kart(key)


## Whether a saved kart pick is still there and can race.
func _saved_kart_ok(key: String) -> bool:
	var path := KartDesign.path_for_key(key)
	if path == "" or not FileAccess.file_exists(path):
		return false
	var saved := KartDesign.load_file(path)
	return saved != null and saved.problems().is_empty()


func set_kart_choice(key: String) -> void:
	set_setting("race", "kart", key)


## How good the AI drivers are in races and Grand Prix cups (see Difficulty).
func difficulty() -> String:
	if quick_race:
		return "easy"
	var level: String = settings.get_value("race", "difficulty", Difficulty.DEFAULT)
	return level if Difficulty.LEVELS.has(level) else Difficulty.DEFAULT


func set_difficulty(level: String) -> void:
	set_setting("race", "difficulty", level)


## The weather and time of day picked for races, or the course defaults.
func weather() -> String:
	if quick_race:
		return "clear"
	var pick: String = settings.get_value("race", "weather", Conditions.RANDOM)
	return pick if Conditions.WEATHER_PICKS.has(pick) else Conditions.RANDOM


func set_weather(pick: String) -> void:
	set_setting("race", "weather", pick)


func time_of_day() -> String:
	if quick_race:
		return "day"
	var pick: String = settings.get_value("race", "time", Conditions.RANDOM)
	return pick if Conditions.TIME_PICKS.has(pick) else Conditions.RANDOM


func set_time_of_day(pick: String) -> void:
	set_setting("race", "time", pick)


## The items choice for races (see Powerups.ITEM_PICKS).
func items_choice() -> String:
	var pick := str(settings.get_value("race", "items", Powerups.ALL_ITEMS))
	return pick if Powerups.ITEM_PICKS.has(pick) else Powerups.ALL_ITEMS


func set_items_choice(pick: String) -> void:
	set_setting("race", "items", pick)


## The power-ups turned on for Some items, all of them until some are picked.
func items_picked() -> Array[String]:
	return Powerups.clean(settings.get_value("race", "items_picked", Powerups.kinds()))


func set_items_picked(kinds: Array) -> void:
	set_setting("race", "items_picked", Array(Powerups.clean(kinds)))


## The power-ups races have, from the items choice. Empty is no items.
func items() -> Array[String]:
	match items_choice():
		Powerups.NO_ITEMS:
			return []
		Powerups.SOME_ITEMS:
			return items_picked()
	return Powerups.kinds()


## Reverse and mirrored, for races and the whole cup.
func reversed() -> bool:
	if quick_race:
		return false
	return bool(settings.get_value("race", "reversed", false))


func set_reversed(on: bool) -> void:
	set_setting("race", "reversed", on)


func mirrored() -> bool:
	if quick_race:
		return false
	return bool(settings.get_value("race", "mirrored", false))


func set_mirrored(on: bool) -> void:
	set_setting("race", "mirrored", on)


## Whether time trials show your best lap's ghost.
func time_trial_ghost() -> bool:
	return bool(settings.get_value("race", "ghost", true))


func set_time_trial_ghost(on: bool) -> void:
	set_setting("race", "ghost", on)


## How much the game draws, "low", "medium", "high" or "ultra" (see Graphics).
func graphics() -> String:
	var level: String = settings.get_value("display", "graphics", Graphics.DEFAULT)
	return level if Graphics.LEVELS.has(level) else Graphics.DEFAULT


func set_graphics(level: String) -> void:
	set_setting("display", "graphics", level)
	Graphics.level = level
	if is_inside_tree():
		Graphics.apply_to(get_tree().root)


## How each person steers on a touch screen, "stick" or "buttons" (see
## TouchControls.STEERING), 0 for player 1.
func steering(person: int) -> String:
	return settings.get_value("controls", "player_%d" % (person + 1), "stick")


func set_steering(person: int, how: String) -> void:
	set_setting("controls", "player_%d" % (person + 1), how)


## Whether each person's kart drives forward by itself (see AutoGo), 0 for
## player 1.
func auto_go(person: int) -> bool:
	return bool(settings.get_value("controls", "auto_go_%d" % (person + 1), false))


func set_auto_go(person: int, on: bool) -> void:
	set_setting("controls", "auto_go_%d" % (person + 1), on)


## Whether controllers shake (see Rumble).
func rumble() -> bool:
	return bool(settings.get_value("controls", "rumble", true))


## How big the touch controls are, "small", "medium" or "large" (see
## TouchControls.SIZES), for everyone.
func touch_size() -> String:
	var pick: String = settings.get_value("controls", "touch_size", "medium")
	return pick if TouchControls.SIZES.has(pick) else "medium"


func set_touch_size(pick: String) -> void:
	set_setting("controls", "touch_size", pick)


## How far up the screen the touch controls sit on your own, as a share of
## its height from the bottom (see TouchControls.height_for()).
func touch_height() -> float:
	var picked = settings.get_value("controls", "touch_height", TouchControls.HEIGHT)
	if not (picked is float or picked is int):
		return TouchControls.HEIGHT
	return clampf(float(picked), TouchControls.HEIGHT_LOWEST, TouchControls.HEIGHT_HIGHEST)


func set_touch_height(picked: float) -> void:
	set_setting("controls", "touch_height", picked)


## The camera view each person last used (see RaceCamera), 0 for player 1.
func camera_view(person: int) -> String:
	return settings.get_value("camera", "player_%d" % (person + 1), "chase")


func set_camera_view(person: int, view: String) -> void:
	set_setting("camera", "player_%d" % (person + 1), view)


## The single player's mirror in first person, hood and bumper views.
func rear_view_mirror() -> bool:
	return settings.get_value("camera", "rear_view_mirror", true)


func set_rear_view_mirror(shown: bool) -> void:
	set_setting("camera", "rear_view_mirror", shown)


## How each person's map in the corner of a race shows (see CourseMap.MODES),
## 0 for player 1.
func map_view(person: int) -> String:
	return settings.get_value("map", "player_%d" % (person + 1), "outline")


func set_map_view(person: int, mode: String) -> void:
	set_setting("map", "player_%d" % (person + 1), mode)


## The kart you race in, from your choice. In a Grand Prix it's the one you
## started the cup with.
func chosen_design() -> KartDesign:
	var key := kart_choice()
	if mode == MODE_GRAND_PRIX and grand_prix != null and grand_prix.player_kart != "":
		key = grand_prix.player_kart
	return kart_design(key)


## Whether starting a race asks for a driver before the kart (Settings).
func driver_picker_step() -> bool:
	return settings.get_value("race", "driver_picker", true)


func show_fps() -> bool:
	return settings.get_value("display", "show_fps", false)


## The volume of the Music, Effects or one of the buses under Effects, 0 to 1.
func volume(bus: String) -> float:
	return settings.get_value("sound", bus.to_lower(), 0.8 if bus == Sounds.MUSIC_BUS else 1.0)


func set_volume(bus: String, value: float) -> void:
	set_setting("sound", bus.to_lower(), value)
	Sounds.set_volume(bus, value)


func set_setting(section: String, key: String, value: Variant) -> void:
	settings.set_value(section, key, value)
	settings.save(SETTINGS)


## Saves the settings after something's changed them, like new bindings.
## Whether the welcome is still to be shown.
func welcome_due() -> bool:
	return not bool(settings.get_value("app", "welcomed", false))


## Saves that the welcome has been shown.
func welcomed() -> void:
	settings.set_value("app", "welcomed", true)
	save_settings()


## Whether there's a saved kart, driver, course or cup from before.
func _has_saves() -> bool:
	if FileAccess.file_exists(CURRENT_KART) or FileAccess.file_exists(CURRENT_DRIVER):
		return true
	for folder in ["karts", "drivers", "courses", "cups"]:
		var dir := DirAccess.open("user://" + folder)
		if dir != null and not dir.get_files().is_empty():
			return true
	return false


func save_settings() -> void:
	settings.save(SETTINGS)


func is_loading() -> bool:
	return _loading != null


## Leave queued pictures and any waiting for readback until the menus return.
func pictures_paused() -> bool:
	return is_loading() or _screen is Race or _screen is TestDrive


func show_loading(on: bool, course := "") -> void:
	if on and _loading == null:
		_loading_since = Time.get_ticks_msec()
		_loading = LoadingScreen.new(course)
		add_child(_loading)
	elif not on and _loading != null:
		print("Loading took %d ms" % (Time.get_ticks_msec() - _loading_since))
		_loading.queue_free()
		_loading = null


func loading_frame(screen: Node, frame: int) -> void:
	if _loading == null or screen != _screen:
		return
	if frame == Race.FRAMES_BEFORE_COUNTDOWN:
		show_loading(false)
	else:
		if _warm_effects and screen is Race:
			_loading.warm_effects(screen, frame, _warmed_effects)
		_loading.drawn(frame, Race.FRAMES_BEFORE_COUNTDOWN)


func _swap(next: Node) -> void:
	if not next is Race and not next is TestDrive:
		show_loading(false)
	if quick_race and not next is Race:
		quick_race = false
		course_back = Callable()
	# Nothing's paused on a new screen.
	get_tree().paused = false
	if _screen != null:
		_screen.queue_free()
	_screen = next
	# A race starts with its cup's tune and the menus with theirs, then both
	# shuffle. In a race each tune plays twice through (see Sounds.RACE_PLAYS).
	# The splash is quiet.
	if next is Race:
		Sounds.music(Sounds.race_tune(Tracks.id_of(track_path)), true, true)
	elif not next is SplashScreen:
		Sounds.music("menu")
	_set_portrait(next is Race and race_split() == FACE_TO_FACE)
	_host.add_child(next)
	# Menus fade in over the backdrop, races and the splash just appear. The
	# backdrop's hidden first, as it would cover a race.
	if _fade_back != null:
		_fade_back.visible = false
		if not next is Race and not next is SplashScreen:
			UiMotion.open_screen(next, _fade_back)
	# With a controller in hand, the new screen's first button is picked out.
	if not next is Race:
		PadFocus.focus_first.call_deferred(next)


## Face to face races are played in portrait. Everything else is landscape.
func _set_portrait(on: bool) -> void:
	if on == _portrait:
		return
	_portrait = on
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT if on else DisplayServer.SCREEN_SENSOR_LANDSCAPE)


func _go_back() -> void:
	if is_loading():
		return
	# With a window open over the screen, Back only closes that window.
	if close_popup():
		return
	if _screen != null and _screen.has_method("go_back"):
		_screen.go_back()
	else:
		show_menu()


## Closes the topmost popup or dialog open over the screen, as Cancel would,
## and says whether there was one.
func close_popup() -> bool:
	if _screen == null:
		return false
	var top: Window = null
	for window in _screen.find_children("*", "Window", true, false):
		if window.visible and (window is Popup or window is AcceptDialog):
			top = window
	if top == null:
		return false
	top.hide()
	if top is AcceptDialog:
		top.canceled.emit()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


## Hides the mouse pointer on computers while it isn't being used: straight
## away when a controller or the keys are used, and after a moment of not
## moving during a race that isn't paused. Moving or clicking brings it back.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_mouse_still = 0.0
		_show_mouse(true)
	elif event is InputEventKey or event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.3):
		_mouse_still = MOUSE_HIDE_AFTER
		_show_mouse(false)


func _process(delta: float) -> void:
	_mouse_still += delta
	if _mouse_still > MOUSE_HIDE_AFTER and is_instance_valid(_screen) and _screen is Race and not get_tree().paused:
		_show_mouse(false)


func _show_mouse(on: bool) -> void:
	if OS.has_feature("mobile"):
		return
	var mode := Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_go_back()
