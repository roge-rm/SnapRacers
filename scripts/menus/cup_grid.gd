class_name CupGrid
extends Control

## The cups on three pages, each with its trophy and its courses' layouts:
## Classic cups, World cups and Your cups (Your courses outside a Grand Prix,
## which opens CourseGrid). The title is the page's name with arrows either
## side, and dots under the cards show the page. The arrows, the dots, LB/RB,
## Q/E, a swipe or the d-pad off the edge of the cards turn the page. The
## trophy's light grey until you finish the cup in the top three, then it's
## gold, silver or bronze for your best place in the layout Reverse and
## Mirrored currently pick. Weather, Time, Reverse and Mirrored sit between
## the title and Back, and for two on one phone the AI's difficulty too
## (not in Versus, which has no AI).
##
## In a Grand Prix you pick a cup to race. For a single race, a time trial,
## practice or a race for two you pick a cup and then one of its courses (see
## CourseGrid). For two on this phone (from the Multiplayer menu) both players
## have picked their karts first (see Game.show_two_setup), so tapping a cup
## starts the Grand Prix at once, and Back goes to player 2's kart page.

const TROPHIES := { 1: "Gold trophy", 2: "Silver trophy", 3: "Bronze trophy" }
const MEDALS := UiKit.MEDALS
## The pages, the game's cups in two (see "page" in data/grand_prix.json)
## and then your own.
const CLASSIC := "classic"
const WORLD := "world"
const YOURS := "yours"
const PAGES: Array[String] = [CLASSIC, WORLD, YOURS]
## Most of the game's cups on a page.
const MOST_ON_PAGE := 12
## How wide a card can get, and how few go across.
const CARD_WIDTH := 200.0
const GAP := 14
## Cards across on a page of the game's cups, and the narrowest a card can be
## before fewer go across.
const GAME_ACROSS := 4
const NARROWEST := 150.0
## How tall the course layouts on a card are, and on a page of three rows,
## which leaves the trophies more room.
const OUTLINES := 40.0
const OUTLINES_LOW := 28.0
## How far a finger slides across to turn the page.
const SWIPE := 120.0
## The trophy's height on a card. The game's cups shrink it down to SMALLEST so
## every card fits on the screen, or grow it to BIGGEST to fill it.
const TROPHY := 106.0
const SMALLEST := 56.0
const BIGGEST := 180.0

## The page last open in each mode, until the game quits.
static var _last_page := {}

var mode := Game.MODE_GRAND_PRIX
var alone := false
## The page that's open.
var page := CLASSIC
## Whether Your cups is open.
var yours: bool:
	get:
		return page == YOURS

var _grid: GridContainer
var _column: VBoxContainer
var _conditions_row: HBoxContainer
## The arrows on the title, and a dot for each page under the cards.
var _back_arrow: PageArrow
var _next_arrow: PageArrow
var _dots := {}
## The title row, and the line under it the conditions go to when the title
## row hasn't room.
var _header: HBoxContainer
var _under_header: HBoxContainer
## Keeps Back on the right while the conditions are under the title.
var _spacer: Control
var _weather: Button
var _time: Button
var _reversed: Button
var _mirrored: Button
## Cycles the AI difficulty, for two on one phone only.
var _difficulty: Button
var _trophies := {}
## Each card's trophy picture.
var _pictures: Array[TextureRect] = []
## Each card's course layouts, lower when there are three rows.
var _outlines: Array[Control] = []
## Where a finger went down, for a swipe, or INF.
var _swipe_from := Vector2.INF


func _init(for_mode := Game.MODE_GRAND_PRIX, for_one := false, your_cups := false) -> void:
	mode = for_mode
	alone = for_one
	page = YOURS if your_cups else str(_last_page.get(mode, CLASSIC))
	if not page in PAGES:
		page = CLASSIC


## Filed apart from the other cup lists in the pad's memory.
func focus_key() -> String:
	return "CupGrid/%s/%s/%s" % [mode, alone, page]


func _ready() -> void:
	Game.cup_shown = ""
	_column = MenuStyle.page(self, _page_title(page), go_back, _width(), true)
	_make_arrows()
	_make_dots()
	_conditions_row = _make_conditions_row()
	_put_in_header(_conditions_row)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_column.add_child(_grid)
	var pictures := Game.trophy_pictures()
	pictures.ready_for.connect(_on_picture)
	# The margins grow to clear a camera hole, which changes the room.
	var margin := MenuStyle.page_margin(_column)
	margin.resized.connect(_fit)
	(_column.get_parent().get_parent() as Control).resized.connect(_fit)
	margin.theme_changed.connect(_fit)
	_show_page(page)
	# The cards come first, not the conditions above them.
	PadFocus.focus_first(_grid)


## The pages in order. Outside a Grand Prix the last is Your courses.
func _pages() -> Array[String]:
	return PAGES


## The title for a page.
func _page_title(which: String) -> String:
	match which:
		CLASSIC:
			return "Classic cups"
		WORLD:
			return "World cups"
	return "Your cups" if mode == Game.MODE_GRAND_PRIX else "Your courses"


## The arrows go one page along, without going round.
func _step(by: int) -> void:
	var to := PAGES.find(page) + by
	if to >= 0 and to < PAGES.size():
		_turn(PAGES[to])


## LB and RB, or Q and E, go to the page before or after, round and round.
## Not while a window like Add a cup or Share is open over the cards.
func next_tab(by: int) -> void:
	if _window_open():
		return
	var pages := _pages()
	_turn(pages[posmod(pages.find(page) + by, pages.size())])


## Opens another page, with a controller's focus on its first card.
func _turn(to: String) -> void:
	if to == page:
		return
	_show_page(to)
	if PadFocus.using_pad and _grid.get_child_count() > 0:
		(_grid.get_child(0) as Control).grab_focus()


## Puts this page's cards in the grid.
func _show_page(which: String) -> void:
	page = which
	_last_page[mode] = which
	MenuStyle.retitle(_column, _page_title(which))
	var at := PAGES.find(which)
	_back_arrow.disabled = at == 0
	_next_arrow.disabled = at == PAGES.size() - 1
	_back_arrow.queue_redraw()
	_next_arrow.queue_redraw()
	for key in _dots:
		_dots[key].on = key == which
	for card in _grid.get_children():
		_grid.remove_child(card)
		card.queue_free()
	_pictures.clear()
	_outlines.clear()
	_trophies.clear()
	var scroll := _column.get_parent().get_parent() as ScrollContainer
	scroll.scroll_vertical = 0
	# Your cups grows down from the top as cups are added.
	_column.get_parent().size_flags_vertical = SIZE_FILL if yours else SIZE_EXPAND_FILL
	if yours and mode != Game.MODE_GRAND_PRIX:
		_your_courses()
	elif yours:
		for path in CupDesign.saved():
			var mine := CupDesign.load_file(path)
			if mine != null and mine.problem() == "":
				_your_cup(mine, path)
		var make := _card_with_words("Make a cup", "", Game.show_cup_builder.bind(""))
		make.set_meta("make", true)
		var add := _card_with_words("Add a cup", "From a code or a file", func() -> void:
			AddWindow.open(self, "Add a cup").done.connect(func(any_added: bool) -> void:
				if any_added:
					Game.show_your_cups()))
		add.set_meta("add", true)
	else:
		var number := 0
		for cup in GrandPrix.cups_on(page).slice(0, MOST_ON_PAGE):
			var card := _cup_card(cup.id, cup.name, cup.get("trophy", {}), Color(cup.get("colour", "#a3a2a4")), cup.tracks.map(func(id): return Tracks.path_of(id)))
			number += 1
			card.number = "%02d" % number
			card.tapped.connect(_pick.bind(cup.id))
	_fit()
	# Again once the new cards are laid out, as the trophies go by their size.
	_fit.call_deferred()


func _input(event: InputEvent) -> void:
	if Game._screen != self or not is_visible_in_tree():
		return
	if not (event is InputEventKey or event is InputEventScreenTouch or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if _window_open():
		_swipe_from = Vector2.INF
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_Q, KEY_E]:
		get_viewport().set_input_as_handled()
		next_tab(-1 if event.keycode == KEY_Q else 1)
	elif event is InputEventScreenTouch and event.index == 0:
		if event.pressed:
			_swipe_from = event.position
		elif _swipe_from != Vector2.INF:
			var moved: Vector2 = event.position - _swipe_from
			_swipe_from = Vector2.INF
			if absf(moved.x) > SWIPE and absf(moved.x) > absf(moved.y) * 2.0:
				next_tab(-1 if moved.x > 0.0 else 1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_left"):
		_off_the_edge(event.is_action_pressed("ui_right"))


## Whether a window like Add a cup or Share is open, or a typing box has
## the focus, which keeps the keys and LB/RB from turning the page.
func _window_open() -> bool:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return true
	for window in find_children("*", "Window", true, false):
		if (window as Window).visible:
			return true
	return false


## The d-pad off the right of the cards goes to the next page, and off the
## left to the one before, without going round.
func _off_the_edge(right: bool) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or focused.get_parent() != _grid:
		return
	var at := focused.get_index()
	var across := _grid.columns
	var pages := _pages()
	var to := pages.find(page) + (1 if right else -1)
	var edge := (at % across == across - 1 or at == _grid.get_child_count() - 1) if right else at % across == 0
	if edge and to >= 0 and to < pages.size():
		get_viewport().set_input_as_handled()
		_turn(pages[to])


## The page is as wide as the margins allow.
func _width() -> float:
	var room := get_viewport_rect().size.x - 80.0
	if _column != null:
		room = MenuStyle.page_room(_column)
	return maxf(room, CARD_WIDTH * 2.0 + GAP)


## Your cups go as many across as fit. The game's cups go 4 across, with as
## many rows as they need (3 or 2 across on a screen too narrow for 4), and
## their trophies sized so the rows fill the screen's height.
func _fit() -> void:
	var room := _width()
	_column.custom_minimum_size.x = room
	var count := _grid.get_child_count()
	var picture := -1.0
	var across := GAME_ACROSS
	while across > 2 and (room - GAP * (across - 1)) / across < NARROWEST:
		across -= 1
	# Your cups are sized like a full page of the game's, however many there are.
	var rows := ceili(MOST_ON_PAGE / float(GAME_ACROSS)) if yours else ceili(count / float(across))
	if not (yours and mode != Game.MODE_GRAND_PRIX):
		for view in _outlines:
			view.custom_minimum_size.y = OUTLINES if rows < 3 else OUTLINES_LOW
	_grid.columns = across
	var width := (room - GAP * (across - 1)) / across
	for card in _grid.get_children():
		card.custom_minimum_size.x = width
		# A cup's name wraps, so it's only as tall as one line once the card
		# has its width.
		for child in (card as MenuCard).content.get_children():
			if child is Label:
				child.size.x = width - 20.0
	if count > 0:
		picture = _picture_height(rows)
	if picture > 0.0:
		for rect in _pictures:
			rect.custom_minimum_size.y = picture


## How tall the trophies can be for this many rows of cards to fill the height
## under the title, or -1 before the page has a size. Past SMALLEST the page
## scrolls instead.
func _picture_height(rows: int) -> float:
	var scroll := _column.get_parent().get_parent() as Control
	var high := scroll.size.y
	if high <= 0.0 or rows < 1 or _pictures.is_empty():
		return -1.0
	# What's on a card besides its trophy and its Change and Share, with the
	# card's margins of 10.
	var content := _pictures[0].get_parent() as Control
	var shown := content.get_children().filter(func(c): return not c is MarginContainer)
	var rest := 20.0 + content.get_theme_constant("separation") * (shown.size() - 1)
	for child in content.get_children():
		if child != _pictures[0] and not child is MarginContainer:
			rest += child.get_combined_minimum_size().y
	var each := (high - GAP * (rows - 1)) / rows
	return clampf(floorf(each - rest), SMALLEST, BIGGEST)


## Your best place in a cup at any level, for its trophy, or 0. With `two`
## it's the cup for two on one phone. `layout` is reverse, mirrored, or both;
## empty is ordinary.
static func best_place(id: String, two := false, layout := "") -> int:
	var best := 0
	for level in Difficulty.LEVELS:
		var place := Records.best_cup_place(id, level, two, layout)
		if place > 0 and (best == 0 or place < best):
			best = place
	return best


## Gold, silver, bronze or clear for each difficulty, in the picked layout.
static func medals_for(id: String, two := false, layout := "") -> Array[Color]:
	var medals: Array[Color] = []
	for level in Difficulty.LEVELS:
		var place := Records.best_cup_place(id, level, two, layout)
		medals.append(MEDALS[place] if place > 0 and place <= 3 else Color.TRANSPARENT)
	return medals


## Whether these are the Grand Prix cups for two, with their own trophies.
func _for_two() -> bool:
	return mode == Game.MODE_GRAND_PRIX and Game.cups_for_two


func _pick(id: String) -> void:
	if mode == Game.MODE_GRAND_PRIX:
		var two := Game.cups_for_two
		Game.mode = Game.MODE_GRAND_PRIX
		if two:
			Game.start_grand_prix(id, true)
		else:
			Game.show_race_setup(Game.start_grand_prix.bind(id, false), Game.show_cups.bind(false), true, false)
	else:
		Game.show_course_grid(mode, alone, id)


func _cup_card(id: String, cup_name: String, spec: Dictionary, colour: Color, paths: Array) -> MenuCard:
	var card := MenuCard.new(colour)
	card.set_meta("cup", id)
	card.set_meta("trophy_spec", spec)
	card.set_meta("trophy_colour", colour)
	var names: Array[String] = []
	for level in Difficulty.LEVELS:
		names.append(Difficulty.name_of(level))
	card.medal_names = names
	var trophy := card.picture(null, TROPHY)
	_pictures.append(trophy)
	card.set_meta("trophy", trophy)
	_paint_card(card)
	card.line(cup_name)
	var layouts := HBoxContainer.new()
	layouts.add_theme_constant_override("separation", 4)
	layouts.mouse_filter = MOUSE_FILTER_IGNORE
	card.content.add_child(layouts)
	for path in paths:
		var view := CourseOutlineView.new(path, colour.lightened(0.3))
		view.thickness = 1.6
		view.custom_minimum_size = Vector2(0.0, OUTLINES)
		_outlines.append(view)
		view.size_flags_horizontal = SIZE_EXPAND_FILL
		layouts.add_child(view)
	_grid.add_child(card)
	return card


func _your_cup(mine: CupDesign, path: String) -> void:
	var id := CupDesign.id_of(path)
	var paths := mine.races.map(func(r): return str(r.from))
	var card := _cup_card(id, mine.name, mine.trophy_spec(), mine.trophy_colour(), paths)
	card.tapped.connect(func() -> void:
		Game.mode = Game.MODE_GRAND_PRIX
		if Game.cups_for_two:
			_starter(mine, id, true).call()
		else:
			Game.show_race_setup(_starter(mine, id, false), Game.show_your_cups, true, false))
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_right", MenuCard.EDGE)
	inset.mouse_filter = MOUSE_FILTER_IGNORE
	card.content.add_child(inset)
	var links := VBoxContainer.new()
	links.alignment = BoxContainer.ALIGNMENT_CENTER
	links.add_theme_constant_override("separation", 6)
	links.mouse_filter = MOUSE_FILTER_IGNORE
	inset.add_child(links)
	for pair in [["Change", Game.show_cup_builder.bind(path)], ["Share", func() -> void: ShareWindow.open(mine.to_dict(), self)]]:
		var link := MenuStyle.chip(pair[0], pair[1])
		link.custom_minimum_size.y = 40.0
		# The card's words ignore the mouse, but these have to be tapped.
		link.mouse_filter = MOUSE_FILTER_STOP
		links.add_child(link)


## A card with only words on it, for Make a cup and Add a cup.
## The courses you've built, each with Share, and a card to add one.
func _your_courses() -> void:
	for path in CourseGrid.your_courses():
		var card := CourseGrid.course_card(path, MenuStyle.ACCENT, mode, alone, true, self, Game.show_tracks.bind(mode, alone))
		var view: Control = card.content.get_child(0)
		view.custom_minimum_size.y = OUTLINES
		_outlines.append(view)
		_grid.add_child(card)
	var add := _card_with_words("Add a course", "From a code or a file", func() -> void:
		AddWindow.open(self, "Add a course").done.connect(func(any_added: bool) -> void:
			if any_added:
				Game.show_tracks(mode, alone)))
	add.set_meta("add", true)


func _card_with_words(text: String, more: String, action: Callable) -> MenuCard:
	var card := MenuCard.new()
	card.content.alignment = BoxContainer.ALIGNMENT_CENTER
	card.plus()
	card.line(text)
	if more != "":
		card.line(more, false)
	card.tapped.connect(action)
	_grid.add_child(card)
	return card


## What starts a cup of yours once a kart's picked. Its courses are put out to
## race then, and it's made here because this screen is gone by then.
static func _starter(mine: CupDesign, id: String, two: bool) -> Callable:
	return func() -> void: Game.start_grand_prix(mine.to_cup(id), two)


## Weather, time, reverse and mirrored, in the header between the title and Back.
func _make_conditions_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_weather = MenuStyle.button("", func() -> void:
		Game.set_weather(Conditions.next_pick(Game.weather(), Conditions.WEATHER_PICKS))
		_show_conditions())
	_time = MenuStyle.button("", func() -> void:
		Game.set_time_of_day(Conditions.next_pick(Game.time_of_day(), Conditions.TIME_PICKS))
		_show_conditions())
	_reversed = MenuStyle.button("", func() -> void:
		Game.set_reversed(not Game.reversed())
		_show_conditions())
	_mirrored = MenuStyle.button("", func() -> void:
		Game.set_mirrored(not Game.mirrored())
		_show_conditions())
	var buttons := [_weather, _time, _reversed, _mirrored]
	if _for_two_players() and not (mode == Game.MODE_RACE and Game.versus):
		_difficulty = MenuStyle.button("", func() -> void:
			var at := Difficulty.LEVELS.find(Game.difficulty())
			Game.set_difficulty(Difficulty.LEVELS[(at + 1) % Difficulty.LEVELS.size()])
			_show_conditions())
		buttons.append(_difficulty)
	for button in buttons:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(button)
	_show_conditions()
	_hold_widths.call_deferred()
	return row


## Whether this is the list for two on one phone, a Grand Prix or a single race.
func _for_two_players() -> bool:
	return (mode == Game.MODE_GRAND_PRIX and Game.cups_for_two) or (mode == Game.MODE_RACE and not alone)


## Makes Weather, Time and Difficulty as wide as their longest name, so
## picking another doesn't move everything else.
func _hold_widths() -> void:
	var weather_names := []
	for pick in Conditions.WEATHER_PICKS:
		weather_names.append(Conditions.race_pick_label(pick, true))
	var time_names := []
	for pick in Conditions.TIME_PICKS:
		time_names.append(Conditions.race_pick_label(pick, false))
	var pairs := [[_weather, weather_names], [_time, time_names]]
	if _difficulty != null:
		var names := []
		for level in Difficulty.LEVELS:
			names.append(Difficulty.name_of(level))
		pairs.append([_difficulty, names])
	for pair in pairs:
		var button: Button = pair[0]
		var shown := button.text
		var widest := 0.0
		for name in pair[1]:
			button.text = name
			widest = maxf(widest, button.get_combined_minimum_size().x)
		button.text = shown
		button.custom_minimum_size.x = widest
	_fit_header()


## Puts an arrow either side of the title's words on the red ribbon.
func _make_arrows() -> void:
	var outer := _column.get_parent().get_parent().get_parent()
	var ribbon := outer.get_child(0).get_child(0) as PanelContainer
	var label := ribbon.get_child(0) as Label
	ribbon.remove_child(label)
	# The title keeps the width of the longest page's, so the arrows and the
	# conditions stay put from page to page.
	ribbon.set_meta("titles", PAGES.map(_page_title))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	ribbon.add_child(row)
	_back_arrow = PageArrow.new(true)
	_back_arrow.pressed.connect(_step.bind(-1))
	row.add_child(_back_arrow)
	row.add_child(label)
	_next_arrow = PageArrow.new(false)
	_next_arrow.pressed.connect(_step.bind(1))
	row.add_child(_next_arrow)


## A dot for each page, centred under the cards. Tapping one opens its page.
func _make_dots() -> void:
	var outer := _column.get_parent().get_parent().get_parent()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	outer.add_child(row)
	for key in PAGES:
		var dot := PageDot.new()
		dot.tooltip_text = _page_title(key)
		dot.pressed.connect(_turn.bind(key))
		if key == YOURS:
			dot.set_meta("yours", true)
		row.add_child(dot)
		_dots[key] = dot


## Puts the conditions in the title row, in the space the red bars used.
func _put_in_header(row: HBoxContainer) -> void:
	var outer: VBoxContainer = _column.get_parent().get_parent().get_parent()
	var top: HBoxContainer = outer.get_child(0)
	var back: Control = top.get_child(top.get_child_count() - 1)
	for child in top.get_children():
		if child is MenuStyle.Bars:
			child.visible = false
			child.custom_minimum_size = Vector2.ZERO
			child.size_flags_horizontal = SIZE_SHRINK_BEGIN
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	row.size_flags_vertical = SIZE_SHRINK_CENTER
	back.size_flags_horizontal = SIZE_SHRINK_END
	top.add_child(row)
	top.move_child(row, 1)
	_header = top
	_under_header = HBoxContainer.new()
	_under_header.alignment = BoxContainer.ALIGNMENT_END
	_under_header.visible = false
	_spacer = Control.new()
	_spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	_spacer.visible = false
	top.add_child(_spacer)
	top.move_child(_spacer, 2)
	outer.add_child(_under_header)
	outer.move_child(_under_header, 1)
	resized.connect(_fit_header)


## Moves the conditions to their own line under the title when the title
## row hasn't room for them, as with the difficulty too on a narrow screen,
## and back when it has.
func _fit_header() -> void:
	var row := _conditions_row
	# From the screen's width, as the page itself grows to fit a row too wide.
	var outer: Control = _header.get_parent()
	var margin: float = outer.global_position.x - global_position.x
	var room: float = size.x - margin * 2.0
	var others := 0.0
	var count := 0
	for child in _header.get_children():
		if child != row and child != _spacer and child is Control and child.visible:
			others += child.get_combined_minimum_size().x
			count += 1
	var gap := float(_header.get_theme_constant("separation"))
	var fits := others + row.get_combined_minimum_size().x + gap * count <= room
	if fits and row.get_parent() != _header:
		_under_header.remove_child(row)
		_header.add_child(row)
		_header.move_child(row, 1)
		_under_header.visible = false
		_spacer.visible = false
	elif not fits and row.get_parent() != _under_header:
		_header.remove_child(row)
		_under_header.add_child(row)
		_under_header.visible = true
		_spacer.visible = true


func _show_conditions() -> void:
	_weather.text = Conditions.race_pick_label(Game.weather(), true)
	_time.text = Conditions.race_pick_label(Game.time_of_day(), false)
	_reversed.text = "Reverse"
	_mirrored.text = "Mirrored"
	MenuStyle.mark(_reversed, Game.reversed())
	MenuStyle.mark(_mirrored, Game.mirrored())
	if _difficulty != null:
		_difficulty.text = Difficulty.name_of(Game.difficulty())
	if _grid != null:
		_paint_all()


func _paint_all() -> void:
	for card in _grid.get_children():
		if card.has_meta("cup"):
			_paint_card(card)


func _paint_card(card: MenuCard) -> void:
	var id: String = card.get_meta("cup")
	var two := _for_two()
	var layout := Records.layout_key(Game.reversed(), Game.mirrored())
	var medals := medals_for(id, two, layout)
	card.medals = medals
	var won: PackedStringArray = []
	for i in medals.size():
		if medals[i].a > 0.0:
			var place := Records.best_cup_place(id, Difficulty.LEVELS[i], two, layout)
			won.append("%s %s" % [Difficulty.name_of(Difficulty.LEVELS[i]), ["", "gold", "silver", "bronze"][place]])
	card.tooltip_text = ", ".join(won)
	var spec: Dictionary = card.get_meta("trophy_spec")
	var colour: Color = card.get_meta("trophy_colour")
	var finish := TrophyModel.finish_for(best_place(id, two, layout))
	var key := TrophyThumbnails.key_of(spec, colour, finish)
	var trophy: TextureRect = card.get_meta("trophy")
	for list in _trophies.values():
		list.erase(trophy)
	trophy.texture = TrophyThumbnails.picture(key)
	_trophies[key] = _trophies.get(key, []) + [trophy]
	Game.trophy_pictures().take(spec, colour, finish)


func _on_picture(key: String, picture: Texture2D) -> void:
	for rect in _trophies.get(key, []):
		if is_instance_valid(rect):
			rect.texture = picture


func go_back() -> void:
	if _for_two_players():
		if Game.two_setup_end.is_valid():
			Game.two_setup_end.call()
		else:
			Game.show_multiplayer()
	else:
		Game.show_single_player()


## A triangle pointing to the page before or after, on the title's ribbon.
## Faded at the first or last page.
class PageArrow extends Button:
	var left := false

	func _init(points_left: bool) -> void:
		left = points_left
		focus_mode = FOCUS_NONE
		custom_minimum_size = Vector2(34.0, 48.0)
		size_flags_vertical = SIZE_SHRINK_CENTER
		tooltip_text = "Page before" if left else "Next page"
		var none := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, none)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var d := -1.0 if left else 1.0
		var ink := Color(UiKit.WHITE, 0.3 if disabled else 1.0)
		if not disabled and is_hovered():
			ink = MenuStyle.ACCENT
		draw_colored_polygon(PackedVector2Array([c + Vector2(10.0 * d, 0.0), c + Vector2(-8.0 * d, -12.0), c + Vector2(-8.0 * d, 12.0)]), ink)


## One of the dots under the cards, filled in for the page that's open.
class PageDot extends Button:
	var on := false:
		set(value):
			on = value
			queue_redraw()

	func _init() -> void:
		focus_mode = FOCUS_NONE
		custom_minimum_size = Vector2(28.0, 20.0)
		var none := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, none)

	func _draw() -> void:
		var c := size * 0.5
		if on:
			draw_circle(c, 6.0, MenuStyle.ACCENT)
		else:
			draw_circle(c, 5.0, Color(UiKit.WHITE, 0.4))
