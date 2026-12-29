class_name RaceCamera
extends Camera3D

## One person's camera in a race or a test drive. It has several views, and
## the camera button (or V, M, or a controller's Back button) goes through
## them:
## - Chase and far chase follow from behind, one close and one further back
##   and higher up. They swing around to follow the way the kart is actually
##   moving, so a slide looks like a slide.
## - First person is from the driver's eyes, looking over their hands on the
##   steering wheel. Their own head is left out of this camera's view. The
##   kart stays solid, so in a cab you see the dashboard and the glass.
## - Hood sits just outside the windshield, looking forward over the nose.
## - Bumper is low down on the nose of the kart.
## - Overhead looks straight down from high above, turned so the kart always
##   points up the screen.
## - TV cameras stand beside the track and cut from one to the next as the
##   kart goes by, like a race on TV.
##
## Holding look back turns the view around. In first person it sits behind
## the head looking down the road behind. Hood looking back is the same
## height at the tail, behind wings and the rest. When you cross the line
## the camera circles your kart for a moment, then follows behind it
## while the AI drives you home.

signal view_changed(view: String)

const VIEWS := ["chase", "far", "driver", "hood", "bumper", "overhead", "tv"]
const NAMES := {
	"chase": "Chase",
	"far": "Far chase",
	"driver": "First person",
	"hood": "Hood",
	"bumper": "Bumper",
	"overhead": "Overhead",
	"tv": "TV cameras",
}
## How far behind the back of the kart and how far above it each chase view
## sits, in metres.
const CHASE := { "chase": [1.9, 1.5], "far": [4.4, 2.7] }
const CHASE_FOV := 70.0
## Leave room either side of the tail for the road in a narrow view.
const FRAME_WIDTH := 0.68
const FOLLOW := 6.0
## How quickly the chase cameras swing around behind the kart as it turns.
## Too slow and the kart seems late to turn in and late to straighten up.
const SWING := 12.0
## How much of the way the kart is moving, instead of the way it's pointing,
## the chase cameras look along, so a slide still looks like a slide.
const FOLLOW_SLIDE := 0.3
const LOOK_HEIGHT := 0.9
## How far above the ground under it a chase camera keeps, in metres.
const ABOVE_GROUND := 1.0
## First person looking back: metres behind the eyes and up, so the camera
## starts behind the head instead of from the eyes looking backwards.
const LOOK_BACK_BEHIND := 0.5
const LOOK_BACK_UP := 0.1
const OVERHEAD_HEIGHT := 16.0
## How far apart the TV cameras are along the track, how far out from the
## middle of the road, and how high.
const TV_SPACING := 70.0
const TV_OUT := 14.0
const TV_HEIGHT := 4.5
const ORBIT_TIME := 5.0
const ORBIT_RADIUS := 6.0
## The render layer (counting from 1) the first person's driver's head is on,
## so their own first person camera can leave it out (see Kart.head_layer).
## The next person's is the one after.
const FIRST_HEAD_LAYER := 13

var target: Kart
## The track, for the TV cameras. A test drive has none, so no TV cameras.
var track: TrackPath
## How high the ground is at an x and z, on a course with rolling ground, so
## the chase cameras stay above it. Unset on flat courses and test drives.
var ground: Callable
## Whose controls to read for looking back and changing view.
var input: LocalPlayerInput
var view := "chase"
## The render layer of this person's own driver's head, or 0 for none.
var head_layer := 0
## Only the single local player's camera can have a mirror.
var mirror_available := false
var finished := false

var _up := Vector3.UP
## Where the chase camera sits around the kart, eased toward where it wants to be.
var _chase_offset := Vector3.ZERO
## A single dip on landing and a push forward on impact, in metres.
var _dip := 0.0
var _push := 0.0
var _resets := 0
var _looking_back := false
var _orbit_left := 0.0
var _orbit_angle := 0.0
var _after_orbit := ""
var _tv_spots: Array[Vector3] = []
var _tv_offsets: Array[float] = []
var _tv_at := -1
var _offset := -1.0


static func head_layer_of(person: int) -> int:
	return FIRST_HEAD_LAYER + person



func _ready() -> void:
	add_to_group("race_cameras")
	top_level = true
	fov = 70.0
	near = 0.05
	if track != null:
		_place_tv_cameras()
	if target != null:
		target.parts_lost.connect(_hit)
		if target.sound != null:
			target.sound.landed.connect(_landed)
	_show_view()


## Moves on to the next view.
func next_view() -> void:
	_orbit_left = 0.0
	var views := _views()
	set_view(views[(views.find(view) + 1) % views.size()])
	view_changed.emit(view)


func set_view(which: String) -> void:
	view = which if _views().has(which) else "chase"
	_show_view()
	snap()


## Circles the kart for a moment, then follows behind it.
func finish() -> void:
	finished = true
	_orbit_left = ORBIT_TIME
	_orbit_angle = 0.0
	_after_orbit = "far"
	_show_view()


func _views() -> Array:
	return VIEWS if track != null else VIEWS.filter(func(v): return v != "tv")


func _show_view() -> void:
	# Leave out your own head in first person looking forward, and nowhere
	# else. The kart itself stays solid.
	if head_layer > 0:
		var inside := view == "driver" and _orbit_left <= 0.0 and not _looking_back
		set_cull_mask_value(head_layer, not inside)
	fov = 75.0 if view in ["driver", "hood", "bumper"] else CHASE_FOV


func _physics_process(delta: float) -> void:
	if target == null:
		return
	if input != null:
		if input.take_view_press():
			next_view()
		if input.take_mirror_press() and mirror_available and not finished:
			Game.set_rear_view_mirror(not Game.rear_view_mirror())
		var back := input.look_back
		if back != _looking_back:
			_looking_back = back
			snap()
	if _orbit_left > 0.0:
		_orbit_left -= delta
		_orbit(delta)
		if _orbit_left <= 0.0:
			set_view(_after_orbit)
		return
	if _resets != target.resets:
		snap()
		reset_physics_interpolation()
		return
	if not _fixed_to_kart():
		_move(delta)


## First person, hood and bumper are fixed to the kart, so they're placed
## after the physics step has moved it, each time the screen's drawn. Placed
## before it, they'd always be a step behind, and the steering wheel would
## shake.
func _process(_delta: float) -> void:
	if target != null and _orbit_left <= 0.0 and _fixed_to_kart():
		_move(0.0, true)


func _fixed_to_kart() -> bool:
	return view in ["driver", "hood", "bumper"]


## Puts the camera straight where it should be, without easing into it.
func snap() -> void:
	_show_view()
	if target == null:
		return
	_resets = target.resets
	_dip = 0.0
	_push = 0.0
	_move(0.0, true)


func _move(delta: float, instantly := false) -> void:
	var blend := 1.0 if instantly else 1.0 - exp(-FOLLOW * delta)
	match view:
		"driver", "hood", "bumper":
			var at := target.eye_point()
			if view == "bumper":
				# Looking back, it's the back bumper's view instead.
				at = target.to_global(target.rear_bumper_point() if _looking_back else target.bumper_point())
			elif view == "hood":
				at = target.to_global(target.rear_hood_point() if _looking_back else target.hood_point())
			elif view == "driver" and _looking_back:
				# Behind the head, looking down the road behind.
				var from := target.global_basis.orthonormalized()
				at += from.z * LOOK_BACK_BEHIND + from.y * LOOK_BACK_UP
			var turn := target.global_basis.orthonormalized()
			if _looking_back:
				turn = turn.rotated(turn.y, PI)
			global_transform = Transform3D(turn, at)
		"overhead":
			var heading := _heading(Vector3.UP)
			if _looking_back:
				heading = -heading
			var middle := target.global_position + heading * 3.0
			var wanted := middle + Vector3.UP * OVERHEAD_HEIGHT
			global_position = global_position.lerp(wanted, blend)
			look_at(global_position + Vector3.DOWN, heading)
		"tv":
			_tv()
		_:
			_chase(CHASE[view][0] + target.tail_length(), CHASE[view][1], delta, instantly)


## The way the kart's going, flat across `up`.
func _heading(up: Vector3) -> Vector3:
	var facing := -target.global_basis.z
	if target.linear_velocity.length() > 3.0:
		facing = facing.lerp(target.linear_velocity.normalized(), FOLLOW_SLIDE)
	facing -= up * facing.dot(up)
	if facing.length() < 0.01:
		return Vector3.FORWARD
	return facing.normalized()


## The chase camera keeps its vertical field of view. Work out the distance
## to the tail from the width of the view at that depth.
static func setback(width: float, aspect: float) -> float:
	var across := 2.0 * tan(deg_to_rad(CHASE_FOV * 0.5)) * maxf(aspect, 0.55)
	return clampf(width / (FRAME_WIDTH * across) - float(CHASE.chase[0]), 0.0, 2.4)


func _landed(speed: float) -> void:
	_dip = clampf(speed * 0.018, 0.0, 0.22)


func _hit(_parts: Array[int]) -> void:
	_push = 0.20


func _chase(distance: float, height: float, delta: float, instantly: bool) -> void:
	var room := setback(target.width(), get_viewport().get_visible_rect().size.aspect())
	distance += room
	height += room * 0.52
	if not _looking_back and not finished:
		# Open up gently from 30 to 120 km/h, with a little more for a turbo.
		var angle := CHASE_FOV + 3.0 * smoothstep(8.0, 33.0, target.forward_speed)
		if target.boost_left > 0.0 and target.forward_speed > 0.0:
			angle += 3.0
		fov = angle if instantly else lerpf(fov, angle, 1.0 - exp(-6.0 * delta))
		height -= _dip
		distance -= _push
		_dip *= exp(-9.0 * delta)
		_push *= exp(-9.0 * delta)
	var wanted_up := Vector3.UP
	if target.sticking:
		wanted_up = target.global_basis.y.normalized()
	# I lerp this instead of using slerp. Slerp between two almost equal
	# directions works out a rotation axis from almost nothing, and Godot
	# complains that it isn't normalised.
	var blended := _up.lerp(wanted_up, 1.0 if instantly else 1.0 - exp(-4.0 * delta))
	if blended.length_squared() > 0.0001:
		_up = blended.normalized()
	var facing := _heading(_up)
	# Looking back, it sits in front of the kart and looks back over it, down
	# the road behind, to see who's coming.
	var side := -1.0 if not _looking_back else 1.0
	# Only where it sits around the kart eases in, and not where the kart is,
	# so it stays the same distance behind however fast the kart goes.
	var wanted := facing * distance * side + _up * height
	_chase_offset = wanted if instantly else _chase_offset.lerp(wanted, 1.0 - exp(-SWING * delta))
	global_position = target.global_position + _chase_offset
	# Keep above the ground on crests and in cuttings, but not on a loop or
	# wall ride, where it follows the kart round.
	if ground.is_valid() and not target.sticking:
		var lowest := float(ground.call(global_position.x, global_position.z)) + ABOVE_GROUND
		if global_position.y < lowest:
			global_position.y = lowest
	var aim := target.global_position + _up * LOOK_HEIGHT
	if _looking_back:
		aim = target.global_position - facing * 12.0 + _up * 0.5
	look_at(aim, _up)


func _orbit(delta: float) -> void:
	_orbit_angle += delta * 0.6
	var around := Vector3(cos(_orbit_angle), 0.0, sin(_orbit_angle)).rotated(Vector3.UP, target.global_rotation.y)
	global_position = target.global_position + around * ORBIT_RADIUS + Vector3.UP * 2.2
	look_at(target.global_position + Vector3.UP * 0.6, Vector3.UP)


## Cameras beside the track, on alternate sides, TV_HEIGHT above the road or
## the ground there, whichever is higher.
func _place_tv_cameras() -> void:
	var count := maxi(int(track.length / TV_SPACING), 4)
	for i in count:
		var at := track.length * i / count
		var side := 1.0 if i % 2 == 0 else -1.0
		var spot := track.point_at(at) + track.right_at(at) * side * (track.width * 0.5 + TV_OUT) + Vector3.UP * TV_HEIGHT
		# Never inside a hill or a cutting's bank beside the road.
		spot.y = maxf(spot.y, track.ground_height(spot.x, spot.z) + TV_HEIGHT)
		_tv_spots.append(spot)
		_tv_offsets.append(at)


## Watches from whichever TV camera is just ahead of the kart, zoomed in to
## keep it a good size however far away it is.
func _tv() -> void:
	_offset = track.offset_of(target.global_position, _offset, 40.0)
	var count := _tv_spots.size()
	var which := int(fposmod(_offset + TV_SPACING * 0.4, track.length) / track.length * count) % count
	_tv_at = which
	global_position = _tv_spots[which]
	var to_kart := target.global_position + Vector3.UP * 0.5 - global_position
	if to_kart.length() > 0.5:
		look_at(target.global_position + Vector3.UP * 0.5, Vector3.UP)
		fov = clampf(rad_to_deg(2.0 * atan(5.0 / to_kart.length())), 12.0, 70.0)
