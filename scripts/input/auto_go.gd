class_name AutoGo
extends RefCounted

## Automatic GO: holds GO for the player, who only steers and brakes. It
## works on the player's own controls after they're read, so the kart and the
## network see an ordinary driver.
##
## The brake lets go of GO, so it slows, stops and then reverses. A short tap
## of it while steering keeps GO on, which slides the kart the same as GO and
## the brake together. Pushing against something for a while, it backs up a
## little with the wheels turned so the nose comes round the way you're
## steering.

## How long the brake can be down, in seconds, and still slide the kart.
## Held longer it only brakes.
const SLIDE_TAP := 0.35
const SLIDE_STEER := 0.2
## Slower than this, in m/s, for this many seconds with GO on is stuck.
const STUCK_SPEED := 0.7
const STUCK_AFTER := 1.5
## How long it backs up, in seconds.
const BACK_UP := 1.2
## The wait after being put back on the track, in seconds.
const SETTLE := 0.5
const BRAKE_FROM := 0.05

var _brake_time := 0.0
var _stuck := 0.0
var _backing := 0.0
var _settling := 0.0


## The kart's just been put back on the track.
func settle() -> void:
	clear()
	_settling = SETTLE


func clear() -> void:
	_brake_time = 0.0
	_stuck = 0.0
	_backing = 0.0


func backing_up() -> bool:
	return _backing > 0.0


## Whether it may drive: not before the start, while sinking or resetting,
## or once the race has given the kart to the AI at the finish.
static func may_drive(kart: Kart, controls: KartControls) -> bool:
	return is_instance_valid(kart) and kart.controls == controls and not kart.locked and kart.sinking_left <= 0.0 and not controls.reset


## Adds GO to this step's controls, or backs up when stuck.
func apply(kart: Kart, controls: KartControls, delta: float) -> void:
	if not may_drive(kart, controls):
		clear()
		return
	_settling = maxf(_settling - delta, 0.0)
	if _settling > 0.0:
		return
	if controls.brake > BRAKE_FROM:
		_stuck = 0.0
		_backing = 0.0
		_brake_time += delta
		var fast := kart.sliding or kart.forward_speed > Kart.SLIDE_SPEED
		if fast and _brake_time <= SLIDE_TAP and controls.brake > 0.5 and absf(controls.steer) > SLIDE_STEER:
			controls.throttle = 1.0
		return
	_brake_time = 0.0
	# The player's own GO always drives forward.
	if _backing > 0.0 and controls.throttle <= 0.0:
		_backing -= delta
		controls.brake = 1.0
		controls.steer = -controls.steer
		return
	_backing = 0.0
	controls.throttle = 1.0
	if kart.linear_velocity.length() < STUCK_SPEED and kart.wheels.any(func(w: Kart.Wheel) -> bool: return w.grounded):
		_stuck += delta
		if _stuck > STUCK_AFTER:
			_stuck = 0.0
			_backing = BACK_UP
	else:
		_stuck = 0.0
