class_name PictureGrid
extends ScrollContainer

## Picture cards for saved and stock designs in a scrolling grid, in sections
## with headings. Pictures already made, in memory or saved, go on the cards
## as they're built. The rest are only made once their card has scrolled into
## view, as many a frame as fit in FRAME_BUDGET.
##
## Each entry is { kind, name } with a "path" to the design's file or its
## "data", and can have "notes", smaller lines under the name. An entry with
## "readable" false gets no picture, and one with neither path nor data stays
## blank until `give` hands it data. A card has the entry's path, or its "id"
## when it has no path, in its "creation" meta.

signal tapped(entry: Dictionary)

const PREVIEW_HEIGHT := 94.0
const CAPTION_SIZE := 18
const GAP := 8
## Room for the scroll bar.
const BAR := 16.0
## Microseconds spent putting pictures on new cards as they're built, and
## starting pictures each frame after that, past the first.
const BUILD_BUDGET := 12000
const FRAME_BUDGET := 6000

## Narrowest a card can be before a column's dropped, and the most columns.
var card_width := 140.0
var most_columns := 4
var picture_height := PREVIEW_HEIGHT
## The path of the card that's lit up as picked, if any.
var selected := ""
var cards: Array[MenuCard] = []

var _sections: VBoxContainer
## Pictures not made yet, as {picture: entry}.
var _pending := {}
var _waiting := {}
## Designs already read for pictures still to make, by picture.
var _designs := {}
## The frame pictures were last put on as cards were built, and the time spent.
var _built_on := -1
var _built_for := 0
## The entry each card was made from.
var _entries := {}
var _portraits: DriverPortraits
var _karts: KartThumbnails
static var _boxes := {}


func _init() -> void:
	follow_focus = true
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sections = VBoxContainer.new()
	_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections.add_theme_constant_override("separation", 8)
	add_child(_sections)
	resized.connect(fit)
	get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: show_pictures())


func _ready() -> void:
	set_process(false)


func clear() -> void:
	_pending.clear()
	_waiting.clear()
	_designs.clear()
	_entries.clear()
	cards.clear()
	for child in _sections.get_children():
		_sections.remove_child(child)
		child.queue_free()


## A line of words in place of cards, for an empty grid.
func show_empty(text: String) -> Label:
	var label := Label.new()
	label.text = text
	_sections.add_child(label)
	return label


## Adds a grid of cards under a heading, or none if `title` is "". Returns
## the new cards.
func add_section(title: String, entries: Array) -> Array[MenuCard]:
	var added: Array[MenuCard] = []
	var grid := GridContainer.new()
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	var font := get_theme_font("font", "CardTitleLabel")
	var line_height := font.get_height(CAPTION_SIZE) if font != null else CAPTION_SIZE * 1.3
	# About a screenful of cards get their pictures as they're built; the rest
	# wait until they're scrolled into view.
	var high := get_viewport_rect().size.y if is_inside_tree() else 720.0
	var screenful := most_columns * ceili(high / picture_height)
	for entry: Dictionary in entries:
		var card := MenuCard.new()
		var picture := card.picture(null, picture_height)
		picture.resized.connect(show_pictures)
		var label := card.line(str(entry.get("name", "")))
		label.add_theme_font_size_override("font_size", CAPTION_SIZE)
		label.max_lines_visible = 2
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.custom_minimum_size.y = line_height * 2.0 + label.get_theme_constant("line_spacing")
		for note in entry.get("notes", []):
			var small := card.line(str(note), false)
			small.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			small.autowrap_mode = TextServer.AUTOWRAP_OFF
		card.tooltip_text = str(entry.get("name", ""))
		card.set_meta("creation", str(entry.get("path", entry.get("id", ""))))
		card.tapped.connect(func() -> void: tapped.emit(entry))
		grid.add_child(card)
		cards.append(card)
		added.append(card)
		_entries[card] = entry
		if entry.get("readable", true) and (str(entry.get("path", "")) != "" or entry.get("data") is Dictionary):
			if cards.size() > screenful or not _try_instant(entry, picture):
				_pending[picture] = entry
	if grid.get_child_count() == 0:
		grid.free()
		return added
	if title != "":
		_sections.add_child(MenuStyle.heading(title))
	_sections.add_child(grid)
	fit()
	return added


## The card for a path, or null.
func card_for(path: String) -> MenuCard:
	for card in cards:
		if card.get_meta("creation", "") == path:
			return card
	return null


## Gives a blank card the design data to make its picture from, once.
func give(card: MenuCard, data: Dictionary) -> void:
	if not _entries.has(card) or card.has_meta("given"):
		return
	card.set_meta("given", true)
	var entry: Dictionary = _entries[card].duplicate()
	entry.data = data
	if (card.size.x > 0.0 and not in_view(card)) or not _try_instant(entry, picture_of(card)):
		_pending[picture_of(card)] = entry
		show_pictures()


## True when some of the card is scrolled into view.
func in_view(card: Control) -> bool:
	return is_instance_valid(card) and card.size.x > 0.0 and get_global_rect().intersects(card.get_global_rect())


## Whether a card's in view or in the row below it.
func near_view(card: Control) -> bool:
	if not is_instance_valid(card) or card.size.x <= 0.0:
		return false
	var shown := get_global_rect()
	shown.size.y += card.size.y + GAP
	return shown.intersects(card.get_global_rect())


## The picture on a card, which things can be put over.
static func picture_of(card: MenuCard) -> TextureRect:
	return card.content.get_child(0)


## Lights up the card for this path as the picked one.
func pick(path: String) -> void:
	selected = path
	for card in cards:
		var on: bool = path != "" and card.get_meta("creation", "") == path
		for state in ["normal", "hover"]:
			card.add_theme_stylebox_override(state, _box(state, on))


## A card's box, and for the picked one filled with the accent colour and
## edged with it, the way BuilderStyle lights up a picked tile.
static func _box(state: String, picked: bool) -> StyleBox:
	var key := state + (" picked" if picked else "")
	if not _boxes.has(key):
		var box: SlantBox = UiKit.card(state)
		if picked:
			box.fill = Color(UiKit.ACCENT, 0.22 if state == "normal" else 0.3)
			box.edge = UiKit.ACCENT
			box.edge_width = 2
		_boxes[key] = box
	return _boxes[key]


## Picks the number of columns for the width and sizes the cards to fill it.
func fit() -> void:
	var width := maxf(size.x - BAR, 1.0)
	var columns := clampi(floori((width + GAP) / (card_width + GAP)), 1, most_columns)
	var wide := floorf((width - (columns - 1) * GAP) / columns)
	for child in _sections.get_children():
		if child is GridContainer:
			child.columns = columns
			for card: MenuCard in child.get_children():
				card.custom_minimum_size.x = wide


## Starts making pictures for the cards in view.
func show_pictures() -> void:
	if is_visible_in_tree() and not _pending.is_empty():
		set_process(true)


func _process(_delta: float) -> void:
	# Starts pictures for the cards in view, as many as fit in the budget.
	var shown := get_global_rect()
	var from := Time.get_ticks_usec()
	for picture: TextureRect in _pending.keys():
		if not is_instance_valid(picture):
			_pending.erase(picture)
			_designs.erase(picture)
			continue
		if picture.size.x > 0.0 and shown.intersects(picture.get_global_rect()):
			if Time.get_ticks_usec() - from > FRAME_BUDGET:
				return
			var entry: Dictionary = _pending[picture]
			_pending.erase(picture)
			_show_picture(entry, picture)
	set_process(false)


## _instant() while this frame has time for it.
func _try_instant(entry: Dictionary, picture: TextureRect) -> bool:
	var frame := Engine.get_process_frames()
	if _built_on != frame:
		_built_on = frame
		_built_for = 0
	if _built_for > BUILD_BUDGET:
		return false
	var from := Time.get_ticks_usec()
	var done := _instant(entry, picture)
	_built_for += Time.get_ticks_usec() - from
	return done


## Puts the picture on now if it's quick: an outline, or a picture that's in
## memory or saved. Gives back false when it has to be made.
func _instant(entry: Dictionary, picture: TextureRect) -> bool:
	match str(entry.get("kind", "")):
		Sharing.COURSE, Sharing.CUP:
			_show_picture(entry, picture)
			return true
		Sharing.DRIVER:
			var driver: CharacterDesign = _design(entry, picture)
			picture.texture = DriverPortraits.picture(driver)
		Sharing.KART:
			var design: KartDesign = _design(entry, picture)
			var driver := CharacterDesign.for_key(Game.driver_choice())
			picture.texture = _kart_pictures().ready_now(kart_key(entry, driver), design, driver)
	if picture.texture != null:
		_designs.erase(picture)
		return true
	return false


## The design an entry's picture shows, read once.
func _design(entry: Dictionary, picture: TextureRect) -> Variant:
	if _designs.has(picture):
		return _designs[picture]
	var path := str(entry.get("path", ""))
	# A file's read the same way the editors read it, so data's only for
	# entries without one.
	var data = entry.get("data") if path == "" else null
	var design: Variant = null
	match str(entry.get("kind", "")):
		Sharing.CUP:
			design = CupDesign.from_dict(data) if data is Dictionary else CupDesign.load_file(path)
		Sharing.DRIVER:
			design = CharacterDesign.from_dict(data) if data is Dictionary else CharacterDesign.load_file(path)
		Sharing.KART:
			design = KartDesign.from_dict(data) if data is Dictionary else KartDesign.load_file(path)
	_designs[picture] = design
	return design


static func kart_key(entry: Dictionary, driver: CharacterDesign) -> String:
	return CreationPictures.kart_key(str(entry.get("path", "")), entry.get("data"), driver)


func _kart_pictures() -> KartThumbnails:
	if _karts == null:
		_karts = Game.kart_pictures()
		_karts.ready_for.connect(_picture_ready)
	return _karts


func _show_picture(entry: Dictionary, picture: TextureRect) -> void:
	var path := str(entry.get("path", ""))
	var data = entry.get("data") if path == "" else null
	var view: Control
	match str(entry.get("kind", "")):
		Sharing.COURSE:
			view = CourseOutlineView.of_data(data) if data is Dictionary else CourseOutlineView.new(path)
		Sharing.CUP:
			view = CupPicture.new(_design(entry, picture))
		Sharing.DRIVER:
			if _portraits == null:
				_portraits = DriverPortraits.new()
				_portraits.ready_for.connect(_picture_ready)
				add_child(_portraits)
			var driver: CharacterDesign = _design(entry, picture)
			picture.texture = DriverPortraits.picture(driver)
			if picture.texture == null:
				_waiting.get_or_add(DriverPortraits.key_of(driver), []).append(picture)
				_portraits.take(driver)
		Sharing.KART:
			var design: KartDesign = _design(entry, picture)
			var driver := CharacterDesign.for_key(Game.driver_choice())
			var key := kart_key(entry, driver)
			picture.texture = _kart_pictures().take(key, design, driver)
			if picture.texture == null:
				_waiting.get_or_add(key, []).append(picture)
	_designs.erase(picture)
	if view != null:
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# Under anything already put over the picture.
		picture.add_child(view)
		picture.move_child(view, 0)


func _picture_ready(key: String, texture: Texture2D) -> void:
	for picture: TextureRect in _waiting.get(key, []):
		if is_instance_valid(picture):
			picture.texture = texture
	_waiting.erase(key)
