class_name EditorLoadWindow
extends PopupPanel

## Saved and stock designs in the editors, with pictures for the cards in view.

signal chosen(path: String)
signal add_pressed

var _kind: String
## The grid of cards, which scrolls.
var _scroll: PictureGrid


func _init(kind: String) -> void:
	_kind = kind


func _ready() -> void:
	theme = MenuStyle.theme()
	PadFocus.close_on_b(self)
	var column := VBoxContainer.new()
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := MenuStyle.heading("Load a " + _kind)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(MenuStyle.link("Close", hide, "close"))
	var add := MenuStyle.button("Add a %s..." % _kind, func() -> void:
		hide()
		add_pressed.emit())
	add.name = "AddDesign"
	column.add_child(add)
	_scroll = PictureGrid.new()
	column.add_child(_scroll)
	_scroll.tapped.connect(func(entry: Dictionary) -> void:
		hide()
		chosen.emit(entry.path))
	popup_hide.connect(_scroll.clear)


func open_library(saved: Array[String], stock: Array[String]) -> void:
	_scroll.clear()
	_scroll.add_section("Your %ss" % _kind, _entries(saved))
	_scroll.add_section("Stock %ss" % _kind, _entries(stock))
	var room := get_parent().get_viewport().get_visible_rect().size
	min_size = Vector2i(room * 0.86).min(Vector2i(800, 570))
	popup_centered(min_size)
	_scroll.scroll_vertical = 0
	_scroll.fit()
	_scroll.show_pictures()
	PadFocus.focus_first(self)


func _entries(paths: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for path in paths:
		# Just the name here. A course may have terrain to unpack and road to build.
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if _kind == Sharing.COURSE and not data is Dictionary:
			continue
		var caption := str(data.get("name", "My " + _kind)) if data is Dictionary else path.get_file().get_basename()
		out.append({"kind": _kind, "name": caption, "path": path})
	return out
