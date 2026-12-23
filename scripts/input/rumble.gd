class_name Rumble
extends Node

## Shakes one local player's controller for what their own kart does. Hits,
## landings and bumps are short, harder the harder they are. Sliding, curbs
## and driving off the road are faint and carry on. It goes under that
## player's LocalPlayerInput, and only while they're using their controller.
##
## It stops at once when the race pauses or their menu opens, when they
## finish or leave, and when the controller changes or comes unplugged.

## A change of speed in one physics step, in m/s, that's a hit, and one
## that's as strong as it gets. Tires and springs alone stay under the first.
const HIT_FROM := 1.6
const HIT_MOST := 9.0
## How long it has to be in the air to land, in seconds, and how fast it comes
## down, in m/s, for the softest and hardest landing.
const AIR_TIME := 0.2
const LAND_FROM := 1.0
const LAND_MOST := 9.0
## How much a wheel's load jumps in a step, against what it carries standing
## still, to be a bump.
const BUMP_FROM := 2.0
const BUMP_MOST := 7.0
## The strong motor for the hardest hit, landing and bump, 0 to 1.
const HIT := 0.8
const LAND := 0.6
const BUMP := 0.25
const LOST_PART := 0.5
## The light motor while sliding, on a curb and off the road at speed.
const SLIDE := 0.14
const KERB := 0.12
const OFF_ROAD := 0.12
const OFF_ROAD_SPEED := 14.0
## The least time between calls to the engine for hits, and for the rest, in
## seconds. A call for the rest lasts a bit longer than the wait for the next.
const HIT_GAP := 0.15
const STEADY_EVERY := 0.2
const STEADY_LASTS := 0.3

var input: LocalPlayerInput
## What shakes a controller and stops it, for tests to listen in on.
var start: Callable = Input.start_joy_vibration
var stop: Callable = Input.stop_joy_vibration

var _kart: Kart
## The controller that's been told to shake, or -1.
var _device := -1
var _since := INF
## The hit going on, as the light and strong motors, and what's left of it.
var _hit := Vector2.ZERO
var _hit_left := 0.0
var _part_lost := false
## Set when the kart's been moved, so the jump isn't taken for a hit.
var _skip := true
var _velocity := Vector3.ZERO
var _air := 0.0
var _resets := 0
var _loads := {}
var _kerbs := {}


func _physics_process(delta: float) -> void:
	_since += delta
	_hit_left = maxf(_hit_left - delta, 0.0)
	if _kart != input.kart:
		_follow(input.kart)
	if _device != -1 and _device != input.joypad:
		quiet()
	if not _wanted():
		quiet()
		_skip = true
		return
	if _kart.resets != _resets:
		_resets = _kart.resets
		_skip = true
		quiet()
	var strength := _knock(delta)
	var steady := _steady()
	if strength > 0.0:
		var hit := Vector2(strength * 0.5, strength)
		if _hit_left <= 0.0 or hit.y > _hit.y:
			if _since >= HIT_GAP or _hit_left <= 0.0:
				_hit = hit
				_hit_left = lerpf(0.08, 0.25, strength)
				_shake(_hit.max(steady), _hit_left)
				return
	if _since < STEADY_EVERY:
		return
	if steady != Vector2.ZERO:
		_shake(steady.max(_hit) if _hit_left > 0.0 else steady, STEADY_LASTS)
	elif _device != -1 and _hit_left <= 0.0:
		quiet()


func _shake(motors: Vector2, seconds: float) -> void:
	_device = input.joypad
	_since = 0.0
	start.call(_device, motors.x, motors.y, seconds)


## Stops the controller, if it's been shaking.
func quiet() -> void:
	_hit_left = 0.0
	if _device != -1:
		stop.call(_device)
		_device = -1


func _wanted() -> bool:
	return Game.rumble() and input.joypad >= 0 and input.pad_in_use and input.camera_controls_enabled \
		and is_instance_valid(_kart) and _kart.controls == input.controls and not _kart.locked and _kart.sinking_left <= 0.0


func _follow(kart: Kart) -> void:
	_kart = kart
	_skip = true
	if kart != null:
		_resets = kart.resets
		kart.parts_lost.connect(func(_indices: Array[int]) -> void: _part_lost = true)


## How hard the kart's just been hit, landed or bumped, 0 for not at all.
func _knock(delta: float) -> float:
	var velocity := _kart.linear_velocity
	var change := (velocity - _velocity + Vector3.UP * KartStats.gravity() * delta).length()
	var falling := -_velocity.dot(_kart.global_basis.y)
	_velocity = velocity
	var grounded := false
	var jolt := 0.0
	for w in _kart.wheels:
		grounded = grounded or w.grounded
		var load := w.load / maxf(w.standing_load, 1.0)
		jolt = maxf(jolt, load - float(_loads.get(w.index, load)))
		_loads[w.index] = load
	var flew := _air
	_air = 0.0 if grounded else _air + delta
	var lost := _part_lost
	_part_lost = false
	if _skip:
		_skip = false
		_air = 0.0
		return 0.0
	var out := LOST_PART if lost else 0.0
	if change > HIT_FROM:
		out = maxf(out, lerpf(0.25, HIT, clampf(inverse_lerp(HIT_FROM, HIT_MOST, change), 0.0, 1.0)))
	if grounded and flew > AIR_TIME:
		if falling > LAND_FROM:
			out = maxf(out, lerpf(0.15, LAND, clampf(inverse_lerp(LAND_FROM, LAND_MOST, falling), 0.0, 1.0)))
	elif jolt > BUMP_FROM:
		out = maxf(out, lerpf(0.1, BUMP, clampf(inverse_lerp(BUMP_FROM, BUMP_MOST, jolt), 0.0, 1.0)))
	return out


## The faint shake that carries on, as the light and strong motors.
func _steady() -> Vector2:
	var out := Vector2.ZERO
	var on_kerb := false
	for w in _kart.wheels:
		on_kerb = on_kerb or w.kerb_travel != float(_kerbs.get(w.index, w.kerb_travel))
		_kerbs[w.index] = w.kerb_travel
	if _air > 0.0:
		return out
	if _kart.sliding:
		out.x = SLIDE
	if on_kerb:
		out.x = maxf(out.x, KERB)
	if _kart.off_road > 0.0:
		var rough := _kart.off_road * clampf(absf(_kart.forward_speed) / OFF_ROAD_SPEED, 0.0, 1.0) * OFF_ROAD
		if rough > 0.02:
			out = out.max(Vector2(rough, rough * 0.5))
	return out


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_EXIT_TREE, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		quiet()
