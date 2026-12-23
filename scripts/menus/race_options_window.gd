class_name RaceOptionsWindow
extends PopupPanel

## The weather, time of day, items and, for two on one phone, the AI's
## difficulty for races, or the ghost for time trials, each a row that cycles its choice, then Done.
## Some items has Change beside it to pick the power-ups (see ItemsWindow).
## Every choice is saved as it's made. Online it shows the lobby's settings
## instead, which only the host can change.

## Sent when it closes.
signal finished

const WIDTH := 460.0
const LABEL_WIDTH := 110.0

## The power-ups last picked for Some items online, kept apart from the
## saved ones for races on this phone.
static var _lobby_picked: Array[String] = []

var with_difficulty := false
## Whether it's the online lobby's settings (see NetSession).
var online := false
var with_ghost := false
var _weather: Button
var _time: Button
var _items: Button
var _change: Button
var _difficulty: Button
var _ghost: Button
var _done: Button
var _column: VBoxContainer


func _init(difficulty := false, for_lobby := false, ghost := false) -> void:
	with_difficulty = difficulty
	with_ghost = ghost
	online = for_lobby


func _ready() -> void:
	theme = MenuStyle.theme()
	# It only closes with Done, Back or B, never on losing focus.
	popup_window = false
	exclusive = true
	PadFocus.close_on_b(self)
	var column := VBoxContainer.new()
	_column = column
	column.custom_minimum_size.x = WIDTH
	column.add_theme_constant_override("separation", UiKit.GAP_M)
	add_child(column)
	var heading := MenuStyle.heading("Race options")
	(heading.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	_weather = _row(column, "Weather", func() -> void:
		_set_pick("weather", Conditions.next_pick(_weather_pick(), Conditions.WEATHER_PICKS)))
	_time = _row(column, "Time", func() -> void:
		_set_pick("time", Conditions.next_pick(_time_pick(), Conditions.TIME_PICKS)))
	_items = _row(column, "Items", _next_items)
	_change = MenuStyle.button("Change", _pick_items)
	_items.get_parent().add_child(_change)
	if with_difficulty:
		_difficulty = _row(column, "Difficulty", func() -> void:
			var at := Difficulty.LEVELS.find(Game.difficulty())
			Game.set_difficulty(Difficulty.LEVELS[(at + 1) % Difficulty.LEVELS.size()]))
	if with_ghost:
		_ghost = _row(column, "Ghost", func() -> void: Game.set_time_trial_ghost(not Game.time_trial_ghost()))
	_done = MenuStyle.button("Done", hide)
	column.add_child(_done)
	popup_hide.connect(func() -> void:
		finished.emit()
		queue_free())
	if online:
		Game.net.changed.connect(_show)
		# Only the host changes the lobby's settings.
		for b in [_weather, _time, _items, _change]:
			b.disabled = not Game.net.is_host()
			b.focus_mode = Control.FOCUS_ALL if Game.net.is_host() else Control.FOCUS_NONE
	_show()
	_hold_widths()


func _exit_tree() -> void:
	if online and Game.net.changed.is_connected(_show):
		Game.net.changed.disconnect(_show)


func _weather_pick() -> String:
	return str(Game.net.settings.get("weather", Conditions.RANDOM)) if online else Game.weather()


func _time_pick() -> String:
	return str(Game.net.settings.get("time", Conditions.RANDOM)) if online else Game.time_of_day()


func _items_pick() -> String:
	return Powerups.choice_of(Powerups.clean(Game.net.settings.get("items"))) if online else Game.items_choice()


## Saves a weather or time, or sends it to everyone online.
func _set_pick(key: String, pick: String) -> void:
	if online:
		Game.net.set_settings({key: pick})
	elif key == "weather":
		Game.set_weather(pick)
	else:
		Game.set_time_of_day(pick)


## Saves an items choice with the power-ups for Some items, or sends the
## power-ups it means to everyone online.
func _set_items(pick: String, kinds: Array) -> void:
	if online:
		var on: Array = [] if pick == Powerups.NO_ITEMS else Array(Powerups.kinds()) if pick == Powerups.ALL_ITEMS else Array(Powerups.clean(kinds))
		Game.net.set_settings({"items": on})
	else:
		Game.set_items_choice(pick)


## Makes each button as wide as its longest name and the window wide enough
## for all of them with Change beside Items, so nothing moves as they change.
func _hold_widths() -> void:
	var names := {
		_weather: Conditions.WEATHER_PICKS.map(func(p): return Conditions.race_pick_label(p, true)),
		_time: Conditions.TIME_PICKS.map(func(p): return Conditions.race_pick_label(p, false)),
		_items: Powerups.ITEM_PICKS.map(Powerups.choice_label),
	}
	if _difficulty != null:
		names[_difficulty] = Difficulty.LEVELS.map(Difficulty.name_of)
	if _ghost != null:
		names[_ghost] = ["On", "Off"]
	var gap := float(UiKit.GAP_S)
	var widest := 0.0
	for button: Button in names:
		var shown := button.text
		var most := 0.0
		for text in names[button]:
			button.text = text
			most = maxf(most, button.get_combined_minimum_size().x)
		button.text = shown
		button.custom_minimum_size.x = most
		var row := most + (gap + _change.get_combined_minimum_size().x if button == _items else 0.0)
		widest = maxf(widest, row)
	_column.custom_minimum_size.x = maxf(WIDTH, LABEL_WIDTH + gap + widest)


## A row with its name on the left and a button that does `action`.
func _row(column: VBoxContainer, title: String, action: Callable) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.GAP_S)
	column.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = LABEL_WIDTH
	row.add_child(label)
	var b := MenuStyle.button("", func() -> void:
		action.call()
		_show())
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	return b


## All items, then No items, then Some items, which opens the picker.
func _next_items() -> void:
	var at := Powerups.ITEM_PICKS.find(_items_pick())
	var pick := Powerups.ITEM_PICKS[(at + 1) % Powerups.ITEM_PICKS.size()]
	if online:
		var kinds := _lobby_picked if not _lobby_picked.is_empty() else Game.items_picked()
		_set_items(pick, kinds if not kinds.is_empty() else Powerups.kinds())
	else:
		if pick == Powerups.SOME_ITEMS and Game.items_picked().is_empty():
			Game.set_items_picked(Powerups.kinds())
		_set_items(pick, Game.items_picked())
	if pick == Powerups.SOME_ITEMS:
		_pick_items.call_deferred()


## Opens the power-ups to turn on and off. None left on is No items, and
## all of them is All items.
func _pick_items() -> void:
	var on: Array = Powerups.clean(Game.net.settings.get("items")) if online else Game.items_picked()
	var picker := ItemsWindow.open(self, on)
	picker.done.connect(func(kinds: Array[String]) -> void:
		if online:
			_lobby_picked = kinds
		else:
			Game.set_items_picked(kinds)
		_set_items(Powerups.choice_of(kinds), kinds)
		_show()
		if _change.visible:
			_change.grab_focus()
		else:
			_items.grab_focus())


func _show() -> void:
	_weather.text = Conditions.race_pick_label(_weather_pick(), true)
	_time.text = Conditions.race_pick_label(_time_pick(), false)
	_items.text = Powerups.choice_label(_items_pick())
	_change.visible = _items_pick() == Powerups.SOME_ITEMS
	if _difficulty != null:
		_difficulty.text = Difficulty.name_of(Game.difficulty())
	if _ghost != null:
		_ghost.text = "On" if Game.time_trial_ghost() else "Off"


## Opens it over `parent`, with the focus on Weather. With `for_lobby` it's
## the online lobby's settings.
static func open(parent: Node, difficulty := false, for_lobby := false, ghost := false) -> RaceOptionsWindow:
	var window := RaceOptionsWindow.new(difficulty, for_lobby, ghost)
	parent.add_child(window)
	window.popup_centered(Vector2i(1, 1))
	window.reset_size()
	window.move_to_center()
	PadFocus.focus_first.call_deferred(window)
	if not PadFocus.using_pad:
		(window._weather if not window._weather.disabled else window._done).grab_focus.call_deferred()
	return window
