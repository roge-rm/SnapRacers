class_name GarageUI
extends Control

## The garage's panels. The kart fills the screen and every panel floats over
## it on its own dark, see-through backing.
##
## Across the top is a row of round tool buttons for leaving, undo, redo,
## mirror, paint, the camera views and the file menu. Down the left is the
## parts drawer, with a rail of tabs and a picture of each part. The drawer
## slides away while you've got a part in hand or picked out, and a little
## handle at the edge brings it back. In the top right is one line of how the
## kart will drive, which opens into the whole card.
##
## A part in hand shows in a chip under the toolbar, with the arrows, up and
## down, turn, flip, way on, slide and place in the bottom right. Tap a part on the kart and its
## actions come up in a bottom corner. Painting, the colours are in a drawer down the
## right. Race and test drive are along the bottom.

signal part_chosen(id: String)
## A part dragged out of the drawer. `finger` is the touch index, or -1 for
## the mouse.
signal part_dragged(id: String, finger: int)
signal nudged(direction: Vector2i)
signal raise_pressed
signal lower_pressed
signal turn_pressed
signal flip_pressed
signal way_pressed
signal slide_pressed
signal place_pressed
signal cancel_pressed
signal move_pressed
signal copy_pressed
signal delete_pressed
signal suspension_chosen(preset: String)
signal deselect_pressed
signal undo_pressed
signal redo_pressed
signal mirror_toggled(on: bool)
signal paint_toggled(on: bool)
signal air_toggled(on: bool)
signal colour_chosen(colour: Color)
signal view_pressed(view: String)
signal new_pressed
signal bike_starter_pressed
signal share_pressed
signal import_pressed
signal save_pressed
signal load_chosen(path: String)
signal drive_pressed
signal race_pressed
signal menu_pressed
signal name_changed(text: String)
## A tab of the drawer was opened, with the parts on it.
signal tab_shown(ids: Array)

## The drawer's tabs: name, kinds of part, groups of part and picture. A
## part goes in the tab for its group, or for its kind if it hasn't got one.
## Wings all go together.
const CATEGORIES := [
	["Plates", ["plate"], ["plates", "tiles"], "plates"],
	["Bricks", ["brick"], ["bricks", "brackets"], "bricks"],
	["Curves", ["body", "fairing", "gadget"], ["curves", "slopes", "arches"], "slopes"],
	["Rods & joints", [], ["bars", "technic", "hinges"], "rods"],
	["Wheels", ["wheel"], ["wheels"], "wheels"],
	["Engines", ["engine"], [], "engines"],
	["Cockpit", ["seat", "steering", "screen"], ["details"], "extras"],
	["Bikes", [], ["bike"], "bikes"],
	["Wings", ["wing"], [], "wings"],
]
const BIKES := 7
enum BikeSection { FRAMES, FORKS, SWINGARMS, WHEELS, SEATS, CONTROLS, BODYWORK }
const BIKE_SECTIONS := [
	"Frames", "Forks", "Swingarms", "Wheels", "Seats", "Controls", "Bodywork",
]
const BIKE_WHEELS := ["w_moto", "w_moto_trail", "w_scrambler", "w_supermoto", "w_street", "w_scooter", "w_scooter_small", "w_quad"]
## Match the part's group, kind, shape or ID. A trailing * matches the start of an ID.
## The row with no rules takes the parts that didn't match.
const PART_SECTIONS := {
	"Plates": [
		["Plates", ["p_plate_1*", "p_plate_2*", "p_plate_4*", "p_round_plate*"]],
		["Chassis", ["p_plate_6*", "plate_6*", "plate_8*"]],
		["Wedges & jumpers", ["wedge_left_4x6", "wedge_right_4x6", "p_wedge*", "p_jumper*"]],
		["Tiles", ["p_tile_*", "p_round_tile*", "tile"]],
		["Trim", []],
	],
	"Bricks": [
		["Bricks", ["brick_*", "p_brick_*"]],
		["Round", ["p_round_brick*"]],
		["Mounts", ["brackets"]],
		["Extras", []],
	],
	"Curves": [
		["Slopes", ["slopes", "slope_*"]],
		["Curves", ["p_curve_*", "p_inverted_curve*", "p_bow_*", "curve_4x4", "curve_6x4"]],
		["Fenders", ["arches", "fender_1x4"]],
		["Fairings", ["nose_*", "p_nose_*", "fairing"]],
		["Bodywork", ["p_bonnet_*", "p_cowl_*", "p_cab_*", "p_truck_cab_*", "p_drag_body_*"]],
		["Scoops & trim", []],
	],
	"Rods & joints": [
		["Bars & clips", ["bars"]],
		["Beams & holes", ["p_beam_*", "p_technic_brick_*", "p_axle_hole_brick*"]],
		["Pins & axles", ["p_pin", "p_axle_2", "p_axle_3", "p_axle_4", "p_axle_6", "p_axle_8"]],
		["Wheel mounts", ["p_wheel_holder*", "p_axle_plate_*", "p_kart_axle_plate*"]],
		["Hinges", ["p_hinge_*"]],
		["Ball joints", []],
	],
	"Wheels": [
		["Road", []],
		["Off-road", ["wheel_knobbly", "wheel_studded", "wheel_balloon", "w_offroad", "w_rally*", "w_mud_narrow"]],
		["Bikes & quads", BIKE_WHEELS + ["wheel_skinny"]],
		["Dragsters", ["w_drag_*"]],
		["Trucks", ["w_truck", "w_monster", "wheel_monster"]],
	],
	"Engines": [
		["Gas & diesel", ["engine_small", "engine_big", "engine_micro", "engine_twin", "engine_diesel", "engine_v8", "engine_rotary", "engine_flat4", "e_blower_v8"]],
		["Electric & hybrid", ["electric_*", "engine_hybrid"]],
		["Jet & pedals", []],
	],
	"Cockpit": [
		["Seats", ["seat"]],
		["Steering", ["steering"]],
		["Windows", ["screen"]],
		["Lights & mirrors", ["d_light_*", "d_taillight_*", "d_amber_*", "d_round_lamp*", "d_spotlights", "d_fog_lamps*", "d_mirror"]],
		["Roll cages", ["d_roll_*"]],
		["Exhausts", ["d_exhaust*", "d_open_exhausts", "d_side_pipe_*"]],
		["Accessories", []],
	],
	"Wings": [
		["Front aero", ["front_wing_*", "d_front_*"]],
		["Rear & top", ["rear_wing_*", "d_rear_wing_*", "d_swan_wing_*", "d_sprint_wing"]],
		["Spoilers", ["spoiler_*", "d_spoiler", "ducktail"]],
		["Diffusers & winglets", []],
	],
}
## The colours you can paint parts, the classic brick ones.
const PAINTS := [
	"#c4281c", "#da8540", "#f2cd37", "#a4bd46", "#4b9f4a", "#237841", "#36aebf", "#0d69ab",
	"#143044", "#7b2e2f", "#694030", "#d7c599", "#f2f3f2", "#a3a2a4", "#635f61", "#1b2a34",
]
## What the stats card says about where most of the kart's drag comes from.
const DRAG_TIPS := {
	"driver": "Most of the drag is the driver. A windshield in front of them, or a seat that lays them back, would help.",
	"wheels": "Most of the drag is the wheels. Fairings in front of them would help.",
	"flat": "Most of the drag is flat fronts. Slopes, curves or a nose cone would help.",
	"smooth": "The air gets past this kart smoothly.",
}
const DANGER := BuilderStyle.DANGER
const DATA := BuilderStyle.DATA

enum Mode { IDLE, PLACING, SELECTED, PAINTING }

var _toolbar: PanelContainer
var _undo: IconButton
var _redo: IconButton
var _mirror: IconButton
var _paint: IconButton
var _air: IconButton
var _views_menu: PopupMenu
var _file_menu: PopupMenu

var _drawer: PanelContainer
## The drawer's row (the rail, then the tiles) and the rail itself, which
## make way for a camera hole partway down the side (see SafeArea).
var _drawer_row: HBoxContainer
var _rail_box: RailBox
var _drawer_handle: Button
var _drawer_open := true
## The drawer was pulled back out while a part is in hand, so it stays out.
var _peek := false
var _rail: Array[IconButton] = []
var _heading: Label
var _tiles: VBoxContainer
var part_tiles: Dictionary[String, PartTile] = {}
var _category := 0

var _stats_chip: Button
var _stats_card: PanelContainer
var _stats_name: Label
var _stats_label: Label
var _problems_label: Label
## The stats as shown, and what the part in hand would change, by key.
var _numbers := {}
var _changed := {}
var _change_strip: PanelContainer
var _change_labels := {}
var _tip_label: Label
var _problem_count := 0

var _held_chip: PanelContainer
var _held_picture: TextureRect
## The parts on the drawer's tab that's open.
var shown: Array = []
var _held_name: Label
## Why the part in hand can't go down where it is, under its name.
var _held_note: Label
var _placing: PanelContainer
var _place: Button
var _turn_buttons: Array[Button] = []
var _flip: Button
var _way: Button
var _slide: Button
var _actions: PanelContainer
var _action_title: Label
var _suspension: VBoxContainer
var _suspension_buttons: Array[Button] = []
## The corner the actions are in, and where the picked out part is on screen.
var _corner := PRESET_BOTTOM_RIGHT
var _picked := Rect2()
var _safe: SafeArea
var _painting: ColourDrawer
var _palette: ColourPalette
var _paint_colour := Color(PAINTS[0])

var _bottom: VBoxContainer
var _status: Label
var _status_panel: PanelContainer
var _drive: Button
var _race: Button
## Done instead of Race, see for_new_kart().
var _new_kart := false
var _toast_left := 0.0
var _hint := ""

var _load_popup: EditorLoadWindow
var _new_dialog: ConfirmationDialog
var _starting_bike := false
var _name_dialog: ConfirmationDialog
var _name_edit: LineEdit
var _kart_name := ""
var _mode := Mode.IDLE
var _mirror_on := false


func _ready() -> void:
	theme = MenuStyle.theme()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_toolbar()
	_build_drawer()
	_build_stats()
	_build_held_chip()
	_build_placing()
	_build_actions()
	_dock_actions(PRESET_BOTTOM_RIGHT)
	_build_painting()
	_build_bottom()
	_build_dialogs()
	_show_category(0)
	set_mode(Mode.IDLE, "")
	# Nothing hides under a camera hole.
	var safe := SafeArea.new()
	add_child(safe)
	_safe = safe
	for panel in [_toolbar, _drawer_handle, _stats_chip, _change_strip, _stats_card, _held_chip, _placing, _actions, _painting, _painting.handle, _bottom]:
		safe.watch(panel)
	safe.watch(_drawer, true)
	safe.flow(_rail_box)
	safe.flow(_drawer_row, 1)


## Whether this screen position is on one of the panels instead of the kart.
func is_over_ui(pos: Vector2) -> bool:
	if _load_popup.visible or _new_dialog.visible or _name_dialog.visible or _views_menu.visible or _file_menu.visible or _palette.more_open():
		return true
	for panel in [_toolbar, _drawer, _drawer_handle, _stats_chip, _stats_card, _held_chip, _placing, _actions, _painting, _painting.handle, _bottom]:
		if panel.visible and panel.get_global_rect().has_point(pos):
			return true
	return false


func is_over_bank(pos: Vector2) -> bool:
	return _drawer_open and _drawer.get_global_rect().has_point(pos)


func set_kart_name(text: String) -> void:
	_kart_name = text
	_stats_name.text = text


## Shows the controls for what you're doing, with `what` being the part you're
## placing or have picked out. `moves` says which of "turn", "flip", "way" and
## "slide" it can do.
func set_mode(mode: Mode, what: String, moves := {}) -> void:
	if mode != _mode:
		_peek = false
		if mode == Mode.SELECTED:
			_dock_actions(PRESET_BOTTOM_RIGHT)
	_mode = mode
	for button in _turn_buttons:
		button.disabled = not moves.get("turn", true)
	_flip.disabled = not moves.get("flip", false)
	_way.disabled = not moves.get("way", false)
	_slide.disabled = not moves.get("slide", false)
	_held_chip.visible = mode == Mode.PLACING
	_placing.visible = mode == Mode.PLACING
	_race.get_parent().visible = mode != Mode.PLACING
	_actions.visible = mode == Mode.SELECTED
	_suspension.visible = mode == Mode.SELECTED and moves.has("suspension")
	for i in _suspension_buttons.size():
		var button := _suspension_buttons[i]
		var on: bool = ["soft", "medium", "hard"][i] == moves.get("suspension", "")
		button.set_pressed_no_signal(on)
		# A toggle that's on is drawn as pressed, so that's outlined too.
		button.remove_theme_stylebox_override("pressed")
		MenuStyle.mark(button, on)
		if on:
			button.add_theme_stylebox_override("pressed", button.get_theme_stylebox("normal"))
	_painting.set_shown(mode == Mode.PAINTING)
	_paint.on = mode == Mode.PAINTING
	match mode:
		Mode.PLACING:
			_held_name.text = what
			_hint = ""
		Mode.SELECTED:
			_action_title.text = what
			_hint = ""
		Mode.PAINTING:
			_hint = "Tap parts to paint them."
		_:
			_hint = ""
	_show_drawer(mode == Mode.IDLE or mode == Mode.PAINTING or _peek)
	_show_status()


func set_held_picture(picture: Texture2D) -> void:
	_held_picture.texture = picture


## `why` says what's stopping it, shown under the part's name.
func set_can_place(ok: bool, why := "") -> void:
	_place.disabled = not ok
	_held_note.text = why
	_held_note.visible = not ok and why != ""


func set_history(can_undo: bool, can_redo: bool) -> void:
	_undo.disabled = not can_undo
	_redo.disabled = not can_redo


func set_mirror(on: bool) -> void:
	_mirror_on = on
	_mirror.on = on


func set_air(on: bool) -> void:
	_air.on = on


func paint_colour() -> Color:
	return _paint_colour


## Where the picked out part is on the screen, so its actions stay off it.
func set_selection_rect(rect: Rect2) -> void:
	_picked = rect
	if _actions.visible:
		_place_actions()


## The part of the screen the panels leave clear while you're building, with
## the drawer out. It goes by where they were put, so it's right before the
## first frame.
func open_room() -> Rect2:
	var screen := get_viewport_rect().size
	var from := Vector2(_drawer.offset_left + _drawer.get_combined_minimum_size().x, _toolbar.offset_top + _toolbar.get_combined_minimum_size().y)
	var to := Vector2(screen.x, screen.y + _bottom.offset_bottom - _race.get_combined_minimum_size().y)
	return Rect2(from, to - from).grow(-UiKit.GAP_S)


func show_stats(stats: KartStats, problems: Array[String]) -> void:
	_numbers = StatLines.numbers(stats)
	_write_card()
	_tip_label.text = DRAG_TIPS.get(stats.most_drag(), "") if not stats.parts.is_empty() else ""
	_tip_label.visible = _tip_label.text != ""
	_problems_label.text = "\n\n".join(problems)
	_problems_label.visible = not problems.is_empty()
	_problem_count = problems.size()
	var main := StatLines.MAIN.map(func(key: String) -> String: return StatLines.written(key, _numbers[key]))
	_stats_chip.text = ("!  " if problems.size() > 0 else "") + "  ·  ".join(main)
	_stats_chip.add_theme_color_override("font_color", DANGER if problems.size() > 0 else DATA)
	_drive.disabled = not problems.is_empty()
	_race.disabled = not problems.is_empty() and not _new_kart
	_show_status()


## What putting the part in hand down would do to the stats, by key (see
## StatLines.changes()), or empty for nothing to show.
func show_changes(changed: Dictionary) -> void:
	if changed == _changed:
		return
	_changed = changed
	for key in _change_labels:
		var label: Label = _change_labels[key]
		label.visible = changed.has(key)
		if label.visible:
			label.text = StatLines.change_text(key, changed[key])
			label.add_theme_color_override("font_color", [UiKit.SOFT, UiKit.GREEN, DANGER][StatLines.better(key, changed[key])])
	_change_strip.reset_size()
	_show_change_strip()
	_write_card()


## The changes go under the chip, or in the card when it's open.
func _show_change_strip() -> void:
	_change_strip.visible = _stats_chip.visible and StatLines.MAIN.any(func(key: String) -> bool: return _changed.has(key))


func _write_card() -> void:
	if not _numbers.is_empty():
		_stats_label.text = StatLines.card(_numbers, _changed)


func toast(text: String) -> void:
	_status.text = text
	_status_panel.visible = true
	_toast_left = 2.0


## The line over the race button. It shows a message for a moment after
## something happens, otherwise what's wrong with the kart, or a hint.
func _show_status() -> void:
	if _toast_left > 0.0:
		return
	var colour := UiKit.SOFT
	if _problem_count > 0 and _mode == Mode.IDLE:
		_status.text = "%d thing%s to fix before it can race (see the card)" % [_problem_count, "" if _problem_count == 1 else "s"]
		colour = DANGER
	else:
		_status.text = _hint
	# Setting it again lays the panel out again, so only when it changes.
	if not _status.has_theme_color_override("font_color") or _status.get_theme_color("font_color") != colour:
		_status.add_theme_color_override("font_color", colour)
	_status_panel.visible = _status.text != ""


func _process(delta: float) -> void:
	var left: Array = [_drawer, _drawer_handle]
	var right: Array = [_stats_card, _placing, _painting, _painting.handle]
	(right if _corner in [PRESET_BOTTOM_RIGHT, PRESET_TOP_RIGHT] else left).append(_actions)
	BuilderStyle.slide_clear(_bottom, left, right)
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_show_status()


# Building the panels.

func _build_toolbar() -> void:
	var close := IconButton.new("close", "Leave the garage")
	close.pressed.connect(func() -> void: menu_pressed.emit())
	_undo = IconButton.new("undo", "Undo")
	_undo.pressed.connect(func() -> void: undo_pressed.emit())
	_redo = IconButton.new("redo", "Redo")
	_redo.pressed.connect(func() -> void: redo_pressed.emit())
	_mirror = IconButton.new("mirror", "Mirror parts onto both sides")
	_mirror.pressed.connect(func() -> void: mirror_toggled.emit(not _mirror_on))
	_paint = IconButton.new("paint", "Paint")
	_paint.pressed.connect(func() -> void: paint_toggled.emit(_mode != Mode.PAINTING))
	_air = IconButton.new("air", "Show the wind")
	_air.pressed.connect(func() -> void: air_toggled.emit(not _air.on))
	var camera := IconButton.new("camera", "Camera views")
	var more := IconButton.new("more", "Save, load or start again")
	_toolbar = BuilderStyle.toolbar([[close], [_undo, _redo], [_mirror, _paint, _air], [camera], [more]])
	add_child(_toolbar)
	_toolbar.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_toolbar.grow_horizontal = GROW_DIRECTION_BOTH
	_toolbar.offset_top = 8.0

	_views_menu = _menu(["Front", "Side", "Top", "Angle", "Fit the kart"])
	_views_menu.id_pressed.connect(func(id: int) -> void: view_pressed.emit(["front", "side", "top", "angle", "fit"][id]))
	camera.pressed.connect(_pop_under.bind(_views_menu, camera))
	_file_menu = _menu(["Save", "Load", "Rename", "New kart", "Share", "Bike starter"])
	_file_menu.id_pressed.connect(_on_file_menu)
	more.pressed.connect(_pop_under.bind(_file_menu, more))


func _on_file_menu(id: int) -> void:
	match id:
		0:
			save_pressed.emit()
		1:
			_open_load()
		2:
			_open_rename()
		3, 5:
			_starting_bike = id == 5
			_new_dialog.title = "Start a new bike?" if _starting_bike else "Start a new kart?"
			_new_dialog.dialog_text = "This replaces the current build. Undo brings it back." if _starting_bike else "This clears the garage. Undo brings it back."
			_new_dialog.popup_centered()
		4:
			share_pressed.emit()


func _menu(items: Array) -> PopupMenu:
	var list := BuilderStyle.menu(items)
	add_child(list)
	return list


func _pop_under(menu: PopupMenu, button: Control) -> void:
	var rect := button.get_global_rect()
	menu.popup(Rect2i(Vector2i(rect.position + Vector2(0, rect.size.y + 6)), Vector2i(220, 0)))


func _build_drawer() -> void:
	_drawer = PanelContainer.new()
	add_child(_drawer)
	_drawer.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	_drawer.offset_left = 8.0
	_drawer.offset_top = 8.0
	_drawer.offset_bottom = -8.0
	var row := HBoxContainer.new()
	_drawer.add_child(row)
	# The rail of tabs down the edge.
	var rail := BuilderStyle.dress_drawer(_drawer, row)
	_rail_box = rail
	_drawer_row = row
	for i in CATEGORIES.size():
		var tab := BuilderStyle.rail_tab(CATEGORIES[i][3], CATEGORIES[i][0])
		tab.pressed.connect(_show_category.bind(i))
		rail.add_child(tab)
		_rail.append(tab)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	row.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	_heading = Label.new()
	_heading.theme_type_variation = "ShelfLabel"
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(_heading)
	var shut := IconButton.new("shut", "Put the parts away")
	shut.custom_minimum_size = Vector2(40, 40)
	shut.pressed.connect(func() -> void:
		_peek = false
		_show_drawer(false))
	heading.add_child(shut)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_tiles = VBoxContainer.new()
	_tiles.add_theme_constant_override("separation", 4)
	scroll.add_child(_tiles)

	# The handle that's left at the edge when the drawer is away.
	_drawer_handle = BuilderStyle.drawer_handle(func() -> void:
		_peek = true
		_show_drawer(true))
	add_child(_drawer_handle)
	_drawer_handle.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	_drawer_handle.offset_top = -40.0
	_drawer_handle.offset_bottom = 40.0


func _show_drawer(open: bool) -> void:
	_drawer_open = open
	_drawer.visible = open
	_drawer_handle.visible = not open


func _show_category(index: int) -> void:
	_category = index
	for i in _rail.size():
		_rail[i].on = i == index
	_heading.text = CATEGORIES[index][0].to_upper()
	for child in _tiles.get_children():
		_tiles.remove_child(child)
		child.queue_free()
	part_tiles.clear()
	(_tiles.get_parent() as ScrollContainer).scroll_vertical = 0
	shown.clear()
	var ids := PartCatalog.in_garage().filter(func(id: String) -> bool: return category_of(PartCatalog.get_part(id)) == index)
	if index == BIKES:
		ids.append_array(BIKE_WHEELS)
	var rules: Array = PART_SECTIONS.get(CATEGORIES[index][0], [["", []]])
	var sections: Array[Array] = []
	var count := BIKE_SECTIONS.size() if index == BIKES else rules.size()
	sections.resize(count)
	for i in count:
		sections[i] = []
	for id in ids:
		var part := PartCatalog.get_part(id)
		var section := _bike_section(part) if index == BIKES else _part_section(part, rules)
		sections[section].append(id)
	for i in count:
		if sections[i].is_empty():
			continue
		sections[i].sort_custom(func(a: String, b: String) -> bool: return _comes_before(index, a, b))
		var grid := _part_grid(BIKE_SECTIONS[i] if index == BIKES else rules[i][0])
		for id in sections[i]:
			var part := PartCatalog.get_part(id)
			var tile := PartTile.new(id, part.name + _engine_line(part))
			tile.chosen.connect(func() -> void: part_chosen.emit(id))
			tile.dragged.connect(func(finger: int) -> void: part_dragged.emit(id, finger))
			grid.add_child(tile)
			part_tiles[id] = tile
			shown.append(id)
	tab_shown.emit(shown)


func _part_grid(title: String) -> GridContainer:
	if title != "":
		var label := Label.new()
		label.text = title
		label.add_theme_font_size_override("font_size", 18)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tiles.add_child(label)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_tiles.add_child(grid)
	return grid


static func _part_section(def: Dictionary, sections: Array) -> int:
	var tags := [def.id, def.kind, def.get("group", ""), def.get("shape", "")]
	var fallback := 0
	for i in sections.size():
		var rules: Array = sections[i][1]
		if rules.is_empty():
			fallback = i
		for rule: String in rules:
			if rule in tags or (rule.ends_with("*") and def.id.begins_with(rule.trim_suffix("*"))):
				return i
	return fallback


static func _bike_section(def: Dictionary) -> int:
	var id: String = def.id
	if "frame" in id:
		return BikeSection.FRAMES
	if Snap.is_bike_fork(id):
		return BikeSection.FORKS
	if "swingarm" in id:
		return BikeSection.SWINGARMS
	if def.kind == "wheel":
		return BikeSection.WHEELS
	if def.kind == "seat":
		return BikeSection.SEATS
	if def.kind == "steering" or id == "b_footpegs":
		return BikeSection.CONTROLS
	return BikeSection.BODYWORK


## A second line on an engine's tile: its top speed and pull on a plain kart.
static func _engine_line(part: Dictionary) -> String:
	if part.get("kind", "") != "engine":
		return ""
	var alone := KartStats.alone(part)
	return "\n%d km/h\n%.2f g" % [roundi(alone.top_speed() * 3.6), alone.pull()]


## Parts in a section go from small to large, then by name.
static func _comes_before(index: int, a: String, b: String) -> bool:
	if index == BIKES:
		var first_a := a.begins_with("b_open_") or a in ["w_moto", "w_moto_trail"]
		var first_b := b.begins_with("b_open_") or b in ["w_moto", "w_moto_trail"]
		if first_a != first_b:
			return first_a
	var size_a := PartCatalog.fine_size(a)
	var size_b := PartCatalog.fine_size(b)
	if CATEGORIES[index][0] == "Wheels":
		if not is_equal_approx(size_a.y, size_b.y):
			return size_a.y < size_b.y
		if not is_equal_approx(size_a.x, size_b.x):
			return size_a.x < size_b.x
	var area_a := size_a.x * size_a.z
	var area_b := size_b.x * size_b.z
	if not is_equal_approx(area_a, area_b):
		return area_a < area_b
	if not is_equal_approx(size_a.y, size_b.y):
		return size_a.y < size_b.y
	var name_a: String = PartCatalog.get_part(a).get("name", a)
	var name_b: String = PartCatalog.get_part(b).get("name", b)
	if name_a != name_b:
		return name_a.naturalnocasecmp_to(name_b) < 0
	return a < b


## Which of the drawer's tabs a part goes in.
static func category_of(def: Dictionary) -> int:
	var kind: String = def.get("kind", "")
	var group: String = def.get("group", "")
	for i in CATEGORIES.size():
		if kind == "wing" and CATEGORIES[i][1].has(kind):
			return i
	if group != "":
		for i in CATEGORIES.size():
			if CATEGORIES[i][2].has(group):
				return i
	for i in CATEGORIES.size():
		if CATEGORIES[i][1].has(kind):
			return i
	return 0


## Puts a part's picture on its tile once it's been taken.
func show_picture(id: String, picture: Texture2D) -> void:
	if part_tiles.has(id):
		part_tiles[id].icon = picture


func _build_stats() -> void:
	_stats_chip = BuilderStyle.stats_chip()
	_stats_chip.pressed.connect(func() -> void:
		_stats_chip.visible = false
		_stats_card.visible = true
		_show_change_strip())
	add_child(_stats_chip)
	_stats_chip.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_stats_chip.grow_horizontal = GROW_DIRECTION_BEGIN
	_stats_chip.offset_right = -8.0
	_stats_chip.offset_top = 8.0

	_change_strip = PanelContainer.new()
	_change_strip.add_theme_stylebox_override("panel", BuilderStyle.scrim(10, 4))
	_change_strip.mouse_filter = MOUSE_FILTER_IGNORE
	_change_strip.visible = false
	add_child(_change_strip)
	_change_strip.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_change_strip.grow_horizontal = GROW_DIRECTION_BEGIN
	_change_strip.offset_right = -8.0
	_change_strip.offset_top = 52.0
	var changes := HBoxContainer.new()
	changes.add_theme_constant_override("separation", UiKit.GAP_M)
	changes.mouse_filter = MOUSE_FILTER_IGNORE
	_change_strip.add_child(changes)
	for key in StatLines.MAIN:
		var change := Label.new()
		change.theme_type_variation = "StatsLabel"
		changes.add_child(change)
		_change_labels[key] = change

	_stats_card = PanelContainer.new()
	_stats_card.add_theme_stylebox_override("panel", BuilderStyle.scrim(10, 8))
	_stats_card.visible = false
	add_child(_stats_card)
	_stats_card.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_stats_card.grow_horizontal = GROW_DIRECTION_BEGIN
	_stats_card.offset_right = -8.0
	_stats_card.offset_top = 8.0
	_stats_card.custom_minimum_size = Vector2(250, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_stats_card.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	_stats_name = Label.new()
	_stats_name.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_stats_name)
	var close := IconButton.new("close", "Close")
	close.custom_minimum_size = Vector2(40, 40)
	close.pressed.connect(func() -> void:
		_stats_card.visible = false
		_stats_chip.visible = true
		_show_change_strip())
	top.add_child(close)
	_stats_label = Label.new()
	_stats_label.theme_type_variation = "StatsLabel"
	box.add_child(_stats_label)
	_tip_label = Label.new()
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.custom_minimum_size = Vector2(230, 0)
	_tip_label.theme_type_variation = "SmallLabel"
	box.add_child(_tip_label)
	_problems_label = Label.new()
	_problems_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problems_label.custom_minimum_size = Vector2(230, 0)
	_problems_label.theme_type_variation = "ProblemLabel"
	box.add_child(_problems_label)


func _build_held_chip() -> void:
	_held_chip = PanelContainer.new()
	_held_chip.add_theme_stylebox_override("panel", BuilderStyle.held_box())
	add_child(_held_chip)
	_held_chip.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_held_chip.grow_horizontal = GROW_DIRECTION_BOTH
	_held_chip.offset_top = 66.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_held_chip.add_child(row)
	_held_picture = TextureRect.new()
	_held_picture.custom_minimum_size = Vector2(40, 40)
	_held_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_held_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_held_picture)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	_held_name = Label.new()
	_held_name.theme_type_variation = "CardTitleLabel"
	words.add_child(_held_name)
	_held_note = Label.new()
	_held_note.theme_type_variation = "ProblemLabel"
	_held_note.visible = false
	words.add_child(_held_note)
	var drop := IconButton.new("close", "Put it down")
	drop.custom_minimum_size = Vector2(40, 40)
	drop.pressed.connect(func() -> void: cancel_pressed.emit())
	row.add_child(drop)


## The controls for putting a part in hand exactly where you want it.
func _build_placing() -> void:
	_placing = PanelContainer.new()
	_placing.add_theme_stylebox_override("panel", BuilderStyle.scrim(9, 14))
	add_child(_placing)
	_placing.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	_placing.grow_horizontal = GROW_DIRECTION_BEGIN
	_placing.grow_vertical = GROW_DIRECTION_BEGIN
	_placing.offset_right = -8.0
	_placing.offset_bottom = -8.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_placing.add_child(row)
	var pad := NudgePad.new()
	pad.nudged.connect(func(d: Vector2i) -> void: nudged.emit(d))
	row.add_child(pad)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 8)
	row.add_child(column)
	var updown := HBoxContainer.new()
	updown.add_theme_constant_override("separation", 8)
	column.add_child(updown)
	for pair in [["Up", raise_pressed], ["Down", lower_pressed]]:
		var button := RepeatButton.new()
		BuilderStyle.chip(button, pair[0])
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		var sig: Signal = pair[1]
		button.fired.connect(func() -> void: sig.emit())
		updown.add_child(button)
	var moves := GridContainer.new()
	moves.columns = 2
	moves.add_theme_constant_override("h_separation", 8)
	moves.add_theme_constant_override("v_separation", 8)
	column.add_child(moves)
	var turn := Button.new()
	BuilderStyle.chip(turn, "Turn")
	turn.pressed.connect(func() -> void: turn_pressed.emit())
	_turn_buttons.append(turn)
	_flip = Button.new()
	BuilderStyle.chip(_flip, "Flip")
	_flip.pressed.connect(func() -> void: flip_pressed.emit())
	_way = Button.new()
	BuilderStyle.chip(_way, "Way on")
	_way.pressed.connect(func() -> void: way_pressed.emit())
	_slide = RepeatButton.new()
	BuilderStyle.chip(_slide, "Slide")
	_slide.fired.connect(func() -> void: slide_pressed.emit())
	for button in [turn, _flip, _way, _slide]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		moves.add_child(button)
	_place = BuilderStyle.pill("Place", UiKit.ACCENT, BuilderStyle.ON_ACCENT, func() -> void: place_pressed.emit(), 52.0)
	# Placing a part makes its own snap, so no click on top.
	_place.set_meta("quiet", true)
	column.add_child(_place)


## A picked out part's actions, in a corner clear of the part: its name, a
## wheel's suspension, then even buttons with Delete last past a line.
func _build_actions() -> void:
	_actions = PanelContainer.new()
	_actions.add_theme_stylebox_override("panel", BuilderStyle.scrim(10, 8))
	add_child(_actions)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiKit.GAP_S)
	_actions.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiKit.GAP_S)
	column.add_child(top)
	_action_title = Label.new()
	_action_title.theme_type_variation = "CardTitleLabel"
	_action_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_action_title.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(_action_title)
	var close := IconButton.new("close", "Done")
	close.size_flags_vertical = SIZE_SHRINK_BEGIN
	close.pressed.connect(func() -> void: deselect_pressed.emit())
	top.add_child(close)

	_suspension = VBoxContainer.new()
	_suspension.add_theme_constant_override("separation", UiKit.GAP_XS)
	column.add_child(_suspension)
	var label := Label.new()
	label.text = "Suspension"
	label.theme_type_variation = "SmallLabel"
	label.mouse_filter = MOUSE_FILTER_PASS
	label.tooltip_text = "S or LB/RB changes suspension"
	_suspension.add_child(label)
	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", UiKit.GAP_S)
	_suspension.add_child(presets)
	for preset in ["soft", "medium", "hard"]:
		var button := Button.new()
		button.text = preset.capitalize()
		button.toggle_mode = true
		button.focus_mode = FOCUS_ALL
		button.pressed.connect(func() -> void: suspension_chosen.emit(preset))
		button.theme_type_variation = "SnugChoiceButton"
		button.custom_minimum_size = Vector2(0, 48)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.tooltip_text = "%s suspension (S or LB/RB to change)" % preset.capitalize()
		presets.add_child(button)
		_suspension_buttons.append(button)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiKit.GAP_S)
	column.add_child(row)
	var turn := BuilderStyle.word("Turn", UiKit.ACCENT, func() -> void: turn_pressed.emit())
	_turn_buttons.append(turn)
	var delete := BuilderStyle.word("Delete", DANGER, func() -> void: delete_pressed.emit())
	for button: Button in [
		BuilderStyle.word("Move", UiKit.ACCENT, func() -> void: move_pressed.emit()), turn,
		BuilderStyle.word("Copy", UiKit.ACCENT, func() -> void: copy_pressed.emit()), delete,
	]:
		BuilderStyle.straighten(button)
		button.custom_minimum_size.x = 86.0
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		if button == delete:
			row.add_child(VSeparator.new())
		row.add_child(button)


## Moves the actions to another corner if they're over the picked out part.
## They stay put while they're clear of it, so they don't jump about.
func _place_actions() -> void:
	if not _actions.get_global_rect().intersects(_picked):
		return
	var best := _corner
	var least := INF
	for corner in [_corner, PRESET_BOTTOM_RIGHT, PRESET_BOTTOM_LEFT, PRESET_TOP_RIGHT, PRESET_TOP_LEFT]:
		var over := _actions_rect(corner).intersection(_picked).get_area()
		if over < least:
			least = over
			best = corner
	if best != _corner:
		_dock_actions(best)


## Where the actions go in a corner, under the toolbar's row in a top one.
func _actions_rect(corner: LayoutPreset) -> Rect2:
	var bar := _actions.get_combined_minimum_size()
	var at := Vector2(8.0, 66.0)
	if corner in [PRESET_BOTTOM_RIGHT, PRESET_TOP_RIGHT]:
		at.x = size.x - 8.0 - bar.x
	if corner in [PRESET_BOTTOM_RIGHT, PRESET_BOTTOM_LEFT]:
		at.y = size.y - 8.0 - bar.y
	return Rect2(at, bar)


func _dock_actions(corner: LayoutPreset) -> void:
	_corner = corner
	var right := corner in [PRESET_BOTTOM_RIGHT, PRESET_TOP_RIGHT]
	var bottom := corner in [PRESET_BOTTOM_RIGHT, PRESET_BOTTOM_LEFT]
	_actions.set_anchors_preset(corner)
	_actions.grow_horizontal = GROW_DIRECTION_BEGIN if right else GROW_DIRECTION_END
	_actions.grow_vertical = GROW_DIRECTION_BEGIN if bottom else GROW_DIRECTION_END
	# Both sides at the same place, so it's only ever as big as what's in it.
	_actions.offset_left = -8.0 if right else 8.0
	_actions.offset_right = _actions.offset_left
	_actions.offset_top = -8.0 if bottom else 66.0
	_actions.offset_bottom = _actions.offset_top
	if _safe != null:
		_safe.moved(_actions)


func _build_painting() -> void:
	_painting = ColourDrawer.new("Paint")
	_painting.place(self)
	# The stats card opens over it.
	move_child(_painting, _stats_chip.get_index())
	move_child(_painting.handle, _stats_chip.get_index())
	_palette = _painting.palette
	_palette.picked.connect(func(colour: Color) -> void:
		_paint_colour = colour
		colour_chosen.emit(colour))
	var done := IconButton.new("close", "Stop painting")
	done.custom_minimum_size = Vector2(40, 40)
	done.pressed.connect(func() -> void: paint_toggled.emit(false))
	_painting.heading.add_child(done)
	_show_swatches()


## The paint colour before or after, for a controller's LB and RB: Recent
## first, then the main colours.
func next_colour(by: int) -> void:
	var all: Array[Color] = ColourPalette.recent_colours()
	for hex in PAINTS:
		if not Color(hex) in all:
			all.append(Color(hex))
	var at := all.find(_paint_colour)
	if at == -1:
		at = -1 if by > 0 else 0
	_paint_colour = all[posmod(at + by, all.size())]
	_painting.set_open(true)
	_show_swatches()
	colour_chosen.emit(_paint_colour)


func _show_swatches() -> void:
	var main: Array[Color] = []
	for hex in PAINTS:
		main.append(Color(hex))
	_palette.show_colours(main, 4, _paint_colour)


## Opens the More colours grid, for a controller's Y while painting.
func open_more_colours() -> void:
	_painting.set_open(true)
	_palette.open_more()


## A line of news, then test drive and a big race button, along the bottom.
func _build_bottom() -> void:
	_bottom = VBoxContainer.new()
	_bottom.alignment = BoxContainer.ALIGNMENT_END
	_bottom.add_theme_constant_override("separation", 8)
	add_child(_bottom)
	_bottom.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_bottom.grow_horizontal = GROW_DIRECTION_BOTH
	_bottom.grow_vertical = GROW_DIRECTION_BEGIN
	_bottom.offset_bottom = -14.0
	_status_panel = PanelContainer.new()
	_status_panel.add_theme_stylebox_override("panel", BuilderStyle.scrim(10, 4))
	_status_panel.size_flags_horizontal = SIZE_SHRINK_CENTER
	_bottom.add_child(_status_panel)
	_status = Label.new()
	_status.theme_type_variation = "StatusLabel"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_panel.add_child(_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_bottom.add_child(row)
	_drive = BuilderStyle.dark_pill("Test drive", func() -> void: drive_pressed.emit())
	row.add_child(_drive)
	_race = BuilderStyle.race_button(func() -> void: race_pressed.emit())
	_race.custom_minimum_size.x = 220.0
	row.add_child(_race)


## Making a new kart from the kart picker: no test drive, and Done goes back.
func for_new_kart() -> void:
	_new_kart = true
	_drive.visible = false
	_race.text = "Done"
	_race.set_meta("sound", "fx/snap")
	_race.disabled = false


func _build_dialogs() -> void:
	_load_popup = EditorLoadWindow.new(Sharing.KART)
	_load_popup.chosen.connect(load_chosen.emit)
	_load_popup.add_pressed.connect(import_pressed.emit)
	add_child(_load_popup)

	_new_dialog = ConfirmationDialog.new()
	PadFocus.close_on_b(_new_dialog)
	PadFocus.start_on_cancel(_new_dialog)
	_new_dialog.theme = MenuStyle.theme()
	_new_dialog.ok_button_text = "New"
	_new_dialog.cancel_button_text = "Keep building"
	_new_dialog.confirmed.connect(func() -> void:
		if _starting_bike:
			bike_starter_pressed.emit()
		else:
			new_pressed.emit())
	add_child(_new_dialog)

	_name_dialog = ConfirmationDialog.new()
	PadFocus.close_on_b(_name_dialog)
	_name_dialog.theme = MenuStyle.theme()
	_name_dialog.title = "Name your kart"
	_name_dialog.ok_button_text = "Rename"
	_name_edit = LineEdit.new()
	PadKeyboard.attach(_name_edit)
	_name_edit.max_length = 32
	_name_edit.custom_minimum_size = Vector2(360, 0)
	_name_dialog.add_child(_name_edit)
	_name_dialog.register_text_enter(_name_edit)
	_name_dialog.confirmed.connect(func() -> void:
		var text := _name_edit.text.strip_edges()
		if text != "":
			name_changed.emit(text)
			set_kart_name(text))
	add_child(_name_dialog)


func _open_rename() -> void:
	_name_edit.text = _kart_name
	_name_dialog.popup_centered()
	_name_edit.grab_focus()


## The karts you've saved, then the stock karts. Loading a stock kart gives
## you a copy of it to change.
func _open_load() -> void:
	var stock: Array[String] = []
	for key in Game.stock_keys():
		stock.append("%s/%s.json" % [Game.STOCK, key])
	_load_popup.open_library(KartDesign.saved_paths(), stock)


## A part in the drawer: its picture and name. Tap it to get it on the kart,
## or drag it sideways out onto the kart. Dragging up or down scrolls instead.
class PartTile:
	extends ScrollButton

	signal chosen
	signal dragged(finger: int)

	const DRAG_START := 28.0

	var id := ""
	var _down := Vector2.ZERO
	var _pressing := false
	var _dragged := false

	func _init(part_id: String, label: String) -> void:
		# ScrollButton's own set up (the tap, and letting drags scroll the
		# list) only happens if it's asked for.
		super()
		id = part_id
		text = label
		icon = PartThumbnails.picture(part_id)
		icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		expand_icon = true
		focus_mode = FOCUS_ALL
		custom_minimum_size = BuilderStyle.TILE
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		BuilderStyle.dress_tile(self)
		tapped.connect(func() -> void:
			if not _dragged:
				chosen.emit())

	## A drag pulls the part out only when it's clearly sideways and the list
	## hasn't scrolled, so a slanted flick still scrolls.
	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED:
			_make_room()

	## A tile with a lot of text (an engine with a long name and its top speed
	## and pull) grows taller, so its picture keeps at least ICON_ROOM pixels.
	const ICON_ROOM := 40.0

	func _make_room() -> void:
		var font := get_theme_font("font")
		if font == null:
			return
		var box := get_theme_stylebox("normal")
		var margins := box.get_minimum_size() if box != null else Vector2.ZERO
		var width := BuilderStyle.TILE.x - margins.x
		var text_size := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, get_theme_font_size("font_size"))
		custom_minimum_size.y = maxf(BuilderStyle.TILE.y, margins.y + ICON_ROOM + text_size.y)

	func _pulled_out(moved: Vector2) -> bool:
		return moved.length() > DRAG_START and absf(moved.x) > absf(moved.y) * 2.0 and not scrolled()

	func _gui_input(event: InputEvent) -> void:
		super(event)
		if event is InputEventScreenTouch:
			_pressing = event.pressed
			if event.pressed:
				_down = event.position
				_dragged = false
		elif event is InputEventScreenDrag and _pressing and not _dragged:
			var moved: Vector2 = event.position - _down
			if _pulled_out(moved):
				_dragged = true
				dragged.emit(event.index)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
			_pressing = event.pressed
			if event.pressed:
				_down = event.position
				_dragged = false
		elif event is InputEventMouseMotion and _pressing and not _dragged and not DisplayServer.is_touchscreen_available():
			var moved: Vector2 = event.position - _down
			if _pulled_out(moved):
				_dragged = true
				dragged.emit(-1)
