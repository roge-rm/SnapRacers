class_name KartSound
extends Node3D

## What a kart sounds like as it drives: its engine, its tires squealing when
## it slides, a rumble on grass and dirt, a splash in water, and (for the
## karts people drive) the wind. It also plays the knocks and crashes, and
## any one shot sound that should follow the kart around goes on it too (see
## Sounds.play_at).
##
## The engine is three loops of that kind of engine running (see
## sound/engine and EngineSound): low and high revs on the throttle and one
## off it. A kart with more than one engine sounds like its most powerful
## one, and a jet roars on top of whatever else it's got. The karts people
## drive are louder than the AI's, so a pack of karts doesn't drone.
##
## It's all worked out from what the kart's doing, so a kart driven over the
## network would sound the same.

## A local kart touched down after a jump, in metres per second towards its wheels.
signal landed(speed: float)

## The engine's level at full for a kart a person drives and for the rest,
## in dB, and how near the rest have to be to be heard at full.
const ENGINE_LEVEL := -11.5
const AI_ENGINE_LEVEL := -17.5
const UNIT_SIZE := 6.0
const AI_UNIT_SIZE := 4.0
## The wind's levels at full: the hiss and the low buffet.
const WIND_LEVEL := -11.0
const WIND_LOW_LEVEL := -14.0
## How hard a knock has to be to make a sound, and to be a crash, in newton
## seconds.
const BUMP := 180.0
const CRASH := 700.0
## Once a knock's made a sound, the next one waits this long.
const KNOCK_GAP := 0.25
## Ignore curbs, small hops and gentle landings.
const JUMP_TIME := 0.22
const LAND_SPEED := 3.5
## The splash of wheels rolling through water, at full.
const SPLASH_LEVEL := -3.0
## The plain skid has a sustained squeal, louder than the drift loops.
const SKID_LEVEL := -12.5
## A drift's tire sound: its level at full, seconds to fade in and out, and
## the surfaces' loops (anything else sounds like tarmac).
const DRIFT_LEVEL := -6.0
const DRIFT_IN := 0.15
const DRIFT_OUT := 0.3
const WHOOSH_LEVEL := -13.0
## A loop can't be heard past HEARD metres (see _loop()). A kart further than
## that and FAR_SPARE from every camera only keeps its sound up to date every
## FAR_EVERY seconds.
const HEARD := 80.0
const FAR_SPARE := 12.0
const FAR_EVERY := 0.1
const DRIFT_SURFACE := {
	"dirt": "dirt", "gravel": "dirt", "ash": "dirt", "mud": "dirt", "grass": "dirt", "shallows": "water",
	"snow": "snow", "ice": "snow",
}

var kart: Kart
## Whether a person drives this kart: they hear the wind and their engine
## is louder.
var wind := false:
	set(value):
		wind = value
		_fit_level()
## The engine's low, high and off loops.
var _engine: AudioStreamPlayer3D
var _engine_high: AudioStreamPlayer3D
var _engine_off: AudioStreamPlayer3D
var _engine_name := ""
var _revs: EngineSound
var _spool := 0.0
## Another device's kart's speed last frame and its guessed throttle.
var _remote_speed := 0.0
var _remote_gas := 0.0
var _wind_low: AudioStreamPlayer3D
## The wind's gusts: now, aiming for, and seconds before a new aim. Its own
## random numbers, so the race's are left alone.
var _gust := 0.0
var _gust_aim := 0.0
var _gust_wait := 0.0
var _rng := RandomNumberGenerator.new()
var _jet: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _skid_gain := 0.0
var _rumble: AudioStreamPlayer3D
var _splash: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _drift_soft: AudioStreamPlayer3D
var _drift_hard: AudioStreamPlayer3D
var _drift_surface := ""
var _drift_gain := 0.0
var _drift_pitch := 1.0
var _charge := 0.0
var _boost_pitch := 1.0
var _boosts_seen := 0
var _top_speed := 20.0
var _knock := 0.0
var _knock_wait := 0.0
var _waited := 0.0
var _warning_left := 0.0
var _warning_db := 0.0
var _air_time := 0.0
var _air_velocity := Vector3.ZERO
var _resets_seen := 0


func _init(owner_kart: Kart) -> void:
	kart = owner_kart
	name = "Sound"


func _ready() -> void:
	_rng.randomize()
	_engine = _loop(null, 0.0, Sounds.ENGINES_BUS)
	_engine_high = _loop(null, 0.0, Sounds.ENGINES_BUS)
	_engine_off = _loop(null, 0.0, Sounds.ENGINES_BUS)
	_jet = _loop(null, -2.0, Sounds.ENGINES_BUS)
	_skid = _loop(Sounds.stream("loop/skid"), SKID_LEVEL, Sounds.SLIDING_BUS)
	_drift_soft = _loop(null, DRIFT_LEVEL, Sounds.SLIDING_BUS)
	_drift_hard = _loop(null, DRIFT_LEVEL, Sounds.SLIDING_BUS)
	_boosts_seen = kart.boost_count
	_rumble = _loop(Sounds.stream("loop/rumble"), -4.0, Sounds.ROAD_BUS)
	_splash = _loop(Sounds.stream("loop/splash"), SPLASH_LEVEL, Sounds.ROAD_BUS)
	_wind = _loop(Sounds.stream("loop/wind"), WIND_LEVEL, Sounds.WIND_BUS)
	_wind_low = _loop(Sounds.stream("loop/wind_low"), WIND_LOW_LEVEL, Sounds.WIND_BUS)
	_fit_level()
	if kart.stats != null:
		refit(kart.stats)


func _exit_tree() -> void:
	# Stopped here, so nothing's left playing when the game closes.
	for player in find_children("*", "AudioStreamPlayer3D", false, false):
		player.stop()


## Picks the engine sound for the kart as it is now, after it's built or has
## lost or got back some parts.
static func engine_for(stats: KartStats) -> String:
	var best := ""
	var most := 0.0
	for info in stats.parts:
		if float(info.def.get("power", 0.0)) > most:
			most = float(info.def.get("power", 0.0))
			# A remodelled engine sounds like the one it was made from.
			best = info.def.get("sound", info.def.id)
	return best


func refit(stats: KartStats) -> void:
	if _engine == null:
		return
	_top_speed = maxf(stats.top_speed(), 5.0)
	var engine := engine_for(stats)
	if engine != _engine_name:
		_engine_name = engine
		_revs = EngineSound.new(engine) if engine != "" else null
	_set_stream(_engine, Sounds.stream("engine/%s_low" % engine) if engine != "" else null)
	_set_stream(_engine_high, Sounds.stream("engine/%s_high" % engine) if engine != "" else null)
	_set_stream(_engine_off, Sounds.stream("engine/%s_off" % engine) if engine != "" else null)
	_set_stream(_jet, Sounds.stream("engine/jet") if stats.thrust > 0.0 else null)


## A knock the kart just took (from Kart._feel_knocks). The hardest one in a
## frame makes the sound.
func knocked(amount: float) -> void:
	_knock = maxf(_knock, amount)


## Leave room for the closest warning beeps on the targeted kart.
func warn() -> void:
	_warning_left = 0.32


func _process(delta: float) -> void:
	_waited += delta
	if _waited < FAR_EVERY and _knock <= 0.0 and not wind and _far_off():
		return
	delta = _waited
	_waited = 0.0
	if _warning_left > 0.0:
		_warning_left = maxf(0.0, _warning_left - delta)
		_warning_db = move_toward(_warning_db, -3.0, 75.0 * delta)
	else:
		_warning_db = move_toward(_warning_db, 0.0, 12.0 * delta)
	var controls := kart.controls
	var throttle := controls.throttle if controls != null else 0.0
	var hushed := Sounds.hushed
	var velocity := kart.remote_velocity if kart.remote else kart.linear_velocity
	var speed := velocity.length()
	var grounded := 0
	for w in kart.wheels:
		if w.grounded:
			grounded += 1
	var on_ground := grounded >= 2
	if kart.remote:
		# Another device's kart doesn't send its throttle or wheels, so it's
		# guessed from its speed picking up or holding near the top.
		on_ground = true
		throttle = _remote_throttle(delta)
	_play_engine(delta, throttle, on_ground, hushed)
	var sideways := absf(velocity.dot(kart.global_basis.x))
	var skid := clampf((sideways - 1.5) / 5.0, 0.0, 1.0) if on_ground else 0.0
	var drifting := _drift(delta, velocity, speed, on_ground, hushed)
	# Smooth out the short bursts when the tires keep catching and letting go.
	if hushed or drifting or not on_ground:
		_skid_gain = 0.0
	else:
		_skid_gain = lerpf(_skid_gain, skid, 1.0 - exp(-delta * 18.0))
	_set_level(_skid, _skid_gain, SKID_LEVEL)
	_skid.pitch_scale = 0.87 + _skid_gain * 0.13
	# Wheels in water splash instead of rumbling.
	var wet := _wet() if on_ground else 0.0
	var rumble := kart.rough * (1.0 - wet) * clampf(speed / 6.0, 0.0, 1.0) if on_ground else 0.0
	_set_level(_rumble, 0.0 if hushed else rumble, -4.0)
	_set_level(_splash, 0.0 if hushed else wet * clampf(speed / 8.0, 0.0, 1.0), SPLASH_LEVEL)
	_splash.pitch_scale = 0.9 + 0.2 * clampf(speed / 25.0, 0.0, 1.0)
	_play_wind(delta, speed, on_ground, hushed)

	var landing := _landing(delta, on_ground, velocity)
	_knock_wait = maxf(_knock_wait - delta, 0.0)
	if _knock > BUMP and _knock_wait <= 0.0:
		_knock_wait = KNOCK_GAP
		var loud := clampf(_knock / CRASH, 0.3, 1.0)
		var level := linear_to_db(loud) - (0.0 if wind else 3.0)
		var pitch := lerpf(1.12, 0.92, loud) * _rng.randf_range(0.96, 1.04)
		Sounds.play_at("fx/crash" if _knock > CRASH else "fx/bump", self, level, pitch)
	elif landing > 0.0 and _knock_wait <= 0.0:
		var hard := smoothstep(LAND_SPEED, 14.0, landing)
		Sounds.play_at("fx/bump", self, lerpf(-15.0, -5.0, hard), lerpf(1.0, 0.75, hard), Sounds.ROAD_BUS)
	_knock = 0.0


## The springs may already have caught the kart by the first grounded frame.
## Use its last velocity in the air, and forget the fall on a reset.
func _landing(delta: float, on_ground: bool, velocity: Vector3) -> float:
	if not wind or kart.remote or kart.locked or kart.sinking_left > 0.0 or _resets_seen != kart.resets:
		_resets_seen = kart.resets
		_air_time = 0.0
	elif not on_ground:
		_air_time += delta
		_air_velocity = velocity
	elif _air_time > 0.0:
		var time := _air_time
		_air_time = 0.0
		var speed := -_air_velocity.dot(kart.global_basis.y)
		if time >= JUMP_TIME and speed >= LAND_SPEED:
			landed.emit(speed)
			return speed
	return 0.0


## Whether it's too far from every race camera to be heard.
func _far_off() -> bool:
	var cameras := get_tree().get_nodes_in_group("race_cameras")
	var here := kart.global_position
	var reach := HEARD + FAR_SPARE
	for camera: Node3D in cameras:
		if camera.global_position.distance_squared_to(here) < reach * reach:
			return false
	return not cameras.is_empty()


## How hard another device's kart seems to be on the throttle, from how
## its speed changes, smoothed.
func _remote_throttle(delta: float) -> float:
	var forward := kart.forward_speed
	var gain := (forward - _remote_speed) / maxf(delta, 0.001)
	_remote_speed = forward
	var want := 0.0
	if forward > 1.0 and (gain > 0.5 or (forward / _top_speed > 0.6 and gain > -2.0)):
		want = 1.0
	_remote_gas = lerpf(_remote_gas, want, 1.0 - exp(-delta * 5.0))
	return _remote_gas


## Another device's kart used a turbo (see NetRace), lasting `seconds`.
func boosted(seconds: float) -> void:
	if not Sounds.hushed:
		_boost(boost_size(seconds))


## The engine's three loops, from how it's running, and the jet's roar
## spooling up and down.
func _play_engine(delta: float, throttle: float, on_ground: bool, hushed: bool) -> void:
	var base := (ENGINE_LEVEL if wind else AI_ENGINE_LEVEL) + _warning_db
	# Keep the boost audible even when the engine has reached its top revs.
	var boosting := kart.boost_left > 0.0
	var lift := 1.0 + 0.03 * kart.boost_level if boosting else 1.0
	_boost_pitch = move_toward(_boost_pitch, lift, delta * (0.7 if boosting else 0.35))
	if _revs != null:
		_revs.step(delta, absf(kart.forward_speed) / _top_speed, throttle, on_ground, kart.locked, boosting)
		var gains := _revs.levels()
		var layers := [_engine, _engine_high, _engine_off]
		var made_at := [EngineSound.LOW, EngineSound.HIGH, EngineSound.OFF]
		for i in 3:
			layers[i].pitch_scale = clampf(_revs.pitch(made_at[i]) * _boost_pitch, 0.25, 3.0)
			_set_level(layers[i], 0.0 if hushed else gains[i], base, 0.01)
	_spool = lerpf(_spool, throttle, 1.0 - exp(-delta * (0.9 if throttle > _spool else 1.4)))
	_jet.pitch_scale = lerpf(0.7, 1.3, _spool) * _boost_pitch
	_set_level(_jet, 0.0 if hushed else lerpf(0.2, 1.0, _spool), base + 1.0, 0.01)


## The wind, rising with speed, in gusts at random times, and louder in the
## air with the wheels quiet.
func _play_wind(delta: float, speed: float, on_ground: bool, hushed: bool) -> void:
	if not wind:
		_run(_wind, false)
		_run(_wind_low, false)
		return
	_gust_wait -= delta
	if _gust_wait <= 0.0:
		_gust_aim = pow(_rng.randf(), 2.0)
		_gust_wait = _rng.randf_range(1.2, 5.0)
	_gust = lerpf(_gust, _gust_aim, 1.0 - exp(-delta * 1.2))
	var fast := clampf((speed - 6.0) / 24.0, 0.0, 1.0)
	var air := 1.4 if not on_ground else 1.0
	var amount := fast * fast * (0.7 + 0.5 * _gust) * air
	_set_level(_wind, 0.0 if hushed else amount, WIND_LEVEL + _warning_db)
	_wind.pitch_scale = 0.85 + 0.3 * fast + 0.08 * _gust
	_set_level(_wind_low, 0.0 if hushed else fast * (0.6 + 0.6 * _gust), WIND_LOW_LEVEL + _warning_db)
	_wind_low.pitch_scale = 0.9 + 0.2 * fast


## A person's engine carries further than an AI's.
func _fit_level() -> void:
	for player in [_engine, _engine_high, _engine_off, _jet]:
		if player != null:
			player.unit_size = UNIT_SIZE if wind else AI_UNIT_SIZE


## The tire sound of a drift, soft fading to hard with how hard and fast it
## slips, and the whoosh when its boost starts. Returns whether a drift is
## being heard, so the plain skid keeps quiet. Only played, never fed back
## into the kart.
func _drift(delta: float, velocity: Vector3, speed: float, on_ground: bool, hushed: bool) -> bool:
	var sideways := absf(velocity.dot(kart.global_basis.x))
	var slipping := (sideways > 3.0) if kart.remote else kart.sliding
	var want := slipping and on_ground and not hushed
	var before := _drift_gain
	_drift_gain = move_toward(_drift_gain, 1.0 if want else 0.0, delta / (DRIFT_IN if want else DRIFT_OUT))
	if not kart.remote and kart.boost_count != _boosts_seen:
		_boosts_seen = kart.boost_count
		if kart.boost_level > 0 and not hushed:
			_boost(boost_size(kart.boost_given))
	if _drift_gain <= 0.0:
		_charge = 0.0
		if before > 0.0:
			_drift_soft.stop()
			_drift_hard.stop()
		return false
	var surface := _drift_surface_now()
	if surface != _drift_surface or before <= 0.0:
		if before <= 0.0:
			_drift_pitch = _rng.randf_range(0.95, 1.05)
		_drift_surface = surface
		_set_stream(_drift_soft, Sounds.stream("loop/drift_%s_soft" % surface))
		_set_stream(_drift_hard, Sounds.stream("loop/drift_%s_hard" % surface))
	var slip := clampf(sideways / 7.0, 0.0, 1.0) * (0.5 + 0.5 * clampf(speed / 20.0, 0.0, 1.0))
	var loud := _drift_gain * (0.45 + 0.55 * slip)
	var level := DRIFT_LEVEL - (0.0 if wind else 3.0)
	var angle := slip * PI * 0.5
	_drift_soft.volume_db = level + linear_to_db(maxf(loud * cos(angle), 0.0001))
	_drift_hard.volume_db = level + linear_to_db(maxf(loud * sin(angle), 0.0001))
	# The held slide climbs in pitch, then holds that note through the tail.
	if want and wind:
		_charge = kart.slide_charge()
	var pitch := _drift_pitch * (0.92 + 0.16 * slip + 0.13 * _charge)
	_drift_soft.pitch_scale = pitch
	_drift_hard.pitch_scale = pitch
	for player in [_drift_soft, _drift_hard]:
		if not player.playing and player.stream != null and Sounds.audible():
			player.play(_rng.randf() * player.stream.get_length())
	return true


## How big a boost of this many seconds is, 0 to 1: a short drift boost
## (0.6 s) is near 0, a turbo (1.6 s) about half and a big turbo (2.8 s) 1.
static func boost_size(seconds: float) -> float:
	return clampf((seconds - 0.4) / 2.4, 0.0, 1.0)


## A boost's sound: a rush of air for its size, a turbo's roar over the
## middling and big ones and a thump under the big ones, each picked from a
## few and pitched at random so no two are the same.
func _boost(size: float) -> void:
	var tier := 1 if size < 0.2 else (2 if size < 0.5 else 3)
	var air := "fx/boost_air_%d_%d" % [tier, _rng.randi_range(1, 3)]
	Sounds.play_at(air, self, WHOOSH_LEVEL + lerpf(-2.0, 3.0, size) + _rng.randf_range(-1.5, 1.5), _rng.randf_range(0.9, 1.12) * (1.05 - 0.1 * size))
	if size >= 0.2:
		var roar := "fx/boost_roar_%d" % _rng.randi_range(1, 3)
		Sounds.play_at(roar, self, lerpf(-15.0, -7.0, size) + _rng.randf_range(-1.5, 1.5), _rng.randf_range(0.88, 1.1))
	if size >= 0.45:
		var thump := "fx/boost_thump_%d" % _rng.randi_range(1, 2)
		Sounds.play_at(thump, self, lerpf(-12.0, -6.0, size) + _rng.randf_range(-1.0, 1.0), _rng.randf_range(0.9, 1.1))


## How much the grounded wheels are in water, from 0 to 1: shallows or a
## deep puddle are 1.
func _wet() -> float:
	var total := 0.0
	var count := 0
	for w in kart.wheels:
		if w.grounded:
			total += _wet_wheel(w)
			count += 1
	return total / count if count > 0 else 0.0


func _wet_wheel(w: Kart.Wheel) -> float:
	return clampf(maxf(w.wade / TrackBuilder.SHALLOWS_WADE, w.water), 0.0, 1.0)


## Which set of drift loops the drive wheels are on.
func _drift_surface_now() -> String:
	for w in kart.wheels:
		if w.driven and w.grounded:
			if w.snow > 0.05:
				return "snow"
			if _wet_wheel(w) > 0.3:
				return "water"
			return DRIFT_SURFACE.get(w.surface, "tarmac")
	return _drift_surface if _drift_surface != "" else "tarmac"


func _loop(stream: AudioStream, level: float, bus: String) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = bus
	player.volume_db = level
	player.unit_size = 6.0
	player.max_distance = HEARD
	add_child(player)
	return player


func _set_stream(player: AudioStreamPlayer3D, stream: AudioStream) -> void:
	if player.stream == stream:
		return
	player.stop()
	player.stream = stream


## Sets a loop's loudness, 0 to 1, pausing it when it's silent so it costs
## nothing.
func _set_level(player: AudioStreamPlayer3D, amount: float, level: float, quietest := 0.02) -> void:
	_run(player, amount >= quietest)
	if amount >= quietest:
		player.volume_db = level + linear_to_db(amount)


## Plays a loop or pauses it. A loop only ever starts playing once it's meant
## to be heard, since one started and paused straight away still plays for a
## moment, which behind the splash screen was every kart at once.
##
## The pause is only changed when it needs to be. In a browser, unpausing a
## sound starts it again from a fresh copy of the whole thing.
func _run(player: AudioStreamPlayer3D, on: bool) -> void:
	if player.stream == null:
		return
	if not on:
		if player.playing and not player.stream_paused:
			player.stream_paused = true
		return
	if not player.playing:
		if not Sounds.audible():
			return
		# From a random place, so karts with the same loop don't line up.
		player.play(_rng.randf() * player.stream.get_length())
	if player.stream_paused:
		player.stream_paused = false
