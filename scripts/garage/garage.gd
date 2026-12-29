class_name Garage
extends Node3D

## Where you build your kart.
##
## Drag a part from the drawer onto the kart, or tap it and it shows up on the
## kart as a see-through preview, red where it doesn't fit. Dots show every
## spot on the kart it could join: studs, bars, axles, holes, hinges and ball
## joints. Drag it or tap a dot and it snaps on there. Turn turns it about the
## joint, Flip turns it over, Way on puts it on by another of its own
## connectors, and Slide moves it along a bar or axle. The arrows still move
## it a stud at a time (right is always right on the screen), and Up and Down
## a plate at a time. Place puts it down and leaves you holding another, so
## you can put down a row.
##
## Tap a part on the kart to move, turn, copy or delete it, or drag it to
## move it. With Mirror on, anything you put down, delete or paint happens on
## the other side too. Paint mode colours whatever part you tap.
##
## One finger turns the view and two fingers slide and zoom it. With a mouse
## the right button turns it, the middle button slides it and the wheel zooms.

const ORBIT_SPEED := 0.006
const DRAG_START := 14.0 # pixels a finger has to move before it counts as a drag
const GRAB_RADIUS := 90.0 # how close to the preview a drag has to start to move it
const SNAP_RADIUS := 60.0 # how close to a dot a finger has to be to snap to it
const SNAP_CM := 1.0 # and on a phone or tablet, how far to reach for a dot it fits on
const SNAP_TRIES := 8 # how many of the nearest dots to try it on
## The colours of the dots, by what joins there.
const DOT_COLOURS := {
	"stud": Color("#b39dff"), "socket": Color("#b39dff"), "side": Color("#b39dff"), "clip": Color("#f2cd37"), "bar": Color("#f2cd37"),
	"pin": Color("#36aebf"), "hole": Color("#36aebf"), "axle": Color("#36aebf"), "axle_hole": Color("#36aebf"), "hub": Color("#36aebf"),
	"hinge_a": Color("#da8540"), "hinge_b": Color("#da8540"), "ball": Color("#da8540"), "cup": Color("#da8540"),
}
## How far ahead of the kart the middle of the FRONT marker is, in metres.
const FRONT_GAP := 0.25
## How much further back than usual the camera goes to fit between the panels.
const MOST_BACK := 1.15
const MIN_DISTANCE := 2.0
const MAX_DISTANCE := 16.0
## The stat changes wait until the part's been still this long, or this long
## at most, so dragging one stays smooth. In seconds.
const CHANGE_STILL := 0.05
const CHANGE_WAIT := 0.25
const UNDO_LIMIT := 100
const BIKE_STARTER := "res://data/karts/bike_starter.json"
const VIEWS := {
	"front": [180.0, -14.0],
	"side": [90.0, -14.0],
	"top": [0.0, -88.0],
	"angle": [215.0, -32.0],
}

var initial_path := ""
var saved_path := ""
var back := Callable()
## The kart to start from instead of the garage kart, for making a new one.
var start: KartDesign
## When set, leaving or Done calls this with the kart instead of keeping it
## as the garage kart, and there's no test drive.
var made := Callable()

var design: KartDesign
var ui: GarageUI
## On a touch screen a part being dragged sits a little above your finger, so
## your finger isn't covering it.
var finger_lift := 90.0 if DisplayServer.is_touchscreen_available() else 0.0
var mirror := false
## Whether the wind is shown on the kart (see AirView).
var air := false
var _air: AirView
var _rig: CharacterRig

var _camera: Camera3D
var _yaw := deg_to_rad(215.0)
var _pitch := deg_to_rad(-32.0)
var _distance := 7.5
var _focus := Vector3.ZERO
## How far the camera's moved over and up to show the kart clear of the
## panels, as a share of _distance.
var _moved_over := Vector2.ZERO
var _front: Label3D
var _shade: MeshInstance3D

var _parts_root: Node3D
## A faint outline of the build area, shown while the kart's empty.
var _outline: MeshInstance3D
var _part_nodes: Array[Node3D] = []
var _selected := -1
var _mode := GarageUI.Mode.IDLE

# The part being placed, and where it is: its place takes its own space to
# the kart's, in the fine unit (see KartDesign).
var _holding := ""
var _holding_colour: Variant = null
var _holding_suspension := "medium"
var _ghost_place := Transform3D.IDENTITY
var _ghost: Node3D
var _twin_ghost: Node3D
var _ghost_turn := Basis.IDENTITY
var _twin_turn := Basis.IDENTITY
var _ghost_ok := false
## Why it doesn't fit where it is, for the note under its name.
var _ghost_why := ""
## How many plates the kart goes up when it's put down, to make room under a
## part that goes below the floor.
var _ghost_lift := 0
## The spot it's snapped onto and how (see Snap), or empty when it's just
## sitting on the grid.
var _spot := {}
var _way := {}
## The spots the part in hand could join, and the dots that show them.
var _spots := []
var _dots: MultiMeshInstance3D
var _dot_here: MeshInstance3D
## The spots the dots were last put on, so they're only moved for new ones.
var _dots_shown := []
## The last place a drag looked for and what it found, as [what, found], so
## it doesn't work it out again until the finger gets somewhere new. Empty
## once the kart changes.
var _last_aim := []
var _last_snap := []
## The best way on for each dot tried so far, by [spot's place, type, turn],
## and whether it fits and joins there. Empty once the kart changes.
var _tried_spots := {}
## Which cells the part in hand works in, turned the way it is (see
## BuildMath.nearest_cell). It starts again with _last_aim.
var _known_cells := {}
## What each part's model was made for (see _rebuild()).
var _node_keys: Array[String] = []
## The stats for the card to show on the next frame, or null.
var _card_stats: KartStats
## The stats of the kart as it is now.
var _stats: KartStats
## The part in hand and its spot that the stat changes were last worked out
## for, whether they're still to be worked out, and for how long the spot's
## been the same and they've been due, in seconds.
var _change_key := []
var _change_due := false
var _change_still := 0.0
var _change_waited := 0.0
## Whether the part in hand's spots are still to be found.
var _spots_due := false
## The kart's open spots, and the parts they were worked out for (see
## _open_spots()).
var _open := []
var _open_for: Array[Dictionary] = []
## A drag on the picked out part moves it.
var _grab_selected := false
## When a part on the kart is being moved, where it came from, so Cancel can
## put it back.
var _moving := {}
## The finger dragging a part out of the bank, -1 for the mouse, or NO_DRAG.
const NO_DRAG := -2
var _bank_finger := NO_DRAG

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []

var _fingers := {} # index -> position
var _press_at := Vector2.ZERO
var _dragging := false
var _moving_ghost := false
var _several_fingers := false
var _pinch_start := 0.0
var _pinch_distance_start := 0.0


func _init(from := "", leave := Callable()) -> void:
	initial_path = from
	saved_path = from
	back = leave


func _ready() -> void:
	if start != null:
		design = start.duplicate_design()
	else:
		design = KartDesign.load_file(initial_path) if initial_path != "" else Game.design.duplicate_design()
	SkyAndSun.add_to(self, 30.0, Color("#2b3440"))
	# Looking down on the kart catches a lot more light than the track camera
	# does, so the garage is lit a little more softly.
	for child in get_children():
		if child is DirectionalLight3D:
			child.light_energy = 0.8
		elif child is WorldEnvironment:
			# Plain white fill light, since the blue sky tints the parts
			# blue.
			child.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			child.environment.ambient_light_color = Color("#e8e8e8")
			child.environment.ambient_light_energy = 0.45
			child.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_add_front_label()
	_add_worktop()
	_parts_root = Node3D.new()
	add_child(_parts_root)
	_air = AirView.new()
	add_child(_air)
	_make_dots()

	_camera = Camera3D.new()
	_camera.fov = 50.0
	add_child(_camera)
	_camera.make_current()

	var layer := CanvasLayer.new()
	add_child(layer)
	ui = GarageUI.new()
	layer.add_child(ui)
	ui.part_chosen.connect(func(id: String) -> void: start_placing(id))
	ui.part_dragged.connect(_start_bank_drag)
	ui.nudged.connect(nudge)
	ui.raise_pressed.connect(func() -> void: lift(1))
	ui.lower_pressed.connect(func() -> void: lift(-1))
	ui.turn_pressed.connect(turn)
	ui.flip_pressed.connect(flip)
	ui.way_pressed.connect(way_on)
	ui.slide_pressed.connect(slide)
	ui.place_pressed.connect(place)
	ui.cancel_pressed.connect(cancel)
	ui.move_pressed.connect(move_selected)
	ui.copy_pressed.connect(copy_selected)
	ui.delete_pressed.connect(delete_selected)
	ui.suspension_chosen.connect(set_suspension)
	ui.deselect_pressed.connect(func() -> void: select(-1))
	ui.undo_pressed.connect(undo)
	ui.redo_pressed.connect(redo)
	ui.mirror_toggled.connect(set_mirror)
	ui.paint_toggled.connect(set_painting)
	ui.air_toggled.connect(set_air)
	ui.view_pressed.connect(show_view)
	ui.new_pressed.connect(_new_kart)
	ui.bike_starter_pressed.connect(_start_bike)
	ui.share_pressed.connect(_share)
	ui.import_pressed.connect(_open_import)
	ui.save_pressed.connect(_save)
	ui.load_chosen.connect(_load)
	ui.drive_pressed.connect(_drive)
	ui.race_pressed.connect(_race)
	ui.menu_pressed.connect(_to_menu)
	ui.name_changed.connect(func(text: String) -> void: design.name = text)
	if made.is_valid():
		ui.for_new_kart()

	# A controller works the garage its own way (see GaragePad).
	var pad := GaragePad.new()
	pad.garage = self
	add_child(pad)

	var pictures := Game.part_pictures()
	pictures.ready_for.connect(_on_picture)
	ui.tab_shown.connect(pictures.hurry)
	pictures.hurry(ui.shown)

	_rebuild()
	show_view("angle")


func _on_picture(id: String, picture: Texture2D) -> void:
	ui.show_picture(id, picture)
	if id == _holding:
		ui.set_held_picture(picture)


# Changing the kart.

func _snapshot(identity := false) -> Dictionary:
	var step := design.to_dict()
	if back.is_valid() and identity:
		step["creation_path"] = saved_path
	return step


func _restore(step: Dictionary) -> void:
	design = KartDesign.from_dict(step)
	if back.is_valid() and step.has("creation_path"):
		saved_path = str(step.get("creation_path", ""))
		Game.creation_path = saved_path


func _remember(identity := false) -> void:
	_undo.append(_snapshot(identity))
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()


func undo() -> void:
	if _undo.is_empty():
		return
	_stop_placing()
	var step: Dictionary = _undo.pop_back()
	_redo.append(_snapshot(step.has("creation_path")))
	_restore(step)
	_selected = -1
	_rebuild()


func redo() -> void:
	if _redo.is_empty():
		return
	_stop_placing()
	var step: Dictionary = _redo.pop_back()
	_undo.append(_snapshot(step.has("creation_path")))
	_restore(step)
	_selected = -1
	_rebuild()


## Starts placing a part, turned by `turn`. It shows up where you're looking
## unless `at` says where, as a Transform3D place or a Vector3i spot on the
## grid.
func start_placing(id: String, turn := Basis.IDENTITY, colour: Variant = null, at: Variant = null, spots_later := false, suspension := "medium") -> void:
	if _mode == GarageUI.Mode.PLACING and not _moving.is_empty():
		cancel()
	_holding = id
	_holding_colour = colour
	_holding_suspension = suspension
	_spot = {}
	_way = {}
	ui.set_held_picture(PartThumbnails.picture(id))
	_set_mode(GarageUI.Mode.PLACING)
	_find_spots(spots_later)
	if KartDesign.is_wheel(id):
		turn = Basis.IDENTITY
	if at is Transform3D:
		_ghost_place = at
	elif at is Vector3i:
		_ghost_place = KartDesign.box_place(id, turn, at)
	else:
		_ghost_place = KartDesign.box_place(id, turn, Vector3i.ZERO)
		_aim_ghost(_view_middle())
	_show_ghost()


func _stop_placing() -> void:
	_holding = ""
	_holding_suspension = "medium"
	_spots_due = false
	_moving = {}
	_spot = {}
	_way = {}
	_spots = []
	_bank_finger = NO_DRAG
	for ghost in [_ghost, _twin_ghost]:
		if ghost != null:
			ghost.queue_free()
	_ghost = null
	_twin_ghost = null
	_note_change()
	_show_dots()
	if _mode == GarageUI.Mode.PLACING:
		_set_mode(GarageUI.Mode.IDLE)


## Where the part in hand is on the stud grid: the front left bottom corner of
## its box.
func ghost_at() -> Vector3i:
	var low := KartDesign.fine_box(_holding, _ghost_place).position / Grid.UNIT_FINE
	return Vector3i(roundi(low.x), roundi(low.y), roundi(low.z))


## Moves the part being placed one stud across the screen. `direction` is in
## screen terms: (1, 0) is right and (0, -1) is up, which is away from you.
func nudge(direction: Vector2i) -> void:
	if _holding == "":
		return
	_shift(Vector3(_screen_to_grid(direction)) * Grid.UNIT_FINE)


## Moves the part being placed up or down a plate.
func lift(plates: int) -> void:
	if _holding == "":
		return
	_shift(Vector3(0.0, plates * Grid.PLATE_FINE, 0.0))


## Moves the part in hand off whatever spot it was snapped to. One that's
## under the floor, with room for the kart to go up, can stay as far under.
func _shift(by: Vector3) -> void:
	var below := mini(KartDesign.lift_for(_holding, _ghost_place), design.headroom())
	_ghost_place.origin += by
	_ghost_place = _clamped(_holding, _ghost_place, below)
	_spot = {}
	_way = {}
	_show_ghost()


## Turns the part in hand a quarter turn about the joint it's on, or about
## its middle when it isn't snapped on anywhere. A part on the kart that's
## picked out turns about its middle.
func turn() -> void:
	if _holding != "":
		if KartDesign.is_wheel(_holding):
			return
		if not _spot.is_empty():
			var way := Snap.turned(design, _holding, _spot, _way)
			if not way.is_empty():
				_take_way(way)
				return
		_ghost_place = _turned_in_place(_holding, _ghost_place, Grid.yaw(1))
		_spot = {}
		_way = {}
		_show_ghost()
	elif _selected != -1:
		var p: Dictionary = design.parts[_selected]
		if KartDesign.is_wheel(p.id):
			return
		var place := _turned_in_place(p.id, KartDesign.place_of(p), Grid.yaw(1))
		if design.fits_place(p.id, place, _selected):
			_remember()
			design.parts[_selected] = KartDesign.placed_entry(p.id, place, p.get("color"))
			_rebuild()
		else:
			ui.toast("There's no room to turn it there.")


## Turns the part in hand over.
func flip() -> void:
	if _holding == "":
		return
	if not _spot.is_empty():
		var way := Snap.flipped(design, _holding, _spot, _way)
		if way.is_empty():
			ui.toast("It only goes on one way up there.")
		else:
			_take_way(way)
		return
	_ghost_place = _turned_in_place(_holding, _ghost_place, Basis(Vector3.RIGHT, PI))
	_show_ghost()


## Puts the part in hand on the same spot by the next of its own connectors.
func way_on() -> void:
	if _holding == "" or _spot.is_empty():
		return
	var way := Snap.next_way(design, _holding, _spot, _way)
	if way.is_empty():
		ui.toast("It only goes on there one way.")
	else:
		_take_way(way)


## Slides the part in hand along the bar, axle or hinge it's on.
func slide() -> void:
	if _holding == "" or _spot.is_empty() or not Snap.slides(_spot, _way):
		return
	var way := Snap.slid(design, _holding, _spot, _way)
	_spot = way.spot
	_take_way(way)


func _take_way(way: Dictionary) -> void:
	_way = way
	_ghost_place = way.place
	_show_ghost()


## A part turned by `turn` about the middle of its box, kept on the grid.
func _turned_in_place(id: String, place: Transform3D, turn: Basis) -> Transform3D:
	var centre := KartDesign.fine_box(id, place).get_center() / Grid.UNIT_FINE
	var basis := Snap.exact(turn * place.basis)
	var size := Vector3(KartDesign.grid_size(id, basis))
	var at := Vector3i(roundi(centre.x - size.x * 0.5), roundi(centre.y - size.y * 0.5), roundi(centre.z - size.z * 0.5))
	return _clamped(id, KartDesign.box_place(id, basis, at))


## What an engine adds by where it ranks, strongest first (see KartStats).
const ENGINE_NOTES: Array[String] = ["", "Adds half its push", "Adds a quarter of its push", "Adds an eighth of its push", "Adds a sixteenth of its push"]
const ENGINE_FIRST := "Now your strongest, the others add less"
const ENGINE_LAST := "Adds very little"


## The note for the engines just put on, as the last `added` parts, or "".
func _engine_note(added: int) -> String:
	var defs: Array = []
	for entry in design.parts:
		var def := PartCatalog.get_part(entry.id)
		if KartStats.is_engine(def):
			defs.append(def)
	var new_engines := 0
	for entry in design.parts.slice(design.parts.size() - added):
		if KartStats.is_engine(PartCatalog.get_part(entry.id)):
			new_engines += 1
	if new_engines == 0 or defs.size() == new_engines:
		return ""
	# The first of the new ones, which is the one the note is about.
	var rank := KartStats.engine_rank(defs, defs.size() - new_engines)
	if rank == 0:
		return ENGINE_FIRST
	if rank >= ENGINE_NOTES.size():
		return ENGINE_LAST
	return ENGINE_NOTES[rank]


func _engine_count() -> int:
	var count := 0
	for entry in design.parts:
		if KartStats.is_engine(PartCatalog.get_part(entry.id)):
			count += 1
	return count


## Puts the part being placed down, and its mirror image too with Mirror on.
func place() -> void:
	if _holding == "":
		return
	if not _ghost_ok:
		Sounds.play("fx/nope")
		return
	Sounds.play("fx/snap", 0.0, randf_range(0.95, 1.05))
	# A move took its undo step when it started.
	if _moving.is_empty():
		_remember()
	var added := _put_down(design)
	var placed := design.parts.size() - added
	if _ghost_lift > 0:
		_ghost_place.origin.y += _ghost_lift * Grid.PLATE_FINE
		_ghost_lift = 0
	if not _moving.is_empty():
		# A part that was being moved is done, so pick it out where it landed.
		_moving = {}
		_stop_placing()
		_selected = placed
		_set_mode(GarageUI.Mode.SELECTED)
		_rebuild()
		return
	_rebuild()
	var note := _engine_note(added)
	if note != "":
		ui.toast(note)
	# Keep holding the same part, so you can put down a row of them.
	_find_spots()
	_show_ghost()


## Puts the part in hand onto a kart where its ghost is, and its mirror image
## with Mirror on, lifting the kart for one under the floor. Returns how many
## parts went on.
func _put_down(onto: KartDesign) -> int:
	var place := _ghost_place
	if _ghost_lift > 0:
		onto.raise(_ghost_lift)
		place.origin.y += _ghost_lift * Grid.PLATE_FINE
	var entry := KartDesign.placed_entry(_holding, place, _holding_colour)
	KartDesign.set_suspension(entry, _holding_suspension)
	# Across the middle from before the part goes on, the same as its ghost.
	var middle := onto.middle()
	onto.parts.append(entry)
	if mirror and _moving.is_empty():
		var twin := mirrored(entry, middle)
		var twin_place := KartDesign.place_of(twin)
		if not twin_place.is_equal_approx(place) and onto.fits_place(twin.id, twin_place):
			onto.parts.append(twin)
			return 2
	return 1


## Has the stat changes worked out in a moment when the part in hand or its
## spot is a new one. They go right away where it can't go.
func _note_change() -> void:
	if _holding == "" or not _ghost_ok:
		_change_key = []
		_change_due = false
		ui.show_changes({})
		return
	var key := [_holding, _ghost_place, _ghost_lift, mirror, not _moving.is_empty()]
	if key != _change_key:
		_change_key = key
		_change_still = 0.0
		if not _change_due:
			_change_waited = 0.0
		_change_due = true


## Shows what putting the part in hand down would change, against the kart
## before it was picked up for one that's being moved.
func _show_change() -> void:
	_change_due = false
	var after := KartDesign.new()
	after.parts = design.parts.duplicate()
	_put_down(after)
	var before: KartStats = _moving.get("stats", _stats)
	ui.show_changes(StatLines.changes(before, KartStats.compute(after, {}, null, Game.character.mass())))


## Stops placing. A part that was being moved goes back where it was.
func cancel() -> void:
	if not _moving.is_empty():
		# Nothing changed after all, so drop the undo step the move took.
		_undo.pop_back()
		design.parts.insert(_moving.index, _moving.entry)
		var back: int = _moving.index
		_moving = {}
		_stop_placing()
		_selected = back
		_set_mode(GarageUI.Mode.SELECTED)
		_rebuild()
		return
	_stop_placing()


func move_selected() -> void:
	if _selected == -1:
		return
	var p: Dictionary = design.parts[_selected]
	# The card keeps the kart as it was while the part's in hand.
	if _card_stats != null:
		ui.show_stats(_card_stats, design.problems())
	var before := _stats
	_remember()
	var index := _selected
	design.parts.remove_at(index)
	Sounds.play("fx/unsnap")
	_selected = -1
	_rebuild()
	_card_stats = null
	start_placing(p.id, KartDesign.place_of(p).basis, p.get("color"), KartDesign.place_of(p), true, KartDesign.suspension_of(p))
	_moving = { "index": index, "entry": p, "stats": before }
	_show_ghost()


## Picks up a copy of the picked out part, turned and painted the same, beside
## it if there's room.
func copy_selected() -> void:
	if _selected == -1:
		return
	var p: Dictionary = design.parts[_selected]
	var from := KartDesign.place_of(p)
	var size := KartDesign.fine_box(p.id, from).size
	var spot := from
	for offset in [Vector3(size.x, 0, 0), Vector3(-size.x, 0, 0), Vector3(0, 0, size.z), Vector3(0, 0, -size.z), Vector3(0, size.y, 0)]:
		var place := Transform3D(from.basis, from.origin + offset)
		if design.fits_place(p.id, place):
			spot = place
			break
	start_placing(p.id, from.basis, p.get("color"), spot, false, KartDesign.suspension_of(p))


## Tunes the installed wheel and its existing twin with Mirror on.
func set_suspension(preset: String) -> void:
	if _mode != GarageUI.Mode.SELECTED or _selected < 0 or not ["soft", "medium", "hard"].has(preset):
		return
	var entry := design.parts[_selected]
	if not KartDesign.is_wheel(entry.id):
		return
	var indices := [_selected]
	if mirror:
		var twin := find_part(mirrored(entry, design.middle()))
		if twin >= 0 and twin != _selected:
			indices.append(twin)
	if indices.all(func(i): return KartDesign.suspension_of(design.parts[i]) == preset):
		_refresh_ui()
		return
	_remember()
	for i in indices:
		KartDesign.set_suspension(design.parts[i], preset)
	_refresh_ui()


func next_suspension(by: int) -> void:
	if _mode != GarageUI.Mode.SELECTED or _selected < 0 or not KartDesign.is_wheel(design.parts[_selected].id):
		return
	var presets := ["soft", "medium", "hard"]
	set_suspension(presets[posmod(presets.find(KartDesign.suspension_of(design.parts[_selected])) + by, presets.size())])


func delete_selected() -> void:
	if _selected == -1:
		return
	_remember()
	var gone: Dictionary = design.parts[_selected]
	# Find the twin before either goes, as the middle can move after.
	var twin := find_part(mirrored(gone, design.middle())) if mirror else -1
	if twin == _selected:
		twin = -1
	design.parts.remove_at(maxi(_selected, twin))
	if twin != -1:
		design.parts.remove_at(mini(_selected, twin))
	Sounds.play("fx/unsnap")
	_selected = -1
	_set_mode(GarageUI.Mode.IDLE)
	_rebuild()


## Paints a part, and its twin with Mirror on.
func paint(index: int, colour: Color) -> void:
	if index < 0 or index >= design.parts.size():
		return
	_remember()
	var twin := find_part(mirrored(design.parts[index], design.middle())) if mirror else -1
	design.parts[index]["color"] = colour
	if twin != -1 and twin != index:
		design.parts[twin]["color"] = colour
	_rebuild()


func set_mirror(on: bool) -> void:
	mirror = on
	ui.set_mirror(on)
	_show_ghost()


func set_air(on: bool) -> void:
	air = on
	ui.set_air(on)
	_show_air()


func _show_air() -> void:
	_air.visible = air
	if not air:
		_air.clear()
		return
	var shapes: Array[Node3D] = []
	shapes.append_array(_part_nodes)
	if _rig != null:
		shapes.append(_rig)
	_air.show_for(_stats, shapes)


func set_painting(on: bool) -> void:
	_stop_placing()
	select(-1)
	_set_mode(GarageUI.Mode.PAINTING if on else GarageUI.Mode.IDLE)


## Where a part would be as the mirror image of this one, across `middle`,
## the middle of the kart from side to side (KartDesign.middle).
static func mirrored(entry: Dictionary, middle: float) -> Dictionary:
	# A left handed part's twin is the right handed one.
	var id: String = PartCatalog.get_part(entry.id).get("mirror", entry.id)
	var twin := KartDesign.placed_entry(id, Snap.mirror_place(entry.id, KartDesign.place_of(entry), middle), entry.get("color"))
	KartDesign.set_suspension(twin, KartDesign.suspension_of(entry))
	return twin


## The index of the part that's exactly this one, or -1.
func find_part(entry: Dictionary) -> int:
	var place := KartDesign.place_of(entry)
	for i in design.parts.size():
		var p: Dictionary = design.parts[i]
		if p.id == entry.id and KartDesign.place_of(p).is_equal_approx(place):
			return i
	return -1


func select(index: int) -> void:
	if _selected != -1 and _selected < _part_nodes.size():
		PartVisuals.set_highlight(_part_nodes[_selected], false)
	_selected = index
	if _selected != -1:
		PartVisuals.set_highlight(_part_nodes[_selected], true)
		_set_mode(GarageUI.Mode.SELECTED)
	elif _mode == GarageUI.Mode.SELECTED:
		_set_mode(GarageUI.Mode.IDLE)
	else:
		_refresh_ui()


## A new kart starts empty, with nothing in hand.
func _new_kart() -> void:
	_remember(true)
	_stop_placing()
	design = KartDesign.new()
	saved_path = ""
	Game.creation_path = ""
	design.name = "New kart"
	_selected = -1
	_rebuild()
	show_view("fit")


func _start_bike() -> void:
	_load(BIKE_STARTER)
	ui._show_category(GarageUI.BIKES)


func _share() -> void:
	if not _moving.is_empty():
		cancel()
	if design.parts.is_empty():
		return
	ShareWindow.open(Sharing.envelope_for(Sharing.KART, design.to_dict()), ui)


func _open_import() -> void:
	var window := AddWindow.open(ui, "Add a kart", Sharing.KART)
	window.added.connect(func(kind: String, path: String) -> void:
		if kind == Sharing.KART:
			_load(path)
			if not made.is_valid():
				Game.keep_design(design))


func _save() -> void:
	if not _moving.is_empty():
		cancel()
	if design.name.strip_edges() == "":
		design.name = "My kart"
	var path := ""
	if back.is_valid():
		var result := CreationLibrary.save(Sharing.KART, saved_path if saved_path != "" else Sharing.path_for(Sharing.KART, design.name), design.to_dict(), saved_path != "")
		if result.has("why"):
			ui.toast(result.why)
			return
		path = result.path
		saved_path = path
		Game.creation_path = path
	else:
		path = design.save()
	ui.toast("Saved %s" % design.name if path != "" else "I couldn't save it.")


func _load(path: String) -> void:
	_remember(true)
	_stop_placing()
	design = KartDesign.load_file(path)
	saved_path = path if path.begins_with(KartDesign.SAVE_DIR + "/") else ""
	if back.is_valid():
		Game.creation_path = saved_path
	_selected = -1
	_rebuild()
	show_view("fit")


func _drive() -> void:
	if not _moving.is_empty():
		cancel()
	if not design.problems().is_empty():
		return
	Game.keep_design(design)
	Game.show_drive()


func _race() -> void:
	if not _moving.is_empty():
		cancel()
	if made.is_valid():
		made.call(design)
		return
	if not design.problems().is_empty():
		return
	Game.keep_design(design)
	Game.show_single_player()


func _to_menu() -> void:
	if not _moving.is_empty():
		cancel()
	if made.is_valid():
		made.call(design)
		return
	Game.keep_design(design)
	if back.is_valid():
		back.call()
	else:
		Game.show_editors()


## The garage has its own way of using a controller and the keys.
func own_controls() -> bool:
	return true


## Back stops whatever you're doing first, then goes to the editors.
func go_back() -> void:
	if _mode == GarageUI.Mode.PLACING:
		cancel()
	elif _mode != GarageUI.Mode.IDLE:
		set_painting(false)
	else:
		_to_menu()


# Showing the kart.

func _set_mode(mode: GarageUI.Mode) -> void:
	_mode = mode
	_refresh_ui()


func _rebuild() -> void:
	# Parts that haven't changed keep their models, since making them all
	# again is most of the time a change takes.
	var old := {}
	for i in _part_nodes.size():
		if i < _node_keys.size():
			var key: String = _node_keys[i]
			if not old.has(key):
				old[key] = []
			old[key].append(_part_nodes[i])
	for child in _parts_root.get_children():
		if child is CharacterRig:
			child.queue_free()
	_rig = null
	_part_nodes.clear()
	_node_keys.clear()
	_last_aim = []
	_last_snap = []
	_tried_spots = {}
	var stats := KartStats.compute(design, {}, null, Game.character.mass())
	for i in design.parts.size():
		var p: Dictionary = design.parts[i]
		var key := str(p)
		var node: Node3D
		if old.has(key) and not old[key].is_empty():
			node = old[key].pop_back()
			PartVisuals.set_highlight(node, false)
		else:
			var place := KartDesign.place_of(p)
			node = _part_node(p.id, place.basis, p.get("color"))
			node.position = _world_centre(p.id, place)
			_parts_root.add_child(node)
		_part_nodes.append(node)
		_node_keys.append(key)
	for left in old.values():
		for node in left:
			node.queue_free()
	if stats.has_seat:
		# The stats put the kart's origin under the middle of it, so put that
		# back onto the grid to find the seat.
		var rig := CharacterRig.new(Game.character, true)
		_rig = rig
		rig.recline = stats.recline
		rig.astride = stats.astride
		rig.feet_forward = stats.feet_forward
		rig.lively = true
		rig.position = stats.seat_top + Grid.to_metres(stats.origin_cell)
		_parts_root.add_child(rig)
		# Hands on the steering wheel if there is one.
		for i in design.parts.size():
			if _part_nodes[i] is SteeringVisual:
				var wheel: SteeringVisual = _part_nodes[i]
				var grips := wheel.grips(0.0)
				var to_rig := rig.transform.affine_inverse() * wheel.transform
				rig.grip(to_rig * grips[0], to_rig * grips[1], to_rig.basis * grips[2], to_rig.basis * grips[3])
				break
	if _selected >= _part_nodes.size():
		_selected = -1
	if _selected != -1:
		PartVisuals.set_highlight(_part_nodes[_selected], true)
	elif _mode == GarageUI.Mode.SELECTED:
		_mode = GarageUI.Mode.IDLE
	_outline.visible = design.parts.is_empty()
	_place_front_label()
	ui.set_kart_name(design.name)
	ui._file_menu.set_item_disabled(4, design.parts.is_empty())
	# Checking for problems takes a while, so the card catches up on the
	# next frame instead of holding this one up.
	_card_stats = stats
	_stats = stats
	if air:
		_show_air()
	_refresh_ui()


func _refresh_ui() -> void:
	var what := ""
	var moves := { "turn": true }
	if _mode == GarageUI.Mode.PLACING:
		what = PartCatalog.get_part(_holding).get("name", _holding)
		moves = {
			"turn": not KartDesign.is_wheel(_holding),
			"flip": true,
			"way": not _spot.is_empty(),
			"slide": not _spot.is_empty() and Snap.slides(_spot, _way),
		}
	elif _mode == GarageUI.Mode.SELECTED and _selected != -1:
		var id: String = design.parts[_selected].id
		what = PartCatalog.get_part(id).get("name", id)
		moves = { "turn": not KartDesign.is_wheel(id) }
		if KartDesign.is_wheel(id):
			moves["suspension"] = KartDesign.suspension_of(design.parts[_selected])
	ui.set_mode(_mode, what, moves)
	ui.set_can_place(_ghost_ok, _ghost_why)
	ui.set_history(not _undo.is_empty(), not _redo.is_empty())


func _part_node(id: String, basis: Basis, colour: Variant = null) -> Node3D:
	var def := PartCatalog.get_part(id)
	if colour != null:
		def = def.duplicate()
		def["color"] = colour
	var extent := (Transform3D(basis, Vector3.ZERO) * AABB(Vector3.ZERO, PartCatalog.fine_size(id))).size * Grid.FINE
	return PartVisuals.make_turned(def, extent, basis)


func _world_centre(id: String, place: Transform3D) -> Vector3:
	return place * (PartCatalog.fine_size(id) * 0.5) * Grid.FINE


## Remakes the part in hand and its twin when they've been turned.
func _make_ghosts() -> void:
	var twin_id: String = PartCatalog.get_part(_holding).get("mirror", _holding)
	var twin_turn := Snap.mirror_place(_holding, _ghost_place, design.middle()).basis
	if _ghost == null or not _ghost_turn.is_equal_approx(_ghost_place.basis):
		if _ghost != null:
			_ghost.queue_free()
		_ghost = _part_node(_holding, _ghost_place.basis, _holding_colour)
		_ghost_turn = _ghost_place.basis
		add_child(_ghost)
	if _twin_ghost == null or not _twin_turn.is_equal_approx(twin_turn):
		if _twin_ghost != null:
			_twin_ghost.queue_free()
		_twin_ghost = _part_node(twin_id, twin_turn, _holding_colour)
		_twin_turn = twin_turn
		add_child(_twin_ghost)


## Points the part being placed at whatever is under this screen position. It
## snaps onto the nearest dot there, or failing that sits on the grid where
## the finger is, the way bricks always have.
func _aim_ghost(screen_pos: Vector2) -> void:
	if _holding == "":
		return
	var hit := _cast(screen_pos)
	if snap_to(_spot_under(screen_pos, hit)):
		return
	if not hit.is_hit():
		return
	var basis := _ghost_place.basis
	var at := BuildMath.placement(hit, KartDesign.grid_size(_holding, basis))
	# A finger moves a pixel at a time, so only look again on a new cell.
	var aim := [_holding, at, basis]
	if _last_aim.is_empty() or _last_aim[0] != aim:
		if _last_aim.is_empty() or _last_aim[0][0] != _holding or _last_aim[0][2] != basis:
			_known_cells = {}
		_last_aim = [aim, BuildMath.nearest_cell(design, _holding, at, basis, _known_cells, true)]
	var place := _clamped(_holding, KartDesign.box_place(_holding, basis, _last_aim[1]))
	if place == _ghost_place and _spot.is_empty() and _way.is_empty():
		return
	_ghost_place = place
	_spot = {}
	_way = {}
	_show_ghost()


## Snaps the part in hand onto a spot, the best way it fits there. Returns
## whether it went on.
func snap_to(spot: Dictionary) -> bool:
	if spot.is_empty() or _holding == "":
		return false
	var keep := _ghost_place.basis
	if KartDesign.is_wheel(_holding):
		keep = Snap.facing_out(keep, spot.at.x, design.middle())
	var aim := [_holding, spot, keep]
	if _last_snap.is_empty() or _last_snap[0] != aim:
		_last_snap = [aim, Snap.way_on(design, _holding, spot, keep)]
	var way: Dictionary = _last_snap[1]
	if way.is_empty():
		return false
	# A wheel can end up on another spot along the same axle (see Snap.way_on).
	var on: Dictionary = way.get("spot", spot)
	if on == _spot and way == _way and way.place == _ghost_place:
		return true
	_spot = on
	_take_way(way)
	return true


## The nearest dot to this screen position the part fits on, within about a
## centimetre on a phone, or failing that the nearest dot close enough. Dots
## hidden behind the kart don't count.
func _spot_under(screen_pos: Vector2, hit: BuildMath.Hit) -> Dictionary:
	var eye := _camera.global_position
	var depth := INF
	if hit.is_hit() and hit.part != -1:
		depth = (Grid.to_metres(hit.point) - eye).length() + Grid.STUD
	var reach := maxf(SNAP_RADIUS, SNAP_CM * TouchControls.units_per_cm_in(get_tree().root))
	var close := []
	var nearest := INF
	for spot in _spots:
		var at: Vector3 = _dot_position(spot)
		var away := (at - eye).length()
		if _camera.is_position_behind(at) or away > depth:
			continue
		var distance := _camera.unproject_position(at).distance_to(screen_pos)
		if distance < reach:
			close.append([distance, spot, away])
			nearest = minf(nearest, away)
	# With no part under the finger, dots on the far side of the kart lose to
	# ones on this side.
	if depth == INF:
		close = close.filter(func(c: Array) -> bool: return c[2] <= nearest + Grid.STUD)
	close.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in mini(close.size(), SNAP_TRIES):
		if _goes_on(close[k][1]):
			return close[k][1]
	if not close.is_empty() and close[0][0] < SNAP_RADIUS:
		return close[0][1]
	return {}


## Whether the part in hand fits on this spot and joins there, the way it's
## turned now.
func _goes_on(spot: Dictionary) -> bool:
	var key := [spot.at, spot.axis, spot.type, _ghost_place.basis]
	if not _tried_spots.has(key):
		var way := Snap.way_on(design, _holding, spot, _ghost_place.basis)
		_tried_spots[key] = not way.is_empty() and way.fits and design.attaches_place(_holding, way.place)
	return _tried_spots[key]


func _show_ghost() -> void:
	if _holding == "":
		_refresh_ui()
		return
	_make_ghosts()
	# It can go anywhere it fits. Parts not joined on are one of the things
	# to fix before the kart can race. One under the floor lifts the kart
	# when it goes down.
	_ghost_lift = KartDesign.lift_for(_holding, _ghost_place)
	_ghost_why = ""
	if _ghost_lift > design.headroom():
		_ghost_why = "Too low, and the kart can't go higher"
	elif not KartDesign.in_area(_holding, _ghost_place, _ghost_lift):
		_ghost_why = "Sticks out past the edge"
	elif not design.fits_place(_holding, _ghost_place, -1, _ghost_lift):
		_ghost_why = "Inside another part"
	_ghost_ok = _ghost_why == ""
	_ghost.position = _world_centre(_holding, _ghost_place)
	_ghost.visible = true
	PartVisuals.set_ghost(_ghost, _ghost_ok)
	var twin := mirrored({ "id": _holding, "place": _ghost_place }, design.middle())
	var twin_place := KartDesign.place_of(twin)
	_twin_ghost.visible = mirror and _moving.is_empty() and not twin_place.is_equal_approx(_ghost_place)
	if _twin_ghost.visible:
		_twin_ghost.position = _world_centre(twin.id, twin_place)
		PartVisuals.set_ghost(_twin_ghost, design.fits_lifted(twin.id, twin_place))
	_note_change()
	_show_dots()
	_refresh_ui()


## Keeps a part inside the build area, or with `below`, inside it once the
## kart's gone up that many plates.
func _clamped(id: String, place: Transform3D, below := 0) -> Transform3D:
	var box := KartDesign.fine_box(id, place)
	var least := Vector3(0.0, -below * Grid.PLATE_FINE, 0.0)
	var most := Vector3(KartDesign.BUILD_SIZE) * Grid.UNIT_FINE + least
	var shift := Vector3.ZERO
	for k in 3:
		if box.position[k] < least[k]:
			shift[k] = least[k] - box.position[k]
		elif box.end[k] > most[k]:
			shift[k] = most[k] - box.end[k]
	return Transform3D(place.basis, place.origin + shift)


# The dots for the spots a part could join.

func _make_dots() -> void:
	var shader := Shader.new()
	# Pulled a little toward the camera, so a dot on a face isn't lost in it.
	shader.code = """
shader_type spatial;
render_mode unshaded;
void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.z += 0.03;
	POSITION = PROJECTION_MATRIX * view;
}
void fragment() {
	ALBEDO = COLOR.rgb;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	var ball := SphereMesh.new()
	ball.radius = 0.035
	ball.height = 0.07
	ball.radial_segments = 10
	ball.rings = 5
	ball.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = ball
	_dots = MultiMeshInstance3D.new()
	_dots.multimesh = multi
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dots)
	var here := SphereMesh.new()
	here.radius = 0.06
	here.height = 0.12
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color.WHITE
	white.no_depth_test = true
	here.material = white
	_dot_here = MeshInstance3D.new()
	_dot_here.mesh = here
	_dot_here.visible = false
	add_child(_dot_here)


## Works out the spots the part in hand could join. When the kart's just
## changed and `later` is set, that waits a frame (see _process()).
func _find_spots(later := false) -> void:
	if later and _holding != "" and _open_for != design.parts:
		_spots = []
		_spots_due = true
	else:
		_spots = Snap.spots_for(design, _holding, _open_spots()) if _holding != "" else []
	_last_aim = []
	_last_snap = []
	_tried_spots = {}


## Every open spot on the kart, kept until the kart changes, since picking
## up each new part needs them.
func _open_spots() -> Array:
	if _open_for != design.parts:
		_open = Snap.open_spots(design)
		_open_for = design.parts.duplicate(true)
	return _open


func _show_dots() -> void:
	if not is_same(_dots_shown, _spots):
		_dots_shown = _spots
		var multi := _dots.multimesh
		multi.instance_count = _spots.size()
		for i in _spots.size():
			var spot: Dictionary = _spots[i]
			multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, _dot_position(spot)))
			multi.set_instance_color(i, DOT_COLOURS.get(spot.type, Color.WHITE))
	_dot_here.visible = not _spot.is_empty()
	if _dot_here.visible:
		_dot_here.position = _dot_position(_spot)


## Where a spot's dot goes, in metres: on the top of a stud, and just off the
## face for everything else.
func _dot_position(spot: Dictionary) -> Vector3:
	var out: float = 0.055 if spot.type == "stud" else 0.012
	return spot.at * Grid.FINE + spot.axis * out


## Which way on the grid a screen direction goes, from where the camera is.
## Right on the screen is whichever grid direction looks most like right, and
## up on the screen is away from you along the ground (or up the screen, when
## looking straight down).
func _screen_to_grid(direction: Vector2i) -> Vector3i:
	var right := _camera.global_basis.x
	right.y = 0.0
	var away := -_camera.global_basis.z
	away.y = 0.0
	if away.length() < 0.3:
		away = _camera.global_basis.y
		away.y = 0.0
	var ground := right.normalized() * direction.x + away.normalized() * -direction.y
	if absf(ground.x) >= absf(ground.z):
		return Vector3i(signi(roundi(ground.x * 10.0)), 0, 0)
	return Vector3i(0, 0, signi(roundi(ground.z * 10.0)))


## The marker sits just ahead of the kart.
func _add_front_label() -> void:
	var front := Label3D.new()
	front.text = "FRONT"
	front.font_size = 60
	front.pixel_size = 0.0023
	front.modulate = UiKit.YELLOW
	front.outline_size = 8
	front.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	add_child(front)
	_front = front

	# One soft footprint under the build, clear of the placement dots.
	var texture := GradientTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	texture.gradient.colors = PackedColorArray([Color(0, 0, 0, 0.72), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0)])
	var look := StandardMaterial3D.new()
	look.albedo_texture = texture
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shade = MeshInstance3D.new()
	_shade.mesh = PlaneMesh.new()
	_shade.material_override = look
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shade)


## Ahead of the frontmost part, or of the build area with no parts.
func _place_front_label() -> void:
	var extent := Grid.to_metres(Vector3(KartDesign.BUILD_SIZE))
	_shade.visible = not design.parts.is_empty()
	if design.parts.is_empty():
		_front.position = Vector3(extent.x * 0.5, 0.06, -FRONT_GAP)
		return
	var bounds := design.box_of(0)
	for i in range(1, design.parts.size()):
		bounds = bounds.merge(design.box_of(i))
	var centre := Grid.to_metres(bounds.get_center())
	var low := Grid.to_metres(bounds.position)
	var size := Grid.to_metres(bounds.size)
	_front.position = Vector3(centre.x, 0.06, low.z - FRONT_GAP)
	_shade.position = Vector3(centre.x, low.y - 0.01, centre.z)
	(_shade.mesh as PlaneMesh).size = Vector2(size.x, size.z) * 1.6


## Repeat one stud per cell. Draw the worktop behind the preview so you can
## see a part that will lift the kart when it goes on.
func _add_worktop() -> void:
	var extent := Grid.to_metres(Vector3(KartDesign.BUILD_SIZE))
	var tile := Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	tile.fill(Color("#344250"))
	for y in 32:
		for x in 32:
			var p := Vector2(x - 15.5, y - 15.5)
			if p.length() < 8.5:
				tile.set_pixel(x, y, Color("#414f5e"))
			elif p.length() < 9.5:
				tile.set_pixel(x, y, Color("#536475"))
			elif (p - Vector2(1, 2)).length() < 9.5:
				tile.set_pixel(x, y, Color("#202b39"))
	tile.generate_mipmaps()
	var surface := StandardMaterial3D.new()
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.albedo_texture = ImageTexture.create_from_image(tile)
	surface.uv1_scale = Vector3(KartDesign.BUILD_SIZE.x, KartDesign.BUILD_SIZE.z, 1)
	surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.render_priority = -2
	var plane := PlaneMesh.new()
	plane.size = Vector2(extent.x, extent.z)
	var worktop := MeshInstance3D.new()
	worktop.mesh = plane
	worktop.material_override = surface
	worktop.position = Vector3(extent.x * 0.5, -0.02, extent.z * 0.5)
	worktop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(worktop)

	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	var corners := [Vector3.ZERO, Vector3(extent.x, 0.0, 0.0), Vector3(extent.x, 0.0, extent.z), Vector3(0.0, 0.0, extent.z)]
	for i in corners.size():
		lines.surface_add_vertex(corners[i])
		lines.surface_add_vertex(corners[(i + 1) % corners.size()])
	lines.surface_end()
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(1.0, 1.0, 1.0, 0.25)
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_outline = MeshInstance3D.new()
	_outline.mesh = lines
	_outline.material_override = look
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_outline)


# The camera.

## Jumps to one of the views (front, side, top or angle), or fits the kart in
## view.
func show_view(view: String) -> void:
	if VIEWS.has(view):
		_yaw = deg_to_rad(VIEWS[view][0])
		_pitch = deg_to_rad(VIEWS[view][1])
	_frame_kart()


## Aims at the middle of the kart and backs off until it all fits, then
## moves over if it or the FRONT marker is under a panel.
func _frame_kart() -> void:
	var box := AABB(Grid.to_metres(Vector3(KartDesign.BUILD_SIZE.x * 0.5 - 4.0, 0.0, KartDesign.BUILD_SIZE.z * 0.5 - 5.0)), Grid.to_metres(Vector3(8, 6, 10)))
	# An empty kart shows the whole build area.
	if design.parts.is_empty():
		box = box.merge(AABB(Vector3.ZERO, Grid.to_metres(Vector3(KartDesign.BUILD_SIZE.x, 0.0, KartDesign.BUILD_SIZE.z))))
	for i in design.parts.size():
		var part_box := design.box_of(i)
		box = box.merge(AABB(Grid.to_metres(part_box.position), Grid.to_metres(part_box.size)))
	_focus = box.get_center()
	var radius := box.size.length() * 0.5
	_distance = clampf(radius / sin(deg_to_rad(_camera.fov * 0.5)) * 0.95, MIN_DISTANCE, MAX_DISTANCE)
	_moved_over = Vector2.ZERO
	_place_camera()
	_clear_panels()


func _clear_panels() -> void:
	var room := ui.open_room()
	var points := _framed_points()
	var shown := _screen_box(points)
	var back := maxf(shown.size.x / room.size.x, shown.size.y / room.size.y)
	_distance = clampf(_distance * clampf(back, 1.0, MOST_BACK), MIN_DISTANCE, MAX_DISTANCE)
	_place_camera()
	var scale := 2.0 * tan(deg_to_rad(_camera.fov * 0.5)) / get_viewport().get_visible_rect().size.y
	# Near things move further than far ones, so it takes a few goes.
	for i in 4:
		shown = _screen_box(points)
		var by := Vector2(_move_into(shown.position.x, shown.end.x, room.position.x, room.end.x), _move_into(shown.position.y, shown.end.y, room.position.y, room.end.y))
		_moved_over += Vector2(-by.x, by.y) * scale
		_place_camera()


## How far to move something between `from` and `to` to get it between
## `least` and `most`, or into the middle of them if it's too big.
static func _move_into(from: float, to: float, least: float, most: float) -> float:
	if to - from > most - least:
		return (least + most - from - to) * 0.5
	return maxf(least - from, 0.0) + minf(most - to, 0.0)


## The corners of everything that should show in a view: the parts (or the
## build area with none), the driver's head and the FRONT marker.
func _framed_points() -> PackedVector3Array:
	var points := PackedVector3Array()
	if design.parts.is_empty():
		points.append_array(_corners(AABB(Vector3.ZERO, Grid.to_metres(Vector3(KartDesign.BUILD_SIZE.x, 0.0, KartDesign.BUILD_SIZE.z)))))
	for i in design.parts.size():
		points.append_array(_corners(_part_box(i)))
	if _rig != null:
		points.append(_rig.transform * Vector3(0.0, CharacterRig.HEAD_Y + CharacterRig.HEAD_HEIGHT, 0.0))
	points.append_array(_corners(_front_box()))
	return points


## The FRONT marker's box in metres, worked out from its font since the label
## only makes its own shape once it's drawn.
func _front_box() -> AABB:
	var font := _front.font if _front.font != null else ThemeDB.fallback_font
	var words := (font.get_string_size(_front.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _front.font_size) + Vector2.ONE * _front.outline_size) * _front.pixel_size
	return _front.global_transform * AABB(Vector3(-words.x, -words.y, 0.0) * 0.5, Vector3(words.x, words.y, 0.0))


func _part_box(index: int) -> AABB:
	var box := design.box_of(index)
	return AABB(Grid.to_metres(box.position), Grid.to_metres(box.size))


static func _corners(box: AABB) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in 8:
		points.append(box.get_endpoint(i))
	return points


## The box on the screen round some points, leaving out any behind the camera.
func _screen_box(points: PackedVector3Array) -> Rect2:
	var least := Vector2.INF
	var most := -Vector2.INF
	for point in points:
		if not _camera.is_position_behind(point):
			var at := _camera.unproject_position(point)
			least = least.min(at)
			most = most.max(at)
	return Rect2(least, most - least) if least.is_finite() else Rect2()


func _place_camera() -> void:
	var offset := Vector3(0.0, 0.0, _distance).rotated(Vector3.RIGHT, _pitch).rotated(Vector3.UP, _yaw)
	_camera.position = _focus + offset
	_camera.look_at(_focus, Vector3.FORWARD if absf(_pitch) > deg_to_rad(80.0) else Vector3.UP)
	_camera.h_offset = _moved_over.x * _distance
	_camera.v_offset = _moved_over.y * _distance
	# The marker reads the right way up from in front of the kart and behind.
	_front.rotation_degrees.y = 180.0 if offset.z < -0.001 else 0.0


func _orbit(by: Vector2) -> void:
	_yaw -= by.x * ORBIT_SPEED
	_pitch = clampf(_pitch - by.y * ORBIT_SPEED, deg_to_rad(-88.0), deg_to_rad(-3.0))
	_place_camera()


func _pan(by: Vector2) -> void:
	var scale := _distance * 0.0016
	_focus += (-_camera.global_basis.x * by.x + _camera.global_basis.y * by.y) * scale
	_place_camera()


func _zoom(factor: float) -> void:
	_distance = clampf(_distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	_place_camera()


func _view_middle() -> Vector2:
	return _camera.unproject_position(_focus) + Vector2(0.0, get_viewport().get_visible_rect().size.y * 0.05)


## Keeps a picked out part's actions off it as the view moves.
func _process(delta: float) -> void:
	_change_still += delta
	_change_waited += delta
	# What a change leaves to do is spread over the next few frames, one
	# thing a frame: the card, then the spots for a part that's been
	# grabbed, then the open spots, ready for the next part picked up.
	if _card_stats != null:
		ui.show_stats(_card_stats, design.problems())
		_card_stats = null
	elif _change_due and (_change_still >= CHANGE_STILL or _change_waited >= CHANGE_WAIT):
		_show_change()
	elif _spots_due:
		_spots_due = false
		_find_spots()
		_show_dots()
	elif _open_for != design.parts:
		_open_spots()
	if _selected != -1 and _selected < _part_nodes.size():
		ui.set_selection_rect(_screen_box(_corners(_part_box(_selected))))


# Touches.

func _start_bank_drag(id: String, finger: int) -> void:
	start_placing(id)
	_bank_finger = finger


## Follows a part being dragged out of the bank. The bank's tile has the
## touch, so this listens before the panels get it.
func _input(event: InputEvent) -> void:
	if _bank_finger == NO_DRAG:
		return
	var pos := Vector2.INF
	var released := false
	if event is InputEventScreenDrag and event.index == _bank_finger:
		pos = event.position
	elif event is InputEventScreenTouch and event.index == _bank_finger and not event.pressed:
		pos = event.position
		released = true
	elif event is InputEventMouseMotion and _bank_finger == -1:
		pos = event.position
	elif event is InputEventMouseButton and _bank_finger == -1 and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		pos = event.position
		released = true
	if pos == Vector2.INF:
		return
	if not ui.is_over_bank(pos):
		_aim_ghost(pos - Vector2(0.0, finger_lift))
	if released:
		_bank_finger = NO_DRAG
		# Let go back over the drawer, so never mind.
		if ui.is_over_bank(pos):
			cancel()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMouseButton and event.pressed and not ui.is_over_ui(event.position):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.1)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_orbit(event.relative)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		_pan(event.relative)
	elif event is InputEventKey and event.pressed:
		_on_key(event)


func _on_key(event: InputEventKey) -> void:
	match event.physical_keycode:
		KEY_LEFT:
			nudge(Vector2i(-1, 0))
		KEY_RIGHT:
			nudge(Vector2i(1, 0))
		KEY_UP:
			nudge(Vector2i(0, -1))
		KEY_DOWN:
			nudge(Vector2i(0, 1))
		KEY_PAGEUP:
			lift(1)
		KEY_PAGEDOWN:
			lift(-1)
		KEY_R:
			turn()
		KEY_F:
			flip()
		KEY_T:
			way_on()
		KEY_S:
			if _mode == GarageUI.Mode.SELECTED:
				if not event.echo:
					next_suspension(1)
			else:
				slide()
		KEY_ENTER, KEY_KP_ENTER:
			place()
		KEY_M:
			if not event.echo:
				set_mirror(not mirror)
		KEY_DELETE, KEY_BACKSPACE:
			delete_selected()
		KEY_Z:
			if event.ctrl_pressed and not event.echo:
				redo() if event.shift_pressed else undo()
		KEY_Y:
			if event.ctrl_pressed and not event.echo:
				redo()


func _on_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if ui.is_over_ui(event.position):
			return
		_fingers[event.index] = event.position
		if _fingers.size() == 1:
			_press_at = event.position
			_dragging = false
			_several_fingers = false
			# A drag that starts on the part being placed moves it. Anywhere
			# else it turns the view.
			_moving_ghost = _ghost != null and _ghost.visible and _camera.unproject_position(_ghost.global_position).distance_to(event.position) < GRAB_RADIUS
			# And one on the part that's picked out moves that.
			_grab_selected = _mode == GarageUI.Mode.SELECTED and _selected != -1 and _camera.unproject_position(_part_nodes[_selected].global_position).distance_to(event.position) < GRAB_RADIUS
		else:
			_several_fingers = true
			_start_pinch()
		return

	if not _fingers.has(event.index):
		return
	_fingers.erase(event.index)
	if _fingers.is_empty():
		if not _several_fingers and not _dragging:
			_tap(event.position)
		_several_fingers = false
		_moving_ghost = false
		_grab_selected = false
	else:
		_start_pinch()


func _tap(pos: Vector2) -> void:
	match _mode:
		GarageUI.Mode.PLACING:
			_aim_ghost(pos)
		GarageUI.Mode.PAINTING:
			var hit := _cast(pos)
			if hit.is_hit() and hit.part != -1:
				paint(hit.part, ui.paint_colour())
		_:
			var hit := _cast(pos)
			select(hit.part if hit.is_hit() else -1)


func _cast(pos: Vector2) -> BuildMath.Hit:
	return BuildMath.cast(design, _camera.project_ray_origin(pos) / Grid.UNIT, _camera.project_ray_normal(pos) / Grid.UNIT)


func _on_drag(event: InputEventScreenDrag) -> void:
	if not _fingers.has(event.index):
		return
	_fingers[event.index] = event.position
	if _fingers.size() >= 2:
		var points: Array = _fingers.values()
		var spread: float = points[0].distance_to(points[1])
		if _pinch_distance_start > 0.0 and spread > 0.0:
			_distance = clampf(_pinch_start * _pinch_distance_start / spread, MIN_DISTANCE, MAX_DISTANCE)
		_pan(event.relative / _fingers.size())
		return
	if not _dragging and event.position.distance_to(_press_at) > DRAG_START:
		_dragging = true
		if _grab_selected:
			_grab_selected = false
			move_selected()
			_moving_ghost = true
	if not _dragging:
		return
	if _moving_ghost:
		_aim_ghost(event.position - Vector2(0.0, finger_lift))
	else:
		_orbit(event.relative)


func _start_pinch() -> void:
	var points: Array = _fingers.values()
	if points.size() >= 2:
		_pinch_start = _distance
		_pinch_distance_start = points[0].distance_to(points[1])
