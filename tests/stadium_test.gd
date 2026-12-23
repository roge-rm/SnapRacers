extends SceneTree

## Checks the stadium themes: the editor offers them, indoor ones get no
## weather, and on a course that comes with the game each one gets stands
## all round with the crowd in them, well clear of the road, its field drawn
## on the ground, and few enough bricks for a phone.
##
## Run it with:
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . -s tests/stadium_test.gd

const STADIUMS := ["stadium_football", "stadium_speedway", "stadium_baseball", "stadium_arena", "stadium_ice", "stadium_athletics"]

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	for id in STADIUMS:
		check(Scenery.THEMES.has(id) and TrackEditorUI.THEME_NAMES.has(id), "the editor offers %s as %s" % [id, TrackEditorUI.THEME_NAMES.get(id, "nothing")])
		var indoor: bool = Scenery.THEMES[id].get("indoor", false)
		var c := Conditions.resolve(id, Conditions.RANDOM, Conditions.RANDOM, 7)
		check(c.indoor == indoor, "%s is %s" % [id, "indoors" if indoor else "out in the weather"])
	check(Scenery.under_jump("stadium_ice") == "ice" and Scenery.under_jump("stadium_arena") == "hay", "jumps in the ice arena have ice under them and in the dirt arena hay")
	for course in ["peach_pit", "neon_nights"]:
		var data = JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of(course)))
		for id in STADIUMS:
			data.theme = id
			var track := TrackPath.from_dict(data)
			var scenery := Scenery.new(track, id)
			scenery._ready()
			var crowd := 0
			var near := 0
			var hall := Scenery.hall_floor(track)
			var outside := true
			for box in scenery._kit.boxes:
				if box[2] != SceneryKit.CROWD:
					continue
				crowd += 1
				var at: Vector3 = box[0].origin
				if scenery._distance_at(at) < Scenery.HALL_MARGIN * 0.5:
					near += 1
				if hall.grow(-1.0).has_point(Vector2(at.x, at.z)):
					outside = false
			check(crowd >= 4 * Scenery.STAND_ROWS and near == 0 and outside, "%s in %s: %d rows of crowd, all outside the field (%d near the road)" % [course, id, crowd, near])
			var bricks: int = scenery._kit.boxes.size() + scenery._kit.cylinders.size() + scenery._kit.cones.size()
			check(bricks < 9000, "%s in %s: %d bricks in all" % [course, id, bricks])
			var ground := TrackBuilder.ground_material(Scenery.theme_named(id))
			Scenery.field_lines(ground, track)
			check(int(ground.get_shader_parameter("field")) == Scenery.FIELDS[Scenery.THEMES[id].stadium], "%s in %s: its field is drawn on the ground" % [course, id])
			scenery.free()
	_jump_over_road()
	var plain := TrackBuilder.ground_material(Scenery.theme_named("orchard"))
	Scenery.field_lines(plain, TrackPath.from_dict(JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of("peach_pit")))))
	var none = plain.get_shader_parameter("field")
	check(none == null or float(none) == 0.0, "other themes draw no field")
	print("%d failed" % failures if failures > 0 else "all passed")
	quit(1 if failures > 0 else 0)


## A raised jump with the course's own road passing under it: its bales and
## the patch under it stay off that road, and are still there beside it.
func _jump_over_road() -> void:
	var pieces := [{"type": "ramp", "length": 4, "rise": 4}, {"type": "jump"}, {"type": "curve", "turn": "right", "size": 1},
		{"type": "ramp", "length": 2, "rise": -4}, {"type": "curve", "turn": "right", "size": 1}, {"type": "straight", "length": 2},
		{"type": "curve", "turn": "right", "size": 1}, {"type": "straight", "length": 5}]
	for id in ["stadium_arena", "orchard", "stadium_ice"]:
		var track := TrackPath.from_dict({"grid": TrackPiece.TILE, "theme": id, "pieces": pieces})
		var scenery := Scenery.new(track, id)
		scenery._hash_track()
		scenery._under_jumps()
		var under := 0
		for k in track.points.size():
			if track.solids[k] and k > track.points.size() * 0.7 and track.points[k].y < 1.0:
				under += 1
		var on_road := 0
		var things: Array = scenery._kit.boxes + scenery._kit.cylinders
		for thing in things:
			var at: Transform3D = thing[0]
			for across in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				var spot := at * Vector3(across, 0.0, 0.0)
				var hit := false
				for k in track.points.size():
					if track.solids[k] and k > track.points.size() * 0.7 and track.lane_gap(k, Vector2(spot.x, spot.z)) < 0.5:
						hit = true
						break
				if hit:
					on_road += 1
					break
		print("%s: %d things, %d samples of road under" % [id, things.size(), under])
		check(under > 0 and on_road == 0, "%s: nothing under a jump is on the road below it (%d)" % [id, on_road])
		var plain := TrackPath.from_dict({"grid": TrackPiece.TILE, "theme": id, "pieces": pieces.slice(0, 4)})
		var alone := Scenery.new(plain, id)
		alone._hash_track()
		alone._under_jumps()
		check(alone._kit.boxes.size() + alone._kit.cylinders.size() > things.size(), "%s: and a jump with no road below has them all" % id)
		scenery.free()
		alone.free()
