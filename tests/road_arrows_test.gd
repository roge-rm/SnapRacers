extends Node

## The soft arrows on the road when a player's been facing backwards for a few
## seconds: when they come and go, which way they point, that they lie on the
## road, the cases that never show them, reverse and mirrored courses, splits
## and split screen.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . tests/road_arrows_test.tscn

const DT := 1.0 / 60.0

var failures := 0
var host: Node
var race: Race
var arrows: RoadArrows
var kart: Kart


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "kart", "kart_kid")
	Game.settings.set_value("race", "weather", "clear")
	Game.settings.set_value("race", "time", "day")
	Game.settings.set_value("race", "split", Game.SOLO)
	await _solo()
	await _not_shown()
	await _layouts()
	await _loops()
	await _splits()
	await _split_screen()
	await _live()
	print("All road arrow checks passed." if failures == 0 else "%d road arrow checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _load_course(mode: String, course: String) -> void:
	var before := Game._screen
	Game.start_course(mode, Tracks.path_of(course))
	for i in 600:
		await get_tree().process_frame
		if not Game.is_loading() and Game._screen is Race and Game._screen != before:
			race = Game._screen as Race
			return
	check(false, "%s on %s finishes loading within 600 frames" % [mode, course])
	get_tree().quit(1)
	await get_tree().process_frame


## A race with its own clock stopped, so the kart stays where it's put.
func _start(course: String) -> void:
	await _load_course(Game.MODE_RACE, course)
	race.set_physics_process(false)
	race.started = true
	for racer in race.racers:
		racer.kart.freeze = true
		racer.kart.set_physics_process(false)
	_use(race.humans[0])


func _use(racer: Race.Racer) -> void:
	kart = racer.kart
	for child in race.get_children():
		if child is RoadArrows and child.racer == racer:
			arrows = child
			arrows.set_physics_process(false)


## Puts the kart on the road, turned this many degrees from the right way.
func _put(offset: float, turned: float, across := 0.0) -> void:
	var at := race.track.place_at(offset, 0.0)
	at.origin += at.basis.x * across
	at.basis = at.basis * Basis(Vector3.UP, deg_to_rad(turned))
	kart.global_transform = at
	arrows.racer.offset = fposmod(offset, race.track.length)
	for w in kart.wheels:
		w.grounded = true


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		arrows._physics_process(DT)


func _reset() -> void:
	arrows._forget()
	arrows.shown = 0.0
	arrows._loose = 0.0
	arrows._physics_process(DT)


## Whether every chevron points along the road and lies on it.
func _right_way() -> bool:
	var count := 0
	for slot in arrows._chevrons:
		var draw: MeshInstance3D = arrows._chevrons[slot]
		if draw == null:
			continue
		count += 1
		var offset: float = slot * arrows._spacing
		var points: PackedVector3Array = draw.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var tip := points[RoadArrows.ACROSS_STEPS / 2]
		var tail := (points[0] + points[RoadArrows.ACROSS_STEPS]) * 0.5
		if (tip - tail).normalized().dot(race.track.forward_at(offset)) < 0.9:
			return false
		for p in points:
			var at := race.track.offset_of(p, offset, 12.0)
			var up := (p - race.track.point_at(at)).dot(race.track.up_at(at))
			if up < 0.0 or up > 0.2:
				print("        %.2f m off the road at %.0f m" % [up, at])
				return false
	return count >= 4


func _solo() -> void:
	print("-- Coming and going")
	await _start("peach_pit")
	_put(100.0, 180.0)
	_run(RoadArrows.WAIT - 0.2)
	check(arrows.shown == 0.0, "nothing shows for the first few seconds")
	_run(0.4)
	check(arrows.shown > 0.0 and arrows.shown < 0.3, "then they start to fade in")
	var last := arrows.shown
	var steady := true
	for i in 120:
		_run(DT)
		steady = steady and arrows.shown >= last and arrows.shown - last < 0.02
		last = arrows.shown
	check(steady and arrows.shown == 1.0, "slowly and evenly, with no pulsing")
	check(_right_way(), "they point the right way and lie on the road")
	var ahead := 0
	for slot in arrows._chevrons:
		if fposmod(100.0 - slot * arrows._spacing, race.track.length) < RoadArrows.AHEAD:
			ahead += 1
	check(ahead >= 4, "most of them ahead of the kart (%d)" % ahead)
	_put(60.0, 180.0)
	_run(0.5)
	check(arrows.shown == 1.0 and arrows._chevrons.has(roundi(40.0 / arrows._spacing)) and not arrows._chevrons.has(roundi(100.0 / arrows._spacing)), "they keep up with a kart driving on backwards")
	_put(60.0, 95.0)
	_run(1.0)
	check(arrows.shown == 1.0, "they stay while it's still turning")
	_put(60.0, 40.0)
	_run(0.5)
	check(arrows.shown > 0.3 and arrows.shown < 0.7, "and fade once it's turned round")
	_run(0.7)
	check(arrows.shown == 0.0 and arrows._chevrons.is_empty(), "gone about a second later")
	_put(race.track.length - 6.0, 180.0)
	_run(6.0)
	check(_right_way() and arrows._chevrons.size() >= 6, "over the start line too")


func _not_shown() -> void:
	print("-- Never")
	var cases := {
		"facing the right way": func() -> void: pass,
		"before the start": func() -> void: race.started = false,
		"after the finish": func() -> void: arrows.racer.progress.finished = true,
		"being put back": func() -> void: kart.slowdown_left = 1.0,
		"sinking": func() -> void: kart.sinking_left = 1.0,
		"in the air": func() -> void:
			for w in kart.wheels:
				w.grounded = false,
		"on its roof": func() -> void: kart.global_basis = kart.global_basis * Basis(Vector3.BACK, PI),
	}
	for what: String in cases:
		_reset()
		_put(100.0, 0.0 if what == "facing the right way" else 180.0)
		cases[what].call()
		_run(8.0)
		check(arrows.shown == 0.0, what)
		race.started = true
		arrows.racer.progress.finished = false
		kart.slowdown_left = 0.0
		kart.sinking_left = 0.0
	_reset()
	for i in 6:
		_put(100.0, 180.0)
		_run(1.6)
		_put(100.0, 10.0)
		_run(0.4)
	check(arrows.shown == 0.0, "backwards for a moment at a time")
	_reset()
	for i in 60 * 8:
		_put(100.0, i * 6.0)
		_run(DT)
	check(arrows.shown == 0.0, "spinning")
	_reset()
	for i in 60 * 8:
		_put(100.0 - i * 0.05, 0.0)
		_run(DT)
	check(arrows.shown == 0.0, "reversing back down the road")
	_reset()
	_put(100.0, 180.0)
	_run(8.0)
	kart.slowdown_left = 1.0
	_run(1.1)
	check(arrows.shown == 0.0, "and they go when it's put back")
	kart.slowdown_left = 0.0


func _layouts() -> void:
	print("-- Reverse and mirrored")
	var forward := race.track.forward_at(0.0)
	for layout in [[true, false], [false, true], [true, true]]:
		Game.settings.set_value("race", "reversed", layout[0])
		Game.settings.set_value("race", "mirrored", layout[1])
		await _start("peach_pit")
		var name := Records.layout_key(layout[0], layout[1])
		check(race.track.reversed == layout[0] and race.track.mirrored == layout[1], "%s is on" % name)
		_put(100.0, 180.0)
		_run(6.0)
		check(arrows.shown == 1.0 and _right_way(), "the arrows point the way it's raced")
		_reset()
		_put(100.0, 0.0)
		_run(6.0)
		check(arrows.shown == 0.0, "and driving that way has none")
		if layout == [true, false]:
			check(race.track.forward_at(0.0).dot(forward) < -0.9, "which is the other way round")
	Game.settings.set_value("race", "reversed", false)
	Game.settings.set_value("race", "mirrored", false)


func _loops() -> void:
	print("-- Loops and corkscrews")
	await _start("rollercoaster_rush")
	var track := race.track
	var tried := 0
	var shown := 0
	var laid := 0
	for k in range(0, track.points.size(), 6):
		if TrackPiece.turns_over(track.pieces[track.piece_of[k]].type):
			tried += 1
			_reset()
			_put(track.distances[k], 180.0)
			_run(5.0)
			shown += 1 if arrows.shown > 0.0 else 0
	check(tried > 3 and shown == 0, "none while on one (%d spots)" % tried)
	for k in range(0, track.points.size(), 40):
		_reset()
		_put(track.distances[k], 180.0)
		_run(5.0)
		for slot in arrows._chevrons:
			if arrows._chevrons[slot] != null and TrackPiece.turns_over(track.piece_type_at(slot * arrows._spacing)):
				laid += 1
	check(laid == 0, "and none laid on one from beside it")


func _splits() -> void:
	print("-- Splits")
	await _start("cornfield_curl")
	var track := race.track
	var at := -1.0
	for k in track.points.size():
		if track.lanes_of(k).size() == 2 and track.branch_flat(k, 0) and track.branch_flat(k, 1) and track.lanes_of((k + 12) % track.points.size()).size() == 2:
			at = track.distances[(k + 10) % track.points.size()]
			break
	check(at >= 0.0, "there's a split to try")
	for side in 2:
		_reset()
		_put(at, 180.0, track.branch_centre_at(at, side))
		_run(6.0)
		var on := 0
		var off := 0
		for slot in arrows._chevrons:
			if arrows._chevrons[slot] == null:
				continue
			var draw: MeshInstance3D = arrows._chevrons[slot]
			for p in draw.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var o := track.offset_of(p, slot * arrows._spacing, 12.0)
				var across: float = (p - track.point_at(o)).dot(track.right_at(o))
				if not track.on_road_across(o, across):
					off += 1
				elif track.lanes_at(o).size() == 2 and track.branch_of(o, across) == side:
					on += 1
		check(on > 0 and off == 0, "they're on the %s branch and never the island (%d on, %d off)" % [["left", "right"][side], on, off])


func _split_screen() -> void:
	print("-- Split screen")
	Game.settings.set_value("race", "split", Game.SIDE_BY_SIDE)
	await _start("peach_pit")
	var layers := []
	for i in 2:
		_use(race.humans[i])
		_put(100.0 + i * 100.0, 180.0 if i == 1 else 0.0)
	for i in 2:
		_use(race.humans[i])
		_run(6.0)
		check(arrows.shown == float(i), "player %d %s" % [i + 1, ["has none, facing the right way", "has them, facing backwards"][i]])
	for slot in arrows._chevrons:
		if arrows._chevrons[slot] != null:
			layers.append(arrows._chevrons[slot].layers)
	check(layers.size() > 3 and layers.all(func(l): return l & race.humans[1].camera.cull_mask != 0 and l & race.humans[0].camera.cull_mask == 0), "and only their own view shows them")
	Game.settings.set_value("race", "split", Game.SOLO)


## A real race, with the AI in the player's kart round a course with a loop,
## and then the kart left standing backwards.
func _live() -> void:
	print("-- Really racing")
	await _load_course(Game.MODE_PRACTICE, "rollercoaster_rush")
	_use(race.humans[0])
	arrows.set_physics_process(true)
	var ai := AIDriver.new()
	ai.kart = kart
	ai.track = race.track
	race.add_child(ai)
	race.player.ai = ai
	race.player.input.set_physics_process(false)
	kart.controls = ai.controls
	var most := 0.0
	for i in 60 * 200:
		await get_tree().physics_frame
		most = maxf(most, arrows.shown)
		if race.player.progress.laps >= 1:
			break
	check(race.player.progress.laps >= 1 and most == 0.0, "a whole lap driven the right way has none")
	race.player.ai = null
	ai.queue_free()
	kart.controls = KartControls.new()
	var spot := race.track.place_at(60.0, 0.5)
	spot.basis = spot.basis * Basis(Vector3.UP, PI)
	for i in 5:
		kart.linear_velocity = Vector3.ZERO
		kart.angular_velocity = Vector3.ZERO
		kart.global_transform = spot
		await get_tree().physics_frame
	for i in 60 * 7:
		await get_tree().physics_frame
	check(arrows.shown == 1.0, "a kart left backwards on the road has them")
	await _load_course(Game.MODE_TIME_TRIAL, "peach_pit")
