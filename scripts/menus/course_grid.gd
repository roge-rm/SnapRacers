class_name CourseGrid
extends Control

## A cup's courses as big layout cards, to pick one for a single race, a time
## trial, practice or a race for two. Each says how long a lap is and what's
## waiting on it, and in a time trial your record too. For two the players
## have picked their karts already, so tapping a course starts the race. It shows your own
## courses the same way, and a card to add one you've been
## sent.

const CreationSort = preload("res://scripts/ui/creation_sort.gd")

## The cup id for the courses you've built.
const YOURS := "yours"
const GAP := 16

var mode := Game.MODE_RACE
var alone := false
var cup := ""

var _grid: GridContainer
var _column: VBoxContainer


func _init(for_mode := Game.MODE_RACE, for_one := false, cup_id := "") -> void:
	mode = for_mode
	alone = for_one
	cup = cup_id


## The courses you've built that are finished, by file.
static func your_courses() -> Array:
	return CourseDesign.saved().filter(func(p: String) -> bool:
		var text := FileAccess.get_file_as_string(p)
		return CourseDesign.problem_now(text, CourseDesign.problem_key(text)) == "")


## Filed apart from the other course pages in the pad's memory.
func focus_key() -> String:
	return "CourseGrid/%s/%s/%s" % [mode, alone, cup]


func _ready() -> void:
	Game.cup_shown = cup
	var paths := []
	var title := "Your courses"
	var colour := MenuStyle.ACCENT
	if cup == YOURS:
		paths = your_courses()
	else:
		var found := GrandPrix.cup_by_id(cup)
		paths = found.get("paths", [])
		title = found.get("name", "Courses")
		colour = Color(found.get("colour", MenuStyle.ACCENT.to_html())).lightened(0.3)
	var width := maxf(get_viewport_rect().size.x - 80.0, 600.0)
	_column = MenuStyle.page(self, title, go_back, width, true)
	var column := _column
	_grid = GridContainer.new()
	# Yours are as wide as a cup's four, however many there are.
	_grid.columns = 4 if cup == YOURS else clampi(paths.size(), 1, 4)
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	column.add_child(_grid)
	var card_width := (width - GAP * (_grid.columns - 1)) / _grid.columns
	for path in paths:
		var card := _course_card(path, colour)
		card.custom_minimum_size.x = card_width
		_grid.add_child(card)
	if cup == YOURS:
		if paths.size() > 1:
			MenuStyle.page_action(column, CreationSort.button(CreationSort.reorder.bind(_grid)))
			CreationSort.reorder(_grid)
		var add := MenuCard.new()
		add.set_meta("add", true)
		add.content.alignment = BoxContainer.ALIGNMENT_CENTER
		add.plus()
		add.line("Add a course")
		add.line("From a code or a file", false)
		add.custom_minimum_size.x = card_width
		add.tapped.connect(func() -> void:
			AddWindow.open(self, "Add a course").done.connect(func(any_added: bool) -> void:
				if any_added:
					Game.show_course_grid(mode, alone, cup)))
		_grid.add_child(add)
	# The margins grow to clear a camera hole, which changes the room.
	var margin := MenuStyle.page_margin(column)
	margin.resized.connect(_fit)
	margin.theme_changed.connect(_fit)
	_fit()
	PadFocus.focus_first(_grid)


## Cards share the room inside the margins evenly.
func _fit() -> void:
	var width := maxf(MenuStyle.page_room(_column), 600.0)
	_column.custom_minimum_size.x = width
	var card_width := (width - GAP * (_grid.columns - 1)) / _grid.columns
	for card in _grid.get_children():
		card.custom_minimum_size.x = card_width


func _course_card(path: String, colour: Color) -> MenuCard:
	var card := course_card(path, colour, mode, alone, Game.show_course_grid.bind(mode, alone, cup))
	var map := card.content.get_child(0) as Control
	map.custom_minimum_size.y = 400.0
	var still := RaceWindow.still_path(Tracks.id_of(path))
	if path.begins_with(Tracks.FOLDER) and ResourceLoader.exists(still):
		var scene := card.picture(load(still), 132.0)
		scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		card.content.move_child(scene, 0)
		map.custom_minimum_size.y = 262.0
	return card


## A card with a course's layout, name and summary, and nothing to tap yet.
static func preview_card(path: String, colour: Color) -> MenuCard:
	var outline := CourseOutline.of(path)
	var card := MenuCard.new(colour)
	card.set_meta("track", path)
	card.set_meta("sort_path", path)
	card.set_meta("sort_name", outline.name)
	card.set_meta("sound", "fx/pick")
	var view := CourseOutlineView.new(path, colour)
	view.thickness = 4.0
	card.content.add_child(view)
	card.line(outline.name)
	card.line(outline.summary, false)
	return card


## A card for a course: its layout, name and summary and your record in a
## time trial. Tapping it picks a kart and races, with `back` for Back from
## the kart picker.
## `checked`, when given, is asked first and the tap does nothing if it's false.
static func course_card(path: String, colour: Color, for_mode: String, for_one: bool, back: Callable, checked := Callable()) -> MenuCard:
	var id := Tracks.id_of(path)
	var card := preview_card(path, colour)
	if for_mode == Game.MODE_TIME_TRIAL and Records.best_time(id) > 0.0:
		var record := card.line("Record %s, best lap %s" % [RaceHud.clock(Records.best_time(id)), RaceHud.clock(Records.best_lap(id))], false)
		record.theme_type_variation = "AccentLabel"
	# A race from the Multiplayer menu is for two on this phone, who have
	# picked their drivers and karts already, so it starts at once.
	var two := for_mode == Game.MODE_RACE and not for_one
	if two:
		card.set_meta("quiet", true)
	# The picker shows what random weather means for this mode.
	card.tapped.connect(func() -> void:
		if checked.is_valid() and not checked.call():
			return
		Game.mode = for_mode
		var start := _starter(for_mode, path, for_one)
		if two:
			Sounds.confirm_race()
			start.call()
		else:
			Game.show_race_setup(start, back, for_mode == Game.MODE_RACE, false, false, CourseOutline.of(path).name))
	return card


## What starts the race once a kart's picked. It's made here, away from the
## course cards, which are gone by then.
static func _starter(for_mode: String, path: String, for_one: bool) -> Callable:
	return func() -> void:
		Game.racing_alone = for_one
		Game.start_course(for_mode, path)


func go_back() -> void:
	Game.show_tracks(mode, alone)
