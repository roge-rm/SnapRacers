class_name AITrafficPlanner
extends RefCounted

## Tries a few road lines and checks the whole move against moving karts.
## All distances are metres in the road frame, times are seconds. Across the
## road they're measured from the driver's own line (see AIDriver.line_at()),
## so karts on the line through a bend count as in the same lane.
## The plan checks each line this often over its horizon, in seconds, and
## takes the karts as moving straight between.
const SAMPLE := 0.3
## A line in line with a kart until this close to the horizon follows it.
const STAYS_SLACK := 0.15
const HOLD_FOR := 1.2
const EDGE := 0.65
## Racecraft, scaled by AIDriver.racecraft. A bend this close, in seconds
## at its speed plus BEND_SEE metres, decides the passing side: the inside
## wins, and the outside only goes with OUTSIDE_SPEED m/s more than the kart
## it's passing. Up to SLIP_GAP metres behind a kart on a straight with more
## than SLIP_LEFT seconds to go, it tucks in to slipstream.
const BEND_SEE := 30.0
const BEND_TIME := 3.0
const OUTSIDE_SPEED := 4.0
const SLIP_GAP := 16.0
const SLIP_LEFT := 2.5
## A pass that gains nothing for this long, plus up to BEATEN_MORE seconds
## more the better its racecraft, or that drops back BEATEN_BACK metres from
## the closest it got, is beaten, and it tucks back in behind. Alongside it
## never gives up for lack of gain.
const BEATEN_AFTER := 1.5
const BEATEN_MORE := 1.5
const BEATEN_BACK := 4.0
## It commits to a pass on a side once its nose is this many metres from
## the kart's tail. Further back it's only setting the pass up.
const COMMIT_GAP := 3.0
## Closing on it this many m/s or more is reason enough to commit anywhere.
const CLOSING := 0.5
## Or able to go this many m/s quicker than it with the road clear.
const QUICKER := 1.5
## A committed rival that drops out of sight (round a tight bend, say) is
## still the rival for this long, in seconds.
const MISSING_FOR := 0.6
## How long it trusts another kart's sideways drift to carry on, in seconds.
const SIDE_SEE := 0.8
## A kart below OBSTACLE_SPEED m/s or OBSTACLE_SHARE of its own speed, or
## facing more than 60 degrees off the road, is driven round, not followed.
const OBSTACLE_SPEED := 5.0
const OBSTACLE_SHARE := 0.45
const OBSTACLE_HEADING := 0.5
## Pulling out round one, it creeps forward at up to PULL_OUT_SPEED m/s
## while there's room to steer out (see _pull_room()), and never closer than
## PULL_OUT_GAP metres from its nose to that kart's tail.
const PULL_OUT_SPEED := 3.0
const PULL_OUT_GAP := 0.6
## It reckons on turning out at PULL_OUT_RADIUS metres at that speed (see
## _pull_room()). Stopped too close to turn out, it backs up first, swinging
## its nose out, if there's BACK_UP_ROOM metres clear behind.
const PULL_OUT_RADIUS := 2.5
const BACK_UP_ROOM := 2.5
## Alongside on the inside into a bend, a driver with this much racecraft
## or more counts on up to LATE_INSIDE more braking for it, more for
## aggressive ones.
const LATE_RACECRAFT := 0.6
const LATE_INSIDE := 0.12
## After getting past on the inside it keeps that side for this long, times
## its racecraft, so the kart it passed can't cut back underneath.
const COVER_FOR := 1.6
## Waiting to pass, it sits this share of the two karts' widths to the side
## it plans to pass on, to look past and be ready to go.
const PEEK := 0.35
## Defending, it moves this far toward the inside, for a kart this close
## behind and a bend coming up within DEFEND_TIME seconds.
const DEFEND_MOVE := 2.5
const DEFEND_BEHIND := 10.0
const DEFEND_TIME := 2.5
## Following, it keeps this many seconds more gap at the speed it's going,
## and this much more after a knock while it's shaken (see AIDriver.shaken).
const FOLLOW_TIME := 0.08
const SHAKEN_TIME := 0.25
const SHAKEN_ROOM := 0.5
## From this many metres before a split, it plans every time it drives
## while it's outside its branch's side of the road.
const SPLIT_SEE := 40.0
## What a line over a trap costs in score, more than lines ever differ by.
const TRAP_COST := 200.0
## Karts behind within this many metres, plus as far as they could close up
## over a plan, count as traffic (see _traffic()). It's more than any gap
## the plan, defending or contact checks look back over.
const KEEP_BEHIND := 20.0
var target := NAN
var speed_limit := INF
var queueing := false
## Whether the line it's taking pulls out from close behind a stopped or very
## slow kart, so it steers hard out at a crawl (see AIDriver._drive()).
var pulling_out := false
## Whether it's stopped too close behind that kart to steer out round it, and
## backs up first, with nobody close behind.
var back_up := false
var contact: Kart
var contact_left := 0.0
var _hold := 0.0
var _cooldown := 0.0
var _contact_gap := INF
## The kart it's following or passing, how long it's been behind it, the
## side it's committed to passing on (1 right, -1 left, 0 none), how long
## until it tries again after a beaten pass, and its closest gap so far.
var _rival: Kart
var _behind_for := 0.0
var pass_side := 0
var _retry := 0.0
var _best_gap := INF
var _stall := 0.0
## The next bend: how far ahead it starts and which way it turns, 1 right.
var _bend := Vector2(INF, 0.0)
## The bend it's defended (where it starts along the track), the line it
## took and how many times it's defended, for the tests.
var _defended := NAN
var _defend_line := NAN
var _defending := false
var defends := 0
## Passes it's started, made (got past its rival), beaten (gave up) and
## lost (the rival got away), and of the started ones how many went for
## the inside of the next bend and how many pulled out of a slipstream,
## for the tests and tools/stock-karts/ai_laps.gd.
var attempts := 0
var made := 0
var beaten := 0
var lost := 0
var inside_moves := 0
var slip_pulls := 0
var fakes := 0
var _rival_ahead := INF
var _was_slipping := false
## How long its committed rival has been out of sight, whether it's already
## dummied one way this pass, the side it plans to pass on before it
## commits (1 right, -1 left), and how much more braking it counts on into
## the next bend (see AIDriver._drive()).
var _missing := 0.0
var _counting := false
var _faked := false
var plan_side := 0
var brake_bonus := 1.0
## After a pass on the inside: how long it keeps covering and the line it holds.
var _cover_left := 0.0
var _cover_line := NAN
## The road's edges from its line when it last planned (see held()).
var _lane := Vector2(NAN, NAN)
## On a split, how many lanes there were where it was and where it was
## aiming, and its branches, when it last planned (see held()).
var _parts := Vector2i.ZERO
var _branches := PackedInt32Array()


func plan(ai: AIDriver, preferred: float, delta: float, wall_line := NAN) -> float:
	var kart := ai.kart
	var track := ai.track
	var right := track.right_at(ai.offset)
	var forward := track.forward_at(ai.offset)
	var here := (kart.global_position - track.point_at(ai.offset)).dot(right) - ai.line_at(ai.offset)
	var speed := maxf(kart.linear_velocity.dot(forward), 0.0)
	var front := _front(kart)
	var width := kart.width()
	var margin := EDGE + (1.0 - minf(kart.stats.control, 1.0)) * 0.6 + (1.0 - kart.weather_grip) * 0.5
	# The road's edges from its line where it's aiming, or on a split its
	# own branch's.
	var mine := ai.line_at(ai._aim_or_here())
	var lane := ai.lane_at(ai._aim_or_here(), width * 0.5 + margin)
	var low := minf(lane.x - mine, 0.0)
	var high := maxf(lane.y - mine, 0.0)
	_lane = Vector2(low, high)
	_parts = _parts_now(ai)
	_branches = ai.branches.duplicate()
	preferred = clampf(preferred, low, high)
	if is_finite(wall_line):
		wall_line = clampf(wall_line, low, high)
	_hold = maxf(_hold - delta, 0.0)
	_cooldown = maxf(_cooldown - delta, 0.0)
	var horizon := clampf(ai.traffic_planning, 1.0, 3.0)
	var decel := braking(ai)
	var reach := maxf(speed * horizon + 12.0, speed * speed / (2.0 * decel) + speed * ai.traffic_reaction + 12.0)
	var traffic := _traffic(ai, reach)
	# Contact belongs to one short pass. A spin, injury or loss of progress ends it.
	if is_instance_valid(contact):
		contact_left -= delta
		var found := false
		for body: Dictionary in traffic:
			if body.kart == contact:
				var gap: float = body.ahead
				found = contact_left > 0.0 and gap > -body.back - front and gap < _contact_gap + 0.05 and _contact_safe(ai, body, traffic)
				_contact_gap = gap
				break
		if not found:
			_end_contact(ai)
	else:
		contact = null
	_bend = _next_bend(ai, speed)
	var rival := _find_rival(ai, traffic, here, speed, horizon)
	_follow(ai, rival, delta, here)
	# Running in to a jump or a loop it keeps to its line, so no racecraft.
	var plain := ai._jump_run_in or ai._loop_within(AIDriver.LOOP_AHEAD)
	_cover_left = maxf(_cover_left - delta, 0.0)
	if plain:
		rival = {}
		_defending = false
		_cover_left = 0.0
	else:
		preferred = _defend(ai, traffic, preferred, here, speed, low, high)
		# Just past on the inside, it holds that side to shut the door.
		if _cover_left > 0.0 and not _defending:
			preferred = clampf(_cover_line, low, high)
	if not rival.is_empty() and pass_side == 0:
		plan_side = _plan_side(ai, rival)
	elif rival.is_empty():
		plan_side = 0
	if not rival.is_empty() and pass_side != 0:
		_dummy(ai, rival)
		_to_inside(ai, rival, speed)
		# The kart ahead has shut the side it was going for against the edge
		# before it got alongside: it goes for the other side.
		var need: float = (width + rival.width) * 0.5 + ai.traffic_clearance + 0.25
		var spot: float = rival.across + pass_side * need
		var other: float = rival.across - pass_side * need
		if rival.ahead > front + rival.back and (spot < low - 0.3 or spot > high + 0.3) and other > low - 0.3 and other < high + 0.3:
			pass_side = -pass_side
			_stall = 0.0
	var choices: Array[float] = [preferred, clampf(here, low, high)]
	if is_finite(target):
		choices.append(clampf(target, low, high))
	var furthest := minf(reach, speed * horizon + 15.0)
	for body: Dictionary in traffic:
		var ahead: float = body.ahead
		if ahead < -body.back - front or ahead > furthest:
			continue
		var need: float = (width + body.width) * 0.5 + ai.traffic_clearance + 0.25
		var middle: float = body.across
		choices.append(clampf(middle - need, low, high))
		choices.append(clampf(middle + need, low, high))
		# Three lines around the nearest relevant kart are enough on each side.
		if choices.size() >= 9:
			break
	if is_finite(wall_line):
		choices.append(clampf(wall_line, low, high))
	# Just either side of a trap ahead (see AIDriver._dodge_traps()).
	var band := ai.trap_band
	if is_finite(band.x):
		choices.append(clampf(band.x, low, high))
		choices.append(clampf(band.y, low, high))
	# Right behind it to slipstream, or a little to the side it plans to
	# pass on, to look past and be ready to go.
	if not rival.is_empty():
		var peek: float = (width + rival.width) * PEEK
		choices.append(clampf(rival.across, low, high))
		choices.append(clampf(rival.across - peek, low, high))
		choices.append(clampf(rival.across + peek, low, high))
	# Lines within a few centimetres of one already in the list judge the same.
	var lines: Array[float] = []
	for across in choices:
		var fresh := true
		for seen in lines:
			if absf(seen - across) < 0.03:
				fresh = false
				break
		if fresh:
			lines.append(across)
	var holding := _holding_back(ai, rival, speed)
	var drafting := holding and _slipstreaming(ai, rival, speed)
	var sweep := _sweep(ai, speed, horizon, traffic)
	var best := -INF
	var chosen := here
	var chosen_limit := 0.0
	var chosen_contact: Kart
	var chosen_pull := false
	for across in lines:
		var result := _evaluate(ai, across, here, speed, horizon, decel, traffic, wall_line, false, sweep)
		if not result.safe:
			continue
		# Predicted progress favours an open passing lane. A held line wins small ties.
		var score: float = minf(result.future, speed + 5.0) * horizon - absf(across - here) * 0.65 * ai.traffic_move_cost - absf(across - preferred) * 0.9
		if is_finite(target) and absf(across - target) < 0.2 and _hold > 0.0:
			score += 1.8
		if result.contact != null:
			score -= 0.05
		if not rival.is_empty():
			score += _racecraft(ai, across, rival, speed, horizon, holding, drafting)
		# Over a trap it pops a tire or slides, worse than any wait.
		if is_finite(band.x) and across > band.x + 0.05 and across < band.y - 0.05:
			score -= TRAP_COST
		if score > best:
			best = score
			chosen = across
			chosen_limit = result.limit
			chosen_contact = result.contact
			chosen_pull = result.pulling_out
	# Off past the edge of where it may aim, among karts, every way back in
	# can cross one. It heads back in anyway at following speed, rather than
	# stopping dead in their way.
	if best == -INF:
		chosen = clampf(here, low, high)
		chosen_limit = _evaluate(ai, chosen, here, speed, horizon, decel, traffic, wall_line, true, sweep).limit
	if not is_finite(target) or absf(chosen - target) > 0.3:
		_hold = HOLD_FOR * ai.traffic_hold
	target = clampf(chosen, low, high)
	if chosen_contact != null and contact == null:
		contact = chosen_contact
		contact_left = ai.traffic_contact_time
		for body: Dictionary in traffic:
			if body.kart == contact:
				_contact_gap = body.ahead
	elif contact != null and chosen_contact != contact:
		_end_contact(ai)
	speed_limit = chosen_limit
	pulling_out = chosen_pull
	back_up = speed < 1.0 and absf(target - here) > 0.25 and _boxed_in(ai, traffic, here)
	# Once it's started a pass on one side, close enough to make it, it
	# sticks to it. Going round a slow or spun kart isn't counted as a pass.
	if not rival.is_empty() and pass_side == 0 and rival.ahead < front + rival.back + COMMIT_GAP and _worth_going(ai, rival, chosen, speed):
		pass_side = _side_of(ai, chosen, rival)
		_best_gap = rival.ahead
		_stall = 0.0
		_faked = false
		_counting = pass_side != 0 and not rival.slow
		if _counting:
			attempts += 1
			if _bend.x < speed * BEND_TIME + BEND_SEE and pass_side == int(_bend.y):
				inside_moves += 1
			if _was_slipping:
				slip_pulls += 1
	_was_slipping = not rival.is_empty() and pass_side == 0 and _slipstreaming(ai, rival, speed)
	brake_bonus = _late_inside(ai, rival, speed)
	# A stopped, aligned queue it has no way round is waiting. A head-on
	# driver still needs recovery, and one whose line goes round the kart
	# isn't waiting for it.
	queueing = speed_limit < 1.0 and traffic.any(func(body: Dictionary) -> bool:
		var half: float = (width + body.width) * 0.5 + ai.traffic_clearance
		return (ai._tries == 0 or body.kart != ai._recover_from) and body.ahead > 0.0 and body.ahead < front + body.back + ai.traffic_clearance + 1.5 and absf(body.across - here) < half and absf(body.across - target) < half and body.speed >= -0.5 and body.speed < 0.6 and body.heading > 0.9)
	return target


## The last plan's line between plans, or NAN when it needs to plan again:
## on a split, when the lanes part or join where it is or where it's aiming
## or it changes branch, on or up to SPLIT_SEE metres before a split while
## it's outside its own branch's side, and anywhere when the road's edges
## where it's aiming have moved since.
func held(ai: AIDriver) -> float:
	var kart := ai.kart
	var track := ai.track
	if track.has_splits and (_parts_now(ai) != _parts or ai.branches != _branches):
		return NAN
	if track.has_splits and (track.lanes_at(ai.offset).size() > 1 or track.lanes_at(ai.offset + SPLIT_SEE * 0.5).size() > 1 or track.lanes_at(ai.offset + SPLIT_SEE).size() > 1):
		var own := ai.lane_at(ai.offset, kart.width() * 0.5)
		var across := (kart.global_position - track.point_at(ai.offset)).dot(track.right_at(ai.offset))
		if across < own.x or across > own.y:
			return NAN
	var margin := EDGE + (1.0 - minf(kart.stats.control, 1.0)) * 0.6 + (1.0 - kart.weather_grip) * 0.5
	var mine := ai.line_at(ai._aim_or_here())
	var lane := ai.lane_at(ai._aim_or_here(), kart.width() * 0.5 + margin)
	var low := minf(lane.x - mine, 0.0)
	var high := maxf(lane.y - mine, 0.0)
	if not (absf(low - _lane.x) < 0.25 and absf(high - _lane.y) < 0.25):
		return NAN
	return clampf(target, low, high)


## Whether it's too close behind a stopped or very slow kart in line with
## it to steer out round it, and has room to back up.
func _boxed_in(ai: AIDriver, traffic: Array[Dictionary], here: float) -> bool:
	var kart := ai.kart
	var boxed := false
	for body: Dictionary in traffic:
		var half: float = (kart.width() + body.width) * 0.5 + ai.traffic_clearance
		if absf(body.across - here) >= half:
			continue
		if body.ahead <= 0.0:
			# Something close behind: it can't back up.
			if body.ahead > -(kart.tail_length() + body.front + BACK_UP_ROOM):
				return false
			continue
		if body.slow and body.ahead - _front(kart) - body.back <= _pull_room(ai, half - absf(body.across - here), signf(target - body.across)):
			boxed = true
	return boxed


## The gap from its nose to a kart's tail it needs to steer out round that
## kart to side `side` (1 right) when it's still `left` metres in line with
## it: what it covers pointing the way it is, turning out at
## PULL_OUT_RADIUS, solved for the gap.
static func _pull_room(ai: AIDriver, left: float, side: float) -> float:
	if left <= 0.0:
		return PULL_OUT_GAP
	var facing := (-ai.kart.global_basis.z).dot(ai.track.right_at(ai.offset)) * side
	var slope := tan(asin(clampf(facing, -0.9, 0.9)))
	var gap := PULL_OUT_RADIUS * (sqrt(slope * slope + 2.0 * left / PULL_OUT_RADIUS) - slope)
	return maxf(gap, PULL_OUT_GAP)


## How many lanes there are where it is and where it's aiming.
func _parts_now(ai: AIDriver) -> Vector2i:
	if not ai.track.has_splits:
		return Vector2i.ZERO
	return Vector2i(ai.track.lanes_at(ai.offset).size(), ai.track.lanes_at(ai._aim_or_here()).size())


## How quickly the driver's own line moves right, in metres across for each
## metre along.
static func line_slope(ai: AIDriver, at: float) -> float:
	return (ai.line_at(at + 2.0) - ai.line_at(at - 2.0)) * 0.25


static func braking(ai: AIDriver) -> float:
	var kart := ai.kart
	var level := kart.stats.cornering() * KartStats.gravity() * kart.weather_grip
	var traction := level
	for wheel in kart.wheels:
		traction = minf(traction, level * lerpf(1.0, Kart.HYDRO_GRIP, wheel.planing) * lerpf(1.0, Kart.WATER_GRIP, wheel.water) * lerpf(1.0, Kart.DRIFT_GRIP, wheel.snow))
	return maxf(minf(Kart.BRAKE_FORCE / maxf(kart.mass, 1.0), traction) * (0.65 + 0.2 * minf(kart.stats.control, 1.0)), 0.4)


func _traffic(ai: AIDriver, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var track := ai.track
	var origin := track.point_at(ai.offset)
	var own_forward := track.forward_at(ai.offset)
	var own_height := (ai.kart.global_position - origin).dot(track.up_at(ai.offset))
	var own_speed := ai.kart.linear_velocity.length()
	var own_along := ai.kart.linear_velocity.dot(own_forward)
	var looks := maxf(3.0, ai.traffic_planning)
	for other in ai.others:
		if not is_instance_valid(other) or other == ai.kart or other.ghost_left > 0.0:
			continue
		var gap := other.global_position - ai.kart.global_position
		var distance := gap.length()
		if distance > reach + track.width:
			continue
		var info := road_info(track, other)
		var at: float = info.at
		var ahead := fposmod(at - ai.offset + track.length * 0.5, track.length) - track.length * 0.5
		if absf(ahead) > reach:
			continue
		# A kart further behind than it could close up in a plan, and too far
		# back to defend against or touch, changes nothing.
		var closing := maxf(info.along - maxf(own_along, 0.0), absf(info.along - own_along))
		if ahead < -(KEEP_BEHIND + closing * looks):
			continue
		# Nearby hairpins and bridges are different pieces of road. Check both
		# their projection and the actual world separation before predicting.
		if absf(info.height - own_height) > 1.8 or (info.forward as Vector3).dot(own_forward) < 0.65:
			continue
		if absf(gap.dot(own_forward) - ahead) > maxf(6.0, absf(ahead) * 0.25):
			continue
		if distance + 3.0 < absf(ahead) * 0.7:
			continue
		# "road" is across from the middle of the road, the rest from its line.
		var line := ai.line_at(at)
		var along: float = info.along
		out.append({"kart": other, "ahead": ahead, "across": info.road - line, "road": info.road, "speed": along, "side": info.side - along * line_slope(ai, at), "width": info.width, "front": info.front, "back": info.back, "heading": info.heading, "slow": _obstacle(along, info.heading, own_speed)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a.ahead) < absf(b.ahead))
	return out


## Where a kart is on the road and its size and speed along and across it,
## worked out once a physics step and shared by every AI driver. It's worked
## out again if the kart has moved or changed since, as tests move karts
## between plans in the same step.
static var _road := {}
static var _road_track := 0
## Where the race found each kart along the track this step, so the planner
## needn't look again: [physics frame, position, offset] by kart.
static var _known := {}


## The race gives each kart's offset along the track once a step.
static func share_offset(track: TrackPath, kart: Kart, at: float) -> void:
	_check_track(track)
	_known[kart.get_instance_id()] = [Engine.get_physics_frames(), kart.global_position, at]


static func _check_track(track: TrackPath) -> void:
	if _road_track != track.get_instance_id():
		_road.clear()
		_known.clear()
		_road_track = track.get_instance_id()
	elif _road.size() > 64 or _known.size() > 64:
		_road.clear()
		_known.clear()


static func road_info(track: TrackPath, other: Kart) -> Dictionary:
	_check_track(track)
	var key := other.get_instance_id()
	var frame := Engine.get_physics_frames()
	var info: Dictionary = _road.get(key, {})
	var position := other.global_position
	var basis := other.global_basis
	var velocity: Vector3 = other.remote_velocity if other.remote else other.linear_velocity
	if not info.is_empty() and info.frame == frame and info.position == position and info.basis == basis and info.velocity == velocity and info.kart_width == other.width():
		return info
	var at := -1.0
	var known: Array = _known.get(key, [])
	if not known.is_empty() and known[0] == frame and known[1] == position:
		at = known[2]
	else:
		var hint: float = info.get("at", -1.0)
		at = track.offset_near(position, hint, 5.0, 20.0) if hint >= 0.0 else track.offset_of(position)
	var point := track.point_at(at)
	if point.distance_to(position) > track.width + 4.0:
		at = track.offset_of(position)
		point = track.point_at(at)
	var local := position - point
	var forward := track.forward_at(at)
	var right := track.right_at(at)
	var along := velocity.dot(forward)
	# A kart turned across the road takes up its length across it, so its
	# size is measured along the road and across it, whichever way it faces.
	var heading := (-basis.z).dot(forward)
	var square := absf(basis.x.dot(forward))
	var half_wide := other.width() * 0.5
	var nose := _front(other)
	var tail := other.tail_length()
	var wide := 2.0 * (absf(basis.x.dot(right)) * half_wide + absf(basis.z.dot(right)) * (nose + tail) * 0.5)
	info = {
		"frame": frame, "position": position, "basis": basis, "velocity": velocity, "kart_width": other.width(),
		"at": at, "height": local.dot(track.up_at(at)), "forward": forward, "road": local.dot(right),
		"along": along, "side": velocity.dot(right), "heading": heading,
		"width": maxf(wide, other.width()),
		"front": absf(heading) * (nose if heading >= 0.0 else tail) + square * half_wide,
		"back": absf(heading) * (tail if heading >= 0.0 else nose) + square * half_wide,
	}
	_road[key] = info
	return info


## What every line's check shares in one plan: the sample times, and for
## each kart in traffic where it'll be across the road at each of them, the
## times it's within a kart's length along it, and whether it can matter at all.
func _sweep(ai: AIDriver, speed: float, horizon: float, traffic: Array[Dictionary]) -> Dictionary:
	var kart := ai.kart
	var steps := maxi(ceili(horizon / SAMPLE - 0.001), 1)
	var dt := horizon / steps
	var own_front := _front(kart)
	var own_back := kart.tail_length()
	var clearance := ai.traffic_clearance + maxf(1.0 - kart.stats.control, 0.0) * 0.4 + (1.0 - kart.weather_grip) * 0.4 + (SHAKEN_ROOM if ai.shaken > 0.0 else 0.0)
	var bodies: Array[Dictionary] = []
	for body: Dictionary in traffic:
		var front_gap: float = own_front + body.back + clearance
		var rear_gap: float = own_back + body.front + clearance
		# When the gap along the road is between -rear_gap and front_gap.
		var ahead: float = body.ahead
		var closing: float = body.speed - speed
		var from := 0.0
		var to := horizon
		if absf(closing) < 0.0001:
			if ahead <= -rear_gap or ahead >= front_gap:
				from = INF
		else:
			var a := (-rear_gap - ahead) / closing
			var b := (front_gap - ahead) / closing
			from = maxf(minf(a, b), 0.0)
			to = minf(maxf(a, b), horizon)
		# A kart behind that never comes up alongside changes nothing.
		if from > to and ahead <= 0.0 and absf(ahead) > 1.5:
			continue
		var sides := PackedFloat32Array()
		sides.resize(steps + 1)
		for k in steps + 1:
			sides[k] = body.across + body.side * minf(k * dt, SIDE_SEE)
		var end_side: float = body.across + body.side * minf(horizon, SIDE_SEE)
		bodies.append({"body": body, "half": (kart.width() + body.width) * 0.5, "from": from, "to": to, "sides": sides, "end_side": end_side, "lowest": minf(body.across, end_side), "highest": maxf(body.across, end_side)})
	var reaction := ai.traffic_reaction + (1.0 - minf(kart.stats.control, 1.0)) * 0.3
	var side_speed := kart.linear_velocity.dot(ai.track.right_at(ai.offset)) - speed * line_slope(ai, ai.offset)
	var rate := clampf(speed * 0.14, 1.0, 3.2) * minf(kart.stats.control, 1.0) * sqrt(kart.weather_grip)
	return {"front": own_front, "back": own_back, "steps": steps, "dt": dt, "clearance": clearance, "bodies": bodies, "reaction": reaction, "side_speed": side_speed, "rate": rate}


## With `anyway` it judges the line even when the move isn't safe. `sweep`
## is from _sweep(), made here if not given.
func _evaluate(ai: AIDriver, across: float, here: float, speed: float, horizon: float, decel: float, traffic: Array[Dictionary], wall_line: float, anyway := false, sweep := {}) -> Dictionary:
	if sweep.is_empty():
		sweep = _sweep(ai, speed, horizon, traffic)
	var kart := ai.kart
	var own_front: float = sweep.front
	var own_back: float = sweep.back
	var limit := INF
	var future := INF
	var touching: Kart
	var creeping := false
	var reaction: float = sweep.reaction
	var side_speed: float = sweep.side_speed
	var rate: float = sweep.rate
	var steps: int = sweep.steps
	var dt: float = sweep.dt
	var clearance: float = sweep.clearance
	# Include the current lateral motion while the driver reacts, then sweep
	# towards the new line instead of checking only its endpoint.
	var path := PackedFloat32Array()
	path.resize(steps + 1)
	var lowest := INF
	var highest := -INF
	for k in steps + 1:
		var t := k * dt
		var lateral := move_toward(here + side_speed * minf(t, reaction), across, rate * maxf(t - reaction, 0.0))
		path[k] = lateral
		lowest = minf(lowest, lateral)
		highest = maxf(highest, lateral)
	for entry: Dictionary in sweep.bodies:
		var body: Dictionary = entry.body
		var body_ahead: float = body.ahead
		var body_across: float = body.across
		var body_speed: float = body.speed
		var half: float = entry.half
		var room_across := half + clearance
		# Recovery may pull past the kart it collided with, provided the
		# destination clears its footprint. Every other body is checked.
		if ai._tries > 0 and ai._stuck > 0.0 and body.kart == ai._recover_from and absf(across - body_across) > room_across and absf(across - body_across) >= absf(here - body_across) and (across - body_across) * (here - body_across) >= 0.0:
			continue
		var contact_ok: bool = absf(across - here) < 0.15 and absf(across - body_across) < half + 0.1 and (body.kart == contact or (_cooldown <= 0.0 and contact == null))
		if contact_ok:
			# The same for every line, so it's worked out once a plan.
			if not entry.has("contact_safe"):
				entry.contact_safe = _contact_safe(ai, body, traffic)
			contact_ok = entry.contact_safe
		var path_conflict := false
		# The last time in the sweep it's still in line with the kart, at
		# whatever gap, so how long until it's moved clear of it. Between
		# samples both paths are taken as straight.
		var in_line := -1.0
		var from: float = entry.from
		var to: float = entry.to
		var sides: PackedFloat32Array = entry.sides
		var d0 := path[0] - sides[0]
		# Never within reach across the road of it, it's never in line.
		var apart: bool = lowest - entry.highest >= room_across or entry.lowest - highest >= room_across
		for k in 0 if apart else steps:
			var d1 := path[k + 1] - sides[k + 1]
			var lo := 0.0
			var hi := 1.0
			if absf(d1 - d0) < 0.0001:
				if absf(d0) >= room_across:
					hi = -1.0
			else:
				var a := (-room_across - d0) / (d1 - d0)
				var b := (room_across - d0) / (d1 - d0)
				lo = maxf(minf(a, b), 0.0)
				hi = minf(maxf(a, b), 1.0)
			if lo <= hi:
				var start := (k + lo) * dt
				var end := (k + hi) * dt
				in_line = maxf(in_line, end)
				if start <= to and end >= from:
					path_conflict = true
			d0 = d1
		var rear_conflict: bool = path_conflict and (body_ahead <= 0.0 or body_speed > speed + 1.0)
		if contact_ok:
			touching = body.kart
			continue
		var toward: bool = absf(across - body_across) < absf(here - body_across) or (across - body_across) * (here - body_across) < 0.0
		if path_conflict and absf(body_ahead) < own_front + body.back + clearance and absf(across - here) > 0.25:
			if not anyway and toward:
				return {"safe": false}
		if rear_conflict:
			# Holding an existing lane is safer than swerving across a faster
			# kart, though while defending, moving further away from it is
			# fine. Existing overlap is handled by slowing and recovery.
			if absf(across - here) > 0.25 and not anyway and (toward or not _defending):
				return {"safe": false}
		# Only the line it's judging counts: one that stays in line with the
		# kart follows it, and one moving out from behind it only has to be
		# slow enough to clear it before it gets there.
		var stays := in_line >= horizon - STAYS_SLACK
		if body_ahead > 0.0 and (path_conflict or stays):
			var room: float = maxf(body_ahead - own_front - body.back - clearance - maxf(speed - body_speed, 0.0) * reaction - speed * (FOLLOW_TIME + (SHAKEN_TIME if ai.shaken > 0.0 else 0.0)), 0.0)
			var following := sqrt(maxf(body_speed, 0.0) ** 2 + 2.0 * decel * room)
			if not stays:
				following = maxf(following, maxf(body_speed, 0.0) + room / maxf(in_line, STAYS_SLACK))
			# Pulling out from behind a stopped or very slow kart to a line
			# clear of it, it has to roll forward to steer at all, so it
			# creeps out while there's room to.
			var pulling_out: bool = body.slow and not toward and absf(across - here) > 0.25 and absf(across - body_across) >= room_across
			var nose_gap: float = body_ahead - own_front - body.back
			if pulling_out and absf(here - body_across) < room_across and nose_gap < PULL_OUT_RADIUS * 3.0:
				creeping = true
			pulling_out = pulling_out and nose_gap > _pull_room(ai, room_across - absf(here - body_across), signf(across - body_across))
			if pulling_out:
				following = maxf(following, PULL_OUT_SPEED)
			limit = minf(limit, following)
			# At walking speed stop at a following gap instead of creeping into
			# an immobile queue, then accidentally using brake to reverse.
			if not pulling_out and body_speed >= -0.5 and body.heading > 0.0 and body_speed < 0.6 and room < 0.8:
				limit = 0.0
		if body_ahead >= -own_back - body.front and absf(across - entry.end_side) < room_across:
			future = minf(future, maxf(body_speed, 0.0))
	# The wall's chosen end remains a preference, but traffic still checks
	# the move. Waiting in front of the wall is allowed when that end is busy.
	if is_finite(wall_line) and absf(across - wall_line) > 0.3:
		future = 0.0
		for wall in AIDriver._walls:
			if not is_instance_valid(wall) or not wall.standing():
				continue
			var gap: Vector3 = wall.global_position - kart.global_position
			var ahead := gap.dot(ai.track.forward_at(ai.offset))
			if ahead > 0.0 and ahead < AIDriver.SEE_WALL:
				limit = minf(limit, sqrt(2.0 * decel * maxf(ahead - own_front - 2.0 - speed * reaction, 0.0)))
	return {"safe": true, "limit": limit, "future": future, "contact": touching, "pulling_out": creeping}


func _contact_safe(ai: AIDriver, body: Dictionary, traffic: Array[Dictionary]) -> bool:
	if ai.traffic_mass_ratio <= 0.0 or ai._backing > 0.0 or ai._leaving > 0.0 or ai._stuck > 0.0:
		return false
	var kart := ai.kart
	var other: Kart = body.kart
	var track := ai.track
	var speed := kart.linear_velocity.dot(track.forward_at(ai.offset))
	var closing: float = speed - body.speed
	var half: float = (kart.width() + body.width) * 0.5
	var road := (kart.global_position - track.point_at(ai.offset)).dot(track.right_at(ai.offset))
	var here := road - ai.line_at(ai.offset)
	if kart.mass < other.mass * ai.traffic_mass_ratio or body.speed < 2.0 or closing < 0.3 or closing > ai.traffic_contact_closing:
		return false
	# Only hold an already contested lane while going past. Never aim a
	# nose at a rear bumper or move into somebody to start contact.
	if absf(here - body.across) < half - 0.18 or absf(here - body.across) > half + 0.25 or absf(body.ahead) > 1.5:
		return false
	if (body.ahead + body.front + kart.tail_length() + 0.5) / closing > minf(3.0, ai.traffic_planning + ai.traffic_contact_time):
		return false
	var way: float = signf(body.across - here)
	if not _armoured(kart, way) or not _armoured(other, -way):
		return false
	if not _stable(kart, track.forward_at(ai.offset), ai.traffic_contact_side) or not _stable(other, track.forward_at(ai.offset), ai.traffic_contact_side):
		return false
	if ai._loop_within(AIDriver.LOOP_RUN_IN) or ai._jump_within(AIDriver.JUMP_RUN_IN):
		return false
	var reach := speed * ai.traffic_planning + LevelCrossing.STOP_BACK
	for crossing in ai.crossings:
		var ahead := -ai._along(crossing.offset)
		if ahead > -LevelCrossing.BARRIER_AT - kart.tail_length() and ahead < reach:
			return false
	for wall in AIDriver._walls:
		if not is_instance_valid(wall) or not wall.standing():
			continue
		var gap: Vector3 = wall.global_position - kart.global_position
		var ahead := gap.dot(track.forward_at(ai.offset))
		if ahead > -kart.tail_length() - BrickWall.BEHIND and ahead < reach and absf(gap.dot(track.right_at(ai.offset))) < track.width * 0.5 + BrickWall.HALF and absf(gap.dot(track.up_at(ai.offset))) < 2.0:
			return false
	for ahead in [0.0, 8.0, speed * ai.traffic_planning]:
		var at: float = ai.offset + ahead
		if track.piece_type_at(at) not in ["straight", "half_straight", "quarter_straight", "adjustable_straight"] or track.bend_at(at) > 0.01 or track.up_at(at).y < 0.98:
			return false
	# Both footprints need room for the lighter kart's lateral displacement.
	if maxf(absf(road) + kart.width() * 0.5, absf(body.road) + body.width * 0.5) + 1.5 > track.width * 0.5:
		return false
	for third: Dictionary in traffic:
		if third.kart != other and absf(third.ahead) < maxf(12.0, absf(third.speed - speed) * ai.traffic_planning + 5.0):
			return false
	return true


static func _stable(kart: Kart, forward: Vector3, side: float) -> bool:
	if kart.ghost_left > 0.0 or kart.sliding or kart.slowdown_left > 0.0 or kart.zapped_left > 0.0 or not kart.lost.is_empty() or kart.global_basis.y.y < 0.96 or kart.weather_grip < 0.95 or kart.angular_velocity.length() > 0.25:
		return false
	if (-kart.global_basis.z).dot(forward) < 0.985 or absf(kart.linear_velocity.dot(kart.global_basis.x)) > side:
		return false
	for wheel in kart.wheels:
		if not wheel.grounded or wheel.water > 0.05 or wheel.snow > 0.05 or wheel.planing > 0.05 or wheel.offroad:
			return false
	return not kart.wheels.is_empty()


func _end_contact(ai: AIDriver) -> void:
	contact = null
	contact_left = 0.0
	_cooldown = ai.traffic_contact_cooldown


static func _front(kart: Kart) -> float:
	return maxf(-kart.bumper_point().z, 0.5)


static func _armoured(kart: Kart, side: float) -> bool:
	if kart.shield_left > 0.6:
		return true
	var wheel_edge := 0.0
	var body_edge := 0.0
	for wheel in kart.wheels:
		wheel_edge = maxf(wheel_edge, wheel.rest.x * side + wheel.radius * Kart.WHEEL_BODY)
	for part in kart.stats.parts:
		if part.def.kind != "wheel" and absf(part.centre.z) < part.extent.z * 0.5 + 0.75:
			body_edge = maxf(body_edge, part.centre.x * side + part.extent.x * 0.5)
	# Exposed wheel spheres catch before the body can rub past. A solid side
	# or an active shield has to protect them for deliberate contact.
	return body_edge >= wheel_edge + 0.02


## Whether a kart going `along` m/s down the road and facing `heading` (1
## straight down it) is something to drive round rather than follow: stopped,
## spun, sideways, facing the wrong way or going far slower than `speed`.
static func _obstacle(along: float, heading: float, speed: float) -> bool:
	return heading < OBSTACLE_HEADING or along < maxf(OBSTACLE_SPEED, speed * OBSTACLE_SHARE)


## Which side of the kart it's following this line passes it on, 1 right,
## -1 left, or 0 for a line that stays behind it.
static func _side_of(ai: AIDriver, across: float, rival: Dictionary) -> int:
	var need: float = (ai.kart.width() + rival.width) * 0.5
	if absf(across - rival.across) < need * 0.9:
		return 0
	return 1 if across > rival.across else -1


## How far ahead the next bend starts and which way it goes, 1 right and
## -1 left, as Vector2(distance, way), or INF when there's none soon.
func _next_bend(ai: AIDriver, speed: float) -> Vector2:
	var track := ai.track
	var reach := minf(speed * BEND_TIME + BEND_SEE, 150.0)
	var ahead := track.next_bend(ai.offset, 5.0, reach, 0.02)
	if is_finite(ahead):
		return Vector2(ahead, ai._turn_way(ai.offset + ahead + 6.0))
	return Vector2(INF, 0.0)


## The kart close ahead in its way that it's following or passing, or {}.
## One it's passing stays its rival until it's fully past.
func _find_rival(ai: AIDriver, traffic: Array[Dictionary], here: float, speed: float, horizon: float) -> Dictionary:
	var kart := ai.kart
	var nearest := {}
	for body: Dictionary in traffic:
		if body.kart == _rival and pass_side != 0 and body.ahead > -kart.tail_length() - body.front - 0.5:
			return body
		if body.ahead <= 0.0 or body.ahead > speed * horizon + 15.0 or body.heading < 0.7:
			continue
		var half: float = (kart.width() + body.width) * 0.5
		if absf(body.across - here) > half + ai.traffic_clearance + 1.0:
			continue
		if nearest.is_empty() or body.ahead < nearest.ahead:
			nearest = body
	return nearest


## Keeps up how long it's followed its rival and whether a pass is made or
## beaten. `here` is where it is across from its line.
func _follow(ai: AIDriver, rival: Dictionary, delta: float, here: float) -> void:
	_retry = maxf(_retry - delta, 0.0)
	# Mid pass, a rival out of sight for a moment is still there.
	if rival.is_empty() and pass_side != 0 and is_instance_valid(_rival) and _missing < MISSING_FOR:
		_missing += delta
		return
	_missing = 0.0
	if pass_side != 0 and (rival.is_empty() or rival.kart != _rival):
		if _rival_ahead < 0.0:
			if _counting:
				made += 1
			# Got by on the inside: a good or aggressive driver shuts the door.
			if pass_side == int(_bend.y) and (ai.racecraft >= 0.8 or (ai.racecraft >= 0.5 and ai.traits.aggression > 0.3)):
				_cover_left = COVER_FOR * ai.racecraft
				_cover_line = here
		elif _counting:
			lost += 1
	_rival_ahead = rival.ahead if not rival.is_empty() else INF
	if rival.is_empty():
		_rival = null
		pass_side = 0
		_behind_for = 0.0
		return
	if rival.kart != _rival:
		_rival = rival.kart
		_behind_for = 0.0
		pass_side = 0
	_behind_for += delta
	if pass_side != 0:
		var alongside: bool = rival.ahead < _front(ai.kart) + rival.back
		if rival.ahead < _best_gap - 0.3:
			_best_gap = rival.ahead
			_stall = 0.0
		elif not alongside and not rival.slow and (_bend.x > ai.kart.linear_velocity.length() * BEND_TIME + BEND_SEE or ai.track.bend_at(ai.offset) > 0.02):
			# Short of the braking zone it's going for it keeps at it, as
			# that's where the pass is made.
			_stall += delta
		if _stall > BEATEN_AFTER + BEATEN_MORE * ai.racecraft or rival.ahead > _best_gap + BEATEN_BACK:
			if _counting and rival.ahead > _best_gap + BEATEN_BACK:
				lost += 1
			elif _counting:
				beaten += 1
			pass_side = 0
			_retry = ai.pass_wait * 0.6
			_behind_for = 0.0


## Whether it waits behind its rival for now instead of pulling out: it
## isn't much quicker and it's not followed it long enough yet, or it's
## tucked in on a straight to slipstream until near the end of it. Not
## once a pass has started, nor with a grudge against that kart.
func _holding_back(ai: AIDriver, rival: Dictionary, speed: float) -> bool:
	if rival.is_empty() or pass_side != 0 or rival.slow or (ai.grudge == rival.kart and ai.grudge_left > 0.0):
		return false
	if _quicker(ai, rival, speed) < 3.0 and (_behind_for < ai.pass_wait or _retry > 0.0):
		return true
	return _slipstreaming(ai, rival, speed)


## The speed it could reach with the road clear, under its top speed share.
static func _could_go(ai: AIDriver) -> float:
	var could := minf(ai.free_speed, ai.kart.stats.top_speed() * pow(maxf(ai.kart.push, 0.0), 0.4))
	if ai.top_share < 1.0:
		could = minf(could, ai.speed_cap())
	return could


## How much quicker it is than its rival, in m/s: going now, or could go
## with the road clear, whichever is more.
static func _quicker(ai: AIDriver, rival: Dictionary, speed: float) -> float:
	var kart := ai.kart
	var could := _could_go(ai)
	return maxf(speed, could) - rival.speed


func _slipstreaming(ai: AIDriver, rival: Dictionary, speed: float) -> bool:
	return ai.racecraft >= 0.4 and rival.ahead < SLIP_GAP and _quicker(ai, rival, speed) < 3.0 and _bend.x > speed * SLIP_LEFT + 25.0 and ai.track.bend_at(ai.offset) < AIDriver.STRAIGHT_BEND


## What racecraft adds to a line's score with a rival ahead.
func _racecraft(ai: AIDriver, across: float, rival: Dictionary, speed: float, horizon: float, holding: bool, drafting: bool) -> float:
	var way := _side_of(ai, across, rival)
	var gain: float = maxf(speed + 5.0 - maxf(rival.speed, 0.0), 0.0) * horizon
	# A slow or spun kart: any side with room, held once picked.
	if rival.slow:
		if way == 0:
			return -1.0
		return -4.0 if pass_side != 0 and way != pass_side else 0.5
	if way == 0:
		var add := 0.0
		if drafting and absf(across - rival.across) < 0.2:
			add += ai.racecraft
		# Waiting, it sits a little to the side it plans to pass on, to look
		# past and be ready to go.
		elif plan_side != 0 and signf(across - rival.across) == plan_side and absf(across - rival.across) > 0.2:
			add += (0.6 if holding else 0.3) * maxf(ai.racecraft, 0.3)
		return add
	if holding:
		return -gain - 1.0
	# No flicking from one side to the other mid pass.
	if pass_side != 0 and way != pass_side:
		return -gain - 4.0
	var score := 1.0 if way == pass_side else 0.0
	if pass_side == 0 and way == plan_side:
		score += ai.racecraft
	var see := speed * BEND_TIME + BEND_SEE
	if _bend.x < see:
		var near := 1.0 - _bend.x / see
		if way == int(_bend.y):
			score += 2.0 * ai.racecraft * near
		elif not _faked and speed - rival.speed < OUTSIDE_SPEED * (1.0 - 0.3 * ai.traits.aggression):
			score -= (gain + 2.0) * ai.racecraft * near
	return score


## Where it plans to pass the kart ahead, 1 right or -1 left, set up a bend
## early: on the inside into the next bend's braking zone (from the end of a
## straight it drafts there first, see _slipstreaming()), underneath out of
## the bend it's in, where its exit is better, or else on whichever side of
## the road has more room beside that kart.
func _plan_side(ai: AIDriver, rival: Dictionary) -> int:
	if _bend.y != 0.0:
		return int(_bend.y)
	if ai.track.bend_at(ai.offset) > 0.02 and not TrackPiece.turns_over(ai.track.piece_type_at(ai.offset)):
		return int(ai._turn_way(ai.offset))
	return 1 if rival.road < 0.0 else -1


## Whether a line beside its rival is a pass worth committing to. A slow
## or spun kart, or one it has a grudge against, always is. In a bend it
## waits for the exit, and it doesn't go while it's the slower of the two.
## With a bend's braking zone coming up only the inside is, as both brake
## there. Otherwise it has to be able to go quicker than the kart here, and
## be closing on it, a good deal quicker or pulling out of the draft.
func _worth_going(ai: AIDriver, rival: Dictionary, chosen: float, speed: float) -> bool:
	if rival.slow or (ai.grudge == rival.kart and ai.grudge_left > 0.0):
		return true
	if ai.track.bend_at(ai.offset) > 0.02 or speed < rival.speed - 1.0:
		return false
	if _bend.x < speed * BEND_TIME + BEND_SEE:
		return _side_of(ai, chosen, rival) == int(_bend.y)
	var could := _could_go(ai)
	if could < rival.speed + CLOSING:
		return false
	return speed - rival.speed > CLOSING or could - rival.speed > QUICKER or _was_slipping


## Mid pass, the kart ahead moving across to cover the side it's going for:
## a good or aggressive driver switches to the other side, once a pass.
func _dummy(ai: AIDriver, rival: Dictionary) -> void:
	if _faked or rival.slow or ai.racecraft < 0.5 or (ai.racecraft < 0.85 and ai.traits.aggression <= 0.3):
		return
	if rival.ahead < _front(ai.kart) + rival.back or rival.ahead > _front(ai.kart) + rival.back + COMMIT_GAP:
		return
	# Moving across fast enough to be in the way within half a second.
	var half: float = (ai.kart.width() + rival.width) * 0.5
	if rival.side * pass_side > 1.0 and absf(rival.across + rival.side * 0.5 - target) < half + 0.2:
		pass_side = -pass_side
		_faked = true
		_stall = 0.0
		if _counting:
			fakes += 1


## Committed on the outside of a bend that's now close, and not alongside
## yet, it moves its pass to the inside, unless it's much quicker.
func _to_inside(ai: AIDriver, rival: Dictionary, speed: float) -> void:
	if _faked or rival.slow or _bend.y == 0.0 or pass_side == int(_bend.y) or _bend.x > speed * BEND_TIME + BEND_SEE:
		return
	if rival.ahead < _front(ai.kart) + rival.back or speed - rival.speed >= OUTSIDE_SPEED:
		return
	pass_side = int(_bend.y)
	_stall = 0.0


## How much more braking it counts on into the next bend: alongside its
## rival on the inside, a good driver brakes later to make the pass stick.
func _late_inside(ai: AIDriver, rival: Dictionary, speed: float) -> float:
	if rival.is_empty() or pass_side == 0 or rival.slow or ai.racecraft < LATE_RACECRAFT or pass_side != int(_bend.y):
		return 1.0
	if _bend.x > speed * BEND_TIME + BEND_SEE:
		return 1.0
	var kart := ai.kart
	if rival.ahead > _front(kart) + rival.back + 3.0 or rival.ahead < -kart.tail_length() - rival.front:
		return 1.0
	return 1.0 + LATE_INSIDE * ai.racecraft * clampf(0.75 + 0.5 * ai.traits.aggression, 0.5, 1.25)


## An aggressive driver with a kart close behind takes the inside before a
## bend, once a bend, and holds it until the bend.
func _defend(ai: AIDriver, traffic: Array[Dictionary], preferred: float, here: float, speed: float, low: float, high: float) -> float:
	if not ai.defends:
		return preferred
	if _defending:
		if ai._along(_defended) < -2.0:
			return clampf(_defend_line, low, high)
		_defending = false
	if _bend.x > speed * DEFEND_TIME + 15.0 or _bend.x < 12.0 or _bend.y == 0.0:
		return preferred
	var at := fposmod(ai.offset + _bend.x, ai.track.length)
	if is_finite(_defended) and absf(fposmod(at - _defended + ai.track.length * 0.5, ai.track.length) - ai.track.length * 0.5) < 30.0:
		return preferred
	for body: Dictionary in traffic:
		if body.ahead < 0.0 and body.ahead > -DEFEND_BEHIND and absf(body.across - here) < 3.5 and body.speed > speed - 1.0:
			_defended = at
			_defend_line = clampf(here + _bend.y * DEFEND_MOVE, low, high)
			_defending = true
			defends += 1
			return _defend_line
	return preferred
