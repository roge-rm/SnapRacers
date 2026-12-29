class_name DriverBuilder
extends Node3D

## Where you build your driver. It looks and works like the garage.
##
## They stand on a round baseplate in the middle, slowly turning while the
## toolbar's turning button is on (drag to spin them yourself). The panels
## are in DriverUI. Pick a piece on the left, then a style of it and a colour.
## Every change can be undone, and everything saves as you go.

const SPIN := 0.35 # radians a second when nobody's touching it

var initial_path := ""
var saved_path := ""
var back := Callable()
## Where Done goes when it's opened from a race's driver picker. Unlike
## `back`, saving works as it does from the Editors menu.
var done := Callable()
## A driver to start from instead of your own, for making a new one.
var start: CharacterDesign
## With a new driver, Done calls this with it instead of making it your own,
## and nothing changes your own driver meanwhile.
var made := Callable()
## The file Save wrote the new driver to, so Done and later saves go there.
var made_path := ""
var _opening := false

var design: CharacterDesign
var ui: DriverUI
var _rig: CharacterRig
var _turntable: Node3D
var _seat: Node3D
var _camera: Camera3D
var _dragging := false
var _last_touch := 0.0
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
## Whether they're shown sitting in a seat and steering, instead of standing.
var _driving := false
var _wheel: SteeringVisual
var _time := 0.0


func _init(from := "", leave := Callable()) -> void:
	initial_path = from
	saved_path = from
	back = leave


func _ready() -> void:
	_opening = initial_path != ""
	if start != null:
		design = start.duplicate_design()
	else:
		design = CharacterDesign.load_file(initial_path) if initial_path != "" else Game.character.duplicate_design()
	# Leave room for highlights on the white helmet and suit as they turn.
	var studio := SkyAndSun.add_to(self, 20.0, BuilderStyle.BACKGROUND)
	studio.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	studio.environment.ambient_light_color = Color("#e8e8e8")
	studio.environment.ambient_light_energy = 0.34
	studio.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	studio.sun.rotation_degrees = Vector3(-48.0, 58.0, 0.0)
	studio.sun.light_energy = 0.39
	studio.sun.shadow_opacity = 0.55
	studio.sun.shadow_blur = 2.5
	studio.sun.shadow_bias = 0.08
	# A faint warm fill across the face and a cool light behind the hair.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25.0, -24.0, 0.0)
	fill.light_color = Color("#fff1dc")
	fill.light_energy = 0.10
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20.0, -140.0, 0.0)
	rim.light_color = Color("#cfe0ff")
	rim.light_energy = 0.16
	add_child(rim)

	_turntable = Node3D.new()
	# Drivers face -Z, so turn them around to face the camera to start with.
	_turntable.rotation.y = PI
	add_child(_turntable)
	# A round grey baseplate, the same as the garage's.
	var stand := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.6
	disc.bottom_radius = 0.6
	disc.height = 0.08
	disc.radial_segments = 48
	stand.mesh = disc
	stand.material_override = PartVisuals.material(Color("#5d6873"))
	stand.position = Vector3(0.0, -0.04, 0.0)
	_turntable.add_child(stand)
	var studs := PartVisuals.make_studs(Vector3(0.8, 0.0, 0.8), Color("#5d6873"))
	studs.position = Vector3(0.0, -0.03, 0.0)
	_turntable.add_child(studs)
	_contact_shadow()

	_camera = Camera3D.new()
	_camera.fov = 36.0
	add_child(_camera)
	# Far enough back that a top hat clears the toolbar and the feet clear
	# the buttons along the bottom.
	_camera.position = Vector3(0.0, 0.85, 3.1)
	_camera.look_at(Vector3(0.0, 0.42, 0.0), Vector3.UP)
	_camera.make_current()
	# Shift the view so the driver stands in the middle of the space right of
	# the drawer.
	_camera.h_offset = -0.4

	var layer := CanvasLayer.new()
	add_child(layer)
	ui = DriverUI.new()
	layer.add_child(ui)
	ui.style_chosen.connect(func(slot: String, style: String) -> void: _change(slot, style))
	ui.face_part_chosen.connect(_change_face)
	ui.colour_chosen.connect(func(slot: String, colour: Color) -> void: _change(slot, "", colour))
	ui.undo_pressed.connect(undo)
	ui.redo_pressed.connect(redo)
	ui.random_pressed.connect(randomise)
	ui.spin.on = Game.settings.get_value("driver", "spin", true)
	ui.spin_toggled.connect(func(on: bool) -> void: Game.set_setting("driver", "spin", on))
	ui.pose_toggled.connect(func(driving: bool) -> void:
		_driving = driving
		_rebuild())
	ui.done_pressed.connect(go_back)
	ui.share_pressed.connect(_share)
	ui.import_pressed.connect(_open_import)
	ui.save_pressed.connect(_save)
	ui.load_chosen.connect(_load)
	ui.new_pressed.connect(_new_driver)
	ui.name_changed.connect(func(text: String) -> void:
		design.name = text.strip_edges() if text.strip_edges() != "" else "Driver"
		_show())
	_rebuild()
	_opening = false


## A soft shadow under the boots or seat, even with shadows turned off.
func _contact_shadow() -> void:
	var texture := GradientTexture2D.new()
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = Gradient.new()
	texture.gradient.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	texture.gradient.colors = PackedColorArray([Color(0, 0, 0, 0.64), Color(0, 0, 0, 0.42), Color(0, 0, 0, 0)])
	var shade := StandardMaterial3D.new()
	shade.albedo_texture = texture
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.76, 0.54)
	var shadow := MeshInstance3D.new()
	shadow.mesh = plane
	shadow.material_override = shade
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position = Vector3(0.0, 0.002, -0.04)
	_turntable.add_child(shadow)


## Changes one piece's style or colour, as one step to undo.
func _change(slot: String, style := "", colour := Color(0, 0, 0, 0)) -> void:
	var before := design.to_dict()
	design.set_piece(slot, style, colour)
	if design.to_dict() == before:
		return
	_undo.append(before)
	_redo.clear()
	_rebuild()


## Changes one part of the face, as one step to undo.
func _change_face(part: String, value: Variant) -> void:
	var before := design.to_dict()
	design.set_face_part(part, value)
	if design.to_dict() == before:
		return
	_undo.append(before)
	_redo.clear()
	_rebuild()


func undo() -> void:
	if not _undo.is_empty():
		var look: Dictionary = _undo.pop_back()
		_redo.append(_marked(_snapshot(look.has("creation_path")), look))
		_restore(look)


func redo() -> void:
	if not _redo.is_empty():
		var look: Dictionary = _redo.pop_back()
		_undo.append(_marked(_snapshot(look.has("creation_path")), look))
		_restore(look)


func _snapshot(identity := false) -> Dictionary:
	var step := design.to_dict()
	if back.is_valid() and identity:
		step["creation_path"] = saved_path
	return step


## Steps from loading another driver carry a mark, so undo and redo swap the
## name too. Other steps keep the name they've got now.
func _marked(step: Dictionary, like: Dictionary) -> Dictionary:
	if like.has("with_name"):
		step["with_name"] = true
	return step


func _restore(look: Dictionary) -> void:
	var name := design.name
	design = CharacterDesign.from_dict(look)
	if back.is_valid() and look.has("creation_path"):
		saved_path = str(look.get("creation_path", ""))
	if not look.has("with_name"):
		design.name = name
	_rebuild()


func randomise() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_undo.append(_snapshot())
	_redo.clear()
	var name := design.name
	design = CharacterDesign.random(rng)
	design.name = name
	_rebuild()


func _share() -> void:
	ShareWindow.open(Sharing.envelope_for(Sharing.DRIVER, design.to_dict()), ui)


func _open_import() -> void:
	var window := AddWindow.open(ui, "Add a driver", Sharing.DRIVER)
	window.added.connect(func(kind: String, path: String) -> void:
		if kind == Sharing.DRIVER:
			_load(path))


func _save() -> void:
	var path := ""
	if back.is_valid():
		var result := CreationLibrary.save(Sharing.DRIVER, saved_path if saved_path != "" else Sharing.path_for(Sharing.DRIVER, design.name), design.to_dict(), saved_path != "")
		if result.has("why"):
			ui.toast(result.why)
			return
		path = result.path
		saved_path = path
	elif made.is_valid():
		if made_path == "":
			var wanted := Game.unique_driver_name(design.name)
			if wanted != design.name:
				design.name = wanted
				_show()
		path = design.save(made_path)
		if path != "":
			made_path = path
	else:
		path = design.save()
	ui.toast("Saved %s" % design.name if path != "" else "I couldn't save it.")


## Swaps in another driver, as one step to undo.
func _load(path: String) -> void:
	_undo.append(_marked(_snapshot(true), { "with_name": true }))
	_redo.clear()
	design = CharacterDesign.load_file(path)
	saved_path = path if path.begins_with(CharacterDesign.SAVE_DIR + "/") else ""
	_rebuild()


func _new_driver() -> void:
	_load("%s/racer.json" % Game.ROSTER)


func _rebuild() -> void:
	# Kept by reference: a new seat added before the old one is freed gets
	# another name, so looking it up by name would miss it.
	for node in [_rig, _wheel, _seat]:
		if node != null:
			node.queue_free()
	_wheel = null
	_seat = null
	var first := _rig == null
	_rig = CharacterRig.new(design, _driving)
	_rig.lively = true
	if _driving:
		# A seat and a steering wheel, spaced just as they are in a kart.
		var seat_def := PartCatalog.get_part("seat")
		var seat_extent := Grid.to_metres(Vector3(Grid.rotated_size(seat_def.size, 0)))
		_seat = PartVisuals.make(seat_def, seat_extent)
		_seat.name = "Seat"
		_seat.position = Vector3(0.0, seat_extent.y * 0.5, 0.0)
		_turntable.add_child(_seat)
		_rig.position = Vector3(0.0, seat_extent.y, 0.0)
		var wheel_def := PartCatalog.get_part("steering_wheel")
		var wheel_extent := Grid.to_metres(Vector3(Grid.rotated_size(wheel_def.size, 0)))
		_wheel = SteeringVisual.new(wheel_def, wheel_extent)
		# In a kart the wheel's part sits one stud in front of the seat's, and
		# half a plate lower than the top of the seat.
		_wheel.position = _rig.position + Vector3(0.0, -0.05, -0.375)
		_turntable.add_child(_wheel)
	else:
		_rig.position = Vector3(0.0, CharacterRig.FEET_BELOW, 0.0)
	_turntable.add_child(_rig)
	# A happy little hop for each new piece they try on.
	if not first:
		_rig.hop()
	_show()


func _show() -> void:
	ui.show_design(design)
	ui.set_history(not _undo.is_empty(), not _redo.is_empty())
	if not _opening and not made.is_valid():
		Game.keep_character(design)


func _process(delta: float) -> void:
	_last_touch += delta
	_time += delta
	if _wheel != null and _rig != null and _rig.is_inside_tree():
		# Steer gently one way and the other, to show them driving.
		var amount := sin(_time * 1.3) * 0.8
		_wheel.steer(amount)
		var grips := _wheel.grips(amount)
		var to_rig := _rig.transform.affine_inverse() * _wheel.transform
		_rig.grip(to_rig * grips[0], to_rig * grips[1], to_rig.basis * grips[2], to_rig.basis * grips[3])
		_rig.look(amount)
	if ui.spin.on and not _dragging and _last_touch > 1.5:
		_turntable.rotation.y += SPIN * delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_dragging = event.pressed and not ui.is_over_ui(event.position)
		_last_touch = 0.0
	elif event is InputEventScreenDrag and _dragging:
		_turntable.rotation.y += event.relative.x * 0.01
		_last_touch = 0.0


## LB and RB on a controller go to the tab before or after.
func next_tab(by: int) -> void:
	var slots: Array = DriverUI.SLOTS.map(func(s): return s[0])
	ui.show_slot(slots[posmod(slots.find(ui.slot) + by, slots.size())])
	PadFocus.focus_first.call_deferred(ui._tiles)


func go_back() -> void:
	if made.is_valid():
		made.call(design)
		return
	Game.keep_character(design)
	if back.is_valid():
		back.call()
	elif done.is_valid():
		done.call()
	else:
		Game.show_editors()
