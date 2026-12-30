class_name SettingsScreen
extends Control

## Settings, in tabs. Everything saves as soon as you change it.

const TABS := ["Player", "Controls", "Sound", "Display"]

var _tab_buttons: Array[Button] = []
var _underlines: Array[ColorRect] = []
var _pages: Array[Control] = []
var _racing_name: Button
var _remove: Button
var _warning: Label


func _ready() -> void:
	var column := MenuStyle.page(self, "Settings", Game.show_menu)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 0)
	column.add_child(tabs)
	for i in TABS.size():
		var slot := VBoxContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_theme_constant_override("separation", 0)
		tabs.add_child(slot)
		var tab := Button.new()
		tab.text = TABS[i]
		tab.theme_type_variation = "TabButton"
		tab.focus_mode = Control.FOCUS_ALL
		tab.pressed.connect(_show_tab.bind(i))
		slot.add_child(tab)
		var line := ColorRect.new()
		line.custom_minimum_size = Vector2(0.0, 4.0)
		slot.add_child(line)
		_tab_buttons.append(tab)
		_underlines.append(line)

	_pages.append(_player_page())
	_pages.append(_controls_page())
	_pages.append(_sound_page())
	_pages.append(_display_page())
	for page in _pages:
		column.add_child(page)
	_show_tab(0)


## LB and RB on a controller go to the tab before or after.
func next_tab(by: int) -> void:
	var now := _pages.find(_pages.filter(func(p): return p.visible)[0])
	_show_tab(posmod(now + by, TABS.size()))
	PadFocus.focus_first(_pages[posmod(now + by, TABS.size())])


func _show_tab(index: int) -> void:
	for i in TABS.size():
		var on := i == index
		_pages[i].visible = on
		_underlines[i].color = UiKit.ACCENT if on else UiKit.EDGE
		MenuStyle.mark_tab(_tab_buttons[i], on)


func _player_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	page.add_child(MenuStyle.heading("Name"))
	var name_edit := LineEdit.new()
	PadKeyboard.attach(name_edit)
	name_edit.placeholder_text = "You"
	name_edit.max_length = 20
	name_edit.text = Game.settings.get_value("player", "name", "")
	name_edit.text_changed.connect(func(text: String) -> void: Game.set_setting("player", "name", text.strip_edges()))
	page.add_child(name_edit)
	page.add_child(MenuStyle.heading("Tag colour"))
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 8)
	page.add_child(tags)
	var swatches := []
	for pick in Game.TAG_COLOURS.size():
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(56.0, 44.0)
		swatch.focus_mode = Control.FOCUS_ALL
		swatch.set_meta("pick", pick)
		swatch.pressed.connect(func() -> void:
			Game.set_tag_pick(pick)
			for other in swatches:
				_style_swatch(other))
		swatches.append(swatch)
		tags.add_child(swatch)
		_style_swatch(swatch)
	var row := HBoxContainer.new()
	page.add_child(row)
	var heading := MenuStyle.heading("Driver picker before karts")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(heading)
	var toggle := CheckButton.new()
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.button_pressed = Game.driver_picker_step()
	toggle.toggled.connect(func(on: bool) -> void: Game.set_setting("race", "driver_picker", on))
	row.add_child(toggle)
	var own_row := HBoxContainer.new()
	page.add_child(own_row)
	var own_heading := MenuStyle.heading("AI can use your drivers")
	own_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	own_row.add_child(own_heading)
	var own_toggle := CheckButton.new()
	own_toggle.focus_mode = Control.FOCUS_ALL
	own_toggle.button_pressed = Game.ai_own_drivers()
	own_toggle.toggled.connect(func(on: bool) -> void: Game.set_setting("race", "ai_own_drivers", on))
	own_row.add_child(own_toggle)
	var karts_row := HBoxContainer.new()
	page.add_child(karts_row)
	var karts_heading := MenuStyle.heading("AI can use your karts")
	karts_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	karts_row.add_child(karts_heading)
	var karts_toggle := CheckButton.new()
	karts_toggle.focus_mode = Control.FOCUS_ALL
	karts_toggle.button_pressed = Game.ai_own_karts()
	karts_toggle.toggled.connect(func(on: bool) -> void: Game.set_setting("race", "ai_own_karts", on))
	karts_row.add_child(karts_toggle)
	var online := HBoxContainer.new()
	page.add_child(online)
	var challenges := MenuStyle.heading("Online challenges")
	challenges.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	online.add_child(challenges)
	_racing_name = MenuStyle.link("Racing name", _edit_racing_name)
	_racing_name.visible = Game.weekly.enabled()
	online.add_child(_racing_name)
	_remove = MenuStyle.link("Remove my times", _confirm_remove)
	_remove.visible = Game.weekly.enabled() and Game.weekly.has_identity()
	online.add_child(_remove)
	var weekly := CheckButton.new()
	weekly.focus_mode = Control.FOCUS_ALL
	weekly.button_pressed = Game.weekly.enabled()
	online.add_child(weekly)
	_warning = Label.new()
	_warning.theme_type_variation = "NoteLabel"
	_warning.text = "Turning this off leaves posted times public."
	_warning.visible = Game.weekly.has_identity()
	page.add_child(_warning)
	weekly.toggled.connect(func(on: bool) -> void:
		Game.weekly.set_enabled(on)
		_racing_name.visible = on
		_remove.visible = on and Game.weekly.has_identity())
	# Neighbours set by hand: the swatch row is narrow and the toggles sit far right, so going by position misses them.
	var column: Array[Control] = [name_edit, swatches[0], toggle, own_toggle, karts_toggle, weekly]
	for i in column.size() - 1:
		column[i].focus_neighbor_bottom = column[i].get_path_to(column[i + 1])
		column[i + 1].focus_neighbor_top = column[i + 1].get_path_to(column[i])
	for swatch in swatches:
		swatch.focus_neighbor_top = swatch.get_path_to(name_edit)
		swatch.focus_neighbor_bottom = swatch.get_path_to(toggle)
	for i in swatches.size():
		swatches[i].focus_neighbor_left = swatches[i].get_path_to(swatches[maxi(i - 1, 0)])
		swatches[i].focus_neighbor_right = swatches[i].get_path_to(swatches[mini(i + 1, swatches.size() - 1)])
	return page


func _edit_racing_name() -> void:
	var dialog := preload("res://scripts/menus/racing_name.gd").new()
	add_child(dialog)
	dialog.saved.connect(func() -> void:
		_remove.show()
		_warning.show())
	dialog.open(true)


func _confirm_remove() -> void:
	var prompt := ConfirmationDialog.new()
	prompt.theme = MenuStyle.theme()
	prompt.title = "Remove my times"
	prompt.dialog_text = "Release your racing name and remove both weeks’ times?\nYour local records will stay."
	prompt.ok_button_text = "Remove"
	PadFocus.close_on_b(prompt)
	PadFocus.start_on_cancel(prompt)
	add_child(prompt)
	prompt.confirmed.connect(_remove_times)
	prompt.canceled.connect(prompt.queue_free)
	prompt.confirmed.connect(prompt.queue_free)
	prompt.popup_centered()


func _remove_times() -> void:
	_remove.disabled = true
	var result: Dictionary = await Game.weekly.remove()
	if not is_inside_tree():
		return
	_remove.disabled = false
	if result.get("removed") == true:
		_remove.hide()
		_warning.hide()
	var message := AcceptDialog.new()
	message.theme = MenuStyle.theme()
	message.title = "Online challenges"
	message.dialog_text = result.get("why", "Your posted times have been removed.")
	add_child(message)
	PadFocus.close_on_b(message)
	message.canceled.connect(message.queue_free)
	message.confirmed.connect(message.queue_free)
	message.popup_centered()


## A tag colour swatch, with a white outline on the picked one and a yellow ring round the focused one.
func _style_swatch(swatch: Button) -> void:
	var pick: int = swatch.get_meta("pick")
	var box := StyleBoxFlat.new()
	box.bg_color = Game.TAG_COLOURS[pick]
	box.set_corner_radius_all(8)
	if pick == Game.tag_pick():
		box.set_border_width_all(4)
		box.border_color = Color.WHITE
	for state in ["normal", "hover", "pressed"]:
		swatch.add_theme_stylebox_override(state, box)
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color.TRANSPARENT
	ring.set_corner_radius_all(10)
	ring.set_border_width_all(4)
	ring.border_color = UiKit.ACCENT
	ring.set_expand_margin_all(4.0)
	swatch.add_theme_stylebox_override("focus", ring)


func _controls_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	page.add_child(MenuStyle.heading("Automatic GO, just steer and brake"))
	var autos := HBoxContainer.new()
	autos.add_theme_constant_override("separation", 60)
	page.add_child(autos)
	for person in 2:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", UiKit.GAP_L)
		autos.add_child(pair)
		var whose := Label.new()
		whose.text = "Player %d" % (person + 1)
		pair.add_child(whose)
		var auto := CheckButton.new()
		auto.focus_mode = Control.FOCUS_ALL
		auto.button_pressed = Game.auto_go(person)
		auto.toggled.connect(func(on: bool) -> void: Game.set_auto_go(person, on))
		pair.add_child(auto)
	page.add_child(MenuStyle.heading("Touch steering"))
	for person in 2:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		page.add_child(row)
		var who := Label.new()
		who.text = "Player %d" % (person + 1)
		who.custom_minimum_size = Vector2(120.0, 0.0)
		row.add_child(who)
		var choices := {}
		for how in TouchControls.STEERING:
			var button := MenuStyle.option(TouchControls.STEERING[how], func() -> void:
				Game.set_steering(person, how)
				for other in choices:
					MenuStyle.mark(choices[other], other == how))
			button.custom_minimum_size = Vector2(160.0, 48.0)
			choices[how] = button
			row.add_child(button)
		for how in choices:
			MenuStyle.mark(choices[how], how == Game.steering(person))
	page.add_child(MenuStyle.heading("Touch controls"))
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 10)
	page.add_child(size_row)
	var size_label := Label.new()
	size_label.text = "Size"
	size_label.custom_minimum_size = Vector2(120.0, 0.0)
	size_row.add_child(size_label)
	var sizes := {}
	for pick in TouchControls.SIZES:
		var button := MenuStyle.option(TouchControls.SIZES[pick], func() -> void:
			Game.set_touch_size(pick)
			for other in sizes:
				MenuStyle.mark(sizes[other], other == pick))
		button.custom_minimum_size = Vector2(160.0, 48.0)
		sizes[pick] = button
		size_row.add_child(button)
	for pick in sizes:
		MenuStyle.mark(sizes[pick], pick == Game.touch_size())
	var height_row := HBoxContainer.new()
	height_row.add_theme_constant_override("separation", 10)
	page.add_child(height_row)
	var height_label := Label.new()
	height_label.text = "Height"
	height_label.custom_minimum_size = Vector2(120.0, 0.0)
	height_row.add_child(height_label)
	height_row.add_child(MenuStyle.slider(Game.touch_height(), Game.set_touch_height, TouchControls.HEIGHT_LOWEST, TouchControls.HEIGHT_HIGHEST, 0.05))
	page.add_child(ControlsPage.new())
	return page


func _sound_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	var buses := [[Sounds.MUSIC_BUS, "Music", ""], [Sounds.EFFECTS_BUS, "Effects", ""]]
	for bus in Sounds.SUB_BUSES:
		buses.append([bus, bus, ""])
	var groups := VBoxContainer.new()
	groups.add_theme_constant_override("separation", 10)
	groups.hide()
	for bus in buses:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		var parent := groups if Sounds.SUB_BUSES.has(bus[0]) else page
		parent.add_child(row)
		var heading := MenuStyle.heading(bus[1], bus[2])
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(heading)
		var name: String = bus[0]
		row.add_child(MenuStyle.slider(Game.volume(name), func(value: float) -> void:
			Game.set_volume(name, value)
			if name != Sounds.MUSIC_BUS:
				Sounds.sample(name)))
	var more := MenuStyle.button("Show effect levels", Callable()) as ScrollButton
	more.tapped.connect(func() -> void:
		groups.visible = not groups.visible
		more.text = "Hide effect levels" if groups.visible else "Show effect levels")
	page.add_child(more)
	page.add_child(groups)
	return page


func _display_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	if WindowMode.available() and not SteamDeck.game_mode():
		page.add_child(MenuStyle.heading("Screen"))
		var shapes := HBoxContainer.new()
		shapes.add_theme_constant_override("separation", 10)
		page.add_child(shapes)
		var picks := {}
		for pick in WindowMode.MODES:
			var button := MenuStyle.option(WindowMode.MODES[pick], func() -> void:
				Game.window_mode.set_mode(pick)
				for other in picks:
					MenuStyle.mark(picks[other], other == pick))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			MenuStyle.mark(button, pick == WindowMode.mode())
			picks[pick] = button
			shapes.add_child(button)
	page.add_child(MenuStyle.heading("Graphics"))
	var levels := HBoxContainer.new()
	levels.add_theme_constant_override("separation", 10)
	page.add_child(levels)
	var buttons := {}
	for level in Graphics.LEVELS:
		var button := MenuStyle.option(Graphics.NAMES[level], func() -> void:
			Game.set_graphics(level)
			for other in buttons:
				MenuStyle.mark(buttons[other], other == level))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MenuStyle.mark(button, level == Game.graphics())
		buttons[level] = button
		levels.add_child(button)
	_display_toggle(page, "Show frame rate", "show_fps", Game.show_fps())
	_display_toggle(page, "Reduce storm flashes", "reduce_flashes", Game.settings.get_value("display", "reduce_flashes", false))
	return page


func _display_toggle(page: Control, title: String, key: String, on: bool) -> void:
	var row := HBoxContainer.new()
	page.add_child(row)
	var heading := MenuStyle.heading(title)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(heading)
	var toggle := CheckButton.new()
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.button_pressed = on
	toggle.toggled.connect(func(value: bool) -> void: Game.set_setting("display", key, value))
	row.add_child(toggle)


func go_back() -> void:
	Game.show_menu()
