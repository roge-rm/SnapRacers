class_name EditorLoadWindow
extends PopupPanel

## Saved and stock designs in the editors, with pictures for the cards in view.

signal chosen(path: String)
signal add_pressed

const CARD_WIDTH := 140.0
const PREVIEW_HEIGHT := 94.0
const CAPTION_SIZE := 18
const GAP := 8
const BAR := 16.0

var _kind: String
var _scroll: ScrollContainer
var _sections: VBoxContainer
var _pending := {}
var _waiting := {}
var _portraits: DriverPortraits
var _karts: KartThumbnails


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
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_sections = VBoxContainer.new()
	_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections.add_theme_constant_override("separation", 8)
	_scroll.add_child(_sections)
	_scroll.resized.connect(_fit_cards)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _queue_previews())
	popup_hide.connect(func() -> void:
		set_process(false)
		_clear_cards())
	set_process(false)


func open_library(saved: Array[String], stock: Array[String]) -> void:
	_clear_cards()
	_add_section("Your %ss" % _kind, saved)
	_add_section("Stock %ss" % _kind, stock)
	var room := get_parent().get_viewport().get_visible_rect().size
	min_size = Vector2i(room * 0.86).min(Vector2i(800, 570))
	popup_centered(min_size)
	_scroll.scroll_vertical = 0
	_fit_cards()
	set_process(true)
	PadFocus.focus_first(self)


func _clear_cards() -> void:
	_pending.clear()
	_waiting.clear()
	for child in _sections.get_children():
		_sections.remove_child(child)
		child.queue_free()


func _add_section(title: String, paths: Array[String]) -> void:
	var grid := GridContainer.new()
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	var line_height := theme.get_font("font", "CardTitleLabel").get_height(CAPTION_SIZE)
	for path in paths:
		# Just the name here. A course may have terrain to unpack and road to build.
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if _kind == Sharing.COURSE and not data is Dictionary:
			continue
		var caption := str(data.get("name", "My " + _kind)) if data is Dictionary else path.get_file().get_basename()
		var card := MenuCard.new()
		var preview := card.picture(null, PREVIEW_HEIGHT)
		preview.resized.connect(_queue_previews)
		var label := card.line(caption)
		label.add_theme_font_size_override("font_size", CAPTION_SIZE)
		label.max_lines_visible = 2
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.custom_minimum_size.y = line_height * 2.0 + label.get_theme_constant("line_spacing")
		card.tooltip_text = caption
		card.set_meta("creation", path)
		card.tapped.connect(func() -> void:
			hide()
			chosen.emit(path))
		grid.add_child(card)
		_pending[path] = preview
	if grid.get_child_count() == 0:
		grid.free()
		return
	_sections.add_child(MenuStyle.heading(title))
	_sections.add_child(grid)


func _fit_cards() -> void:
	var width := maxf(_scroll.size.x - BAR, 1.0)
	var columns := clampi(floori((width + GAP) / (CARD_WIDTH + GAP)), 1, 4)
	var card_width := floorf((width - (columns - 1) * GAP) / columns)
	for child in _sections.get_children():
		if child is GridContainer:
			child.columns = columns
			for card: MenuCard in child.get_children():
				card.custom_minimum_size.x = card_width


func _queue_previews() -> void:
	if visible:
		set_process(true)


func _process(_delta: float) -> void:
	# One new preview per frame, only when its card has scrolled into view.
	var shown := _scroll.get_global_rect()
	for path: String in _pending.keys():
		var picture: TextureRect = _pending[path]
		if picture.size.x > 0.0 and shown.intersects(picture.get_global_rect()):
			_pending.erase(path)
			_show_preview(path, picture)
			return
	set_process(false)


func _show_preview(path: String, picture: TextureRect) -> void:
	match _kind:
		Sharing.COURSE:
			var outline := CourseOutlineView.new(path)
			outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			picture.add_child(outline)
		Sharing.DRIVER:
			if _portraits == null:
				_portraits = DriverPortraits.new()
				_portraits.ready_for.connect(_show_picture)
				add_child(_portraits)
			var driver := CharacterDesign.load_file(path)
			picture.texture = DriverPortraits.picture(driver)
			if picture.texture == null:
				_waiting.get_or_add(DriverPortraits.key_of(driver), []).append(picture)
				_portraits.take(driver)
		Sharing.KART:
			if _karts == null:
				_karts = Game.kart_pictures()
				_karts.ready_for.connect(_show_picture)
			var design := KartDesign.load_file(path)
			var driver := CharacterDesign.for_key(Game.driver_choice())
			var key := (KartDesign.key_for(path) if path.begins_with(KartDesign.SAVE_DIR) else path.get_file().get_basename()) + "@" + DriverPortraits.key_of(driver)
			picture.texture = _karts.take(key, design, driver)
			if picture.texture == null:
				_waiting.get_or_add(key, []).append(picture)


func _show_picture(key: String, texture: Texture2D) -> void:
	for picture: TextureRect in _waiting.get(key, []):
		if is_instance_valid(picture):
			picture.texture = texture
	_waiting.erase(key)
