extends SceneTree

## Painted ground: it goes to a course file as runs and back, merges
## neighbours, drops types it doesn't know, has soft edges, keeps water and
## lava off road on the ground but not under raised road, lets mud and the like
## up to the kerb, and moves out with an old course's tiles. Water and lava
## on a course with no map come back as lakes that keep their squares (see
## Waters), so these read all_paint().
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/painted_area_test.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


## Paint of `count` squares in mixed types, every other one, so it's as many
## runs as squares.
static func limit_paint(count: int) -> Dictionary:
	var runs := []
	var types := PaintedAreas.TYPES.keys()
	for k in count:
		runs.append([k / 60, (k % 60) * 2, 1, types[k % types.size()]])
	return {"cell": 8.0, "runs": runs}


func _initialize() -> void:
	var areas := PaintedAreas.new()
	for x in range(2, 6):
		areas.set_square(Vector2i(x, 3), "water")
	areas.set_square(Vector2i(6, 3), "lava")
	areas.set_square(Vector2i(-2, -1), "mud")
	areas.set_square(Vector2i(8, 3), "water")
	var dict := areas.to_dict()
	check(dict.runs == [[-1, -2, 1, "mud"], [3, 2, 4, "water"], [3, 6, 1, "lava"], [3, 8, 1, "water"]], "neighbours of one type merge into runs, a different type or a gap starts another (%s)" % str(dict.runs))
	var back := PaintedAreas.from_dict(JSON.parse_string(JSON.stringify(dict)))
	check(back.squares == areas.squares and back.count() == 7, "it comes back the same through JSON")
	check(PaintedAreas.from_dict(back.to_dict()).to_dict() == dict, "and again")

	var odd := PaintedAreas.from_dict({"cell": 8.0, "runs": [[0, 0, 2, "water"], [1, 0, 3, "quicksand"], "junk", [2, 0], [3, 0, 0, "water"], [4, 0, 1, 7]]})
	check(odd.count() == 2 and odd.square_type(Vector2i(1, 0)) == "water", "unknown types and bad runs are dropped, the rest kept")
	check(PaintedAreas.from_dict(null).is_empty() and PaintedAreas.from_dict({"runs": 5}).is_empty(), "nothing to read gives nothing painted")

	var lake := PaintedAreas.new()
	lake.set_square(Vector2i(0, 0), "water")
	var middle := PaintedAreas.middle_of(Vector2i(0, 0))
	check(lake.kind_at(middle.x, middle.y) == "water" and lake.inside(middle.x, middle.y), "the middle of a square is deep water")
	check(lake.kind_at(middle.x + 6.0, middle.y) == "" and lake.level_at(middle.x + 6.0, middle.y) == 0.0, "6 m from its middle is dry")
	var edge := lake.level_at(8.0, middle.y)
	check(is_equal_approx(edge, 0.5) and lake.kind_at(9.0, middle.y) == "water" and not lake.inside(9.0, middle.y), "the edge is the 0.5 line and just outside it is the shallow band (%.2f)" % edge)
	check(lake.covered(Vector3(middle.x + 6.0, 0, middle.y), 3.0) and not lake.covered(Vector3(middle.x + 6.0, 0, middle.y), 0.1), "covered looks round a spot by its room")
	check(lake.field_at(middle.x, middle.y, "lava") == 0.0, "the field of another type is 0")

	var brushed := PaintedAreas.new()
	check(brushed.paint_at(20.0, 20.0, "sand", 3) == 9 and brushed.count() == 9, "a brush of 3 paints 9 squares")
	check(brushed.paint_at(20.0, 20.0, "sand", 3) == 0, "painting the same again changes nothing")
	check(brushed.erase_at(20.0, 20.0, 1) == 1 and brushed.count() == 8, "the eraser takes one square")

	var track := TrackPath.from_dict({"theme": "orchard", "start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 6}]})
	var z := track.points[track.points.size() / 2].z
	var half := track.outer_half(track.points.size() / 2)
	var near := Vector2i(0, floori(z / PaintedAreas.CELL))
	var side := (track.points[track.points.size() / 2].x)
	var reach := half + TrackPath.KERB
	# A square whose near edge is 'gap' metres off the road's edge line.
	var at := func(gap: float) -> Vector2i:
		return Vector2i(floori((side + reach + gap) / PaintedAreas.CELL) + (1 if (side + reach + gap) < 0.0 else 0), near.y)
	var touching := Vector2i(floori(side / PaintedAreas.CELL), near.y)
	check(not PaintedAreas.allowed(touching, "water", track) and not PaintedAreas.allowed(touching, "mud", track), "no type goes on the road itself")
	var far_x := side + reach + PaintedAreas.ROAD_ROOM + 1.0
	var water_square := Vector2i(floori(far_x / PaintedAreas.CELL) + 1, near.y)
	check(PaintedAreas.allowed(water_square, "water", track), "water is fine well clear of the road")
	var found_water := false
	var found_mud := false
	for k in range(-4, 8):
		var sq := Vector2i(k, near.y)
		var gap := minf(absf(sq.x * PaintedAreas.CELL - side), absf((sq.x + 1) * PaintedAreas.CELL - side))
		var inside := side >= sq.x * PaintedAreas.CELL and side <= (sq.x + 1) * PaintedAreas.CELL
		if inside:
			continue
		if gap >= reach and gap < reach + PaintedAreas.ROAD_ROOM:
			found_mud = found_mud or (PaintedAreas.allowed(sq, "mud", track) and not PaintedAreas.allowed(sq, "water", track))
			found_water = true
	check(found_water and found_mud, "between the kerb and 2 m past it, mud is allowed and water is not")
	var refused := PaintedAreas.new()
	check(refused.paint_at(side, z, "water", 3, track) == 0 and refused.is_empty(), "a brush over the road paints nothing")

	var bridge := TrackPath.from_dict({"theme": "orchard", "start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 2}, {"type": "ramp", "length": 4, "rise": 3}, {"type": "straight", "length": 4}, {"type": "ramp", "length": 4, "rise": -3}, {"type": "straight", "length": 2}]})
	var top := 0
	for i in bridge.points.size():
		if bridge.points[i].y - bridge.grounds[i] > bridge.points[top].y - bridge.grounds[top]:
			top = i
	var high := bridge.points[top]
	var raised: float = high.y - bridge.grounds[top]
	check(raised > PaintedAreas.RAISED, "the test road rises %.1f m" % raised)
	var under := PaintedAreas.square_at(high.x, high.z)
	check(PaintedAreas.allowed(under, "water", bridge), "water can go under raised road")
	check(not PaintedAreas.allowed(PaintedAreas.square_at(bridge.points[0].x, bridge.points[0].z), "water", bridge), "but not on the same road where it's on the ground")

	var old_data := {"grid": TrackPiece.OLD_TILE, "start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 3}],
		"paint": {"cell": 8.0, "runs": [[1, 2, 2, "lava"]]}}
	var grow := TrackPath.growth(old_data)
	var old_track := TrackPath.from_dict(old_data)
	var design := CourseDesign.from_dict(old_data)
	check(grow == 2.0 and old_track.all_paint().count() == 8 and design.all_paint().count() == 8, "an old course's squares are %d times as many, grown out to fit" % int(grow))
	var lo := Vector2(2 * 8.0 * grow, 1 * 8.0 * grow)
	var hi := Vector2(4 * 8.0 * grow, 2 * 8.0 * grow)
	var fits := true
	for sq: Vector2i in old_track.all_paint().squares:
		var m := PaintedAreas.middle_of(sq)
		fits = fits and m.x > lo.x and m.x < hi.x and m.y > lo.y and m.y < hi.y
	check(fits and old_track.all_paint().kind_at(lo.x + 4.0, lo.y + 4.0) == "lava" and old_track.all_paint().kind_at(hi.x + 6.0, hi.y + 6.0) == "", "and cover the same ground")
	check(CourseDesign.from_dict(design.to_dict()).all_paint().squares == old_track.all_paint().squares and design.to_dict().grid == TrackPiece.TILE, "a design saves them at the new size")

	var plain := CourseDesign.from_dict({"start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 3}]})
	check(not plain.to_dict().has("paint"), "a course with none saves no paint")
	var painted := CourseDesign.from_dict({"grid": TrackPiece.TILE, "start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 3}], "paint": dict})
	check(painted.all_paint().to_dict() == dict and painted.duplicate_design().all_paint().squares == areas.squares, "a design keeps its paint through to_dict and duplicate")
	check(TrackPath.from_dict(painted.to_dict()).all_paint().squares == areas.squares, "a track reads it too")

	var shared := Sharing.read(Sharing.code_for(painted.to_dict()))
	check(shared.get("kind") == Sharing.COURSE and CourseDesign.from_dict(shared.data).all_paint().to_dict() == dict, "paint survives a share code")
	var bad := painted.to_dict()
	# Its painted water is a lake now; these check paint on its own.
	bad.erase("water")
	bad.paint = {"cell": 8.0, "runs": [[0, 0, 1, 5]]}
	check(Sharing.read(Sharing.code_for(bad)).has("why"), "a code with a run that isn't well formed is turned away")
	bad.paint = limit_paint(PaintedAreas.MOST_SQUARES + 1)
	check(Sharing.read(Sharing.code_for(bad)).has("why"), "a code with one square more than %d is turned away" % PaintedAreas.MOST_SQUARES)
	bad.paint = limit_paint(PaintedAreas.MOST_SQUARES)
	var most := Sharing.read(Sharing.code_for(bad))
	check(most.get("kind") == Sharing.COURSE and TrackPath.from_dict(most.data).all_paint().count() == PaintedAreas.MOST_SQUARES, "and one with %d is let in" % PaintedAreas.MOST_SQUARES)
	bad.paint = {"cell": 8.0, "runs": []}
	for k in PaintedAreas.MOST_SQUARES + 1:
		bad.paint.runs.append([k % 100, 0, 1, "water"])
	check(Sharing.read(Sharing.code_for(bad)).has("why"), "and so is one with a square painted over and over")
	bad.paint = {"cell": 1000.0, "runs": [[0, 0, 1, "water"]]}
	check(Sharing.read(Sharing.code_for(bad)).has("why"), "and one with squares of another size")
	bad.paint = {"cell": 8.0, "runs": [[0, PaintedAreas.MOST_SPAN - 1, 3, "water"]]}
	check(Sharing.read(Sharing.code_for(bad)).has("why"), "and one with a run past the edge")

	var old_far := {"grid": TrackPiece.OLD_TILE, "start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 3}],
		"paint": {"cell": 8.0, "runs": [[0, PaintedAreas.MOST_SPAN / 2 - 1, 2, "water"]]}}
	var far := TrackPath.from_dict(old_far).all_paint()
	var inside := true
	for sq: Vector2i in far.squares:
		inside = inside and PaintedAreas.within(sq)
	check(inside and not far.is_empty(), "an old course's squares grown past the edge are left out")

	var filling := PaintedAreas.new()
	for k in PaintedAreas.MOST_SQUARES:
		filling.set_square(Vector2i(k % 100, k / 100), "mud")
	check(filling.count() == 2000 and filling.full() and not filling.set_square(Vector2i(-5, -5), "mud") and filling.set_square(Vector2i(0, 0), "ice"), "past the most squares no more go in, but one can change type")
	var saved_course := CourseDesign.from_dict({"grid": TrackPiece.TILE, "start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 3}]})
	saved_course.paint = filling
	check(not Sharing.validate_saved(Sharing.COURSE, saved_course.to_dict()).has("why"), "a full painting saves and loads")

	_check_kept_water()
	_check_mirrored_paint()
	_check_meshes()
	print("All painted area checks passed." if failures == 0 else "%d painted area checks failed." % failures)
	quit(1 if failures > 0 else 0)


## Water and lava painted with the brush stay squares through saving, sharing,
## more painting and erasing, with a ground map or without. The same squares
## in an old file, with no "keep_water", are still read as lakes.
func _check_kept_water() -> void:
	for mapped in [false, true]:
		var what: String = "with a map" if mapped else "with no map"
		var course := {"grid": TrackPiece.TILE, "start": [0, 0, 0, 0], "pieces": [{"type": "straight", "length": 3}]}
		if mapped:
			var map := GroundMap.blank(Vector2(-256.0, -256.0), 65, 65)
			for i in map.heights.size():
				map.heights[i] = (i % 65) * 0.2
			course.ground = map.to_dict()
		var design := CourseDesign.from_dict(course)
		design.paint.paint_at(100.0, 100.0, "water", 3)
		design.paint.paint_at(100.0, -100.0, "lava", 3)
		var squares := design.paint.squares.duplicate()
		var saved: Dictionary = JSON.parse_string(JSON.stringify(design.to_dict()))
		var back := CourseDesign.from_dict(saved)
		var track := TrackPath.from_dict(saved)
		check(back.paint.squares == squares and back.waters.is_empty() and track.paint.squares == squares and track.waters.is_empty(), "%s: painted water and lava stay painted when saved" % what)
		check(back.ground == null or back.ground.heights == design.duplicate_design().ground.heights, "%s: and nothing's dug into the ground" % what)
		back.paint.paint_at(124.0, 100.0, "water", 3)
		back.paint.erase_at(100.0, -100.0, 3)
		var again := back.duplicate_design().duplicate_design()
		check(again.paint.count() == 18 and not again.paint.squares.values().has("lava") and again.waters.is_empty(), "%s: more can be painted and erased after (%d squares)" % [what, again.paint.count()])
		var shared := Sharing.read(Sharing.code_for(saved))
		check(shared.get("kind") == Sharing.COURSE and CourseDesign.from_dict(shared.data).paint.squares == squares, "%s: and it stays painted through a share code" % what)
		var old := saved.duplicate(true)
		old.paint.erase("keep_water")
		var read := CourseDesign.from_dict(old)
		check(read.paint.is_empty() and read.waters.bodies.size() == 2 and read.waters.bodies[0].has("pool" if mapped else "cells"), "%s: an old course's painted water is still read as lakes" % what)
		if not mapped:
			read.take_old_squares()
			check(read.paint.squares == squares and read.waters.is_empty(), "and the brush can take those squares back")


func _check_mirrored_paint() -> void:
	var basalt := TrackPath.load_file("res://data/tracks/basalt_bluffs.json")
	var lava := Vector2i(-5, 0)
	var ash := Vector2i(-6, 0)
	basalt.paint.set_square(ash, "ash")
	check(basalt.all_paint().square_type(lava) == "lava", "Basalt Bluffs has lava beside the road")
	basalt.apply_layout(true, true)
	var flipped := basalt.all_paint()
	check(flipped.kind_at(36.0, 4.0) == "lava" and flipped.kind_at(-36.0, 4.0) == "", "Basalt Bluffs' lava follows the mirrored layout")
	check(flipped.kind_at(44.0, 4.0) == "ash" and flipped.kind_at(-44.0, 4.0) == "", "painted ground follows the mirrored layout too")

	var angled := TrackPath.from_dict({"grid": TrackPiece.TILE, "start": [3.5, 0, -2.25, 1.0 / 6.0],
		"pieces": [{"type": "straight", "length": 3}], "paint": {"cell": 8.0, "runs": [[-2, 2, 1, "lava"]]}})
	var original := angled.all_paint()
	angled.apply_layout(true, false)
	var reflected := angled.all_paint()
	var same_field := true
	for sample_z in range(-17, -6):
		for sample_x in range(14, 27):
			var at := angled.laid_out(sample_x, sample_z)
			same_field = same_field and absf(reflected.field_at(at.x, at.y, "lava") - original.field_at(sample_x, sample_z, "lava")) < 0.00001
	check(same_field and reflected.to_dict() == original.to_dict(), "a 15 degree start mirrors the lava field without moving its saved squares")

	var hazard := DeepWater.new()
	hazard.paint = reflected
	hazard.paint_tops = {Vector2i(2, -2): 2.0}
	var wet := angled.laid_out(17.0, -12.0)
	var dry := angled.laid_out(15.0, -12.0)
	check(hazard.kind_at(Vector3(wet.x, 0.0, wet.y)) == "lava" and is_equal_approx(hazard.paint_top(wet.x, wet.y), 2.0)
		and hazard.kind_at(Vector3(dry.x, 0.0, dry.y)) == "", "a kart starts to burn at the reflected edge of its lava square")

	var scenery := Scenery.new(angled, angled.theme)
	scenery.paint = reflected
	scenery.water = hazard
	scenery._build_paint()
	var draw := scenery.get_node_or_null("Paint lava") as MultiMeshInstance3D
	var covers_wet := false
	var covers_dry := false
	var faces_up := draw != null
	if draw != null:
		var faces := draw.multimesh.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var triangle := PackedVector2Array()
			for j in range(i, i + 3):
				triangle.append(Vector2(faces[j].x, faces[j].z))
			faces_up = faces_up and (triangle[1] - triangle[0]).cross(triangle[2] - triangle[0]) > 0.0
			covers_wet = covers_wet or Geometry2D.is_point_in_polygon(wet, triangle)
			covers_dry = covers_dry or Geometry2D.is_point_in_polygon(dry, triangle)
	check(covers_wet and not covers_dry and faces_up, "the reflected lava mesh faces up and follows the hazard edge")
	scenery.free()


## The meshes cover the ground each type's field says is its own, and
## nothing else, wherever types meet or squares touch at their corners.
func _check_meshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var types := ["water", "mud", "sand", "ice"]
	var looks := {}
	for k in types.size():
		looks[types[k]] = [Color.WHITE, Color.WHITE, 0, 1, k, k]
	for mirrored in [false, true]:
		var areas := PaintedAreas.new()
		for z in 9:
			for x in 9:
				if rng.randf() < 0.6:
					areas.set_square(Vector2i(x - 4, z - 4), types[rng.randi() % types.size()])
		if mirrored:
			# Across a line at 20 degrees, 3 m from the middle.
			var turn := deg_to_rad(40.0)
			areas.grid_to_world = Transform2D(Vector2(cos(turn), sin(turn)), Vector2(sin(turn), -cos(turn)), Vector2(-sin(turn * 0.5), cos(turn * 0.5)) * 6.0)
		var water := DeepWater.new()
		water.paint = areas
		water.paint_tops = areas.surface_levels(func(_x: float, _z: float) -> float: return 0.0)
		var flat := func(_x: float, _z: float) -> float: return 0.0
		var drawn := {}
		var up := true
		for draw in PaintMesher.new(areas, null, water, flat, 0.0).build(looks):
			var type: String = types[draw.grain]
			for i in range(0, draw.order.size(), 3):
				var triangle := PackedVector2Array()
				for j in 3:
					var p := draw.points[draw.order[i + j]]
					triangle.append(Vector2(p.x, p.z))
				up = up and (triangle[1] - triangle[0]).cross(triangle[2] - triangle[0]) > 0.0
				drawn[triangle] = type
		var tried := 0
		var wrong := 0
		for n in 1500:
			var at := areas.world_at(Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-40.0, 40.0)))
			var kind := areas.kind_at(at.x, at.y)
			var level := areas.level_at(at.x, at.y)
			# Not right on an edge, which the mesh cuts straight across.
			var ahead := level
			for type: String in types:
				if type != kind:
					ahead = minf(ahead, level - areas.field_at(at.x, at.y, type))
			if (kind != "" and (level < 0.33 or ahead < 0.12)) or (kind == "" and types.any(func(type: String) -> bool: return areas.field_at(at.x, at.y, type) > 0.17)):
				continue
			tried += 1
			var found := []
			for triangle: PackedVector2Array in drawn:
				if Geometry2D.point_is_inside_triangle(at, triangle[0], triangle[1], triangle[2]) and not drawn[triangle] in found:
					found.append(drawn[triangle])
			if found != ([kind] if kind != "" else []):
				wrong += 1
		check(up and tried > 800 and wrong == 0, "%s: the meshes cover just the ground their types' fields do (%d spots, %d wrong)" % ["mirrored" if mirrored else "plain", tried, wrong])
