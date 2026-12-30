extends RefCounted

## Local creations share an order for this session. Karts and drivers have no author.
enum { NAME, SAVED, AUTHOR }
static var _order := NAME
static var _reverse := false


static func button(changed: Callable, authors := true) -> Button:
	var sort := Button.new()
	sort.text = "Sort"
	sort.theme_type_variation = "SmallButton"
	sort.set_meta("authors", authors)
	sort.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sort.pressed.connect(_choose.bind(sort, changed))
	return sort


static func _choose(sort: Button, changed: Callable) -> void:
	var authors: bool = sort.get_meta("authors")
	var popup := PopupPanel.new()
	popup.theme = MenuStyle.theme()
	sort.add_child(popup)
	PadFocus.close_on_b(popup)
	popup.popup_hide.connect(popup.queue_free)
	var grid := GridContainer.new()
	grid.columns = 2
	popup.add_child(grid)
	var titles := [["Name A to Z", "Name Z to A"], ["Newest save", "Oldest save"], ["Author A to Z", "Author Z to A"]]
	var current := NAME if not authors and _order == AUTHOR else _order
	var focus: Button
	for key in (3 if authors else 2):
		for reverse in [false, true]:
			var choice := MenuStyle.option(titles[key][int(reverse)], func() -> void:
				_order = key
				_reverse = reverse
				popup.hide()
				changed.call())
			grid.add_child(choice)
			if key == current and reverse == (_reverse and current == _order):
				MenuStyle.mark(choice, true)
				focus = choice
	popup.popup_centered()
	if PadFocus.using_pad:
		focus.grab_focus()


static func _before(a: Dictionary, b: Dictionary) -> bool:
	var order := 0
	if _order == SAVED:
		order = signi(int(b.stamp) - int(a.stamp))
	elif _order == AUTHOR:
		if a.author.is_empty() != b.author.is_empty():
			return b.author.is_empty()
		order = str(a.author).nocasecmp_to(b.author)
	var name_order := str(a.name).nocasecmp_to(b.name)
	if _order == NAME:
		order = name_order
	if order != 0:
		return order > 0 if _reverse else order < 0
	return name_order < 0 if name_order != 0 else a.path < b.path


static func entries(items: Array[Dictionary]) -> void:
	for item in items:
		if _order == SAVED:
			item.stamp = FileAccess.get_modified_time(item.path)
		elif _order == AUTHOR:
			item.author = str(item.get("data", {}).get("made_by", item.get("author", ""))).strip_edges()
	items.sort_custom(_before)


static func _entry(child: Node) -> Dictionary:
	var path: String = child.get_meta("sort_path")
	var title: String = child.get_meta("sort_name", "")
	var author: String = child.get_meta("sort_author", "")
	if title == "" or (_order == AUTHOR and not child.has_meta("sort_author")):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			title = str(data.get("name", title))
			author = str(data.get("made_by", author))
	return {"name": title if title != "" else path.get_file().get_basename(), "path": path, "author": author}


## Move just the saved cards, leaving the garage, new design and stock cards in place.
static func reorder(parent: Control) -> void:
	var slots: Array[int] = []
	var items: Array[Dictionary] = []
	for child in parent.get_children():
		if child.has_meta("sort_path"):
			var item := _entry(child)
			item.card = child
			items.append(item)
			slots.append(child.get_index())
	entries(items)
	for i in items.size():
		parent.move_child(items[i].card, slots[i])
