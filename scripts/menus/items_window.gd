class_name ItemsWindow
extends PopupPanel

## The power-ups to turn on and off for Some items, each a tile with its
## picture and name, with All, None and Done under them. It sends `done` with
## the ones turned on when it closes, which can be none.

signal done(kinds: Array[String])

const ACROSS := 5
const TILE := Vector2(124.0, 96.0)

var _on: Array[String] = []
var _tiles := {}
var _done_button: Button


func _init(kinds: Array = []) -> void:
	_on = Powerups.clean(kinds)


func _ready() -> void:
	theme = MenuStyle.theme()
	# It only closes with Done, Back or B, never on losing focus.
	popup_window = false
	exclusive = true
	PadFocus.close_on_b(self)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiKit.GAP_M)
	add_child(column)
	var heading := MenuStyle.heading("Some items")
	(heading.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var grid := GridContainer.new()
	grid.columns = ACROSS
	grid.add_theme_constant_override("h_separation", UiKit.GAP_S)
	grid.add_theme_constant_override("v_separation", UiKit.GAP_S)
	column.add_child(grid)
	for kind in Powerups.ALL:
		var tile := ItemTile.new(kind)
		tile.custom_minimum_size = TILE
		tile.tapped.connect(_flip.bind(kind))
		grid.add_child(tile)
		_tiles[kind] = tile
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.GAP_M)
	column.add_child(row)
	var all := MenuStyle.button("All", func() -> void:
		_on = Powerups.kinds()
		_show())
	var none := MenuStyle.button("None", func() -> void:
		_on = []
		_show())
	_done_button = MenuStyle.button("Done", hide)
	for b in [all, none, _done_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	popup_hide.connect(func() -> void:
		done.emit(_on.duplicate())
		queue_free())
	_show()


## The power-ups turned on now.
func kinds() -> Array[String]:
	return _on.duplicate()


func _flip(kind: String) -> void:
	if _on.has(kind):
		_on.erase(kind)
	else:
		_on.append(kind)
	_on = Powerups.clean(_on)
	_show()


func _show() -> void:
	for kind in _tiles:
		var tile: ItemTile = _tiles[kind]
		tile.on = _on.has(kind)
		MenuStyle.mark(tile, tile.on)
		tile.queue_redraw()


## Opens it over `parent` with these power-ups on, a controller's focus on
## the first tile.
static func open(parent: Node, kinds: Array) -> ItemsWindow:
	var window := ItemsWindow.new(kinds)
	parent.add_child(window)
	window.popup_centered(Vector2i(1, 1))
	PadFocus.focus_first.call_deferred(window)
	if not PadFocus.using_pad:
		window._done_button.grab_focus.call_deferred()
	return window


## A power-up's picture with its name under it, faded when it's off.
class ItemTile extends ScrollButton:
	var kind := ""
	var on := true

	func _init(which: String) -> void:
		super()
		kind = which
		focus_mode = FOCUS_ALL
		tooltip_text = Powerups.name_of(which)

	func _draw() -> void:
		# The picture above, with room for the name under it.
		var picture := minf(size.x, size.y) - 46.0
		var middle := Vector2(size.x * 0.5, 8.0 + picture * 0.5)
		PowerupIcons.draw(self, kind, middle, picture)
		var font := get_theme_font("font")
		var font_size := UiKit.TINY
		var words := Powerups.name_of(kind)
		var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var colour := MenuStyle.ACCENT if on else Color(UiKit.WHITE, 0.45)
		draw_string(font, Vector2((size.x - width) * 0.5, size.y - 9.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
		# Off ones are dimmed with a dark wash over the picture.
		if not on:
			draw_rect(Rect2(Vector2(6.0, 4.0), Vector2(size.x - 12.0, picture + 12.0)), Color(UiKit.PANEL, 0.6))
