extends Node

## A split up off the ground: a course with one built like the editor saves
## it is ready to race, though a raised jump split isn't. In the race its
## branches have walls down their outside edges, its island is a deck with
## a tree standing on it, and there are supports under both branches. A
## kart shoved sideways at the wall stays on the road, and one pushed off
## over the wall falls and is put back on a branch. Splits on the ground in
## the editor have no walls.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/raised_split_test.tscn

const COURSE := "res://tests/data/raised_split_course.json"
const SAVED := "user://raised_split_test.json"
const EDITOR_COURSE := "user://courses/raised_split_test.json"

var failures := 0
var host: Node
var race: Race
var human: Race.Racer


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	var saved := Game.settings.encode_to_text()
	Game.settings.set_value("race", "kart", "kart_kid")
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.settings.set_value("race", "weather", "clear")
	Game.settings.set_value("race", "time", "day")
	_design()
	await _editor(false)
	await _editor(true)
	await _wide_island()
	await _run()
	Game.settings.clear()
	Game.settings.parse(saved)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVED))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(EDITOR_COURSE))
	print("All raised split checks passed." if failures == 0 else "%d raised split checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _load() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(COURSE))


## The course in the editor, raised and on the ground, and with a jump split.
func _design() -> void:
	var course := CourseDesign.from_dict(_load())
	var track := course.track()
	check(track.closes and course.problems().is_empty(), "a course with a raised split is ready to race %s" % [course.problems()])
	check(track.walled_splits.size() == 1 and track.walled_splits.has(2), "its split is walled (%s)" % track.walled_splits)
	var flat := _load()
	flat.pieces[1] = {"type": "straight", "length": 3}
	flat.pieces[6] = {"type": "straight", "length": 3}
	var ground := CourseDesign.from_dict(flat)
	check(ground.problems().is_empty() and ground.track().walled_splits.is_empty(), "the same split on the ground isn't walled")
	var jump := _load()
	jump.pieces[2] = {"type": "jump_split", "side": "left"}
	jump.pieces[7] = {"type": "straight", "length": 9}
	var refused := CourseDesign.from_dict(jump).problems()
	check(refused.has("Jump splits have to be on the ground."), "a raised jump split is refused %s" % [refused])


## The course on the ground or raised, in the editor: trees and small props
## go in the split's island, standing on its deck when it's raised, and big
## ones, or any too near a branch or just outside the split, are refused.
func _editor(raised: bool) -> void:
	var data := _load()
	var what := "raised" if raised else "ground"
	if not raised:
		data.pieces[1] = {"type": "straight", "length": 3}
		data.pieces[6] = {"type": "straight", "length": 3}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://courses"))
	var file := FileAccess.open(EDITOR_COURSE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var editor := TrackEditor.new(EDITOR_COURSE)
	host.add_child(editor)
	await get_tree().process_frame
	var track := editor.track
	var middle := _island_middle(track)
	var lanes := track.lanes_at(middle)
	var p := track.point_at(middle)
	var right := track.right_at(middle)
	var flat_right := Vector2(right.x, right.z).normalized()
	var centre := Vector2(p.x, p.z) + flat_right * (lanes[0].y + lanes[1].x) * 0.5
	var mark := func(prop: String, at: Vector2) -> Dictionary:
		return {"prop": prop, "at": [at.x, at.y], "facing": 0, "angle": 0}
	for prop in ["broadleaf", "pine", "jungle_tree", "bush", "rocks", "lamp_post"]:
		check(editor._clear_of_road(mark.call(prop, centre)), "on the %s split a %s goes in the island (%.1f m wide)" % [what, prop, lanes[1].x - lanes[0].y])
	check(not editor._clear_of_road(mark.call("chalet", centre)), "on the %s split a chalet is too big for the island" % what)
	var by_branch := centre + flat_right * ((lanes[1].x - lanes[0].y) * 0.5 - 2.0)
	check(not editor._clear_of_road(mark.call("broadleaf", by_branch)), "on the %s split a tree 2 m from a branch is refused" % what)
	var outside := Vector2(p.x, p.z) + flat_right * (lanes[1].y + 4.0)
	check(not editor._clear_of_road(mark.call("broadleaf", outside)), "on the %s split a tree 4 m outside a branch is refused" % what)
	var height := editor._mark_height(mark.call("broadleaf", centre))
	if raised:
		check(absf(height - p.y) < 0.2 and p.y > 5.0, "on the raised split it stands on the island's deck (%.2f m, road %.2f m)" % [height, p.y])
	else:
		check(absf(height) < 0.2, "on the ground split it stands on the ground (%.2f m)" % height)
	editor.queue_free()
	await get_tree().process_frame


## With a wide adjustable split up off the ground, the fillers the scenery
## puts in its island stand on the deck.
func _wide_island() -> void:
	var data := _load()
	data.pieces[2] = {"type": "adjustable_split", "metres": 96.0, "island": 40.0}
	var track := TrackPath.from_dict(data)
	var dressing := Scenery.new(track, track.theme)
	host.add_child(dressing)
	await get_tree().process_frame
	var on_deck := 0
	var off_deck := 0
	for spot: Array in dressing._placed:
		var at: Vector3 = spot[0]
		var deck := track.island_deck(Vector2(at.x, at.z))
		if is_nan(deck):
			continue
		if absf(at.y - deck) < 0.2:
			on_deck += 1
		else:
			off_deck += 1
	check(not track.walled_splits.is_empty() and on_deck > 0 and off_deck == 0, "on a wide raised split the island's fillers stand on its deck (%d on, %d off)" % [on_deck, off_deck])
	dressing.queue_free()
	await get_tree().process_frame


## The middle of the split's island along the lap, in metres.
func _island_middle(track: TrackPath) -> float:
	var from := INF
	var to := -INF
	for k in track.points.size():
		if track.lanes_of(k).size() > 1:
			from = minf(from, track.distances[k])
			to = maxf(to, track.distances[k])
	return (from + to) * 0.5


func _run() -> void:
	# A tree in the middle of the island.
	var data := _load()
	var plain := TrackPath.from_dict(data)
	var middle := _island_middle(plain)
	var tree_at := plain.point_at(middle)
	data.landmarks = [{"prop": "broadleaf", "at": [tree_at.x, tree_at.z], "facing": 0}]
	var file := FileAccess.open(SAVED, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var previous := Game._screen
	Game.start_race(SAVED)
	for i in 300:
		await get_tree().process_frame
		if Game._screen is Race and Game._screen != previous:
			break
	race = Game._screen as Race
	check(race != null, "the race starts")
	if race == null:
		return
	await frames(5)
	race.started = true
	race.time = 10.0
	race.train_clock.now = race.time
	human = race.humans[0]
	human.input.set_physics_process(false)
	var track := race.track
	human.kart.locked = false
	var parked := 0
	for racer in race.racers:
		if racer == human:
			continue
		racer.kart.locked = true
		racer.kart.global_transform = track.place_at(fposmod(middle + track.length * 0.5 + parked * 8.0, track.length))
		racer.offset = fposmod(middle + track.length * 0.5 + parked * 8.0, track.length)
		parked += 1
	# The race may have the course mirrored or reversed.
	middle = _island_middle(track)
	var lanes := track.lanes_at(middle)
	check(lanes.size() == 2, "the split has two branches in the race (%s)" % lanes)
	if lanes.size() < 2:
		return
	var p := track.point_at(middle)
	var right := track.right_at(middle)
	var up := track.up_at(middle)
	var space := human.kart.get_world_3d().direct_space_state
	# Walls down the outside of each branch, a kart's height up.
	for side in 2:
		var lane: Vector2 = lanes[side]
		var centre := (lane.x + lane.y) * 0.5
		var out := -1.0 if side == 0 else 1.0
		var edge := lane.x if side == 0 else lane.y
		var from := p + right * centre + up * 0.6
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + right * out * 15.0, Kart.LAYER_WORLD))
		var reach := INF if hit.is_empty() else absf((hit.position - p).dot(right))
		check(absf(reach - absf(edge) - TrackPath.KERB) < 0.2, "the %s branch has a wall outside its shoulder (%.2f m out, edge %.2f m)" % [["left", "right"][side], reach, absf(edge)])
	# The island is a deck at the road's height, with the tree on it.
	var island := p + right * (lanes[0].y + lanes[1].x) * 0.5
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(island + up * 0.5 + right * 3.0, island + right * 3.0 + Vector3.DOWN * 20.0, Kart.LAYER_WORLD))
	check(not down.is_empty() and absf(down.position.y - p.y) < 0.2 and p.y > 5.0, "the island is a deck up with the road (%.2f m, road %.2f m)" % [down.get("position", Vector3.ZERO).y, p.y])
	var at := Vector2(tree_at.x, tree_at.z)
	check(absf(track.island_deck(at) - p.y) < 0.3, "the tree's spot is on the island's deck (%.2f m)" % track.island_deck(at))
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, p.y + 30.0, at.y), Vector3(at.x, -5.0, at.y), Kart.LAYER_WORLD))
	check(not top.is_empty() and top.position.y > p.y + 1.0, "the tree stands on the deck and is solid (top at %.2f m)" % top.get("position", Vector3.ZERO).y)
	# Supports under both branches.
	var under := [false, false]
	for i in race.builder.supports.size():
		var k := race.builder.support_samples[i]
		if track.lanes_of(k).size() < 2 or not track.walled_split_sample(k):
			continue
		var across := (race.builder.supports[i].origin - track.points[k]).dot(track.rights[k].normalized())
		var two := track.lanes_of(k)
		under[0] = under[0] or (across > two[0].x and across < two[0].y)
		under[1] = under[1] or (across > two[1].x and across < two[1].y)
	check(under[0] and under[1], "there are supports under both branches %s" % [under])

	# Shoved sideways into the wall at speed, it stays on the road.
	var resets := [0]
	human.kart.was_reset.connect(func() -> void: resets[0] += 1)
	for side in 2:
		var lane: Vector2 = lanes[side]
		var out := -1.0 if side == 0 else 1.0
		await _put(middle, (lane.x + lane.y) * 0.5, right * out * 14.0 + track.forward_at(middle) * 8.0)
		await frames(120)
		var below := (human.kart.global_position - track.point_at(human.offset)).dot(track.up_at(human.offset))
		check(resets[0] == 0 and below > -1.0, "shoved at the %s wall it stays up on the road (%.2f m)" % [["left", "right"][side], below])

	# Pushed off over the wall, it falls and is put back on a branch.
	await frames(int(Kart.RESET_SLOWDOWN_TIME * 60.0))
	var outside := absf(lanes[0].x) + TrackPath.KERB + TrackBuilder.WALL_THICKNESS + 3.0
	await _put(middle, -outside, -right * 4.0)
	human.kart.on_road = false
	for i in 60 * 8:
		await frames(1)
		if resets[0] > 0:
			break
	var back: bool = resets[0] > 0
	await frames(60)
	var offset := human.offset
	var across := (human.kart.global_position - track.point_at(offset)).dot(track.right_at(offset))
	var height := (human.kart.global_position - track.point_at(offset)).dot(track.up_at(offset))
	check(back and resets[0] == 1, "pushed off the side it's put back (%d resets)" % resets[0])
	check(track.on_road_across(offset, across) and absf(height) < 1.5, "on the road up on the split (%.1f m across, %.1f m up)" % [across, height])


func _put(offset: float, across: float, velocity: Vector3) -> void:
	var track := race.track
	var kart := human.kart
	var spot := track.place_at(offset)
	spot.origin += spot.basis.x * across + spot.basis.y * 0.6
	kart.global_transform = spot
	kart.linear_velocity = velocity
	kart.angular_velocity = Vector3.ZERO
	human.offset = offset
	await frames(2)
