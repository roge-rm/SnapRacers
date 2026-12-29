extends Node

## Uses the garage the way a player would, and checks what happens to the
## kart: placing parts from the bank and nudging them into place, snapping
## them onto the dots and turning, flipping and sliding them there, mirror,
## moving, copying, painting and deleting parts, undo and redo, and the camera
## views.
##
## It runs as a scene instead of a -s script, because the screens use the
## Game autoload and -s scripts can't see autoloads. Run it with:
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . res://tests/garage_test.tscn

## A free spot on top of the starter's chassis, and its mirror image across
## the middle of the kart.
const SPOT := Vector3i(7, 3, 11)
const TWIN := Vector3i(11, 3, 11)
const OLD_STARTER := "res://tests/data/old_starter.json"

var failures := 0
var garage: Garage
var host: Node


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## A pretend touch, straight to the garage. The headless window is tiny and
## stretched, so a touch pushed through the viewport lands somewhere else.
func touch(pos: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = pos
	event.pressed = pressed
	garage._unhandled_input(event)


## Where a grid position shows up on the screen.
func screen_of(cell: Vector3) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(Grid.to_metres(cell))


func count(id: String, at: Vector3i) -> int:
	return garage.design.parts.filter(func(p): return p.id == id and p.at == at).size()


## Nothing sits under a camera hole, wherever it is: the panels step out of
## the way or wrap around it, and go back when it's gone.
func _camera_hole() -> void:
	var ui: GarageUI = garage.ui
	var safe: SafeArea = ui.find_children("SafeArea", "SafeArea", false, false)[0]
	var drawer_height: float = ui._drawer.size.y
	var window := SafeArea.screen_size(get_viewport())
	# Holes like a phone's, in the corners and partway down the left side, a
	# tenth of the screen's height across.
	var across := window.y * 0.1
	var spots := {
		"top left": Vector2(0.0, 0.0), "bottom left": Vector2(0.0, window.y - across),
		"top right": Vector2(window.x - across, 0.0), "partway down the left": Vector2(across * 0.3, window.y * 0.3),
	}
	for spot in spots:
		SafeArea.pretend = [Rect2(spots[spot], Vector2(across, across))]
		safe.refit()
		await frames(8)
		var hole: Rect2 = safe.holes()[0]
		var drawer: Rect2 = ui._drawer.get_global_rect()
		var under := []
		for button in ui.find_children("*", "BaseButton", true, false):
			if not button.is_visible_in_tree():
				continue
			var rect: Rect2 = button.get_global_rect()
			# Tiles scrolled out of the drawer can't be seen anyway.
			if ui._drawer.is_ancestor_of(button):
				rect = rect.intersection(drawer)
			if rect.has_area() and rect.intersects(hole):
				under.append(button.tooltip_text if button.tooltip_text != "" else button.name)
		check(under.is_empty(), "with a camera hole %s, no button's under it %s" % [spot, under])
		if spot == "partway down the left":
			check(ui._drawer.size.y > drawer_height * 0.95, "and the drawer wraps around it instead of getting shorter")
			# The tabs stay put going from one category to another.
			var first: Array = ui._rail.map(func(t: Control) -> float: return t.global_position.y)
			var moved := []
			for i in ui.CATEGORIES.size():
				for j in [i, 0]:
					ui._show_category(j)
					await frames(40)
					var now: Array = ui._rail.map(func(t: Control) -> float: return t.global_position.y)
					if now != first:
						moved.append("%s %s" % [ui.CATEGORIES[j][0], now])
			check(moved.is_empty(), "and the tabs don't move between categories (first %s) %s" % [first, moved])
	# Painting, the colours drawer down the right clears a hole on that side,
	# open or put away.
	garage.set_painting(true)
	for spot in {"top right": Vector2(window.x - across, 0.0), "partway down the right": Vector2(window.x - across * 1.3, window.y * 0.4)}.values():
		for open in [true, false]:
			ui._painting.set_open(open)
			SafeArea.pretend = [Rect2(spot, Vector2(across, across))]
			safe.refit()
			await frames(8)
			var hole: Rect2 = safe.holes()[0]
			var under := []
			for button in ui.find_children("*", "BaseButton", true, false):
				if button.is_visible_in_tree() and button.get_global_rect().intersects(hole):
					under.append(button.tooltip_text if button.tooltip_text != "" else button.name)
			check(under.is_empty(), "painting with a hole at %s and the colours %s, no button's under it %s" % [spot, "out" if open else "away", under])
	ui._painting.set_open(true)
	garage.set_painting(false)
	SafeArea.pretend = []
	safe.refit()
	await frames(8)
	check(is_equal_approx(ui._drawer.size.y, drawer_height), "with no hole the drawer's back to full height")


func _ready() -> void:
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	# Start from the starter kart as it was built before parts had their own
	# connectors, which also checks a kart saved back then still works, and
	# not from whatever an earlier run left as the kart being worked on.
	Game.design = KartDesign.load_file(OLD_STARTER)
	Game.show_garage()
	await frames(3)
	garage = host.get_child(host.get_child_count() - 1)
	check(garage is Garage, "the game opens in the garage")
	garage.finger_lift = 0.0
	var parts := garage.design.parts.size()
	check(parts == KartDesign.load_file(OLD_STARTER).parts.size(), "with the old starter kart in it (%d parts)" % parts)
	await _bank()
	_check_new_building_parts()
	await _placing(parts)
	await _mirror_and_paint(parts)
	await _air(parts)
	await _moving(parts)
	await _snapping(parts)
	await _controller(parts)
	await _suspension()
	await _panels()
	await _camera()
	await _camera_hole()
	await _loose_and_new(parts)
	await _wheel_on_bike(parts)
	_mirror_off_centre()
	_mirror_wheels()
	await _modular_bikes()
	garage.ui.drive_pressed.emit()
	await frames(6)
	var drive := host.get_child(host.get_child_count() - 1) as TestDrive
	check(drive != null, "Test Drive takes the electric trail bike out to the track")
	if drive != null:
		await _ride_trail_bike(drive.kart)
	print("All garage checks passed." if failures == 0 else "%d garage checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _bank() -> void:
	var tiles := garage.ui.find_children("*", "Button", true, false).filter(func(b): return b is GarageUI.PartTile)
	var plates := PartCatalog.in_garage().filter(func(id): return GarageUI.category_of(PartCatalog.get_part(id)) == 0).size()
	check(tiles.size() == plates and plates > 20, "the bank starts on the plates and tiles (%d of %d)" % [tiles.size(), plates])
	# Every part is in one of the drawer's tabs, and every tab has something.
	var shown := {}
	for i in GarageUI.CATEGORIES.size():
		garage.ui._show_category(i)
		await frames(1)
		var ids: Array = garage.ui.find_children("*", "Button", true, false).filter(func(b): return b is GarageUI.PartTile and not b.is_queued_for_deletion()).map(func(b): return b.id)
		check(not ids.is_empty(), "the %s tab has parts in it" % GarageUI.CATEGORIES[i][0])
		var headings := garage.ui._tiles.get_children().filter(func(child): return child is Label)
		check(headings.all(func(label): return label.text.replace("&", "").split(" ", false).size() <= 2),
			"the %s headings use one or two words" % GarageUI.CATEGORIES[i][0])
		_check_part_sections(GarageUI.CATEGORIES[i][0])
		if i == GarageUI.BIKES:
			check(headings.map(func(label): return label.text) == Array(GarageUI.BIKE_SECTIONS),
				"the Bikes drawer has labelled sections in build order")
			check(ids.front() == "b_open_frame" and GarageUI.BIKE_WHEELS.all(func(id): return id in ids),
				"the modular frame is first and the bike wheels are easy to find")
			var sections := garage.ui._tiles.get_children().filter(func(child): return child is GridContainer)
			var section_parts := func(section: int) -> Array:
				return sections[section].get_children().map(func(tile): return tile.id)
			check(section_parts.call(GarageUI.BikeSection.FRAMES).has("b_frame_superbike")
				and section_parts.call(GarageUI.BikeSection.FRAMES).has("b_open_frame"), "stock and open frames share one section")
			check(section_parts.call(GarageUI.BikeSection.FORKS).has("b_fork_sport")
				and section_parts.call(GarageUI.BikeSection.FORKS).has("b_open_fork_road"), "stock and modular forks share one section")
			check(section_parts.call(GarageUI.BikeSection.BODYWORK).has("b_body_superbike")
				and section_parts.call(GarageUI.BikeSection.BODYWORK).has("b_open_tank"), "stock and modular bodywork share one section")
		for id in ids:
			shown[id] = true
	var missing := PartCatalog.in_garage().filter(func(id): return not shown.has(id))
	check(missing.is_empty(), "every part is in the drawer somewhere %s" % [missing])
	check(shown.has("p_round_brick_1x1") and shown.has("p_round_tile_1x1"), "the round 1×1 brick and tile are in the drawer")
	var mounts := ["p_inverted_bracket_1x2", "p_opposite_stud_brick", "p_jumper_2x2", "p_technic_brick_1x2", "p_axle_hole_brick_1x1"]
	check(mounts.all(func(id): return shown.has(id)), "the inverted and opposite-side mounts, centred jumper and compact Technic adapters are in the drawer")
	var shapes := ["p_inverted_slope_1x2", "p_inverted_slope_1x3", "p_brick_1x3", "p_tile_1x3", "p_tile_2x3", "p_wedge_2x4_left", "p_wedge_2x4_right"]
	check(shapes.all(func(id): return shown.has(id)), "the narrow inverted slopes, 1×3 brick, smooth tiles and medium wedges are in the drawer")
	check(shown.size() == 377 and PartCatalog.ids().size() == 400, "the drawer offers 377 parts and keeps all 400 saved IDs")
	check(GarageUI.category_of(PartCatalog.get_part("d_number_brick")) == 1, "the race-number brick is in Bricks")
	check(shown.has("p_tile_2x4") and not shown.has("tile_2x4"), "the smooth 2×4 tile replaces the legacy tile in the drawer")
	check(shown.has("plate_6x10") and shown.has("p_plate_6x10") and shown.has("plate_6x12") and shown.has("p_plate_6x12"), "both chassis plate sizes offer the side-mount and plain versions")
	var replaced := PartCatalog.ids().filter(func(id): return PartCatalog.get_part(id).has("replaced_by"))
	check(not replaced.is_empty() and replaced.all(func(id): return not shown.has(id)), "but not the old parts that have been replaced (%d)" % replaced.size())
	var names := {}
	for id in shown:
		names[PartCatalog.get_part(id).name] = names.get(PartCatalog.get_part(id).name, 0) + 1
	var twice := names.keys().filter(func(n): return names[n] > 1)
	check(twice.is_empty(), "and no two parts in it have the same name %s" % [twice])
	# A finger dragging up through a part is scrolling, so letting go doesn't
	# pick it. A tap does.
	var tile: GarageUI.PartTile = garage.ui.find_children("*", "Button", true, false).filter(func(b): return b is GarageUI.PartTile and not b.is_queued_for_deletion())[0]
	var picked := []
	tile.chosen.connect(func() -> void: picked.append(tile.id))
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = Vector2(50, 50)
	tile._gui_input(down)
	var drag := InputEventScreenDrag.new()
	drag.position = Vector2(54, -60)
	drag.relative = Vector2(4, -110)
	tile._gui_input(drag)
	tile.pressed.emit()
	check(picked.is_empty() and garage._mode != GarageUI.Mode.PLACING, "dragging up through a part in the bank doesn't pick it")
	tile._gui_input(down)
	tile.pressed.emit()
	check(picked == [tile.id], "and a tap does")
	garage.cancel()
	garage.ui._show_category(6)
	await frames(1)
	var extras: Array = garage.ui.find_children("*", "Button", true, false).filter(func(b): return b is GarageUI.PartTile).map(func(b): return b.id)
	check(extras.has("steering_wheel") and extras.has("s_seat"), "extras have the seat and the steering wheel %s" % [extras])
	garage.ui._show_category(1)
	var line := ""
	for category in 7:
		garage.ui._show_category(category)
		await frames(1)
		for b in garage.ui.find_children("*", "Button", true, false):
			if b is GarageUI.PartTile and b.id == "engine_v8":
				line = b.text
	check(line.contains("km/h") and line.contains(" g"), "an engine tile shows top speed and pull: %s" % line.replace("\n", " / "))
	garage.ui._show_category(1)


## A part goes anywhere it fits, joined on or not, but the kart can't go out
## until everything's joined. A new kart starts empty with nothing in hand.
func _loose_and_new(parts: int) -> void:
	var away := Vector3i(0, 0, 0)
	garage.start_placing("brick_2x2", Basis.IDENTITY, null, away)
	check(garage._ghost_ok, "a part off on its own can be put down")
	garage.place()
	garage.cancel()
	check(count("brick_2x2", away) == 1, "and it's there")
	check(garage.design.problems().has("Some parts aren't attached to the rest."), "but the kart has to be joined up before it can race")
	garage.ui.drive_pressed.emit()
	await frames(3)
	check(host.get_child(host.get_child_count() - 1) == garage, "so Drive doesn't take it out")
	garage.undo()
	check(garage.design.parts.size() == parts and garage.design.problems().is_empty(), "undo takes it away again")

	garage.ui.new_pressed.emit()
	await frames(2)
	check(garage.design.parts.is_empty(), "a new kart starts empty")
	check(garage._outline.visible and not garage._shade.visible, "the empty worktop shows its edges without a shadow")
	check(garage._front_box().end.z < 0.0, "the FRONT marker leaves the first row clear")
	check(garage._holding == "" and garage._ghost == null, "with nothing in hand")
	garage.start_placing("p_plate_6x10", Basis.IDENTITY, null, Vector3i.ZERO)
	garage.place()
	garage.cancel()
	check(garage.design.parts.size() == 1, "and it goes down")
	check(not garage._outline.visible and garage._shade.visible, "the first plate casts a shadow and the outline goes away")
	garage.undo()
	garage.start_placing("engine_small", Basis.IDENTITY, null, Vector3i(0, 0, 0))
	garage.place()
	check(garage.ui._status.text != "Adds half its push", "a first engine has no note")
	garage.start_placing("engine_small", Basis.IDENTITY, null, Vector3i(10, 0, 0))
	garage.place()
	garage.cancel()
	check(garage.ui._status.text == "Adds half its push", "a second engine says it adds half: %s" % garage.ui._status.text)
	garage.undo()
	garage.undo()
	garage.undo()
	check(garage.design.parts.size() == parts, "undo goes back to the kart before")

	# The starter kart has one engine, so one more adds half.
	check(garage._engine_count() == 1, "the starter kart has one engine: %d" % garage._engine_count())
	garage.ui._status.text = ""
	garage.start_placing("engine_small")
	var spot := {}
	for s in garage._spots:
		if garage.snap_to(s) and garage._ghost_ok:
			spot = s
			break
	check(not spot.is_empty(), "an engine has somewhere to go on the starter kart")
	garage.snap_to(spot)
	garage.place()
	garage.cancel()
	check(garage._engine_count() == 2, "and it goes on")
	check(garage.ui._status.text == "Adds half its push", "a second engine on the starter kart adds half: %s" % garage.ui._status.text)
	garage.undo()
	check(garage.design.parts.size() == parts, "undo takes it off again")

	# The note follows the engines' ranking, strongest first.
	var saved := garage.design.parts.duplicate()
	garage.design.parts.clear()
	var notes: Array[String] = []
	for id in ["engine_small", "engine_v8", "engine_small", "engine_small", "engine_small", "engine_small"]:
		garage.design.parts.append(KartDesign.placed_entry(id, Transform3D(Basis.IDENTITY, Vector3(notes.size() * 40, 0, 0))))
		notes.append(garage._engine_note(1))
	check(notes[0] == "", "a first engine has no note: [%s]" % notes[0])
	check(notes[1] == garage.ENGINE_FIRST, "a stronger second engine says it is now the strongest: %s" % notes[1])
	check(notes[2] == "Adds a quarter of its push", "a weaker one after those two ranks third and adds a quarter: %s" % notes[2])
	check(notes[3] == "Adds an eighth of its push", "then an eighth: %s" % notes[3])
	check(notes[4] == "Adds a sixteenth of its push", "then a sixteenth: %s" % notes[4])
	check(notes[5] == garage.ENGINE_LAST, "past that it adds very little: %s" % notes[5])
	garage.design.parts.clear()
	for id in ["engine_v8", "engine_small"]:
		garage.design.parts.append(KartDesign.placed_entry(id, Transform3D(Basis.IDENTITY, Vector3(notes.size() * 40, 0, 0))))
	check(garage._engine_note(1) == "Adds half its push", "a weaker engine on a stronger one adds half")
	garage.design.parts.assign(saved)


## A bike frame on the floor takes a wheel on its back axle, from a finger
## near the dot, and the kart goes up to make room under it.
func _wheel_on_bike(parts: int) -> void:
	garage.ui.new_pressed.emit()
	await frames(2)
	garage.start_placing("b_frame_sport", Basis.IDENTITY, null, Vector3i(9, 0, 7))
	garage.place()
	garage.cancel()
	garage.show_view("side")
	await frames(1)
	garage.start_placing("w_moto_trail")
	var axles: Array = garage._spots.filter(func(s): return s.type == "axle")
	check(axles.size() == 5, "a trail bike wheel can go on the sports bike frame's back axle (%d dots)" % axles.size())
	var camera := get_viewport().get_camera_3d()
	var near := camera.unproject_position(garage._dot_position(axles[2])) + Vector2(0.0, 40.0)
	garage._aim_ghost(near)
	check(not garage._spot.is_empty() and garage._spot.type == "axle", "a finger near the axle snaps the wheel onto it")
	check(garage._ghost_ok and not garage.ui._place.disabled and not garage.ui._held_note.visible, "and it fits, though the frame sits on the floor (%s)" % garage._ghost_why)
	var low: float = garage._ghost_place.origin.y
	garage.nudge(Vector2i(1, 0))
	check(is_equal_approx(garage._ghost_place.origin.y, low), "nudging it keeps it as far under the floor (%.1f, %.1f)" % [low, garage._ghost_place.origin.y])
	# On a phone it reaches about a centimetre for a dot.
	TouchControls._dpi = 432.0
	var per_cm := TouchControls.units_per_cm_in(get_tree().root)
	var far := camera.unproject_position(garage._dot_position(axles[2])) + Vector2(0.0, Garage.SNAP_RADIUS * 1.5)
	garage.cancel()
	garage.start_placing("w_moto_trail", Basis.IDENTITY, null, Vector3i(0, 0, 0))
	garage._aim_ghost(far)
	check(per_cm > Garage.SNAP_RADIUS * 1.5 and garage._spot.get("type", "") == "axle" and garage._ghost_ok, "and on a phone from further, up to a centimetre (%.0f)" % per_cm)
	TouchControls._dpi = -1.0
	garage.place()
	var wheel: Dictionary = garage.design.parts[garage.design.parts.size() - 1]
	var frame: Dictionary = garage.design.parts[0]
	check(KartDesign.place_of(frame).origin.y >= 4 * Grid.PLATE_FINE and KartDesign.fine_box(wheel.id, KartDesign.place_of(wheel)).position.y >= -0.01, "putting it down lifts the frame so the wheel's above the floor")
	check(KartDesign.joined(wheel, frame), "with the wheel on the axle")
	# A second wheel on what's left of the axle goes through the first.
	var left: Array = garage._spots.filter(func(s): return s.type == "axle")
	check(not left.is_empty() and garage.snap_to(left[0]), "a second wheel can snap onto what's left of the axle")
	check(not garage._ghost_ok and garage.ui._held_note.visible and garage.ui._held_note.text == "Inside another part", "but it's red and says why (%s)" % garage.ui._held_note.text)
	garage.cancel()
	check(not garage.ui._held_note.visible or not garage.ui._held_chip.visible, "and the note goes with the part")
	garage.undo()
	garage.undo()
	garage.undo()
	check(garage.design.parts.size() == parts, "undo goes back to the kart before")


func _placing(parts: int) -> void:
	garage.ui.part_chosen.emit("brick_2x2")
	check(not garage.ui._race.is_visible_in_tree(), "Place takes priority while holding a brick")
	check(garage._mode == GarageUI.Mode.PLACING and garage._ghost.visible, "tapping a part in the bank shows it on the kart")
	garage.start_placing("brick_2x2", Basis.IDENTITY, null, SPOT)
	check(garage._ghost_ok, "it fits in the free spot on the chassis")
	garage.ui.place_pressed.emit()
	check(garage.design.parts.size() == parts + 1 and count("brick_2x2", SPOT) == 1, "Place puts it down")
	check(garage._mode == GarageUI.Mode.PLACING, "and you're still holding one, to put down a row")
	# Nudging moves it a stud at a time, and back again.
	var before := garage.ghost_at()
	garage.ui.nudged.emit(Vector2i(1, 0))
	var moved := garage.ghost_at() - before
	check(absi(moved.x) + absi(moved.z) == 1 and moved.y == 0, "an arrow moves it one stud (%s)" % moved)
	garage.ui.nudged.emit(Vector2i(-1, 0))
	check(garage.ghost_at() == before, "and the other arrow moves it back")
	garage.ui.raise_pressed.emit()
	check(garage.ghost_at().y == before.y + 1, "Up moves it up a plate")
	garage.ui.lower_pressed.emit()
	check(garage.ghost_at().y == before.y, "and Down back down")
	garage.ui.turn_pressed.emit()
	check(garage._ghost_place.basis.is_equal_approx(Grid.yaw(1)), "Turn turns it")
	garage.ui.cancel_pressed.emit()
	check(garage._mode == GarageUI.Mode.IDLE and garage.design.parts.size() == parts + 1, "Cancel stops without putting anything else down")
	garage.ui.undo_pressed.emit()
	check(garage.design.parts.size() == parts, "undo takes the brick back off")
	garage.ui.redo_pressed.emit()
	check(garage.design.parts.size() == parts + 1, "and redo puts it back")
	garage.ui.undo_pressed.emit()

	# Dragging a part out of the bank onto the kart.
	garage.ui.part_dragged.emit("brick_1x2", 0)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = screen_of(Vector3(10, 3, 12))
	garage._input(drag)
	var lift := InputEventScreenTouch.new()
	lift.index = 0
	lift.position = drag.position
	lift.pressed = false
	garage._input(lift)
	check(garage._mode == GarageUI.Mode.PLACING and garage._ghost.visible and garage.ghost_at().y >= 3, "dragging a part out of the bank drops it on the kart (%s)" % garage.ghost_at())
	garage.cancel()


func _mirror_and_paint(parts: int) -> void:
	garage.ui.mirror_toggled.emit(true)
	check(garage.mirror, "Mirror turns on")
	garage.start_placing("brick_2x2", Basis.IDENTITY, null, SPOT)
	check(garage._twin_ghost.visible, "and shows where the other one goes")
	garage.place()
	garage.cancel()
	check(count("brick_2x2", SPOT) == 1 and count("brick_2x2", TWIN) == 1, "putting one down puts its twin down on the other side")
	garage.ui.paint_toggled.emit(true)
	check(garage._mode == GarageUI.Mode.PAINTING, "Paint starts painting")
	var blue := Color("#0d69ab")
	garage.paint(garage.find_part(KartDesign.grid_entry("brick_2x2", SPOT, 0)), blue)
	var painted: Array = garage.design.parts.filter(func(p): return p.id == "brick_2x2" and p.get("color", Color.BLACK).is_equal_approx(blue))
	check(painted.size() == 2, "painting one paints its twin too (%d)" % painted.size())
	garage.ui.paint_toggled.emit(false)
	garage.select(garage.find_part(KartDesign.grid_entry("brick_2x2", SPOT, 0)))
	check(garage._mode == GarageUI.Mode.SELECTED, "picking a part out shows its buttons")
	garage.ui.delete_pressed.emit()
	check(count("brick_2x2", SPOT) == 0 and count("brick_2x2", TWIN) == 0 and garage.design.parts.size() == parts, "deleting one deletes its twin")
	garage.ui.mirror_toggled.emit(false)


## Mirror goes across the middle of the kart, wherever the kart sits in the
## build area. The Redline with no front wheels or nose, a stud to the left.
func _mirror_off_centre() -> void:
	var before := garage.design
	var kart := KartDesign.load_file("res://data/karts/stock/redline.json")
	var kept: Array[Dictionary] = []
	for p in kart.parts:
		if p.id in ["w_kart_wide", "d_front_wing_8x2", "p_nose_cone_2x6"]:
			continue
		var place := KartDesign.place_of(p)
		place.origin.x -= Grid.STUD_FINE
		kept.append(KartDesign.placed_entry(p.id, place, p.get("color")))
	kart.parts = kept
	garage.design = kart
	garage._rebuild()
	var middle := kart.middle()
	check(is_equal_approx(middle, 180.0), "the shifted kart's middle is a stud left of the build area's (%.1f)" % middle)
	garage.ui.mirror_toggled.emit(true)
	# The left end of the front axle, from Dan's picture.
	var end := Vector3(120.0, 24.0, 80.0)
	for id in ["w_monster", "w_kart_wide", "w_slick"]:
		garage.start_placing(id)
		var spots := garage._spots.filter(func(s): return s.type == "pin" and s.at.is_equal_approx(end))
		var on := not spots.is_empty() and garage.snap_to(spots[0])
		var box := KartDesign.fine_box(id, garage._ghost_place)
		var twin := Garage.mirrored({ "id": id, "place": garage._ghost_place }, garage.design.middle())
		var twin_box := KartDesign.fine_box(twin.id, KartDesign.place_of(twin))
		var even := is_equal_approx(middle - box.end.x, twin_box.position.x - middle)
		var twin_on := garage.design.attaches_place(twin.id, KartDesign.place_of(twin))
		check(on and even and twin_on, "a %s on the left axle end has its twin on the right one (%.0f..%.0f and %.0f..%.0f)" % [id, box.position.x, box.end.x, twin_box.position.x, twin_box.end.x])
		check(garage._twin_ghost.visible and garage._twin_ghost.position.is_equal_approx(garage._world_centre(twin.id, KartDesign.place_of(twin))), "with its ghost there too")
		garage.cancel()
	# A brick, put down, painted and deleted with its twin.
	var parts := garage.design.parts.size()
	var at := Vector3i(5, 4, 1)
	garage.start_placing("brick_1x2", Basis.IDENTITY, null, at)
	garage.place()
	garage.cancel()
	var twin_at := Vector3i(roundi(middle * 2.0 / Grid.STUD_FINE) - at.x - 1, at.y, at.z)
	check(count("brick_1x2", at) == 1 and count("brick_1x2", twin_at) == 1, "a brick's twin goes the same way from the middle (%s and %s)" % [at, twin_at])
	check(is_equal_approx(garage.design.middle(), middle), "and the middle stays put")
	var blue := Color("#0d69ab")
	garage.paint(garage.find_part(KartDesign.grid_entry("brick_1x2", at, 0)), blue)
	var painted := garage.design.parts.filter(func(p): return p.id == "brick_1x2" and p.get("color", Color.BLACK).is_equal_approx(blue))
	check(painted.size() == 2, "painting one paints its twin")
	garage.select(garage.find_part(KartDesign.grid_entry("brick_1x2", twin_at, 0)))
	garage.ui.delete_pressed.emit()
	check(count("brick_1x2", at) == 0 and count("brick_1x2", twin_at) == 0 and garage.design.parts.size() == parts, "deleting one deletes its twin")
	garage.ui.mirror_toggled.emit(false)
	garage.design = before
	garage._rebuild()


## A wheel's twin is the same as one put on the other side by hand: turned
## round with its outside out, on the same axle, and it looks turned round too.
func _mirror_wheels() -> void:
	var before := garage.design
	var stock := KartDesign.load_file("res://data/karts/stock/redline.json")
	var bare := stock.duplicate_design()
	bare.parts = bare.parts.filter(func(p): return not KartDesign.is_wheel(p.id))
	# Puts a wheel on the first hub dot nearest `near` it fits on, and gives
	# back where it went once the kart has gone up for it.
	var wheel_on := func(id: String, near: Vector3) -> Dictionary:
		garage.start_placing(id)
		var spots: Array = garage._spots.filter(func(s): return s.type in ["pin", "axle"])
		spots.sort_custom(func(a, b): return a.at.distance_to(near) < b.at.distance_to(near))
		var on := false
		for spot in spots:
			if garage.snap_to(spot) and garage._ghost_ok:
				on = true
				break
		var index := garage.design.parts.size()
		garage.place()
		garage.cancel()
		return { "on": on, "place": KartDesign.place_of(garage.design.parts[index]) if on else Transform3D() }
	# Near the front axle plate's pins, from the stock kart.
	var left := Vector3(130.0, 24.0, 80.0)
	var right := Vector3(270.0, 24.0, 80.0)
	garage.design = bare.duplicate_design()
	garage._rebuild()
	garage.set_mirror(false)
	var by_hand: Dictionary = wheel_on.call("w_kart_wide", left)
	var by_hand_right: Dictionary = wheel_on.call("w_kart_wide", right)
	check(by_hand.on and by_hand.place.basis.x.x > 0.99 and by_hand_right.on and by_hand_right.place.basis.x.x < -0.99, "a wheel put on by hand has its outside out on either side (%s, %s)" % [by_hand.place.basis.x, by_hand_right.place.basis.x])
	garage.design = bare.duplicate_design()
	garage._rebuild()
	garage.set_mirror(true)
	var middle := garage.design.middle()
	var first: Dictionary = wheel_on.call("w_kart_wide", left)
	var twin := Garage.mirrored({ "id": "w_kart_wide", "place": first.place }, middle)
	var twin_place := KartDesign.place_of(twin)
	check(first.on and garage.find_part(twin) >= 0, "Mirror puts the wheel's twin on")
	check(twin_place.basis.is_equal_approx(by_hand_right.place.basis), "turned the same as one put on the right by hand (%s)" % twin_place.basis.x)
	var box := KartDesign.fine_box("w_kart_wide", first.place)
	var twin_box := KartDesign.fine_box("w_kart_wide", twin_place)
	check(is_equal_approx(middle - box.end.x, twin_box.position.x - middle) and garage.design.attaches_place("w_kart_wide", twin_place), "the same way out from the middle, on the right pin (%.0f..%.0f)" % [twin_box.position.x, twin_box.end.x])
	var hub: Dictionary = Connectors.placed("w_kart_wide", twin_place)[0]
	check(is_equal_approx(hub.at.x, twin_box.end.x), "with its outside, where its hub starts, on the outer edge (%.0f)" % hub.at.x)
	var look := PartVisuals.make_turned(PartCatalog.get_part("w_kart_wide"), Vector3.ONE, twin_place.basis)
	var flat := PartVisuals.make_turned(PartCatalog.get_part("w_kart_wide"), Vector3.ONE, first.place.basis)
	var outside := func(node: Node3D) -> float:
		var mesh: MeshInstance3D = node.find_children("*", "MeshInstance3D", true, false)[0]
		return _chain(mesh, node).x.x
	check(outside.call(look) < -0.99 and outside.call(flat) > 0.99, "and it looks turned round, where the left one doesn't")
	look.free()
	flat.free()
	# An axle across the middle with a wheel on its left end.
	garage._new_kart()
	garage.start_placing("p_axle_8", Basis.IDENTITY, null, Vector3i(6, 2, 10))
	garage.place()
	garage.cancel()
	check(garage.design.parts.size() == 1, "an axle across the middle has no twin of its own")
	var axle_middle := garage.design.middle()
	var on_axle: Dictionary = wheel_on.call("w_kart_wide", Vector3(110.0, 24.0, 210.0))
	var axle_twin := KartDesign.place_of(Garage.mirrored({ "id": "w_kart_wide", "place": on_axle.place }, axle_middle))
	check(on_axle.on and on_axle.place.basis.x.x > 0.99 and garage.find_part(KartDesign.placed_entry("w_kart_wide", axle_twin)) >= 0 and axle_twin.basis.x.x < -0.99 and garage.design.attaches_place("w_kart_wide", axle_twin), "a wheel on one end of an axle has its twin turned round on the other end")
	# An axle sticking out the left has its twin sticking out the right.
	garage._new_kart()
	garage.start_placing("p_axle_4", Basis.IDENTITY, null, Vector3i(3, 2, 10))
	garage.place()
	garage.cancel()
	var axles := garage.design.parts.filter(func(p): return p.id == "p_axle_4")
	var mid := garage.design.middle()
	var boxes := axles.map(func(p): return KartDesign.fine_box(p.id, KartDesign.place_of(p)))
	check(axles.size() == 2 and is_equal_approx(mid - boxes[0].position.x, boxes[1].end.x - mid), "an axle out one side has its twin out the other (%s)" % [boxes])
	garage.set_mirror(false)
	garage.design = before
	garage._rebuild()


## A node's basis from `top` down to `node`, for one that isn't in the tree.
func _chain(node: Node3D, top: Node3D) -> Basis:
	var basis := node.basis
	var at := node.get_parent()
	while at != null and at != top.get_parent():
		basis = (at as Node3D).basis * basis
		at = at.get_parent()
	return basis


func _air(parts: int) -> void:
	garage.ui.air_toggled.emit(true)
	check(garage.air and garage._air.visible, "the wind button shows the wind")
	var faces := func() -> int:
		var mesh: Mesh = garage._air._squares.mesh
		return 0 if mesh == null else mesh.surface_get_array_len(0) / 6
	var before: int = faces.call()
	check(before > 0 and garage._air._lines.mesh != null, "with squares on the kart and lines of wind (%d squares)" % before)
	var old_mesh: Mesh = garage._air._squares.mesh
	garage.start_placing("brick_2x2", Basis.IDENTITY, null, SPOT)
	garage.place()
	garage.cancel()
	check(count("brick_2x2", SPOT) == 1, "parts still go down with it on")
	check(garage._air._squares.mesh != old_mesh and faces.call() > 0, "and the squares are made again for the new kart (%d)" % faces.call())
	garage.undo()
	check(garage.design.parts.size() == parts, "undo takes it off again")
	garage.ui.air_toggled.emit(false)
	check(not garage.air and garage._air._squares.mesh == null, "pressing it again hides the wind")
	await frames(1)


func _moving(parts: int) -> void:
	# Touching the engine picks it out.
	var engine := garage.design.parts.map(func(p): return p.id).find("engine_small")
	var p: Dictionary = garage.design.parts[engine]
	var middle := Vector3(p.at) + Vector3(Grid.rotated_size(PartCatalog.get_part(p.id).size, p.rot)) * Vector3(0.5, 1.0, 0.5)
	touch(screen_of(middle), true)
	touch(screen_of(middle), false)
	check(garage._selected != -1, "touching a part on the kart picks it out (%s)" % (garage.design.parts[garage._selected].id if garage._selected != -1 else "nothing"))
	var picked: Dictionary = garage.design.parts[garage._selected]
	var undo_steps := garage._undo.size()
	garage.ui.move_pressed.emit()
	check(garage._mode == GarageUI.Mode.PLACING and garage.design.parts.size() == parts - 1, "Move lifts it off to move it")
	garage.nudge(Vector2i(0, -1))
	garage.ui.cancel_pressed.emit()
	check(garage.design.parts.size() == parts and count(picked.id, picked.at) == 1, "and Cancel puts it back where it was")
	check(garage._undo.size() == undo_steps, "without an undo step for nothing")
	garage.ui.copy_pressed.emit()
	check(garage._mode == GarageUI.Mode.PLACING and garage._holding == picked.id, "Copy picks up another one the same")
	garage.cancel()
	garage.select(-1)


func _suspension() -> void:
	var original := garage.design.duplicate_design()
	var old_undo := garage._undo.duplicate(true)
	var old_redo := garage._redo.duplicate(true)
	var old_mirror := garage.mirror
	var wheels: Array = range(garage.design.parts.size()).filter(func(i): return KartDesign.is_wheel(garage.design.parts[i].id))
	var wheel: int = wheels[0]
	var twin: int = wheels[1]
	garage.design.parts[twin] = Garage.mirrored(garage.design.parts[wheel], garage.design.middle())
	garage._rebuild()
	garage.set_mirror(false)
	garage.select(wheel)
	await frames(2)
	check(garage.ui._suspension.visible and garage.ui._suspension_buttons[1].button_pressed, "an installed wheel shows Soft, Medium and Hard with Medium selected")
	var steps := garage._undo.size()
	garage.ui._suspension_buttons[0].pressed.emit()
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "soft" and KartDesign.suspension_of(garage.design.parts[twin]) == "medium", "Soft tunes only the selected wheel with Mirror off")
	check(garage._selected == wheel and garage._undo.size() == steps + 1 and garage.ui._suspension_buttons[0].button_pressed, "and keeps it selected with one undo step")
	garage.set_suspension("soft")
	check(garage._undo.size() == steps + 1, "choosing the same suspension adds no undo step")
	garage.undo()
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "medium", "undo restores its suspension")
	garage.redo()
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "soft", "redo restores the tuning")
	garage.select(wheel)
	garage.set_mirror(true)
	steps = garage._undo.size()
	garage.set_suspension("hard")
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "hard" and KartDesign.suspension_of(garage.design.parts[twin]) == "hard" and garage._undo.size() == steps + 1, "Mirror tunes the existing opposite wheel in one step")
	garage.undo()
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "soft" and KartDesign.suspension_of(garage.design.parts[twin]) == "medium", "undo restores both wheels independently")
	garage.select(wheel)
	var pad: GaragePad = garage.find_children("*", "GaragePad", false, false)[0]
	pad._button(JOY_BUTTON_RIGHT_SHOULDER)
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "medium" and KartDesign.suspension_of(garage.design.parts[twin]) == "medium", "RB steps wheel suspension and honours Mirror")
	pad._button(JOY_BUTTON_LEFT_SHOULDER)
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "soft", "LB steps it back")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_S
	key.pressed = true
	garage._on_key(key)
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "medium", "S steps suspension on the selected wheel")
	key.echo = true
	garage._on_key(key)
	check(KartDesign.suspension_of(garage.design.parts[wheel]) == "medium", "holding S doesn't repeat the setting")
	garage.set_mirror(false)
	garage.set_suspension("hard")
	var entry := garage.design.parts[wheel].duplicate(true)
	garage.move_selected()
	check(garage._holding_suspension == "hard", "moving a wheel carries its tuning")
	garage.cancel()
	check(KartDesign.suspension_of(garage.design.parts[garage._selected]) == "hard", "cancelling a move restores its tuning")
	garage.move_selected()
	check(garage._ghost_ok, "the wheel still fits where it was installed")
	garage.place()
	check(KartDesign.suspension_of(garage.design.parts[garage._selected]) == "hard", "placing a moved wheel retains its tuning")
	garage.copy_selected()
	check(garage._holding_suspension == "hard" and KartDesign.suspension_of(Garage.mirrored(entry, garage.design.middle())) == "hard", "copying and mirroring carry the wheel's tuning")
	garage.cancel()
	var source := garage.find_part(entry)
	var opposite := garage.find_part(Garage.mirrored(entry, garage.design.middle()))
	garage.select(opposite)
	garage.delete_selected()
	source = garage.find_part(entry)
	garage.select(source)
	garage.copy_selected()
	# The old starter's wheels clip onto the chassis sides, and wheels only
	# snap onto axles and pins now.
	check(garage._spots.all(func(s): return s.type in ["axle", "pin"]), "a copied wheel only gets axle and pin dots, not the old starter's side mount")
	# Put down by hand where the opposite one was, it still joins.
	garage._ghost_place = KartDesign.place_of(Garage.mirrored(entry, garage.design.middle()))
	garage._show_ghost()
	check(garage._ghost_ok, "but put where the opposite wheel was it still fits")
	if garage._ghost_ok:
		garage.place()
		check(KartDesign.suspension_of(garage.design.parts.back()) == "hard" and garage._holding_suspension == "hard", "a placed copy retains tuning and keeps it for the next copy")
	garage.cancel()
	garage.start_placing(entry.id)
	check(garage._holding_suspension == "medium", "a new wheel starts at Medium after copying a tuned one")
	garage.cancel()
	var body: int = range(garage.design.parts.size()).filter(func(i): return not KartDesign.is_wheel(garage.design.parts[i].id))[0]
	garage.select(body)
	check(not garage.ui._suspension.visible, "other parts have no suspension controls")
	steps = garage._undo.size()
	garage.set_suspension("soft")
	pad._button(JOY_BUTTON_LEFT_SHOULDER)
	check(not garage.design.parts[body].has("suspension") and garage._undo.size() == steps, "suspension shortcuts don't tune other parts")
	garage.design = original
	garage._undo.assign(old_undo)
	garage._redo.assign(old_redo)
	garage.set_mirror(old_mirror)
	garage.select(-1)
	garage._rebuild()
	await frames(2)


## The part menu keeps off the picked out part, and the FRONT marker shows
## clear of the panels, for a wide phone and a narrower one.
func _panels() -> void:
	var ui := garage.ui
	var original := garage.design
	var window := get_window()
	var was := window.size
	for wide in [1600, 1280]:
		window.size = Vector2i(wide, 720)
		await frames(3)
		check(ui.size == Vector2(wide, 720), "the garage is %d by 720 (%s)" % [wide, ui.size])
		for key in ["", "quarter_mile", "fire_chief", "night_shift"]:
			garage.design = original if key == "" else Game.stock_kart(key).duplicate_design()
			garage.select(-1)
			garage._rebuild()
			garage.show_view("angle")
			await frames(3)
			var label := "%s at %d wide" % ["the starter" if key == "" else key, wide]
			var front := garage._screen_box(garage._corners(garage._front_box()))
			check(not front.intersects(ui._drive.get_global_rect()) and not front.intersects(ui._race.get_global_rect()), "%s: Test drive and Race are off the FRONT marker" % label)
			check(ui._drawer.visible and not front.intersects(ui._drawer.get_global_rect()) and Rect2(Vector2.ZERO, ui.size).encloses(front), "%s: and all of it shows beside the drawer" % label)
			var over := []
			var most := 0
			for i in garage.design.parts.size():
				garage.select(i)
				await frames(2)
				var menu: Rect2 = ui._actions.get_global_rect()
				if not ui._actions.visible or menu.intersects(garage._screen_box(garage._corners(garage._part_box(i)))):
					over.append(garage.design.parts[i].id)
				most = maxi(most, range(garage.design.parts.size()).filter(func(j: int) -> bool: return menu.intersects(garage._screen_box(garage._corners(garage._part_box(j))))).size())
			check(over.is_empty(), "%s: the part menu is off every part picked out %s" % [label, over])
			check(most <= garage.design.parts.size() * 0.1, "%s: and off nearly all of the kart (over %d of %d parts at most)" % [label, most, garage.design.parts.size()])
			check(not ui._actions.get_global_rect().intersects(ui._bottom.get_global_rect()), "%s: and off the race buttons" % label)
	# Slid under the menu, the part sends it to another corner.
	garage.design = original
	garage._rebuild()
	garage.show_view("angle")
	garage.select(0)
	await frames(2)
	var part := garage._screen_box(garage._corners(garage._part_box(0)))
	garage._pan(ui._actions.get_global_rect().get_center() - part.get_center())
	await frames(3)
	part = garage._screen_box(garage._corners(garage._part_box(0)))
	var moved: Rect2 = ui._actions.get_global_rect()
	check(ui._corner != Control.PRESET_BOTTOM_RIGHT and not moved.intersects(part) and Rect2(Vector2.ZERO, ui.size).encloses(moved), "the part menu goes to another corner when the part's under it")
	garage.select(-1)
	garage.show_view("angle")
	window.size = was
	await frames(3)


func _camera() -> void:
	garage.show_view("top")
	check(garage._pitch < deg_to_rad(-80.0), "the top view looks down on the kart")
	# From above with the front up the screen, right on the screen is +X.
	garage.start_placing("brick_1x2", Basis.IDENTITY, null, SPOT)
	var before := garage.ghost_at()
	garage.nudge(Vector2i(1, 0))
	check(garage.ghost_at() - before == Vector3i(1, 0, 0), "from the top, the right arrow moves it right (%s)" % (garage.ghost_at() - before))
	garage.nudge(Vector2i(0, -1))
	check(garage.ghost_at() - before == Vector3i(1, 0, -1), "and the up arrow moves it toward the front")
	garage.cancel()
	garage.show_view("front")
	check(is_equal_approx(garage._yaw, PI), "the front view looks at the front")
	var far := garage._distance
	garage.show_view("fit")
	check(garage._distance > 2.0 and garage._distance < 16.0 and is_equal_approx(garage._distance, far), "and fit frames the whole kart (%.1f m)" % garage._distance)
	var scroll := garage.ui._tiles.get_parent() as ScrollContainer
	var wheel := InputEventMouseButton.new()
	wheel.position = scroll.get_global_rect().get_center()
	wheel.pressed = true
	for edge in [0, int(scroll.get_v_scroll_bar().max_value)]:
		scroll.scroll_vertical = edge
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP if edge == 0 else MOUSE_BUTTON_WHEEL_DOWN
		garage._unhandled_input(wheel)
		check(garage._distance == far, "the wheel at each end of the parts list leaves the kart zoom alone")
	wheel.position = get_viewport().get_visible_rect().size * Vector2(0.75, 0.5)
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	garage._unhandled_input(wheel)
	check(is_equal_approx(garage._distance, far * 0.9), "the wheel over the kart still zooms")
	garage.show_view("fit")


## The free spot on the kart at this point, in the fine unit, from the ones
## the part in hand could join.
func spot_at(at: Vector3) -> Dictionary:
	for spot in garage._spots:
		if spot.at.distance_to(at) < 0.5:
			return spot
	return {}


func _check_part_sections(tab: String) -> void:
	const EXAMPLES := {
		"Plates": {"Chassis": ["plate_6x10", "p_plate_6x10"], "Tiles": ["p_tile_2x4", "p_round_tile_1x1"]},
		"Bricks": {"Bricks": ["p_brick_corner_2x2"], "Round": ["p_round_brick_1x2"],
			"Mounts": ["p_bracket_1x2", "p_side_stud_brick", "p_side_stud_brick_1x2"], "Extras": ["p_ballast_1x2"]},
		"Curves": {"Fenders": ["fender_1x4", "p_arch_1x4"], "Bodywork": ["p_bonnet_4x4", "p_truck_cab_4x4", "p_drag_body_2x10_flames"]},
		"Rods & joints": {"Wheel mounts": ["p_kart_axle_plate", "p_wheel_holder_2x2", "p_wheel_holder_narrow", "p_wheel_holder_offset"], "Ball joints": ["p_ball_plate", "p_cup_plate"]},
		"Wheels": {"Bikes & quads": ["w_quad", "wheel_skinny", "w_scrambler"], "Dragsters": ["w_drag_front", "w_drag_slick"],
			"Off-road": ["w_rally", "w_rally_small", "w_mud_narrow"]},
		"Engines": {"Gas & diesel": ["engine_small", "engine_diesel", "e_blower_v8"], "Electric & hybrid": ["electric_motor", "engine_hybrid"]},
		"Cockpit": {"Windows": ["windscreen_2", "d_canopy"], "Seats": ["s_seat", "s_bucket_seat"]},
		"Bikes": {"Seats": ["b_saddle", "b_open_saddle_low", "b_open_saddle_bench"],
			"Controls": ["b_bars", "b_open_bars_riser"], "Swingarms": ["b_open_swingarm_road", "b_open_swingarm_short"]},
		"Wings": {"Front aero": ["front_wing_6x2", "d_front_splitter"], "Spoilers": ["spoiler_4", "d_spoiler"]},
	}
	if not EXAMPLES.has(tab):
		return
	var in_section := {}
	var section := ""
	for child in garage.ui._tiles.get_children():
		if child is Label:
			section = child.text
		elif child is GridContainer:
			in_section[section] = child.get_children().map(func(tile): return tile.id)
	for title in EXAMPLES[tab]:
		var ids: Array = in_section.get(title, [])
		check(EXAMPLES[tab][title].all(func(id): return id in ids), "%s groups related parts under %s" % [tab, title])
	if tab == "Wheels":
		for title in in_section:
			var diameters: Array = in_section[title].map(func(id): return PartCatalog.fine_size(id).y)
			var sorted := diameters.duplicate()
			sorted.sort()
			check(diameters == sorted, "%s are sorted by diameter" % title)


func _check_new_building_parts() -> void:
	var corner := KartDesign.placed_entry("p_brick_corner_2x2", Transform3D(Basis.IDENTITY, Vector3(100, 24, 120)))
	var twin := Garage.mirrored(corner, 200.0)
	check(not KartDesign.clash(corner.id, KartDesign.place_of(corner), "p_brick_1x1", Transform3D(Basis.IDENTITY, Vector3(120, 24, 140)))
		and not KartDesign.clash(twin.id, KartDesign.place_of(twin), "p_brick_1x1", Transform3D(Basis.IDENTITY, Vector3(260, 24, 140)))
		and KartDesign.clash(twin.id, KartDesign.place_of(twin), "p_brick_1x1", Transform3D(Basis.IDENTITY, Vector3(280, 24, 140))),
		"the corner brick leaves a stud clear and Mirror puts that gap on the other side")
	var corner_build := KartDesign.new()
	corner_build.parts.append(corner)
	check(BuildMath.cast(corner_build, Vector3(6.5, 12.0, 7.5), Vector3.DOWN).part == -1,
		"the garage lets you pick through the corner brick's gap")
	var small: Dictionary = PartCatalog.get_part("p_ballast_1x2")
	check(is_equal_approx(small.mass * 2.0, PartCatalog.get_part("ballast").mass), "the narrow ballast weighs half as much")
	var panel_mount := KartDesign.new()
	panel_mount.parts.append(KartDesign.placed_entry("p_side_stud_brick_1x2", Transform3D(Basis.IDENTITY, Vector3(160, 80, 120))))
	var face := Snap.spots_for(panel_mount, "p_tile_2x2").filter(func(spot): return spot.axis == Vector3.FORWARD)
	check(face.size() == 2 and face.all(func(spot):
		return Snap.way_on(panel_mount, "p_tile_2x2", spot, Basis(Vector3.RIGHT, -PI * 0.5)).get("fits", false)
	), "both side studs can hold a panel")
	for row in [["p_wheel_holder_narrow", "w_rally_small", 130.0], ["p_wheel_holder_offset", "w_mud_narrow", 150.0]]:
		var mount := KartDesign.new()
		mount.parts.append(KartDesign.placed_entry(row[0], Transform3D(Basis.IDENTITY, Vector3(160, 80, 120))))
		var pins := Snap.spots_for(mount, row[1]).filter(func(spot): return spot.step == 10)
		for pin in pins:
			var turn := Snap.facing_out(Basis.IDENTITY, pin.at.x, mount.middle())
			var way := Snap.way_on(mount, row[1], pin, turn)
			if way.get("fits", false):
				mount.parts.append(KartDesign.placed_entry(row[1], way.place))
		check(pins.size() == 2 and mount.parts.size() == 3 and is_equal_approx(mount.box_of(1).get_center().z * Grid.STUD_FINE, row[2])
			and is_equal_approx(mount.box_of(2).get_center().z * Grid.STUD_FINE, row[2]),
			"%s fits both %s wheels at the right axle position" % [PartCatalog.get_part(row[0]).name, PartCatalog.get_part(row[1]).name])


func _snap_bike_part(id: String, at: Vector3, origin: Vector3) -> void:
	garage.start_placing(id, Basis.IDENTITY, null, Vector3i(0, 4, 0))
	var snapped := garage.snap_to(spot_at(at))
	var on_mount := func() -> bool:
		return garage._ghost_place.origin.distance_to(origin) < Connectors.NEAR and garage._ghost_place.basis.is_equal_approx(Basis.IDENTITY)
	for attempt in Connectors.of(id).size():
		if not snapped or on_mount.call():
			break
		garage.ui.way_pressed.emit()
	var placed: bool = snapped and garage._ghost_ok and on_mount.call()
	check(placed, "%s snaps into place (%s)" % [id, garage._ghost_place.origin])
	if placed:
		garage.ui.place_pressed.emit()
	garage.cancel()


func _modular_bikes() -> void:
	var before := garage.design.to_dict()
	garage.ui._on_file_menu(5)
	await frames(1)
	check(garage.ui._new_dialog.visible and garage.ui._new_dialog.title == "Start a new bike?",
		"Bike starter opens the confirmation")
	garage.ui._new_dialog.get_ok_button().pressed.emit()
	check(garage.ui._category == GarageUI.BIKES and garage.saved_path == "" and garage.design.problems().is_empty(),
		"the Bike starter opens the Bikes tab with a rideable, unsaved bike %s" % [garage.design.problems()])
	_check_bike_clearance(garage.design)
	garage.show_view("side")
	var side := garage._camera
	garage._tap(side.unproject_position(Vector3(220, 105, 130) * Grid.FINE))
	check(garage._selected >= 0 and garage.design.parts[garage._selected].id == "b_tank", "clicking the tank selects it through the gap in the bars")
	garage._tap(side.unproject_position(Vector3(220, 46, 140) * Grid.FINE))
	var engine_selected: bool = garage._selected >= 0 and garage.design.parts[garage._selected].id == "engine_small"
	check(engine_selected, "clicking the exposed engine selects it through the open frame")
	if engine_selected:
		garage.delete_selected()
		check(garage.design.problems().has("It needs an engine."), "the starter gets its power from the removable engine")
		_snap_bike_part("p_jumper_2x2", Vector3(190, 36, 130), Vector3(180, 36, 120))
		_snap_bike_part("engine_micro", Vector3(200, 44, 140), Vector3(190, 44, 130))
		check(garage.design.problems().is_empty(), "the centred Micro engine powers the starter %s" % [garage.design.problems()])
		garage.undo()
		garage.undo()
		garage.undo()
	garage.undo()
	check(garage.design.to_dict() == before, "Undo restores the build from before the Bike starter")

	garage._new_kart()
	garage.start_placing("b_open_frame", Basis.IDENTITY, null, Vector3i(9, 4, 4))
	garage.place()
	garage.cancel()
	_check_shared_fork_mount()
	_snap_bike_part("b_open_fork_dirt", Vector3(190, 92, 90), Vector3(180, 32, 36))
	_snap_bike_part("b_open_swingarm_short", Vector3(200, 92, 190), Vector3(180, 32, 180))
	_snap_bike_part("w_moto_trail", Vector3(198, 40, 46), Vector3(191.2, 4, 10))
	_snap_bike_part("w_moto_trail", Vector3(198, 40, 220), Vector3(191.2, 4, 184))
	_snap_bike_part("electric_motor", Vector3(190, 40, 120), Vector3(180, 40, 110))
	_snap_bike_part("b_footpegs", Vector3(190, 40, 160), Vector3(160, 40, 150))
	_snap_bike_part("b_open_bars_riser", Vector3(190, 100, 90), Vector3(160, 100, 80))
	_snap_bike_part("b_open_tank", Vector3(190, 100, 110), Vector3(180, 100, 100))
	_snap_bike_part("b_open_saddle_low", Vector3(190, 100, 150), Vector3(180, 100, 140))
	_snap_bike_part("b_open_guard_front", Vector3(190, 92, 70), Vector3(180, 92, 18))
	_snap_bike_part("b_open_guard_rear", Vector3(190, 100, 210), Vector3(180, 100, 200))
	garage.set_mirror(true)
	_snap_bike_part("b_open_panel", Vector3(220, 96, 150), Vector3(220, 80, 140))
	garage.set_mirror(false)
	var panels := garage.design.parts.filter(func(entry): return entry.id == "b_open_panel")
	check(panels.size() == 2 and panels.all(func(entry): return KartDesign.joined(garage.design.parts[0], entry)),
		"Mirror attaches a side panel to each side of the frame")
	check(garage.design.parts.size() == 14 and garage.design.problems().is_empty(),
		"the electric trail bike built in the garage is ready to ride %s" % [garage.design.problems()])
	_check_bike_clearance(garage.design)
	var rebuilt := KartDesign.from_dict(garage.design.to_dict())
	check(rebuilt.problems().is_empty() and rebuilt.to_dict() == garage.design.to_dict(), "the custom bike survives a save and load")
	rebuilt.parts = rebuilt.parts.filter(func(entry): return entry.id not in ["b_open_saddle_low", "b_open_guard_rear"])
	rebuilt.parts.append(KartDesign.placed_entry("b_open_saddle_bench", Transform3D(Basis.IDENTITY, Vector3(180, 100, 140))))
	check(rebuilt.problems().is_empty(), "the bench saddle fits on the same frame %s" % [rebuilt.problems()])
	var mixed := KartDesign.load_file(Garage.BIKE_STARTER)
	mixed.parts = mixed.parts.filter(func(entry): return entry.id not in ["b_open_fork_road", "b_bars", "b_tank", "w_moto"])
	for part in [
		["b_fork_dirt_small", Vector3(173, 38.4, 70)],
		["w_scrambler", Vector3(192, 12, 50)],
		["w_scrambler", Vector3(192, 6, 210)],
	]:
		mixed.parts.append(KartDesign.placed_entry(part[0], Transform3D(Basis.IDENTITY, part[1])))
	check(mixed.problems().is_empty(), "the Scrambler fork with its own controls and wheels makes a rideable open bike %s" % [mixed.problems()])


func _check_shared_fork_mount() -> void:
	for id in PartCatalog.in_garage().filter(Snap.is_bike_fork):
		garage.start_placing(id, Basis.IDENTITY, null, Vector3i(0, 4, 0))
		var axle: Dictionary = Connectors.of(id).filter(func(connector): return connector.type == "axle")[0]
		var axle_middle: Vector3 = axle.at + axle.axis * (axle.length * 0.5)
		var centred := true
		for x in [190, 210]:
			var snapped := garage.snap_to(spot_at(Vector3(x, 92, 90)))
			var axle_here: Vector3 = garage._ghost_place * axle_middle
			centred = centred and snapped and garage._ghost_ok and absf(axle_here.x - 200.0) < Connectors.NEAR
		check(centred, "%s snaps on centred from either socket" % PartCatalog.get_part(id).name)
		garage.cancel()
	var stock := KartDesign.new()
	stock.parts.append(KartDesign.placed_entry("b_frame_superbike", Transform3D(Basis.IDENTITY, Vector3(180, 32, 90))))
	var sockets := Snap.open_spots(stock).filter(func(spot): return spot.type == "socket" and spot.at.y == 74)
	for id in ["b_open_fork_road", "b_open_fork_dirt"]:
		check(sockets.size() == 2 and sockets.all(func(spot):
			var way := Snap.way_on(stock, id, spot, Basis.IDENTITY)
			return way.get("fits", false) and is_equal_approx(way.place.origin.x, 180.0)
		), "%s also snaps onto the stock Superbike frame" % PartCatalog.get_part(id).name)


func _check_bike_clearance(design: KartDesign) -> void:
	var wheels := design.parts.filter(func(entry): return KartDesign.is_wheel(entry.id))
	if wheels.size() != 2:
		return
	var wheel: Dictionary = wheels[0]
	var frame: Dictionary = design.parts[0]
	var wheel_place := KartDesign.place_of(wheel)
	wheel_place.origin.y += Kart.SUSPENSION_TRAVEL / Grid.FINE
	var front := design.parts.filter(func(entry): return entry.id.begins_with("b_open_fork") or entry.id == "b_open_guard_front")
	check(front.all(func(entry): return not KartDesign.clash(wheel.id, wheel_place, entry.id, KartDesign.place_of(entry))),
		"the front tire clears the fork and any front mudguard at full suspension travel")
	var axle := KartDesign.fine_box(wheel.id, wheel_place).get_center()
	for angle in [-Kart.SHOWN_LOCK, Kart.SHOWN_LOCK]:
		var turn := Basis(Vector3.UP, angle)
		var steered := Transform3D(turn * wheel_place.basis, axle + turn * (wheel_place.origin - axle))
		check(not KartDesign.clash(wheel.id, steered, frame.id, KartDesign.place_of(frame)),
			"the compressed front tire clears the frame at full steering lock")


func _ride_trail_bike(kart: Kart) -> void:
	await frames(90)
	check(kart.wheels.size() == 2 and kart.wheels.all(func(w): return w.grounded), "the trail bike settles on both wheels")
	var controls := KartControls.new()
	kart.controls = controls
	controls.throttle = 0.6
	await frames(120)
	check(kart.forward_speed > 10.0, "the trail bike accelerates with its Electric motor (%.1f m/s)" % kart.forward_speed)
	var turning := kart.turning_parts()
	check(turning.size() == 2, "the trail fork and front mudguard turn with the wheel")
	if turning.size() == 2:
		var straight := turning[0].position
		controls.steer = 0.7
		await frames(45)
		var fork_travel := turning[0].position.distance_to(straight)
		var guard_turn := turning[1].basis.z.signed_angle_to(Vector3.BACK, Vector3.UP)
		check(fork_travel > 0.02 and absf(guard_turn - kart.shown_steer()) < 0.001 and absf(guard_turn) > 0.05,
			"the trail fork swings around the axle and the mudguard turns with the wheel (%.1f degrees)" % rad_to_deg(guard_turn))


func _snapping(parts: int) -> void:
	garage.show_view("top")
	garage.ui.part_chosen.emit("p_curve_2x2")
	check(not garage._spots.is_empty() and garage._dots.multimesh.instance_count == garage._spots.size(), "holding a part shows dots where it could join (%d)" % garage._spots.size())
	check(garage._spots.all(func(s): return s.type == "stud"), "and a curve only joins studs")
	# The free stud on the chassis at SPOT, tapped the way a finger would.
	var stud := spot_at((Vector3(SPOT) + Vector3(0.5, 0.0, 0.5)) * Grid.UNIT_FINE)
	check(not stud.is_empty(), "there's a dot on a free stud of the chassis")
	garage._aim_ghost(get_viewport().get_camera_3d().unproject_position(garage._dot_position(stud)))
	check(not garage._spot.is_empty() and garage._spot.at == stud.at, "tapping the dot snaps the curve onto it")
	check(garage._ghost_ok, "and it fits there")
	var on := func() -> bool: return (garage._ghost_place * garage._way.own.at).distance_to(stud.at) < 0.5
	var before: Transform3D = garage._ghost_place
	var own: int = garage._way.own.index
	garage.ui.way_pressed.emit()
	check(garage._way.own.index != own and on.call() and not garage._ghost_place.is_equal_approx(before), "Way on puts it on the same stud by another of its sockets")
	before = garage._ghost_place
	garage.ui.turn_pressed.emit()
	check(not garage._ghost_place.basis.is_equal_approx(before.basis) and on.call(), "Turn turns it about the stud")
	before = garage._ghost_place
	garage.ui.flip_pressed.emit()
	check(garage._ghost_place.is_equal_approx(before), "Flip leaves it, since it can't go on a stud upside down")
	check(garage.ui._slide.disabled, "and there's nothing to slide it along")
	garage.ui.place_pressed.emit()
	check(garage.design.parts.size() == parts + 1, "Place puts it on")
	garage.cancel()

	# A clip slides along a bar.
	var handle := Vector3i(12, 3, 11)
	garage.start_placing("p_plate_handle_1x2", Basis.IDENTITY, null, handle)
	check(garage._ghost_ok, "a plate with a handle fits on the chassis")
	garage.place()
	garage.cancel()
	garage.start_placing("p_plate_clip_1x1")
	var bars := garage._spots.filter(func(s): return s.type == "bar")
	check(not bars.is_empty(), "and a clip can go on its handle (%d dots)" % bars.size())
	if not bars.is_empty():
		check(garage.snap_to(bars[0]) and Snap.slides(garage._spot, garage._way), "it snaps onto the handle")
		check(not garage.ui._slide.disabled, "and can slide")
		var from: Vector3 = garage._ghost_place.origin
		garage.ui.slide_pressed.emit()
		var moved: Vector3 = garage._ghost_place.origin - from
		check(is_equal_approx(moved.length(), Snap.SLIDE) and absf(moved.normalized().dot(bars[0].axis)) > 0.99, "Slide moves it along the handle (%s)" % moved)
		for i in 20:
			garage.slide()
		check(KartDesign.joined({ "id": "p_plate_clip_1x1", "place": garage._ghost_place }, garage.design.parts[garage.design.parts.size() - 1]), "and past the end it goes back, still on the handle")
	garage.cancel()
	check(garage.design.parts.size() == parts + 2, "with the curve and the handle on")

	# Dragging a part that's picked out moves it.
	var curve := garage.design.parts.size() - 2
	garage.select(curve)
	await frames(1)
	var at := get_viewport().get_camera_3d().unproject_position(garage._part_nodes[curve].global_position)
	touch(at, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = at + Vector2(40, 0)
	drag.relative = Vector2(40, 0)
	garage._unhandled_input(drag)
	check(garage._mode == GarageUI.Mode.PLACING and not garage._moving.is_empty() and garage._holding == "p_curve_2x2", "dragging a picked out part picks it up to move it")
	touch(drag.position, false)
	garage.cancel()
	check(garage.design.parts.size() == parts + 2, "and Cancel puts it back")
	garage.ui.undo_pressed.emit()
	garage.ui.undo_pressed.emit()
	check(garage.design.parts.size() == parts, "undo takes them both off")


## The garage with a controller (see GaragePad).
func _controller(parts: int) -> void:
	var pad: GaragePad = garage.find_children("*", "GaragePad", false, false)[0]
	garage.select(-1)
	pad.on_kart = false
	pad._button(JOY_BUTTON_DPAD_DOWN)
	await frames(1)
	var focused := get_viewport().gui_get_focus_owner()
	check(focused is GarageUI.PartTile, "the d-pad picks out a part in the drawer (%s)" % focused)
	var tab := garage.ui._category
	pad._button(JOY_BUTTON_RIGHT_SHOULDER)
	await frames(2)
	check(garage.ui._category == (tab + 1) % GarageUI.CATEGORIES.size() and get_viewport().gui_get_focus_owner() is GarageUI.PartTile, "RB goes to the next tab, still picking out a part")
	pad._button(JOY_BUTTON_LEFT_SHOULDER)
	await frames(2)

	garage.ui.part_chosen.emit("p_curve_2x2")
	pad._button(JOY_BUTTON_DPAD_RIGHT)
	check(not garage._spot.is_empty(), "holding a part, the d-pad hops it onto a dot")
	var turned_from: Basis = garage._ghost_place.basis
	pad._button(JOY_BUTTON_X)
	check(not garage._ghost_place.basis.is_equal_approx(turned_from), "X turns it")
	var high := garage.ghost_at().y
	pad._trigger(true)
	check(garage.ghost_at().y == high + 1, "RT lifts it a plate")
	pad._trigger(false)
	pad._button(JOY_BUTTON_DPAD_RIGHT)
	var ok := garage._ghost_ok
	pad._button(JOY_BUTTON_A)
	check(not ok or garage.design.parts.size() == parts + 1, "A puts it down where it fits")
	pad._button(JOY_BUTTON_B)
	check(garage._mode == GarageUI.Mode.IDLE, "B puts the part in hand back")
	if garage.design.parts.size() > parts:
		garage.undo()

	pad._button(JOY_BUTTON_Y)
	check(pad.on_kart and garage._mode == GarageUI.Mode.SELECTED, "Y goes over to the kart and picks out a part")
	var first := garage._selected
	pad._button(JOY_BUTTON_DPAD_LEFT)
	pad._button(JOY_BUTTON_DPAD_UP)
	check(garage._selected != -1 and garage._selected != first, "the d-pad hops to another part (%d to %d)" % [first, garage._selected])
	pad._button(JOY_BUTTON_BACK)
	check(garage.design.parts.size() == parts - 1 and not pad.on_kart, "Back deletes it")
	pad._trigger(false)
	check(garage.design.parts.size() == parts, "and LT undoes that")

	pad._button(JOY_BUTTON_BACK)
	check(garage._mode == GarageUI.Mode.PAINTING and pad.paint_at != -1, "Back in the drawer starts painting, with a part picked out")
	var colour := garage.ui.paint_colour()
	var drawer: ColourDrawer = garage.ui._painting
	check(drawer.visible and not drawer.handle.visible, "and the colours drawer is out")
	drawer.set_open(false)
	check(not drawer.visible and drawer.handle.visible, "it puts away, leaving its handle")
	pad._button(JOY_BUTTON_RIGHT_SHOULDER)
	check(not garage.ui.paint_colour().is_equal_approx(colour), "RB picks the next colour")
	check(drawer.visible, "and brings the colours drawer back out")
	var target := pad.paint_at
	pad._button(JOY_BUTTON_A)
	check(garage.design.parts[target].get("color", Color.BLACK).is_equal_approx(garage.ui.paint_colour()), "and A paints the part")
	garage.undo()
	pad._button(JOY_BUTTON_B)
	check(garage._mode == GarageUI.Mode.IDLE, "B stops painting")
