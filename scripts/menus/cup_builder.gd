class_name CupBuilder
extends Control

## Make a Grand Prix cup of your own or change one, with a name, its trophy,
## its items and its races in order, from the courses you've built.

## A trophy tile's size.
const TILE := Vector2(96.0, 120.0)
## The course cards to a row, and the gap between them.
const COLUMNS := 3
const GAP := 12

var path := ""
var back := Callable()
var cup: CupDesign
var _name: LineEdit
var _trophies: HFlowContainer
## All items, No items and Some items, by their choice.
var _item_buttons := {}
## The trophy tiles' pictures by their key, filled in as they're taken.
var _tiles := {}
var _list: VBoxContainer
var _picker: GridContainer
var _problem: Label
var _save: Button
var _share: Button
var _delete_dialog: ConfirmationDialog


func _init(from := "", leave := Callable()) -> void:
	path = from
	back = leave


func _ready() -> void:
	cup = CupDesign.load_file(path) if path != "" else null
	if cup == null:
		cup = CupDesign.new()
		cup.made_by = Game.player_name()
		path = ""
	var column := MenuStyle.page(self, "Change a cup" if path != "" else "Make a cup", go_back, 760.0)

	column.add_child(MenuStyle.heading("Name"))
	_name = LineEdit.new()
	PadKeyboard.attach(_name)
	_name.max_length = 32
	_name.text = cup.name
	_name.text_changed.connect(func(text: String) -> void:
		cup.name = text.strip_edges()
		_show())
	column.add_child(_name)

	column.add_child(MenuStyle.heading("Trophy"))
	_trophies = HFlowContainer.new()
	_trophies.add_theme_constant_override("h_separation", 8)
	_trophies.add_theme_constant_override("v_separation", 8)
	column.add_child(_trophies)
	Game.trophy_pictures().ready_for.connect(_on_picture)
	_show_trophies()

	column.add_child(MenuStyle.heading("Items"))
	var items_row := HBoxContainer.new()
	items_row.add_theme_constant_override("separation", UiKit.GAP_M)
	column.add_child(items_row)
	for pick in Powerups.ITEM_PICKS:
		var b := MenuStyle.button(Powerups.choice_label(pick), _pick_items.bind(pick))
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		items_row.add_child(b)
		_item_buttons[pick] = b
	_show_items()

	column.add_child(MenuStyle.heading("Races"))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	column.add_child(_list)
	_problem = Label.new()
	_problem.theme_type_variation = "DangerLabel"
	column.add_child(_problem)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	_save = MenuStyle.button("Save the cup", save)
	_save.theme_type_variation = "MainButton"
	_save.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(_save)
	_share = MenuStyle.button("Share", share)
	row.add_child(_share)
	if path != "":
		row.add_child(MenuStyle.link("Delete it", func() -> void: _delete_dialog.popup_centered()))

	column.add_child(MenuStyle.heading("Add a race"))
	_picker = GridContainer.new()
	_picker.columns = COLUMNS
	_picker.add_theme_constant_override("h_separation", GAP)
	_picker.add_theme_constant_override("v_separation", GAP)
	column.add_child(_picker)
	var yours := CourseGrid.your_courses()
	for p in yours:
		var card := CourseGrid.preview_card(p, MenuStyle.ACCENT)
		card.content.get_child(0).custom_minimum_size.y = 150.0
		card.tapped.connect(func() -> void:
			if cup.add(p):
				_show()
			else:
				Sounds.play("fx/nope"))
		_picker.add_child(card)
	if yours.is_empty():
		var make := MenuCard.new()
		make.set_meta("add", true)
		make.content.alignment = BoxContainer.ALIGNMENT_CENTER
		make.plus()
		make.line("Make a course")
		make.tapped.connect(Game.show_track_editor)
		_picker.add_child(make)
	# The margins grow to clear a camera hole, which changes the room.
	var margin := MenuStyle.page_margin(column)
	margin.resized.connect(_fit.bind(column))
	margin.theme_changed.connect(_fit.bind(column))
	_fit(column)
	MenuStyle.back_at_bottom(column, go_back)

	_delete_dialog = ConfirmationDialog.new()
	PadFocus.close_on_b(_delete_dialog)
	PadFocus.start_on_cancel(_delete_dialog)
	_delete_dialog.theme = MenuStyle.theme()
	_delete_dialog.title = "Delete %s?" % cup.name
	_delete_dialog.dialog_text = "The courses in it stay where they are."
	_delete_dialog.ok_button_text = "Delete"
	_delete_dialog.confirmed.connect(func() -> void:
		var result := CreationLibrary.delete(Sharing.CUP, path)
		if result.has("why"):
			_problem.text = result.why
			_problem.show()
		else:
			go_back())
	add_child(_delete_dialog)
	_show()


## One tile for the trophy picked from the cup's name, one for each trophy
## the game's cups use, then the extra ones. The one the cup awards is lit.
func _show_trophies() -> void:
	for child in _trophies.get_children():
		child.queue_free()
	_tiles.clear()
	var by_name := Button.new()
	by_name.text = "From its name"
	by_name.autowrap_mode = TextServer.AUTOWRAP_WORD
	by_name.set_meta("trophy", "")
	by_name.custom_minimum_size = TILE
	by_name.pressed.connect(_pick_trophy.bind(""))
	BuilderStyle.dress_tile(by_name, cup.trophy == "")
	_trophies.add_child(by_name)
	var picks := []
	for game_cup in GrandPrix.cups():
		picks.append([str(game_cup.id), str(game_cup.name), game_cup.get("trophy", {}), Color(game_cup.get("colour", "#a3a2a4"))])
	for id in TrophyModel.EXTRAS:
		var extra: Dictionary = TrophyModel.EXTRAS[id]
		picks.append([id, extra.name, {"top": extra.top}, Color(extra.colour)])
	for pick in picks:
		var id: String = pick[0]
		var spec: Dictionary = pick[2]
		var colour: Color = pick[3]
		var key := TrophyThumbnails.key_of(spec, colour, "gold")
		var tile := Button.new()
		tile.set_meta("trophy", id)
		tile.tooltip_text = pick[1]
		tile.custom_minimum_size = TILE
		tile.icon = TrophyThumbnails.picture(key)
		tile.expand_icon = true
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.pressed.connect(_pick_trophy.bind(id))
		BuilderStyle.dress_tile(tile, cup.trophy == id)
		_trophies.add_child(tile)
		_tiles[key] = _tiles.get(key, []) + [tile]
		Game.trophy_pictures().take(spec, colour, "gold")


## All items and No items are set at once, and Some items opens the
## power-ups to turn on and off.
func _pick_items(pick: String) -> void:
	match pick:
		Powerups.ALL_ITEMS:
			cup.set_items(null)
		Powerups.NO_ITEMS:
			cup.set_items([])
		Powerups.SOME_ITEMS:
			var on: Array = cup.items if cup.items is Array and not cup.items.is_empty() else Array(Game.items_picked())
			ItemsWindow.open(self, on).done.connect(func(kinds: Array[String]) -> void:
				cup.set_items(kinds)
				_show_items()
				_item_buttons[Powerups.choice_of(cup.items_on())].grab_focus())
	_show_items()


func _show_items() -> void:
	var now := Powerups.choice_of(cup.items_on())
	for pick in _item_buttons:
		MenuStyle.mark(_item_buttons[pick], pick == now)


func _pick_trophy(id: String) -> void:
	cup.trophy = id
	_show_trophies()


func _on_picture(key: String, picture: Texture2D) -> void:
	for tile in _tiles.get(key, []):
		if is_instance_valid(tile):
			tile.icon = picture


## Cards share the room inside the margins evenly.
func _fit(column: Control) -> void:
	var width := minf(MenuStyle.page_room(column), 760.0)
	var card_width := (width - GAP * (COLUMNS - 1)) / COLUMNS
	for card in _picker.get_children():
		card.custom_minimum_size.x = card_width


## The races so far and whether it can be saved.
func _show() -> void:
	for child in _list.get_children():
		child.queue_free()
	for i in cup.races.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var label := Label.new()
		label.text = "%d.  %s" % [i + 1, cup.course_names()[i]]
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(label)
		if i > 0:
			row.add_child(MenuStyle.chip("Earlier", func() -> void:
				var race = cup.races.pop_at(i)
				cup.races.insert(i - 1, race)
				_show()))
		row.add_child(MenuStyle.chip("Take out", func() -> void:
			cup.races.remove_at(i)
			_show()))
		_list.add_child(row)
	var problem := cup.problem()
	if problem == "" and cup.name == "":
		problem = "It needs a name."
	_problem.text = problem
	_problem.visible = problem != ""
	_save.disabled = problem != ""
	_share.disabled = problem != ""


func share() -> void:
	if cup.problem() != "" or cup.name.strip_edges() == "":
		return
	ShareWindow.open(Sharing.envelope_for(Sharing.CUP, cup.to_dict()), self)


func save() -> void:
	if cup.problem() != "" or cup.name == "":
		return
	var old := path
	# Keep the saved file's identity while editing from Creations.
	if back.is_valid():
		var result := CreationLibrary.save(Sharing.CUP, path if path != "" else Sharing.path_for(Sharing.CUP, cup.name), cup.to_dict(), path != "")
		if result.has("why"):
			_problem.text = result.why
			_problem.show()
			return
		path = result.path
	else:
		path = cup.save()
	if path == "":
		_problem.text = "I couldn't save the cup."
		_problem.show()
		return
	if old != "" and old != path:
		var result := CreationLibrary.delete(Sharing.CUP, old)
		if result.has("why"):
			_problem.text = result.why
			_problem.show()
			return
	go_back()


func go_back() -> void:
	if back.is_valid():
		back.call()
	else:
		Game.show_your_cups()
