class_name NetRace
extends Node

## The part of a race that happens over the network (see NetSession).
##
## Every kart belongs to one device: people's karts to their own phones, and
## the AI karts to the host. A device drives its own karts and sends where
## they are about twenty times a second. Everyone else's are remote karts
## (see Kart.remote), shown a tenth of a second behind their updates so
## there are always two to blend between, which keeps them smooth when
## updates arrive unevenly. If one's late, the kart carries on the way it was
## going for a moment.
##
## What happens to a kart is sent as it happens: parts coming off, repairs,
## resets, gadgets, power-up boxes it takes and scenery it breaks, so its
## wreckage, bubble and bricks show up everywhere and a box is gone for all.
## Only a kart's own device decides whether it was hit, so a brick that
## misses on one screen and hits on another hurts it once, where it counts.
## The device whose kart uses a shockwave decides which traps and shots it
## knocks away, and the host says where each trap comes to rest.
##
## The host decides when karts finish, so everyone agrees on the order, and
## ends the race once everyone's home.

const SEND_EVERY := 0.05
## Bluetooth carries a lot less, so karts are sent half as often over it, and
## shown further behind to make up for it.
const SEND_EVERY_BLUETOOTH := 0.1
## How far behind its updates a remote kart is shown, in seconds.
const BEHIND := 0.1
## How long a remote kart carries on by itself when its updates stop.
const GUESS_FOR := 0.3
const BEHIND_BLUETOOTH := 0.2
## After the first person finishes, the race ends anyway after this long.
const WAIT_FOR_LAST := 90.0
## The host's peer id.
const HOST := 1
const END_AFTER := 4.0

var race: Race
var session: NetSession
var setup: Dictionary
## Each kart's slot, with the Racer and who drives it.
var racers := {}
var owners := {}
## Updates for each remote kart: [when it came, state].
var _updates := {}
var _send_in := 0.0
var _clock := 0.0
var _first_home := -1.0
var _all_home := -1.0
var _ended := false
## Whether it's over Bluetooth.
var _slow := false


func _init(for_race: Race, for_session: NetSession) -> void:
	race = for_race
	session = for_session
	setup = session.setup
	name = "NetRace"


func add(slot: int, racer: Race.Racer, owner: int) -> void:
	racers[slot] = racer
	owners[slot] = owner
	var kart := racer.kart
	if owner != session.my_id():
		kart.remote = true
		_updates[slot] = []
		return
	kart.parts_lost.connect(func(indices: Array[int]) -> void: session.kart_event.rpc(slot, "lost", indices))
	kart.repaired.connect(func() -> void: session.kart_event.rpc(slot, "repaired", null))
	# It sends how long it's a ghost for, so it's one on every screen through
	# its hold.
	kart.was_reset.connect(func() -> void: session.kart_event.rpc(slot, "reset", kart.ghost_left))
	# It sends what it went into. Older copies of the game ignore it and splash.
	kart.splashed.connect(func(what: String) -> void: session.kart_event.rpc(slot, "splash", what))
	kart.gadget_used.connect(func(kind: String) -> void: session.kart_event.rpc(slot, "gadget", kind))
	kart.shoved_trap.connect(func(move: Array) -> void: send_knocked(kart, [move], []))
	kart.towed.connect(func(to: Kart) -> void: session.kart_event.rpc(slot, "tow", _slot_of_kart(to)))
	kart.took_box.connect(func(box: int) -> void: session.kart_event.rpc(slot, "box", box))
	kart.broke_barrier.connect(func(crossing: int, arm: int, velocity: Vector3) -> void:
		session.kart_event.rpc(slot, "barrier", [crossing, arm, velocity.x, velocity.y, velocity.z]))
	kart.broke_scenery.connect(func(group: int, at: Vector3, velocity: Vector3) -> void:
		session.kart_event.rpc(slot, "broke", [group, at.x, at.y, at.z, velocity.x, velocity.y, velocity.z]))


func _slot_of_kart(kart: Kart) -> int:
	for slot in racers:
		if racers[slot].kart == kart:
			return slot
	return -1


func _kart_in(slot: int) -> Kart:
	return racers[slot].kart if racers.has(slot) and is_instance_valid(racers[slot].kart) else null


func slot_of(racer: Race.Racer) -> int:
	for slot in racers:
		if racers[slot] == racer:
			return slot
	return -1


func _ready() -> void:
	_slow = session.multiplayer.multiplayer_peer is BluetoothPeer
	# The host decides when dropped things go, and tells everyone.
	race.dropped.deciding = session.is_host()
	if session.is_host():
		race.dropped.send = func(changes: PackedInt32Array) -> void: session.drops_changed.rpc(changes)
		race.dropped.send_place = func(key: int, place: Transform3D, falling: bool) -> void: session.drop_placed.rpc(key, place, falling)
	session.race_ready(self)


## Tells everyone what a kart driven here knocked away with a shockwave or
## its shield.
func send_knocked(kart: Kart, traps: Array, shots: Array) -> void:
	session.kart_event.rpc(_slot_of_kart(kart), "knocked", [traps, shots])


## Whether these are [key, place, velocity] with places of type `place_type`,
## no broken numbers and nothing faster than `fastest` m/s.
static func _good_moves(moves: Variant, place_type: int, fastest: float) -> bool:
	if not moves is Array:
		return false
	for move: Variant in moves:
		if not move is Array or move.size() != 3 or not move[0] is int or typeof(move[1]) != place_type or not move[2] is Vector3:
			return false
		if not move[1].is_finite() or not move[2].is_finite() or move[2].length() > fastest + 0.1:
			return false
		# Patches are never stretched or squashed.
		if move[1] is Transform3D and not move[1].basis.is_conformal():
			return false
		if move[1] is Transform3D and absf(move[1].basis.determinant() - 1.0) > 0.1:
			return false
	return true


## The host says go, and the countdown starts.
func go() -> void:
	race.net_go = true


func _physics_process(delta: float) -> void:
	_clock += delta
	_send_in -= delta
	if _send_in <= 0.0:
		_send_in = SEND_EVERY_BLUETOOTH if _slow else SEND_EVERY
		# A host that drives no kart, like a dedicated server, still says how
		# far the weather's built up.
		if session.is_host() and not owners.values().has(HOST):
			session.build_up.rpc(Puddles.steps_of(race.build_up))
		for slot in racers:
			if owners[slot] == session.my_id() and is_instance_valid(racers[slot].kart):
				var state: PackedFloat32Array = racers[slot].kart.net_state()
				# The host's train clock rides along (see Race.train_clock),
				# and how far the weather's built up in STEPs (see
				# Race.build_up), a whole number so it comes through exactly.
				if session.is_host():
					state.append(race.train_clock.now)
					state.append(Puddles.steps_of(race.build_up))
				session.kart_state.rpc(slot, state)
	for slot in _updates:
		_show(slot)
	if session.is_host():
		_referee(delta)


func got_state(sender: int, slot: int, state: PackedFloat32Array) -> void:
	if owners.get(slot, -1) != sender or not _updates.has(slot) or state.size() < 12:
		return
	# A broken update would put the kart nowhere, so it's left out.
	for value in state:
		if not is_finite(value):
			return
	if Vector4(state[3], state[4], state[5], state[6]).length_squared() < 0.5:
		return
	if sender == HOST and state.size() > 12 and not session.is_host():
		race.train_clock.from_host(state[12], _lag())
		if state.size() > 13:
			got_build_up(int(state[13]))
	var list: Array = _updates[slot]
	list.append([_clock, state])
	while list.size() > 8:
		list.pop_front()


## How far the host says the weather's built up, in Puddles.STEPs.
func got_build_up(steps: int) -> void:
	if not session.is_host():
		race.build_up = maxf(race.build_up, Puddles.from_steps(clampi(steps, 0, Puddles.steps_of(1.0))))


## Half the round trip to the host in seconds, where the connection knows it,
## so a client's train clock can allow for how long the host's took to come.
func _lag() -> float:
	var peer := session.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer != null:
		var host := peer.get_peer(HOST)
		if host != null:
			return host.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) * 0.0005
	return 0.0


## Puts a remote kart where its updates say it was a moment ago.
func _show(slot: int) -> void:
	var list: Array = _updates[slot]
	if list.is_empty() or not is_instance_valid(racers[slot].kart):
		return
	var at := _clock - (BEHIND_BLUETOOTH if _slow else BEHIND)
	var before: Array = list[0]
	var after: Array = list[0]
	for u in list:
		if u[0] <= at:
			before = u
		else:
			after = u
			break
	var s: PackedFloat32Array = before[1]
	var pos := Vector3(s[0], s[1], s[2])
	var rot := Quaternion(s[3], s[4], s[5], s[6]).normalized()
	var vel := Vector3(s[7], s[8], s[9])
	var steer := s[10]
	if after != before and after[0] > before[0]:
		var t := clampf((at - before[0]) / (after[0] - before[0]), 0.0, 1.0)
		var e: PackedFloat32Array = after[1]
		pos = pos.lerp(Vector3(e[0], e[1], e[2]), t)
		rot = rot.slerp(Quaternion(e[3], e[4], e[5], e[6]).normalized(), t)
		vel = vel.lerp(Vector3(e[7], e[8], e[9]), t)
		steer = lerpf(steer, e[10], t)
	elif at > before[0]:
		# Nothing newer yet, so it carries on the way it was going.
		pos += vel * minf(at - before[0], GUESS_FOR)
	var last: PackedFloat32Array = list[-1][1]
	racers[slot].kart.show_net_state(Transform3D(Basis(rot), pos), vel, steer, last[11])


## What a "splash" event's data says the kart went into: a type from
## PaintedAreas.TYPES that sinks or burns, or "water" for anything else,
## including none from an older copy of the game.
static func splash_kind(data: Variant) -> String:
	if data is String and PaintedAreas.effect_of(data) != "":
		return data
	return "water"


func got_event(sender: int, slot: int, kind: String, data: Variant) -> void:
	if owners.get(slot, -1) != sender or not racers.has(slot):
		return
	var kart: Kart = racers[slot].kart
	if not is_instance_valid(kart):
		return
	match kind:
		"lost":
			var indices: Array[int] = []
			indices.assign(data)
			kart.lose_parts(indices)
		"repaired":
			kart.repair_now()
		"reset":
			Sounds.play_at("fx/reset", kart.sound)
			kart.start_ghost(clampf(float(data), 0.0, Kart.RESET_GHOST_TIME) if data is float else Kart.RESET_GHOST_TIME)
		"splash":
			kart.show_splash(splash_kind(data))
		"tow":
			var to := _kart_in(int(data))
			if to != null:
				var rope := TowRope.new()
				rope.from = kart
				rope.to = to
				race.add_child(rope)
		"box":
			if race.boxes != null:
				race.boxes.take(int(data))
		"broke":
			var damage := WorldDamage.in_tree(get_tree())
			if damage != null and data is Array and data.size() == 7:
				damage.break_at(int(data[0]), Vector3(data[1], data[2], data[3]), Vector3(data[4], data[5], data[6]))
		"barrier":
			var crossings: Array = race.builder.crossings
			if data is Array and data.size() == 5 and int(data[0]) >= 0 and int(data[0]) < crossings.size():
				crossings[int(data[0])].break_arm(int(data[1]), Vector3(data[2], data[3], data[4]))
		"knocked":
			if data is Array and data.size() == 2 and _good_moves(data[0], TYPE_TRANSFORM3D, BrickTrap.SHOCK_SPEED) and _good_moves(data[1], TYPE_VECTOR3, Vector2(BrickShot.KNOCK_SPEED, BrickShot.KNOCK_HOP).length()):
				race.take_knocked(kart, data[0], data[1])
		"gadget":
			var noise: String = Kart.GADGET_SOUNDS.get(str(data), "")
			if noise != "":
				Sounds.play_at(noise, kart.sound)
			match str(data):
				"turbo":
					if kart.sound != null: kart.sound.boosted(Kart.TURBO_TIME)
				"big_turbo":
					if kart.sound != null: kart.sound.boosted(Kart.BIG_TURBO_TIME)
				"triple_turbo":
					if kart.sound != null: kart.sound.boosted(Kart.TRIPLE_TURBO_TIME)
				"shield":
					kart.show_net_state(kart.global_transform, kart.remote_velocity, kart.steer_angle, Kart.SHIELD_TIME)
				"cannon":
					race.add_child(BrickShot.fire(kart))
				"homing":
					race.add_child(BrickShot.fire(kart, true))
				"ghost":
					kart.start_ghost()
				"lightning":
					race.strike_from(kart)
					if kart.sound != null: kart.sound.boosted(Kart.ZAP_BURST)
				"shockwave":
					race.shockwave_from(kart)
				"wall":
					race.add_child(BrickWall.drop_behind(kart))
				"spikes":
					race.add_child(BrickTrap.drop_behind(kart, "spikes"))
				"dropper":
					for brick in BrickPile.drop_behind(kart):
						race.add_child(brick)
				"marbles":
					race.add_child(BrickTrap.drop_behind(kart))


## The host's word on what karts dropped: worn down or gone.
func got_drops(changes: PackedInt32Array) -> void:
	if not session.is_host():
		race.dropped.take_changes(changes)


## The host's word on where a patch a shockwave slid ended up.
func got_drop_place(key: int, place: Transform3D, falling: bool) -> void:
	if not session.is_host() and place.is_finite():
		race.dropped.take_place(key, place, falling)


## The host's word that a kart's finished, and when.
func got_finish(slot: int, time: float) -> void:
	if not racers.has(slot):
		return
	var progress: RaceProgress = racers[slot].progress
	progress.finished = true
	progress.finish_time = time


## Someone's left, so their karts go.
func forget(peer: int) -> void:
	for slot in owners.keys():
		if owners[slot] != peer:
			continue
		var racer: Race.Racer = racers[slot]
		race.drop_racer(racer)
		if is_instance_valid(racer.kart):
			racer.kart.queue_free()
		racers.erase(slot)
		owners.erase(slot)
		_updates.erase(slot)


## The host watches for karts finishing, and ends the race once all the
## people are home (or it's been going on long after the first of them).
func _referee(delta: float) -> void:
	if _ended or not race.started:
		return
	var people_home := true
	for slot in racers:
		var racer: Race.Racer = racers[slot]
		if racer.progress.finished and not racer.get_meta("told", false):
			racer.set_meta("told", true)
			session.finished.rpc(slot, racer.progress.finish_time)
		var human: bool = setup.entries[slot].get("human", false)
		if human:
			if racer.progress.finished and _first_home < 0.0:
				_first_home = race.time
			if not racer.progress.finished:
				people_home = false
	if people_home and _all_home < 0.0:
		_all_home = race.time
	var long_after := _first_home >= 0.0 and race.time - _first_home > WAIT_FOR_LAST
	if (_all_home >= 0.0 and race.time - _all_home > END_AFTER) or long_after:
		_ended = true
		session.end_race(race.standings().map(func(r): return r.name))
