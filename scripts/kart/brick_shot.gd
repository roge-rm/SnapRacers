class_name BrickShot
extends RigidBody3D

## A cannonball, or a homing brick. A cannonball goes off with a flash and
## smoke, flies fast and nearly flat trailing fire, and the first kart it hits
## loses several parts and is shoved, with a bang. A homing brick knocks one
## part off, mostly a wheel, and beeps for the person it's after. It's gone
## when its flight time runs out. A shockwave knocks either kind off course.

const SPEED := 34.0
## A cannonball falls this much slower than everything else, so it flies
## nearly flat (see Kart.air_gravity for the Moon).
const DROP := 0.25
const LIFETIME := 5.0
## A homing brick flies a little slower and for longer, turning this fast
## toward its kart, in radians a second.
const HOMING_SPEED := 30.0
const HOMING_LIFETIME := 12.0
const TURN := 3.0
## Round a split it heads for its kart's branch this far ahead, in metres.
const ISLAND_LOOK := 12.0
## The warning beeps every BEEP_FAR seconds a long way off, down to BEEP_NEAR
## close up, rising in pitch, closest at BEEP_CLOSE metres, at BEEP_LEVEL dB.
const BEEP_FAR := 0.8
const BEEP_NEAR := 0.2
const BEEP_CLOSE := 60.0
const BEEP_LEVEL := -8.0
const BALL_RADIUS := 0.4
## Seconds between puffs of the trail behind a cannonball.
const TRAIL_EVERY := 0.05
## Metres of flame streaming behind a cannonball.
const FLAME_LENGTH := 2.6
## A shockwave throws a shot away this fast and up this fast, in m/s, and it's
## gone this many seconds later.
const KNOCK_SPEED := 18.0
const KNOCK_HOP := 8.0
const KNOCK_LIFETIME := 1.5
## Online, a shot that looks to have hit something here is kept hidden this
## many seconds, since a shockwave on another device may have knocked it away
## first.
const HOLD_FOR := 1.0

static var _hots: Dictionary = {}

var shooter: Kart
## The kart a homing brick is after.
var chasing: Kart
var homing := false
## Seeds which part a homing brick takes, the same on every machine.
var roll_seed := 0
## Which shot it is, from its kart's grid slot and how many it's fired, the
## same on every device, or -1 when no kart fired it.
var shot_key := -1
## Karts whose shockwaves knocked it away, which it goes through.
var _spared: Array[Kart] = []
var _air_gravity := 1.0
## How many warning beeps it's played, for the tests.
var beeps := 0
var _beep_wait := 0.0
var _age := 0.0
var _spent := false
var _trail_wait := 0.0
var _flame: Node3D
## Where along the track it was last step, for following a split's branch.
var _track_at := -1.0


static func fire(from: Kart, homing_ := false) -> BrickShot:
	var shot := BrickShot.new()
	shot.shooter = from
	shot.homing = homing_
	shot.shot_key = from.grid_slot * 65536 + from.shots
	from.shots += 1
	shot._air_gravity = from.air_gravity
	shot.gravity_scale = DROP * from.air_gravity
	if homing_:
		shot.chasing = _kart_ahead(from)
		shot.gravity_scale = 0.0
		shot.roll_seed = hash([from.grid_slot, from.drops, "homing"])
		from.drops += 1
	shot._dress()
	var forward := -from.global_basis.z
	var up := from.global_basis.y
	shot.transform = Transform3D(from.global_basis, from.global_position + forward * 2.0 + up * 0.7)
	shot.linear_velocity = from.linear_velocity + forward * SPEED
	return shot


func _init() -> void:
	mass = 2.0
	gravity_scale = DROP
	collision_layer = Kart.LAYER_HAZARD
	collision_mask = Kart.LAYER_WORLD | Kart.LAYER_KARTS | Kart.LAYER_HAZARD
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = true
	body_entered.connect(_on_hit)


## A homing brick is a brick, and anything else a cannonball.
func _dress() -> void:
	var shape := CollisionShape3D.new()
	if homing:
		var size := Vector3(2.0, 3.0, 2.0) * Grid.UNIT
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		add_child(PartVisuals.make({ "kind": "brick", "color": Color("#6b6f76"), "size": Vector3i(2, 3, 2) }, size))
	else:
		mass = 4.0
		var round_ := SphereShape3D.new()
		round_.radius = BALL_RADIUS
		shape.shape = round_
		var ball := MeshInstance3D.new()
		var look := SphereMesh.new()
		look.radius = BALL_RADIUS
		look.height = BALL_RADIUS * 2.0
		ball.mesh = look
		ball.material_override = PartVisuals.shiny(Color("#2b2d31"))
		add_child(ball)
		# A hot glow round it, drawn from the inside so it rims the ball
		# instead of covering it.
		var glow := MeshInstance3D.new()
		var halo := SphereMesh.new()
		halo.radius = BALL_RADIUS * 1.5
		halo.height = BALL_RADIUS * 3.0
		glow.mesh = halo
		glow.material_override = _hot(Color(1.0, 0.5, 0.1, 0.6), true)
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(glow)
		# A streak of flame behind it, an outer orange one and a yellow core.
		_flame = Node3D.new()
		_flame.top_level = true
		_flame.visible = false
		for layer in [[1.0, 1.0, Color(1.0, 0.42, 0.05, 0.75)], [0.55, 0.6, Color(1.0, 0.88, 0.4, 0.9)]]:
			var streak := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = BALL_RADIUS * 1.1 * layer[0]
			cone.height = FLAME_LENGTH * layer[1]
			cone.radial_segments = 12
			cone.rings = 1
			streak.mesh = cone
			streak.material_override = _hot(layer[2])
			streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The cone points along its own Y, which is turned to face back.
			streak.basis = Basis(Vector3.RIGHT, -PI * 0.5)
			streak.position = Vector3(0.0, 0.0, cone.height * 0.5)
			_flame.add_child(streak)
		add_child(_flame)
	add_child(shape)


## A glowing see-through material, made once for each colour.
static func _hot(colour: Color, inside := false) -> StandardMaterial3D:
	var key := colour.to_html() + (" inside" if inside else "")
	if not _hots.has(key):
		var hot := StandardMaterial3D.new()
		hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hot.albedo_color = colour
		if inside:
			hot.cull_mode = BaseMaterial3D.CULL_FRONT
		_hots[key] = hot
	return _hots[key]


func _ready() -> void:
	add_to_group("gadget_shots")
	# The parent is still adding this when _ready runs, so the flash goes in
	# just after.
	if not homing:
		CannonFx.muzzle.call_deferred(get_parent(), global_position, linear_velocity.normalized())


func _on_hit(body: Node) -> void:
	if _spent or body == shooter or body in _spared:
		return
	if body is Kart:
		# The hit arrives in the middle of a physics step, when shapes can't
		# change, so the part comes off just after. A kart driven on another
		# device loses it there instead, when its own copy of the brick hits.
		if not body.remote:
			if homing:
				body.struck_by_homing.call_deferred(hit_roll(roll_seed, body.grid_slot))
			else:
				body.struck_by_cannon.call_deferred(linear_velocity)
		if not homing:
			CannonFx.bang.call_deferred(get_parent(), global_position)
		_use_up(not body.remote)
	elif body is BrickPile or body.get_parent() is BrickWall:
		# Dropped bricks and walls get blasted away, which uses the shot up.
		if homing:
			var push := linear_velocity.normalized() * BrickPile.HOMING_SPEED
			BrickPile.throw.call_deferred(body, push)
		else:
			BrickPile.blast(get_tree(), global_position, BrickPile.CANNON_REACH, BrickPile.CANNON_SPEED)
			CannonFx.bang.call_deferred(get_parent(), global_position)
		_use_up(get_parent().get("net") == null)


## It's hit something, so it goes. When it isn't `certain`, it's hidden first
## in case another device knocked it away (see HOLD_FOR).
func _use_up(certain: bool) -> void:
	_spent = true
	if certain:
		queue_free()
		return
	_age = 0.0
	visible = false
	# Shapes can't change in the middle of a physics step.
	set_deferred("freeze", true)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)


## Knocks every shot in the air within `reach` metres away from `from`'s
## shockwave. Returns [shot key, place, velocity] for each, for other devices
## to do the same with (see knock_away()).
static func blast(tree: SceneTree, from: Kart, reach: float) -> Array:
	var moves := []
	for shot: BrickShot in tree.get_nodes_in_group("gadget_shots"):
		var away := shot.global_position - from.global_position
		if shot._spent or away.length() > reach:
			continue
		away.y = 0.0
		var out := away.normalized() if away.length() > 0.1 else from.global_basis.x
		var velocity := out * KNOCK_SPEED + Vector3.UP * KNOCK_HOP
		shot.knock_away(from, shot.global_position, velocity)
		moves.append([shot.shot_key, shot.global_position, velocity])
	return moves


## The shot with this key in the air or hidden, or null.
static func find(tree: SceneTree, key: int) -> BrickShot:
	for shot: BrickShot in tree.get_nodes_in_group("gadget_shots"):
		if shot.shot_key == key and not shot.is_queued_for_deletion():
			return shot
	return null


## Thrown from `at` by `by`'s shockwave: it's after nobody now, falls like
## anything else and goes through `by`.
func knock_away(by: Kart, at: Vector3, velocity: Vector3) -> void:
	chasing = null
	_spent = false
	_spared.append(by)
	add_collision_exception_with(by)
	visible = true
	freeze = false
	collision_layer = Kart.LAYER_HAZARD
	collision_mask = Kart.LAYER_WORLD | Kart.LAYER_KARTS | Kart.LAYER_HAZARD
	gravity_scale = _air_gravity
	global_position = at
	linear_velocity = velocity
	angular_velocity = Vector3(velocity.z, 4.0, -velocity.x) * 0.5
	_age = LIFETIME - KNOCK_LIFETIME


func _physics_process(delta: float) -> void:
	_age += delta
	if _spent:
		if _age > HOLD_FOR:
			queue_free()
		return
	if _age > (HOMING_LIFETIME if chasing != null else LIFETIME):
		if not homing:
			get_parent().add_child(CannonFx.puff(global_position, 0.8, Color(0.6, 0.58, 0.55, 0.7), Color(0.5, 0.5, 0.5, 0.0), 0.5))
		queue_free()
		return
	if not homing:
		_trail(delta)
	# A homing brick turns toward the kart it's after, a little at a time.
	if chasing != null and is_instance_valid(chasing):
		var to := _homing_on() - global_position
		var heading := linear_velocity.normalized()
		var wanted := to.normalized()
		var turned := heading.slerp(wanted, minf(TURN * delta / maxf(heading.angle_to(wanted), 0.001), 1.0))
		linear_velocity = turned * HOMING_SPEED
		if chasing.hears_warnings and not chasing.remote:
			_warn(delta, to.length())


## Where a homing brick heads for: its kart, or with a split's island in
## the way, down the branch its kart is on, or the nearer one once its kart
## is past the split.
func _homing_on() -> Vector3:
	var at := chasing.global_position + chasing.global_basis.y * 0.5
	var race := get_parent()
	var track := (race.get("track") if race != null else null) as TrackPath
	if track == null or not track.has_splits or at.distance_to(global_position) > ISLAND_LOOK * 4.0:
		return at
	var mine := track.offset_of(global_position, _track_at, 40.0)
	_track_at = mine
	var theirs := track.offset_of(chasing.global_position, mine, 80.0)
	var gap := fposmod(theirs - mine, track.length)
	if gap > ISLAND_LOOK * 4.0:
		return at
	# The first spot between here and the kart where the road has parted.
	var ahead := 0.0
	var parted := -1.0
	while ahead < gap:
		if track.lanes_at(mine + ahead).size() > 1:
			parted = ahead
			break
		ahead += 2.0
	if parted < 0.0:
		return at
	var their_across := (chasing.global_position - track.point_at(theirs)).dot(track.right_at(theirs))
	var side := track.branch_of(theirs, their_across)
	if track.lanes_at(theirs).size() < 2:
		var my_across := (global_position - track.point_at(mine)).dot(track.right_at(mine))
		side = track.branch_of(mine, my_across)
	var aim := mine + minf(ISLAND_LOOK, gap)
	return track.point_at(aim) + track.right_at(aim) * track.branch_centre_at(aim, side) + track.up_at(aim) * 0.9


## Seconds to the next beep for this kart, or negative when it isn't a target.
func warning_for(kart: Kart) -> float:
	if chasing != kart or _spent or is_queued_for_deletion() or not kart.hears_warnings or kart.remote:
		return -1.0
	return maxf(0.0, _beep_wait)


## A soft beep for the person this brick's after, quicker and higher the
## closer it gets.
func _warn(delta: float, far: float) -> void:
	_beep_wait -= delta
	if _beep_wait > 0.0:
		return
	var near := 1.0 - clampf(far / BEEP_CLOSE, 0.0, 1.0)
	_beep_wait = lerpf(BEEP_FAR, BEEP_NEAR, near)
	beeps += 1
	if near >= 0.6 and chasing.sound != null and Sounds.audible() and not Sounds.hushed:
		var bus := AudioServer.get_bus_index(Sounds.bus_for("fx/homing_warning", false))
		if bus >= 0 and not AudioServer.is_bus_mute(bus):
			chasing.sound.warn()
	Sounds.play("fx/homing_warning", BEEP_LEVEL, lerpf(1.0, 1.3, near))


## The roll (0 to 1) for a homing brick seeded `roll_seed` hitting the kart in
## grid slot `slot`.
static func hit_roll(seed_: int, slot: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_, slot])
	return rng.randf()


## Fire and smoke left behind a flying cannonball, hot near the ball and
## going grey as it fades.
func _trail(delta: float) -> void:
	var speed := linear_velocity.length()
	# The flame points back the way it came, and shrinks as it slows.
	if speed > 1.0:
		var ahead := linear_velocity / speed
		var up := Vector3.UP if absf(ahead.y) < 0.95 else Vector3.RIGHT
		var stretch := clampf(speed / SPEED, 0.2, 1.0)
		_flame.global_transform = Transform3D(Basis.looking_at(ahead, up) * Basis.from_scale(Vector3(1.0, 1.0, stretch)), global_position)
	_flame.visible = speed > 4.0
	_trail_wait -= delta
	if _trail_wait > 0.0:
		return
	_trail_wait = TRAIL_EVERY
	if speed < 4.0:
		return
	# Smoke off the end of the flame that hangs about.
	var wobble := Vector3(sin(_age * 37.0), cos(_age * 29.0), sin(_age * 23.0)) * 0.12
	var behind := global_position - linear_velocity.normalized() * FLAME_LENGTH * 0.8
	get_parent().add_child(CannonFx.puff(behind + wobble, 0.6, Color(0.42, 0.4, 0.38, 0.7), Color(0.65, 0.65, 0.65, 0.0), 0.8, 1.8, Vector3.UP * 0.5))


## The kart just ahead of this one in the race, or null if it's in front. A
## kart that isn't in a race has nobody to chase.
static func _kart_ahead(from: Kart) -> Kart:
	# The race is asked without naming it, since Race needs the Game autoload
	# and the -s tests load karts without one.
	var race = from.get_parent()
	if race == null or not race.has_method("standings"):
		return null
	var order: Array = race.standings()
	for i in order.size():
		if order[i].kart == from:
			return order[i - 1].kart if i > 0 else null
	return null
