class_name DriverGrid
extends VBoxContainer

const CreationSort = preload("res://scripts/ui/creation_sort.gd")

## One grid of drivers, starting with your own (the
## one on the driver screen), the ones you've saved and a last card to make a
## new one. Stock drivers fill the rest of the row. Each card has a picture of the driver
## standing and their name. It's on the driver picker's page, and goes in a
## popup too.

signal picked(key: String)
signal new_driver

## How wide a card can be, and the most to a row. As many go across as fit,
## and they share the width.
const NARROWEST := 184.0
const WIDEST := 204.0
const MOST_ACROSS := 7
const GAP := 12
## How far in from a card's sides its picture and words are.
const INSET := 12.0
## Room beside the cards for the scroll bar.
const BAR := 16.0
## Room above the picture and under the words.
const EDGE := 8.0
## How tall a card is with its name on one line. A longer name makes its card
## taller, so every picture is the same size.
const HIGH := 184.0

## The pick key each card is for, as key -> card.
var cards := {}
var _current := ""
var _taken_by_p1 := ""
var _player := 0
var _can_make := true
var _portraits: DriverPortraits
## Which cards show which picture, as look key -> [card, ...].
var _waiting := {}
var sort_button: Button
var _grid: GridContainer
var _stock_twin := ""


## `current` is the pick marked as yours, and on player 2's grid
## `taken_by_p1` is the one player 1 has, which gets a P1 tag. Without
## `can_make` there's no New driver card.
func _init(current: String, taken_by_p1 := "", for_player := 0, can_make := true) -> void:
	# A saved driver the same as your own has no card, so your own's stands
	# in for it.
	var twin := CharacterDesign.own_twin()
	if twin != "":
		current = CharacterDesign.OWN_KEY if current == twin else current
		taken_by_p1 = CharacterDesign.OWN_KEY if taken_by_p1 == twin else taken_by_p1
	_current = current
	_taken_by_p1 = taken_by_p1
	_player = for_player
	_can_make = can_make
	add_theme_constant_override("separation", 8)


## How many cards go across in this much room.
static func across(room: float) -> int:
	return clampi(floori((room - BAR + GAP) / (NARROWEST + GAP)), 1, MOST_ACROSS)


## How wide each card is in this much room.
static func card_width(room: float) -> float:
	var count := across(room)
	return clampf(floorf((room - BAR - GAP * (count - 1)) / count), NARROWEST, WIDEST)


## How wide a row of cards is in this much room, for the page or popup around it.
static func width(room: float) -> float:
	var count := across(room)
	return card_width(room) * count + GAP * (count - 1)


## Sizes a section's cards for this much room, `high` with a name on one line.
static func fit_section(grid: GridContainer, room: float, high: float) -> void:
	grid.columns = across(room)
	for card: Control in grid.get_children():
		var words := 0.0
		for label: Label in card.get_node("Box").find_children("*", "Label", false, false):
			if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
				words += _fit_words(label, card_width(room) - INSET * 2.0)
			else:
				words += label.get_combined_minimum_size().y
		var picture: Control = card.get_node("Box/Picture")
		picture.custom_minimum_size.y = high - EDGE * 2.0 - _line(card, "CardTitleLabel") - _line(card, "NoteLabel")
		card.custom_minimum_size = Vector2(card_width(room), maxf(high, picture.custom_minimum_size.y + words + EDGE * 2.0))


## How tall one line of this kind of label is.
static func _line(on: Control, kind: String) -> float:
	return on.get_theme_font("font", kind).get_height(on.get_theme_font_size("font_size", kind))


## Makes the letters of a long name, or of what's wrong with a kart, smaller
## till it's on two lines, or three of the smallest. Returns how tall they are.
static func _fit_words(label: Label, wide: float) -> float:
	label.remove_theme_font_size_override("font_size")
	var font := label.get_theme_font("font")
	var biggest := label.get_theme_font_size("font_size")
	var tall := 0.0
	for points in [biggest, UiKit.NOTE, UiKit.SMALL]:
		label.add_theme_font_size_override("font_size", points)
		label.max_lines_visible = 3 if points == UiKit.SMALL else 2
		var words := TextParagraph.new()
		words.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		words.width = wide
		words.add_string(label.text, font, points)
		var lines := mini(words.get_line_count(), label.max_lines_visible)
		tall = lines * font.get_height(points) + (lines - 1) * label.get_theme_constant("line_spacing")
		if words.get_line_count() <= label.max_lines_visible:
			break
	return tall


## Fits the cards to this much room, each `lower` shorter where there's less
## height. The page or popup calls it, and again when its room changes.
func fit(room: float, lower := 0.0) -> void:
	custom_minimum_size.x = width(room)
	fit_section(_grid, room, HIGH - lower)


func _ready() -> void:
	_portraits = DriverPortraits.new()
	_portraits.ready_for.connect(_show_picture)
	add_child(_portraits)
	_grid = _section()
	# A fresh driver is also in the roster as Racer. Keep the stock pick
	# independent if it was already selected, even with just one card.
	var own := Game.character.to_dict()
	var designs := {}
	for key in CharacterDesign.pick_keys():
		var design := CharacterDesign.for_key(key)
		if key.begins_with(CharacterDesign.STOCK_KEY) and design.to_dict() == own:
			_stock_twin = key
			continue
		designs[key] = design
	if _stock_twin != "" and _taken_by_p1 == _stock_twin:
		_taken_by_p1 = CharacterDesign.OWN_KEY
	var make := _can_make
	for key in designs:
		if make and key.begins_with(CharacterDesign.STOCK_KEY):
			_grid.add_child(_new_card())
			make = false
		_add(key, designs[key])
	if make:
		_grid.add_child(_new_card())
	if cards.keys().filter(func(key: String) -> bool: return key.begins_with(CharacterDesign.SAVED_KEY)).size() > 1:
		CreationSort.reorder(_grid)
		sort_button = CreationSort.button(CreationSort.reorder.bind(_grid), false)
	mark(_current if cards.has(_current) or _current == _stock_twin else CharacterDesign.OWN_KEY)
	_scroll_to_marked()


## Marks this pick's card as the one picked.
func mark(key: String) -> void:
	_current = key
	for other in cards:
		MenuStyle.mark(cards[other], cards[other] == marked_card())


## Scrolls the page or popup this is in to the marked card, once it's laid
## out, since it can be down in the stock drivers.
func _scroll_to_marked() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var card := marked_card()
	var node := get_parent()
	while node != null and not node is ScrollContainer:
		node = node.get_parent()
	if node != null and card != null and is_instance_valid(card):
		(node as ScrollContainer).ensure_control_visible(card)


## The card for the marked pick, for a pad to start on.
func marked_card() -> Control:
	return cards.get(CharacterDesign.OWN_KEY if _current == _stock_twin else _current)


func _section() -> GridContainer:
	var grid := GridContainer.new()
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	add_child(grid)
	return grid


func _add(key: String, design: CharacterDesign) -> void:
	var card := _card(design.name)
	card.set_meta("driver", key)
	card.set_meta("sound", "fx/pick")
	var picture: TextureRect = card.get_node("Box/Picture")
	var look := DriverPortraits.key_of(design)
	picture.texture = DriverPortraits.picture(design)
	if picture.texture == null:
		if not _waiting.has(look):
			_waiting[look] = []
		_waiting[look].append(card)
		_portraits.take(design)
	var weight := design.weight_class()
	if key == CharacterDesign.OWN_KEY:
		weight = "Yours · " + weight
	elif key.begins_with(CharacterDesign.SAVED_KEY):
		weight = "Saved · " + weight
		card.set_meta("sort_author", "")
		card.set_meta("sort_path", "%s/%s.json" % [CharacterDesign.SAVE_DIR, key.trim_prefix(CharacterDesign.SAVED_KEY)])
		card.set_meta("sort_name", design.name)
	card.get_node("Box").add_child(weight_label(weight))
	if key == _taken_by_p1 and _player == 2:
		card.add_child(_p1_tag())
	card.tapped.connect(func() -> void:
		var pick := _stock_twin if key == CharacterDesign.OWN_KEY and _stock_twin != "" and _current == _stock_twin else key
		mark(pick)
		picked.emit(pick))
	_grid.add_child(card)
	cards[key] = card


func _new_card() -> ScrollButton:
	var card := _card("New driver")
	card.set_meta("driver", "new")
	add_plus(card)
	card.tapped.connect(func() -> void: new_driver.emit())
	return card


func _card(title: String) -> ScrollButton:
	return base_card(title)


## A card with a picture and a name under it, for a driver or a kart.
## fit_section() sets the picture's height.
static func base_card(title: String) -> ScrollButton:
	var card := ScrollButton.new()
	card.theme_type_variation = "CardButton"
	card.focus_mode = FOCUS_ALL
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = INSET
	box.offset_right = -INSET
	box.offset_top = EDGE
	box.offset_bottom = -EDGE
	card.add_child(box)
	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(picture)
	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = title
	name_label.theme_type_variation = "CardTitleLabel"
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.max_lines_visible = 2
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(name_label)
	return card


## The line under a card's name.
static func weight_label(text: String) -> Label:
	var label := Label.new()
	label.name = "Weight"
	label.text = text
	label.theme_type_variation = "NoteLabel"
	label.mouse_filter = MOUSE_FILTER_IGNORE
	return label


## The big plus on the card that makes a new one.
static func add_plus(card: Control) -> void:
	var plus := Label.new()
	plus.text = "+"
	plus.theme_type_variation = "HeadingLabel"
	plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plus.add_theme_font_size_override("font_size", 80)
	plus.mouse_filter = MOUSE_FILTER_IGNORE
	plus.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	card.get_node("Box/Picture").add_child(plus)


## A tag in player 1's colour on the card player 1 picked.
func _p1_tag() -> PanelContainer:
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", UiKit.pad(UiKit.slant(Game.tag_colour(0)), 12, 2, UiKit.LEAN, 32.0))
	tag.mouse_filter = MOUSE_FILTER_IGNORE
	tag.set_anchors_preset(PRESET_TOP_RIGHT)
	tag.grow_horizontal = GROW_DIRECTION_BEGIN
	tag.offset_left = -8.0
	tag.offset_right = -8.0
	tag.offset_top = 8.0
	var label := Label.new()
	label.text = "P1"
	label.theme_type_variation = "TagLabel"
	tag.add_child(label)
	return tag


func _show_picture(look: String, picture: Texture2D) -> void:
	for card in _waiting.get(look, []):
		if is_instance_valid(card):
			card.get_node("Box/Picture").texture = picture
	_waiting.erase(look)
