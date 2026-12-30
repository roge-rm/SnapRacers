extends Control

## One event per week. The board, preview and race always use the same event.
var _week: Button
var _body: BoxContainer
var _preview: VBoxContainer
var _course: Label
var _pictures: HBoxContainer
var _kart: TextureRect
var _picture_key := ""
var _equipment: Label
var _ends: Label
var _best: Label
var _mine: Label
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _earlier: Button
var _later: Button
var _page: Label
var _race: Button
var _post: Button
var _retry: Button
var _status: Label

var _event := {}
var _previous := false
var _offline := false
var _busy := false
var _offset := 0
var _total := 0
var _refresh_in := 0.0
var _posted := 0


func _ready() -> void:
	var column := MenuStyle.page(self, "Weekly challenge", go_back)
	_week = MenuStyle.link("Last week", func() -> void: _load_board(not _previous))
	MenuStyle.page_action(column, _week)
	var scroll := column.get_parent().get_parent()
	column.reparent(scroll.get_parent())
	scroll.get_parent().remove_child(scroll)
	scroll.queue_free()
	column.custom_minimum_size.x = 0.0
	column.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	_body = BoxContainer.new()
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 18)
	column.add_child(_body)
	_preview = VBoxContainer.new()
	_preview.size_flags_horizontal = SIZE_EXPAND_FILL
	_preview.alignment = BoxContainer.ALIGNMENT_CENTER
	_body.add_child(_preview)
	_course = _line(_preview, "LeadLabel")
	_pictures = HBoxContainer.new()
	_pictures.size_flags_vertical = SIZE_EXPAND_FILL
	_preview.add_child(_pictures)
	_kart = TextureRect.new()
	_kart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_kart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_kart.size_flags_horizontal = SIZE_EXPAND_FILL
	_pictures.add_child(_kart)
	Game.kart_pictures().ready_for.connect(_show_picture)
	_equipment = _line(_preview, "SmallLabel")
	_ends = _line(_preview, "AccentLabel")
	_best = _line(_preview, "LeadLabel")
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.pad(UiKit.panel(), 24, 12))
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	_body.add_child(panel)
	var board := VBoxContainer.new()
	panel.add_child(board)
	_mine = _line(board, "AccentLabel")
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	board.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	var pages := HBoxContainer.new()
	board.add_child(pages)
	_earlier = MenuStyle.link("Previous", func() -> void: _load_board(_previous, _offset - 25))
	pages.add_child(_earlier)
	_page = _line(pages, "SmallLabel")
	_later = MenuStyle.link("Next", func() -> void: _load_board(_previous, _offset + 25))
	pages.add_child(_later)
	_status = _line(column, "AccentLabel")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	column.add_child(actions)
	_retry = MenuStyle.button("Try again", func() -> void: _load_board(_previous, _offset))
	_post = MenuStyle.button("Post time", _submit)
	_race = MenuStyle.button("Race", _start)
	_race.theme_type_variation = "MainButton"
	for button in [_retry, _post, _race]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		actions.add_child(button)
	_body.resized.connect(_fit)
	_fit()
	_load_board(false)


func _fit() -> void:
	var narrow := _body.size.x < 860
	_body.vertical = narrow
	_pictures.visible = not narrow
	_preview.size_flags_vertical = SIZE_SHRINK_CENTER if narrow else SIZE_EXPAND_FILL


func _line(parent: Control, style: String, text := "") -> Label:
	var label := Label.new()
	label.theme_type_variation = style
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.text = text
	parent.add_child(label)
	return label


func _clock(hundredths: int) -> String:
	return "%d:%02d.%02d" % [hundredths / 6000, hundredths / 100 % 60, hundredths % 100]


func _load_board(previous: bool, offset := 0, notice := "") -> void:
	if _busy:
		return
	_busy = true
	_buttons("Loading...")
	var result: Dictionary = await Game.weekly.board(previous, offset)
	if not is_inside_tree():
		return
	_busy = false
	_previous = previous
	_week.text = "This week" if previous else "Last week"
	_offline = result.has("why")
	_event = ({} if previous else Game.weekly.cached()) if _offline else result.event
	_offset = 0 if _offline else offset
	_total = int(result.get("total", 0))
	_show_standings(result)
	_preview.visible = not _event.is_empty() and Game.weekly.compatible(_event)
	if _preview.visible:
		_show_course()
		_tick()
	if _offline:
		notice = result.why
	elif _event.get("cancelled", false):
		notice = "This challenge was cancelled."
	elif not _preview.visible:
		notice = "Update SnapRacers to play this challenge."
	_buttons(notice)
	if PadFocus.using_pad:
		if _offset > 0 and _rows.get_child_count() > 0:
			_rows.get_child(0).grab_focus()
		elif _race.visible:
			_race.grab_focus()
		else:
			_week.grab_focus()


func _show_course() -> void:
	var path := Tracks.path_of(_event.course)
	_course.text = "%s · %d laps" % [CourseOutline.of(path).name, _event.laps]
	if _pictures.get_child_count() > 1:
		var old := _pictures.get_child(0)
		_pictures.remove_child(old)
		old.queue_free()
	var map := CourseOutlineView.new(path)
	map.size_flags_horizontal = SIZE_EXPAND_FILL
	_pictures.add_child(map)
	_pictures.move_child(map, 0)
	var driver := Game.roster_driver(_event.driver)
	var kart := Game.stock_kart(_event.kart)
	_equipment.text = "%s · %s" % [kart.name, driver.name]
	_picture_key = "weekly/" + _event.week
	_kart.texture = Game.kart_pictures().take(_picture_key, kart, driver)
	var best: int = Game.weekly.best(_event)
	_best.text = "Your best  %s" % _clock(best) if best else ""


func _show_picture(key: String, picture: Texture2D) -> void:
	if key == _picture_key:
		_kart.texture = picture


func _show_standings(result: Dictionary) -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_scroll.scroll_vertical = 0
	var mine: Dictionary = result.get("mine", {})
	_posted = int(mine.get("time", 0))
	_mine.text = "Standings"
	if _posted > 0:
		_mine.text = "You   %d of %d   %s" % [mine.rank, _total, _clock(_posted)]
		if int(mine.get("gap", 0)) > 0:
			_mine.text += "   +%s" % _clock(int(mine.gap))
	elif _total == 0 and not _offline:
		_mine.text = "No times posted"
	for entry in result.get("rows", []):
		var line := HBoxContainer.new()
		line.focus_mode = FOCUS_ALL
		line.add_theme_stylebox_override("focus", UiKit.focus_ring(0.0, 3.0))
		_rows.add_child(line)
		var style := "AccentLabel" if entry.name == mine.get("name") else "SmallLabel"
		var rank := _line(line, style, str(int(entry.rank)))
		rank.custom_minimum_size.x = 64
		rank.size_flags_horizontal = SIZE_SHRINK_BEGIN
		var name_label := _line(line, style, entry.name)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var clock := _line(line, style, _clock(int(entry.time)))
		clock.custom_minimum_size.x = 116
		clock.size_flags_horizontal = SIZE_SHRINK_END
	_page.text = "%d racers" % _total if _total else ""
	_earlier.visible = _total > 25
	_later.visible = _total > 25


func _buttons(message: String) -> void:
	_status.text = message
	_status.visible = message != ""
	_week.disabled = _busy
	_earlier.disabled = _busy or _offset == 0
	_later.disabled = _busy or _offset + 25 >= _total
	_retry.visible = _offline
	_retry.disabled = _busy
	_race.visible = not _previous and not _event.is_empty() and _preview.visible and not _event.get("cancelled", false)
	_race.disabled = _busy
	if _race.visible:
		_race.text = "Race again" if Game.weekly.best(_event) > 0 else "Race"
		if _offline:
			_race.text = "Practice offline"
	_post.visible = _race.visible and not _offline and Game.weekly.can_post(_event)
	_post.disabled = _busy
	if _post.visible:
		_post.text = "Post %s" % _clock(Game.weekly.pending_time())


func _submit() -> void:
	_busy = true
	_buttons("")
	Game.weekly.post_prompt(self, _event, func(message: String) -> void:
		_busy = false
		if message.is_empty():
			_buttons("")
		else:
			_load_board(false, 0, message))


func _start() -> void:
	_busy = true
	_buttons("Getting ready...")
	Game.weekly.race_again(self, _event, _offline, func(message: String) -> void:
		_busy = false
		_buttons(message)
		_retry.show())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready() and is_visible_in_tree():
		_load_board(_previous, _offset)


func _process(delta: float) -> void:
	_refresh_in -= delta
	if _refresh_in <= 0 and not _busy and _preview.visible:
		_refresh_in = 1.0
		_tick()
		if _post.visible and not Game.weekly.can_post(_event):
			_post.hide()
		if not _previous and not _offline and not _event.get("cancelled", false) and Game.weekly.ended(_event):
			_load_board(false)


func _tick() -> void:
	if _previous:
		_ends.text = "Final standings"
		return
	var left: int = Game.weekly.remaining(_event)
	if left <= 0:
		_ends.text = "This week's challenge has ended."
	elif left >= 86400:
		_ends.text = "Ends in %d d %02d h" % [left / 86400, left / 3600 % 24]
	else:
		var when := Time.get_datetime_dict_from_unix_time(int(_event.ends) + int(Time.get_time_zone_from_system().bias) * 60)
		_ends.text = "Ends in %d h %02d min · %02d:%02d on %02d-%02d" % [left / 3600, left / 60 % 60, when.hour, when.minute, when.month, when.day]


func go_back() -> void:
	Game.show_single_player()
	if PadFocus.using_pad:
		Game._screen._weekly.grab_focus.call_deferred()
