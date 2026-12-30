class_name KartPicker
extends Control

const CreationSort = preload("res://scripts/ui/creation_sort.gd")

## Pick a kart before a race. Your karts come first: the one in the garage,
## the ones you've saved and a last card to make a new one. Then the stock
## karts. Each card has a picture of the kart, its name and its weight, and
## one panel at the top shows the bars for the kart picked or the one a
## controller is on. In a race against the AI, Easy, Normal, Hard and Expert
## sit in the header between the title and Back. It remembers what you
## picked last time. A card at the top shows who's driving, and tapping it
## opens the driver cards to change them.
##
## Two on one phone each pick in turn on this screen, player 1 first, before
## the cups or courses are picked (see Game.show_two_setup), with
## a big tag in their own colour saying whose turn it is. Their names are on
## the Multiplayer menu.

## How tall a kart's card is with its name on one line, so a row of yours and a
## row of stock ones fit together. They're as wide as the driver cards.
const HIGH := 186.0
## How much of a kart's picture to show, from its middle, so the kart fills
## more of the card.
const ZOOM := 0.8
## The narrowest a stat can be before they go on two lines, and before its
## label is smaller.
const STAT := 76.0
const STAT_BIG := 104.0
## The bars in the stats panel, as [label, what they measure].
const BARS := [["Speed", "speed"], ["Pull", "pull"], ["Grip", "grip"], ["Control", "control"], ["Off-road", "offroad"]]
## Each player's colour, for their tag when two are picking.
const PLAYER_COLOURS := UiKit.PLAYERS

## The stock karts don't change while the game runs, so they're loaded and
## measured once, as key -> [KartDesign, measures, weight].
static var _stock := {}

var _go: Callable
var _back: Callable
## Each kart's card, as key -> card.
var _cards := {}
var _chosen := ""
var _previous := ""
var _kart_name: Label
var destination := ""
var _race: Button
var _pictures: KartThumbnails
## Who drives the karts in the pictures, the driver this player picked.
var _driver: CharacterDesign
## Added to each kart's key for its picture, since it's kept per driver.
var _look := ""
## Each card's kart, as key -> KartDesign.
var _designs := {}
## How each card's kart measures up (see _measure()), and its weight in kg.
var _measures := {}
var _masses := {}
## The lowest and highest of each measure across every kart here.
var _ranges := {}
## The stats panel's bars, as measure -> StatBar.
var _bars := {}
var _stats_grid: GridContainer
var _top: HBoxContainer
var _column: VBoxContainer
## The card at the top with who's driving, which opens the driver cards.
var driver_card: DriverCard
## The New kart card.
var new_card: Button
## The two sections' grids.
var yours: GridContainer
var stock: GridContainer
## This same screen again, for coming back from making a new driver or kart.
## With none it's a new kart picker like this one.
var here := Callable()
var _ai := false
var _levels := {}
var _difficulty_row: HBoxContainer
## Which of two players on this phone is picking, 1 or 2, or 0 when it's one.
var player := 0
## The scroll the cards are in, once they're laid out.
var _scroll: ScrollContainer


func _init(go: Callable, back: Callable, ai := false, for_player := 0) -> void:
	_go = go
	_back = back
	_ai = ai
	player = for_player


## Filed apart from the other player's picker in the pad's memory.
func focus_key() -> String:
	return "KartPicker/%d/%s" % [player, _ai]


func _ready() -> void:
	# With two, the PLAYER tag under it says whose turn it is.
	var title := "Pick a kart" if player == 0 else "Pick your kart"
	var column := MenuStyle.page(self, title, go_back)
	_column = column
	_driver = CharacterDesign.for_key(Game.driver_choice(player == 2))
	_look = "@" + DriverPortraits.key_of(_driver)
	_pictures = Game.kart_pictures()
	_pictures.ready_for.connect(_show_picture)

	# Who's driving, the picked kart's bars and the button to go, which stay
	# put above the cards as you scroll, in the page's outer column.
	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", 20)
	var outer: VBoxContainer = column.get_parent().get_parent().get_parent()
	outer.add_child(_top)
	outer.move_child(_top, 1)
	if _ai and player != 2:
		_difficulty_row = _make_difficulty_row()
		_put_in_header(_difficulty_row, outer)
		_show_level(Game.difficulty())
	if player > 0:
		_top.add_child(_player_tag())
	driver_card = DriverCard.new()
	driver_card.set_caption("Change driver")
	driver_card.tapped.connect(open_drivers)
	_top.add_child(driver_card)
	driver_card.show_driver(_driver)
	_top.add_child(_stats_panel())
	_race = MenuStyle.button("Race" if player == 0 else "Next", func() -> void: _go.call())
	_race.set_meta("sound", "race" if player == 0 else "fx/pick")
	_race.custom_minimum_size.x = 220.0 if player == 0 else 170.0
	_race.theme_type_variation = "RaceButton" if player == 0 else "MainButton"
	_top.add_child(_race)
	# Up from Race goes to Back above it.
	var header: HBoxContainer = outer.get_child(0)
	var back: Control = header.get_child(header.get_child_count() - 1)
	_race.focus_neighbor_top = _race.get_path_to(back)

	var same_as_garage: Array[String] = []
	var entries := own_karts(same_as_garage)
	var stock_entries := stock_karts()
	for entry in entries:
		var stats := KartStats.compute(entry[1])
		_measures[entry[0]] = _measure(entry[1], stats)
		_masses[entry[0]] = stats.mass
	for key in _stock:
		_measures[key] = _stock[key][1]
		_masses[key] = _stock[key][2]
	_ranges = _ranges_of(_measures.values())
	var sections := VBoxContainer.new()
	sections.add_theme_constant_override("separation", 8)
	column.add_child(sections)
	yours = _grid()
	if entries.size() > 2:
		MenuStyle.page_action(column, CreationSort.button(CreationSort.reorder.bind(yours), false))
	sections.add_child(MenuStyle.heading("Your karts"))
	sections.add_child(yours)
	for entry in entries:
		var card := _card(entry[0], entry[1])
		if entry[0] != Game.OWN_KART:
			card.set_meta("sort_author", "")
			card.set_meta("sort_path", KartDesign.path_for_key(entry[0]))
			if entry[1] != null:
				card.set_meta("sort_name", entry[1].name)
		yours.add_child(card)
	CreationSort.reorder(yours)
	new_card = _new_card()
	yours.add_child(new_card)
	sections.add_child(MenuStyle.heading("Stock karts"))
	stock = _grid()
	sections.add_child(stock)
	for entry in stock_entries:
		stock.add_child(_card(entry[0], entry[1]))
	# The margins grow to clear a camera hole, which changes the room.
	var margin := MenuStyle.page_margin(column)
	margin.resized.connect(_fit)
	margin.theme_changed.connect(_fit)
	_fit()
	var last := Game.player_two_kart() if player == 2 else Game.kart_choice()
	if last in same_as_garage:
		last = Game.OWN_KART
	_choose(last if _cards.has(last) and not _cards[last].disabled else Game.DEFAULT_STOCK)
	_scroll_to_chosen()


## Your karts, as [pick key, KartDesign]: the one in the garage, then the saved
## ones. A saved kart that's the same as the one in the garage isn't shown
## twice, and its key goes in `same_as_garage`, since picking it last time
## picks the garage card.
static func own_karts(same_as_garage: Array[String] = []) -> Array:
	var entries := [[Game.OWN_KART, Game.design]]
	var garage_json := JSON.stringify(Game.design.to_dict())
	for path in KartDesign.saved_paths():
		var saved := KartDesign.load_file(path)
		if saved != null and JSON.stringify(saved.to_dict()) == garage_json:
			same_as_garage.append(KartDesign.key_for(path))
			continue
		entries.append([KartDesign.key_for(path), saved])
	return entries


## The stock karts, as [pick key, KartDesign].
static func stock_karts() -> Array:
	var keys := Game.stock_keys()
	if _stock.size() != keys.size() or not keys.all(func(key: String) -> bool: return _stock.has(key)):
		_stock.clear()
		for key in keys:
			var design := Game.stock_kart(key)
			var stats := KartStats.compute(design)
			_stock[key] = [design, _measure(design, stats), stats.mass]
	return _stock.keys().map(func(key: String) -> Array: return [key, _stock[key][0]])


## Asks for every kart's picture with player 1's driver, in the background, so
## they're mostly ready before the picker opens. The splash does this as it
## hands over to the menu.
static func warm_pictures() -> void:
	var driver := CharacterDesign.for_key(Game.driver_choice())
	var look := "@" + DriverPortraits.key_of(driver)
	for entry in own_karts() + stock_karts():
		Game.kart_pictures().take_later(entry[0] + look, entry[1], driver)


func go_back() -> void:
	_back.call()


## Start on a controller does what the Race or Next button does (PadFocus
## calls this).
func on_start() -> void:
	if _race != null and not _race.disabled:
		_race.pressed.emit()


## A big tag in the player's colour saying whose turn it is to pick.
func _player_tag() -> PanelContainer:
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", UiKit.pad(UiKit.slant(Game.tag_colour(player - 1)), 22, 4, UiKit.LEAN, 48.0))
	tag.size_flags_vertical = SIZE_SHRINK_CENTER
	var label := Label.new()
	label.text = "PLAYER %d" % player
	label.theme_type_variation = "TagLabel"
	tag.add_child(label)
	return tag


## Easy, Normal, Hard and Expert, in the header between the title and Back.
func _make_difficulty_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for level in Difficulty.LEVELS:
		var button := MenuStyle.button(Difficulty.name_of(level), _show_level.bind(level))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		button.custom_minimum_size.y = 48.0
		button.set_meta("level", level)
		row.add_child(button)
		_levels[level] = button
	return row


## Puts the difficulty picks in the title row, in the space the red bars used.
func _put_in_header(row: HBoxContainer, outer: VBoxContainer) -> void:
	var header: HBoxContainer = outer.get_child(0)
	var back: Control = header.get_child(header.get_child_count() - 1)
	for child in header.get_children():
		if child is MenuStyle.Bars:
			child.visible = false
			child.custom_minimum_size = Vector2.ZERO
			child.size_flags_horizontal = SIZE_SHRINK_BEGIN
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	row.size_flags_vertical = SIZE_SHRINK_CENTER
	back.size_flags_horizontal = SIZE_SHRINK_END
	header.add_child(row)
	header.move_child(row, 1)
	# The title is cut short with dots so the picks and Back always fit.
	var title_box: PanelContainer = header.get_child(0)
	var title := (title_box.get_child(0) as Label).text
	var margin := MenuStyle.page_margin(outer)
	var fit := func() -> void:
		var room := MenuStyle.page_room(outer) - row.get_combined_minimum_size().x - back.get_combined_minimum_size().x - header.get_theme_constant("separation") * 3
		for action in header.get_children():
			if action.has_meta("page_action"):
				room -= action.get_combined_minimum_size().x + header.get_theme_constant("separation")
		MenuStyle.fit_ribbon(title_box, title, room)
	margin.resized.connect(fit)
	margin.theme_changed.connect(fit)
	fit.call_deferred()


func _show_level(level: String) -> void:
	Game.set_difficulty(level)
	for other in _levels:
		MenuStyle.snug(_levels[other], other == level)


func _choose(key: String) -> void:
	if key != _chosen:
		_previous = _chosen
	_chosen = key
	if player == 2:
		Game.set_setting("race", "player_two", key)
	else:
		Game.set_kart_choice(key)
	for other in _cards:
		MenuStyle.mark(_cards[other], other == key)
	show_stats(key)


## The picked kart, as its pick key.
func chosen() -> String:
	return _chosen


## Scrolls to the picked card once it's laid out, since it can be down in the
## stock karts.
func _scroll_to_chosen() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var card: Control = _cards.get(_chosen)
	var node: Node = card
	while node != null and not node is ScrollContainer:
		node = node.get_parent()
	if node != null and is_instance_valid(card):
		var scroll := node as ScrollContainer
		_scroll = scroll
		scroll.ensure_control_visible(card)
		_hurry_shown.call_deferred(scroll)
		scroll.get_v_scroll_bar().value_changed.connect(_hurry_shown.bind(scroll).unbind(1))


## Takes the pictures of the cards on the screen first.
func _hurry_shown(scroll: ScrollContainer) -> void:
	if not is_instance_valid(scroll):
		return
	var seen := scroll.get_global_rect()
	var keys := []
	for key in _cards:
		if (_cards[key] as Control).get_global_rect().intersects(seen):
			keys.append(key + _look)
	_pictures.hurry(keys)


## How a kart measures up on each bar, before it's compared with the others.
static func _measure(design: KartDesign, stats: KartStats = null) -> Dictionary:
	if stats == null:
		stats = KartStats.compute(design)
	return {
		"speed": stats.top_speed(),
		"pull": stats.pull(),
		"grip": stats.cornering() + stats.lift_area * 0.5,
		"control": stats.control,
		"offroad": stats.offroad,
	}


## The lowest and highest of each measure across every kart.
static func _ranges_of(all: Array) -> Dictionary:
	var out := {}
	for bar in BARS:
		var values: Array = all.map(func(m): return m[bar[1]])
		out[bar[1]] = Vector2(values.min(), values.max())
	return out


## How full each bar is for this kart, 0.12 to 1, as measure -> amount.
func amounts_for(design: KartDesign, measured := {}) -> Dictionary:
	if measured.is_empty():
		measured = _measure(design)
	var out := {}
	for bar in BARS:
		var range: Vector2 = _ranges[bar[1]]
		var amount := inverse_lerp(range.x, range.y, measured[bar[1]]) if range.y > range.x else 1.0
		out[bar[1]] = lerpf(0.12, 1.0, clampf(amount, 0.0, 1.0))
	return out


## Shows this kart's bars in the stats panel.
func show_stats(key: String) -> void:
	if _bars.is_empty() or not _designs.has(key) or not is_inside_tree():
		return
	var amounts := amounts_for(_designs[key], _measures.get(key, {}))
	var other := _chosen if key != _chosen else _previous
	var reference := amounts_for(_designs[other], _measures[other]) if _designs.has(other) else {}
	_kart_name.text = _designs[key].name
	if destination != "":
		_kart_name.text += "   ·   " + destination
	for bar in BARS:
		_bars[bar[1]].reference = reference.get(bar[1], -1.0)
		_bars[bar[1]].amount = amounts[bar[1]]
		_bars[bar[1]].queue_redraw()
	_stats_grid.set_meta("kart", key)


## The bars for the picked kart, between the driver card and Race.
func _stats_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Stats"
	panel.add_theme_stylebox_override("panel", UiKit.pad(UiKit.slant(Color(UiKit.PANEL, 0.88), UiKit.CARD_LEAN, Color(1, 1, 1, 0.14), 1), 22, 6, UiKit.CARD_LEAN, DriverCard.SIZE.y))
	panel.custom_minimum_size.y = DriverCard.SIZE.y
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_vertical = SIZE_SHRINK_CENTER
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	_stats_grid = GridContainer.new()
	_stats_grid.add_theme_constant_override("h_separation", 16)
	_stats_grid.add_theme_constant_override("v_separation", 0)
	_stats_grid.size_flags_vertical = SIZE_SHRINK_CENTER
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(stack)
	_kart_name = Label.new()
	_kart_name.theme_type_variation = "SmallLabel"
	_kart_name.add_theme_color_override("font_color", UiKit.BLUE)
	_kart_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(_kart_name)
	stack.add_child(_stats_grid)
	for bar in BARS:
		var stat := VBoxContainer.new()
		stat.size_flags_horizontal = SIZE_EXPAND_FILL
		stat.add_theme_constant_override("separation", 2)
		_stats_grid.add_child(stat)
		var label := Label.new()
		label.name = "Name"
		label.text = bar[0]
		label.add_theme_color_override("font_color", UiKit.WHITE)
		stat.add_child(label)
		var meter := StatBar.new(0.5)
		stat.add_child(meter)
		_bars[bar[1]] = meter
	return panel


## Fits the cards and the stats to the room between the page's margins.
func _fit() -> void:
	var room := MenuStyle.page_room(_column)
	_column.custom_minimum_size.x = DriverGrid.width(room)
	DriverGrid.fit_section(yours, room, HIGH)
	DriverGrid.fit_section(stock, room, HIGH)
	_fit_stats(room)


## The stats go side by side with their labels over their bars, smaller when
## the panel's squeezed and on two lines when that's not enough, like two
## players' tag beside it with the camera hole.
func _fit_stats(room: float) -> void:
	var panel := _stats_grid.get_parent().get_parent() as PanelContainer
	for child in _top.get_children():
		if child is Control and child.visible and child != panel:
			room -= child.get_combined_minimum_size().x
	room -= _top.get_theme_constant("separation") * (_top.get_child_count() - 1)
	room -= panel.get_theme_stylebox("panel").get_minimum_size().x
	var gap := _stats_grid.get_theme_constant("h_separation")
	var each := (room - gap * (BARS.size() - 1)) / BARS.size()
	var one_line := each >= STAT
	_kart_name.visible = one_line
	_stats_grid.columns = BARS.size() if one_line else 3
	for stat in _stats_grid.get_children():
		stat.get_node("Name").theme_type_variation = "" if each >= STAT_BIG else "NoteLabel"
	for meter: StatBar in _bars.values():
		meter.custom_minimum_size.y = 18.0 if one_line else 10.0


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.add_theme_constant_override("h_separation", DriverGrid.GAP)
	grid.add_theme_constant_override("v_separation", DriverGrid.GAP)
	return grid


## A card like a driver card: the kart's picture, its name and its weight.
## Your own karts that can't be driven say why and can't be picked.
func _card(key: String, design: KartDesign) -> ScrollButton:
	var card := DriverGrid.base_card(design.name)
	card.set_meta("kart", key)
	var own := key == Game.OWN_KART or key.begins_with(KartDesign.SAVED_KEY)
	var problems: Array[String] = design.problems() if own else ([] as Array[String])
	var line: Label
	if problems.is_empty():
		line = DriverGrid.weight_label("%d kg" % roundi(_masses[key] if _masses.has(key) else KartStats.compute(design).mass))
	else:
		line = DriverGrid.weight_label(problems[0])
		line.theme_type_variation = "DangerLabel"
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.get_node("Box").add_child(line)
	card.disabled = not problems.is_empty()
	card.set_meta("sound", "fx/pick")
	card.tapped.connect(_choose.bind(key))
	card.focus_entered.connect(show_stats.bind(key))
	card.focus_exited.connect(func() -> void: show_stats(_chosen))
	_designs[key] = design
	_cards[key] = card
	_set_picture(card, _pictures.take(key + _look, design, _driver))
	return card


func _new_card() -> ScrollButton:
	var card := DriverGrid.base_card("New kart")
	card.set_meta("new_kart", true)
	DriverGrid.add_plus(card)
	card.tapped.connect(new_kart)
	return card


## Puts a kart's picture on its card, cut in to the middle of it.
func _set_picture(card: Control, picture: Texture2D) -> void:
	var rect: TextureRect = card.get_node("Box/Picture")
	if picture == null:
		rect.texture = null
		return
	var zoomed := AtlasTexture.new()
	zoomed.atlas = picture
	var whole := Vector2(picture.get_size())
	zoomed.region = Rect2(whole * (1.0 - ZOOM) * 0.5, whole * ZOOM)
	rect.texture = zoomed


func _show_picture(look_key: String, picture: Texture2D) -> void:
	var key := look_key.trim_suffix(_look)
	if look_key.ends_with(_look) and _cards.has(key):
		_set_picture(_cards[key], picture)


## Opens the garage with a new kart, and comes back here with it picked once
## it's saved.
func new_kart() -> void:
	var back := here
	if not back.is_valid():
		back = func() -> void:
			var again := KartPicker.new(_go, _back, _ai, player)
			Game._swap(again)
	KartPicker.make_new_kart(player == 2, back)


## The garage with an empty kart under a name of its own. Leaving it saves it
## with your karts if it has any parts, under a name of its own if a saved one
## has its name, picks it for player 1 or (with `second`) player 2 if it can
## be driven, and goes to `done`. If Save was used, it saves over that file.
static func make_new_kart(second: bool, done: Callable) -> Garage:
	var fresh := KartDesign.new()
	fresh.name = unique_kart_name("New kart")
	var garage := Garage.new("", done)
	garage.start = fresh
	garage.made = func(made: KartDesign) -> void:
		var path := ""
		if garage.saved_path != "":
			path = str(CreationLibrary.save(Sharing.KART, garage.saved_path, made.to_dict(), true).get("path", ""))
		elif not made.parts.is_empty():
			made.name = unique_kart_name(made.name)
			path = str(CreationLibrary.save(Sharing.KART, Sharing.path_for(Sharing.KART, made.name), made.to_dict()).get("path", ""))
		if path != "" and made.problems().is_empty():
			if second:
				Game.set_setting("race", "player_two", KartDesign.key_for(path))
			else:
				Game.set_kart_choice(KartDesign.key_for(path))
		done.call()
	Game._swap(garage)
	return garage


## `wanted` if no saved kart has its file, or else "<wanted> 2", "<wanted> 3"
## and so on.
static func unique_kart_name(wanted: String) -> String:
	wanted = wanted.strip_edges()
	if wanted == "":
		wanted = "My kart"
	var taken := func(kart_name: String) -> bool:
		return FileAccess.file_exists(Sharing.path_for(Sharing.KART, kart_name))
	if not taken.call(wanted):
		return wanted
	var n := 2
	while taken.call("%s %d" % [wanted, n]):
		n += 1
	return "%s %d" % [wanted, n]


## Opens the driver cards in a window over this screen.
func open_drivers() -> DriverWindow:
	var taken := Game.driver_choice() if player == 2 else ""
	var window := DriverWindow.open(self, Game.driver_choice(player == 2), taken, player)
	window.picked.connect(pick_driver)
	window.new_driver.connect(func() -> void:
		var back := here
		if not back.is_valid():
			back = func() -> void:
				var again := KartPicker.new(_go, _back, _ai, player)
				Game._swap(again)
		Game.show_new_driver(player == 2, back))
	return window


## Races this player as the driver with this pick key, and takes the kart
## pictures again with them in.
func pick_driver(key: String) -> void:
	Game.set_driver_choice(key, player == 2)
	_driver = CharacterDesign.for_key(key)
	var old_look := _look
	_look = "@" + DriverPortraits.key_of(_driver)
	if old_look != _look:
		_pictures.drop_look(old_look)
	driver_card.show_driver(_driver)
	for kart in _cards:
		var picture := _pictures.take(kart + _look, _designs[kart], _driver)
		if picture != null:
			_set_picture(_cards[kart], picture)
	if _scroll != null:
		_hurry_shown(_scroll)


## A short bar showing how a kart compares, filled from the left.
class StatBar:
	extends Control

	var amount := 0.5
	var reference := -1.0

	func _init(value: float) -> void:
		amount = value
		custom_minimum_size = Vector2(0, 18)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bar := Rect2(Vector2.ZERO, size)
		UiKit.draw_slant(self, bar, UiKit.EDGE)
		UiKit.draw_slant(self, Rect2(bar.position, Vector2(bar.size.x * amount, bar.size.y)), UiKit.BLUE)
		if reference >= 0.0 and not is_equal_approx(reference, amount):
			var x := clampf(roundf(size.x * reference), 2.0, size.x - 2.0)
			draw_line(Vector2(x, 0), Vector2(x, size.y), UiKit.INK, 4.0)
			draw_line(Vector2(x, 0), Vector2(x, size.y), UiKit.WHITE, 2.0)
