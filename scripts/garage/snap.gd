class_name Snap
extends RefCounted

## Where a part can go onto a kart by its connectors, for the garage. It's
## kept apart from anything on screen so it can be tested on its own.
##
## A spot is one of the kart's connectors with nothing joined to it yet:
## { "type", "at", "axis", "part", "index", "along", "step" }, in the fine
## unit in the kart's space (see Connectors.placed). Bars, axles and the other
## lines have a spot every SPOT_EVERY steps along them.
##
## A way on is one way a part can go onto a spot: { "place", "own", "cost" },
## with "own" the part's own connector spot that meets it, in the part's own
## space. Ways on that have been checked also say whether the part "fits"
## there without going through anything.

## Every this many steps along a line is a spot, a quarter of a stud apart.
## Slide moves a part this far along a line too.
const SPOT_EVERY := 5
const SLIDE := 5.0
## What turning a part from how it's turned now costs, against how far its
## middle is from where it's wanted, in the fine unit. Turning it is a lot
## worse.
const TURN_COST := 1000.0
## The spots a wheel goes on by its hub: axles and pins, nothing else.
const WHEEL_HOLDS := { "axle": true, "pin": true }
## A wheel goes on as near the middle of an axle as it fits when the axle is
## no longer than this, in the fine unit, like a fork's between its arms or
## the pin on a kart's axle plate. On a longer one it goes where it's put.
const SHORT_AXLE := 60.0


## Every spot on the kart that something could join.
static func open_spots(design: KartDesign) -> Array:
	var all := []
	var by_key := {}
	for i in design.parts.size():
		for c in Connectors.placed(design.parts[i].id, KartDesign.place_of(design.parts[i])):
			c["part"] = i
			var key := Connectors.key_of(c.at)
			if not by_key.has(key):
				by_key[key] = []
			by_key[key].append(c)
			all.append(c)
	var out := []
	for c in all:
		if c.step % SPOT_EVERY != 0:
			continue
		var taken := false
		for other in by_key[Connectors.key_of(c.at)]:
			if other.part != c.part and Connectors.meet(c, other):
				taken = true
				break
		if not taken:
			out.append(c)
	return out


## The spots on the kart this part could go onto by one of its connectors.
## `open` is open_spots() for the kart, if it's already been worked out.
static func spots_for(design: KartDesign, id: String, open: Variant = null) -> Array:
	var types := {}
	var all: Array = open if open != null else open_spots(design)
	if KartDesign.is_wheel(id):
		return all.filter(func(s: Dictionary) -> bool: return WHEEL_HOLDS.has(s.type))
	for c in Connectors.of(id):
		for t in Connectors.PAIRS.get(c.type, {}):
			types[t] = true
	return all.filter(func(s: Dictionary) -> bool: return types.has(s.type))


## How the part's connector and the spot have to line up to join: "facing",
## "along", "any", or "" if they don't go together.
static func how(own: Dictionary, spot: Dictionary) -> String:
	return Connectors.PAIRS.get(own.type, {}).get(spot.type, "")


static func is_bike_fork(id: String) -> bool:
	return id.begins_with("b_") and "_fork" in id


## Every way the part can go onto the spot, best first: turned as near as it
## can be to `keep`, then with its middle as near as it can be to `near`, seen
## along the spot's axis. So a part goes on the way it's already turned,
## centred over the spot you picked.
static func ways(id: String, spot: Dictionary, keep: Basis, near: Vector3) -> Array:
	var out := []
	var middle := PartCatalog.fine_size(id) * 0.5
	var turns := Grid.turns()
	var wheel := KartDesign.is_wheel(id)
	if wheel:
		# Wheels keep their axles across the kart, and only go on by their hub.
		turns = turns.filter(func(turn: Basis) -> bool: return absf(turn.x.x) >= 0.99)
		if not WHEEL_HOLDS.has(spot.type):
			return out
	for own in Connectors.placed(id, Transform3D.IDENTITY):
		if own.step % SPOT_EVERY != 0:
			continue
		if wheel and own.type != "hub":
			continue
		var join := how(own, spot)
		if join == "":
			continue
		for turn in turns:
			var axis: Vector3 = turn * own.axis
			if join == "facing" and axis.dot(spot.axis) > -0.99:
				continue
			if join == "along" and absf(axis.dot(spot.axis)) < 0.99:
				continue
			var place := Transform3D(turn, spot.at - turn * own.at)
			var off: Vector3 = place * middle - near
			off -= spot.axis * off.dot(spot.axis)
			out.append({ "place": place, "own": own, "cost": off.length() + TURN_COST * apart(turn, keep) })
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cost < b.cost)
	return out


## The best way the part goes onto the spot, turned as near as it can be to
## `keep` (see ways() and best()). A wheel on a short axle goes as near the
## middle of it as it fits, wherever along it the spot is, if the whole
## wheel is on the axle there, and the way it
## gives back says the spot it ended up on as "spot".
static func way_on(design: KartDesign, id: String, spot: Dictionary, keep: Basis) -> Dictionary:
	var near: Vector3 = spot.at
	if spot.type == "socket" and spot.get("part", -1) >= 0 and is_bike_fork(id):
		var frame: Dictionary = design.parts[spot.part]
		if frame.id.begins_with("b_") and "frame" in frame.id:
			near = _fork_mount_middle(frame, spot)
	var choices := ways(id, spot, keep, near)
	if choices.is_empty() or not KartDesign.is_wheel(id) or spot.get("part", -1) < 0:
		return best(design, id, choices)
	var other: Dictionary = design.parts[spot.part]
	var line: Dictionary = Connectors.of(other.id)[spot.index]
	var length: float = line.get("length", 0.0)
	if length > SHORT_AXLE:
		return best(design, id, choices)
	# Moved along the axle by whole steps, so the hub stays on its spots,
	# nearest the middle first. Step 0 is where you pointed.
	var first: Dictionary = choices[0]
	var mid: Vector3 = spot.at + spot.axis * (length * 0.5 - spot.along)
	var wheel_mid: Vector3 = first.place * (PartCatalog.fine_size(id) * 0.5)
	var off: float = (mid - wheel_mid).dot(spot.axis)
	var shifts := []
	var reach := ceili(length + PartCatalog.fine_size(id).x)
	for k in range(-reach, reach + 1):
		shifts.append(k)
	# Two as near the middle go to the one nearer where you pointed.
	shifts.sort_custom(func(a: int, b: int) -> bool:
		var da := absf(a - off)
		var db := absf(b - off)
		return da < db if not is_equal_approx(da, db) else absi(a) < absi(b))
	# Only where the whole wheel is on the axle, so one wider than a pin
	# goes on as before.
	var start: float = (spot.at - spot.axis * spot.along).dot(spot.axis)
	var half: float = PartCatalog.fine_size(id).x * 0.5
	var centred := []
	for k in shifts:
		var place := Transform3D(first.place.basis, first.place.origin + spot.axis * float(k))
		var at: float = (place * (PartCatalog.fine_size(id) * 0.5)).dot(spot.axis) - start
		if at - half < -Connectors.NEAR or at + half > length + Connectors.NEAR:
			continue
		if not KartDesign.joined({ "id": id, "place": place }, other):
			continue
		if not KartDesign.in_area(id, place, KartDesign.lift_for(id, place)):
			continue
		var on := spot.duplicate()
		on.at = spot.at + spot.axis * float(k)
		on.along = spot.along + float(k)
		centred.append({ "place": place, "own": first.own, "cost": 0.0, "spot": on })
	if centred.is_empty():
		return best(design, id, choices)
	var way := best(design, id, centred)
	if not way.fits:
		var plain := best(design, id, choices)
		if plain.fits:
			return plain
	return way


## The two sockets at the head of a bike frame centre the axle.
static func _fork_mount_middle(frame: Dictionary, spot: Dictionary) -> Vector3:
	var sockets := Connectors.of(frame.id)
	var anchor: Vector3 = sockets[spot.index].at
	var across := Vector3.RIGHT * Grid.STUD_FINE
	for socket in sockets:
		if socket.type != "socket":
			continue
		var offset: Vector3 = socket.at - anchor
		if offset.distance_to(across) < Connectors.NEAR or offset.distance_to(-across) < Connectors.NEAR:
			return spot.at + KartDesign.place_of(frame).basis * (offset * 0.5)
	return spot.at


## How far apart two turns are, 0 for the same up to 4 for opposite.
static func apart(a: Basis, b: Basis) -> float:
	return 3.0 - (a.x.dot(b.x) + a.y.dot(b.y) + a.z.dot(b.z))


## The first of these ways on where the part fits, or the first of them
## anyway if it doesn't fit anywhere. Empty if there are none. A part that
## goes under the floor fits if the whole kart can go up (see
## KartDesign.fits_lifted).
static func best(design: KartDesign, id: String, choices: Array) -> Dictionary:
	# Only the parts near one of the ways on can be in the way.
	var area := AABB()
	for i in choices.size():
		var box := KartDesign.fine_box(id, choices[i].place)
		area = box if i == 0 else area.merge(box)
	var near := design.only_near(area.grow(0.1))
	# A way on under the floor fits if the kart can go up to make room.
	var room := -1
	for way in choices:
		var lift := KartDesign.lift_for(id, way.place)
		if lift > 0 and room < 0:
			room = design.headroom()
		if lift > 0 and lift > room:
			continue
		if near.fits_place(id, way.place, -1, lift):
			way["fits"] = true
			return way
	if choices.is_empty():
		return {}
	var first: Dictionary = choices[0]
	first["fits"] = false
	return first


## The way on by the next of the part's own connectors after the one it's on
## now, kept turned the same if it can be. Empty if there's no other.
static func next_way(design: KartDesign, id: String, spot: Dictionary, way: Dictionary) -> Dictionary:
	var count := Connectors.of(id).size()
	var now: int = way.own.index
	var choices := ways(id, spot, way.place.basis, spot.at).filter(func(w: Dictionary) -> bool: return w.own.index != now)
	choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var after_a := posmod(a.own.index - now - 1, count)
		var after_b := posmod(b.own.index - now - 1, count)
		return after_a < after_b if after_a != after_b else a.cost < b.cost)
	return best(design, id, choices)


## The part turned a quarter turn about the joint, staying on the same spot.
## Empty if it can't be.
static func turned(design: KartDesign, id: String, spot: Dictionary, way: Dictionary) -> Dictionary:
	var basis := exact(Basis(spot.axis, -PI * 0.5) * way.place.basis)
	return _turned_to(design, id, spot, way, basis)


## The part turned over, staying on the same spot. Empty if it only goes on
## one way up there.
static func flipped(design: KartDesign, id: String, spot: Dictionary, way: Dictionary) -> Dictionary:
	var over := Vector3.RIGHT if absf(spot.axis.x) < 0.5 else Vector3.UP
	var basis := exact(Basis(over, PI) * way.place.basis)
	return _turned_to(design, id, spot, way, basis)


static func _turned_to(design: KartDesign, id: String, spot: Dictionary, way: Dictionary, basis: Basis) -> Dictionary:
	var middle: Vector3 = way.place * (PartCatalog.fine_size(id) * 0.5)
	var choices := ways(id, spot, basis, middle).filter(func(w: Dictionary) -> bool: return apart(w.place.basis, basis) < 0.01)
	return best(design, id, choices)


## Whether the part slides along this joint, like a clip on a bar or a wheel
## on an axle.
static func slides(spot: Dictionary, way: Dictionary) -> bool:
	return how(way.own, spot) == "along"


## The part slid along the joint a quarter of a stud, or back to the start
## once it gets to the end. It comes with the spot it's on now.
static func slid(design: KartDesign, id: String, spot: Dictionary, way: Dictionary) -> Dictionary:
	var other: Dictionary = design.parts[spot.part]
	var step: Vector3 = spot.axis * SLIDE
	var place: Transform3D = way.place
	var moved := 1.0
	if KartDesign.joined({ "id": id, "place": Transform3D(place.basis, place.origin + step) }, other):
		place.origin += step
	else:
		# Past the end, so back to the other end.
		moved = 0.0
		for i in 400:
			var back := Transform3D(place.basis, place.origin - step)
			if not KartDesign.joined({ "id": id, "place": back }, other):
				break
			place = back
			moved -= 1.0
	var on := spot.duplicate()
	on.at = spot.at + step * moved
	return { "place": place, "own": way.own, "cost": 0.0, "fits": design.fits_lifted(id, place), "spot": on }


## The nearest of the 24 turns to this one.
static func exact(basis: Basis) -> Basis:
	var all := Grid.turns()
	var best_turn: Basis = all[0]
	var best_apart := INF
	for turn in all:
		var a := apart(turn, basis)
		if a < best_apart:
			best_apart = a
			best_turn = turn
	return best_turn


## Where a part would go as the mirror image of one at `place`, across
## `middle`, the middle of the kart from side to side in the fine unit (see
## KartDesign.middle). Parts can't really be mirrored, so its twin is turned
## to look like it: the same, end for end. A wheel's twin is turned round
## instead, so its outside faces out on both sides (see facing_out).
static func mirror_place(id: String, place: Transform3D, middle: float) -> Transform3D:
	var width := middle * 2.0
	var size := PartCatalog.fine_size(id)
	var across := Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3(width, 0.0, 0.0))
	var own := Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3(size.x, 0.0, 0.0))
	if KartDesign.is_wheel(id):
		own = Transform3D(Basis.from_scale(Vector3(1.0, 1.0, -1.0)), Vector3(0.0, 0.0, size.z))
	var twin := across * place * own
	var quarter_turns: int = PartCatalog.get_part(id).get("mirror_quarter_turn", 0)
	if quarter_turns != 0:
		var turn := Basis(Vector3.UP, quarter_turns * PI * 0.5)
		var centre := size * 0.5
		twin *= Transform3D(turn, centre - turn * centre)
	return Transform3D(exact(twin.basis), twin.origin)


## A wheel turned `basis`, turned round if it has to be so its outside (its
## own left, -X) faces away from the middle of the kart, for a wheel going on
## at `x` across. One within a stud of the middle, like a bike's, stays as
## it is, so it doesn't turn round as it slides along its axle.
static func facing_out(basis: Basis, x: float, middle: float) -> Basis:
	var right := x > middle + Grid.STUD_FINE
	var left := x < middle - Grid.STUD_FINE
	if (right and basis.x.x < 0.0) or (left and basis.x.x > 0.0) or not (right or left):
		return basis
	return Basis.from_scale(Vector3(-1.0, 1.0, -1.0)) * basis
