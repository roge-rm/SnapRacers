class_name GhostRun
extends Node3D

## Records your laps in a time trial and shows your best one as a see-through
## kart that starts each lap with you. It goes by the race's clock, a physics
## frame ahead of it, as the karts have moved on by the time they're drawn.
## The best lap is saved once the race is done, along with the best times.

## A sample every this many physics frames.
const EVERY := 4
## How solid it is well away from the camera. It fades out between these
## distances from it, in metres, so it never hides the road.
const SOLID := 0.55
const NEAR := 2.0
const FAR := 6.5
## How much of it's left when it's right on top of your kart, and how far away
## it has to be for all of it, in metres.
const ON_TOP := 0.3
const CLEAR := 2.4
## Seconds it takes to come in at the line, and to fade once its lap's done.
const COME_IN := 0.3
const GO_OUT := 0.7

## Writes depth just inside the kart, so you don't see its insides through it.
const DEPTH := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;
void vertex() {
	VERTEX -= NORMAL * 0.006;
}
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
"""

static var _depth: ShaderMaterial

var race: Race
var racer: Race.Racer
## Whether it's shown. Laps are recorded either way.
var showing := true
var layout := ""
var mark := ""
## The ghost driving now, or null.
var ghost: LapGhost
## The best lap of this race or before it, in seconds, or 0. `kept` is its
## recording, or null for a best lap with none.
var best := 0.0
var kept: LapGhost

## The race so far, with each lap that's no longer needed cut off the front.
var _points := PackedVector3Array()
var _turns := PackedVector4Array()
var _from := 0.0
var _tick := 0
var _step := 0.0
var _laps_seen := 0
## [best, kept] before each lap, for when you back over the line.
var _before := []
var _kart := {}
var _driver := {}
## The models, by what they were made from, and the one showing.
var _models := {}
var _model: Node3D
var _solid := -1.0


func _init(for_race: Race, on := true) -> void:
	race = for_race
	racer = race.player
	showing = on
	layout = Records.layout_key(race.track.reversed, race.track.mirrored)
	mark = LapGhost.course_mark(race.track)
	_kart = racer.kart.design.to_dict()
	_driver = (racer.kart.driver if racer.kart.driver != null else Kart.default_driver()).to_dict()
	best = Records.best_lap(race.track_id, layout)
	kept = LapGhost.load_for(race.track_id, layout, mark)
	# Only the best lap's own ghost will do.
	if kept != null and absf(kept.time - best) > 0.01:
		kept = null
	ghost = kept


func _ready() -> void:
	if not showing:
		return
	# Your own kart's is made now too, for when you beat it.
	if ghost != null:
		_model_for(ghost.kart, ghost.driver)
	_model_for(_kart, _driver)


func _physics_process(delta: float) -> void:
	if not race.started:
		return
	watch(delta)
	if showing:
		_show(race.time - racer.progress.lap_started() + delta)


## Adds to the recording and looks for a finished lap.
func watch(delta: float) -> void:
	if racer.progress.finished and _laps_seen == racer.progress.lap_times.size():
		return
	if race.time - racer.progress.lap_started() > LapGhost.LONGEST:
		_points.clear()
		_turns.clear()
		_tick = 0
	if _points.is_empty():
		_from = race.time
		_step = delta * EVERY
	if _tick % EVERY == 0:
		_sample()
	_tick += 1
	var laps := racer.progress.lap_times
	if laps.size() > _laps_seen:
		_laps_seen = laps.size()
		_before.append([best, kept])
		_lap_done(laps[-1])
		ghost = kept
	elif laps.size() < _laps_seen:
		_laps_seen = laps.size()
		best = _before[-1][0]
		kept = _before[-1][1]
		_before.pop_back()
		ghost = kept


## Saves the best lap if it was driven in this race. Called once the race is
## done and the best times are kept.
func save() -> void:
	watch(1.0 / Engine.physics_ticks_per_second)
	if kept != null and absf(kept.time - Records.best_lap(race.track_id, layout)) < 0.001:
		kept.save(race.track_id, layout, mark)


func _sample() -> void:
	var at := racer.kart.looks().global_transform
	var q := at.basis.get_rotation_quaternion()
	_points.append(at.origin)
	_turns.append(Vector4(q.x, q.y, q.z, q.w))


func _lap_done(took: float) -> void:
	var began := race.time - took
	if best <= 0.0 or took < best:
		best = took
		kept = _cut(began, race.time, took)
	# This lap stays, in case you back over the line and carry on with it.
	var spare := clampi(floori((began - _from) / _step), 0, _points.size() - 1)
	_points = _points.slice(spare)
	_turns = _turns.slice(spare)
	_from += spare * _step


## The recording between two race times, or null if it doesn't reach back
## that far.
func _cut(began: float, ended: float, took: float) -> LapGhost:
	var at := floori((began - _from) / _step + 0.001)
	if at < 0 or took > LapGhost.LONGEST:
		return null
	var out := LapGhost.new()
	out.time = took
	out.step = _step
	out.first = minf(_from + at * _step - began, 0.0)
	out.kart = _kart
	out.driver = _driver
	out.points = _points.slice(at)
	out.turns = _turns.slice(at)
	# One more sample past the line, in line with where the kart is now.
	var last := _from + (_points.size() - 1) * _step
	var over := (ended - last) / _step
	if over > 0.001 and not out.points.is_empty():
		var now := racer.kart.looks().global_transform
		var q := now.basis.get_rotation_quaternion()
		var from := out.points[-1]
		out.points.append(from + (now.origin - from) / over if from.distance_to(now.origin) < LapGhost.LEAP else now.origin)
		out.turns.append(Vector4(q.x, q.y, q.z, q.w))
	return out if out._sound() else null


## Moves the ghost to where it was this far into its lap.
func _show(at: float) -> void:
	var on := ghost != null and racer.progress.laps >= 0 and not racer.progress.finished and at < ghost.time + GO_OUT
	var model: Node3D = _model_for(ghost.kart, ghost.driver) if on else null
	if model != _model:
		if _model != null:
			_model.visible = false
		_model = model
		_solid = -1.0
	if model == null:
		return
	model.global_transform = ghost.pose(at)
	var amount := minf(clampf(at / COME_IN, 0.0, 1.0), clampf((ghost.time + GO_OUT - at) / GO_OUT, 0.0, 1.0))
	amount *= lerpf(ON_TOP, 1.0, smoothstep(0.4, CLEAR, racer.kart.global_position.distance_to(model.global_position)))
	if racer.camera != null:
		amount *= smoothstep(NEAR, FAR, racer.camera.global_position.distance_to(model.global_position + Vector3.UP * 0.5))
	_set_solid(model, amount * SOLID)


func _set_solid(model: Node3D, amount: float) -> void:
	model.visible = amount > 0.01
	if absf(amount - _solid) < 0.01:
		return
	_solid = amount
	for looks: Array in model.get_meta("looks"):
		(looks[0] as BaseMaterial3D).albedo_color.a = looks[1] * amount


func _model_for(kart: Dictionary, driver: Dictionary) -> Node3D:
	var key := hash([kart, driver])
	if not _models.has(key):
		var model := see_through(KartDesign.from_dict(kart), CharacterDesign.from_dict(driver))
		model.visible = false
		add_child(model)
		_dress(model)
		_models[key] = model
	return _models[key]


## A kart and driver to be made see-through once it's in the scene.
static func see_through(design: KartDesign, driver: CharacterDesign) -> Node3D:
	return KartModel.make(design, driver)


## Gives every mesh a see-through copy of its material and no shadow. The
## copies are listed with their own alpha in the model's "looks".
static func _dress(model: Node3D) -> void:
	if _depth == null:
		_depth = ShaderMaterial.new()
		_depth.shader = TrackBuilder.shader_for(DEPTH)
	var copies := {}
	var looks := []
	var copy_of := func(from: Material) -> Material:
		if copies.has(from):
			return copies[from]
		var copy: BaseMaterial3D
		if from is BaseMaterial3D:
			copy = from.duplicate()
		else:
			# The lamps' lenses have a shader of their own.
			copy = StandardMaterial3D.new()
			copy.vertex_color_use_as_albedo = true
			copy.vertex_color_is_srgb = true
			copy.roughness = 0.55
		copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		copy.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		copy.render_priority = 1
		looks.append([copy, copy.albedo_color.a])
		var pair := _depth.duplicate() as ShaderMaterial
		pair.next_pass = copy
		copies[from] = pair
		return pair
	for node: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.material_override != null:
			node.material_override = copy_of.call(node.material_override)
		elif node is MeshInstance3D and node.mesh != null:
			for i in node.mesh.get_surface_count():
				var from: Material = node.get_active_material(i)
				if from != null:
					node.set_surface_override_material(i, copy_of.call(from))
	model.set_meta("looks", looks)


## One to draw while the game loads, so its shaders are ready.
static func sample(kart: Kart) -> Node3D:
	var holder := Node3D.new()
	var model := see_through(kart.design, kart.driver if kart.driver != null else Kart.default_driver())
	holder.add_child(model)
	holder.ready.connect(func() -> void:
		_dress(model)
		for looks: Array in model.get_meta("looks"):
			(looks[0] as BaseMaterial3D).albedo_color.a = looks[1] * SOLID)
	return holder
