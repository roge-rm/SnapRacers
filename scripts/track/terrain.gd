class_name Terrain
extends StaticBody3D

## The ground a hilly course sits on: grass that rolls with the hills or the
## course's ground map (see TrackPath.ground_height()) and meets the road
## level, so the road never floats above it or sinks into it.
##
## Right beside the road the ground is as high as the road, level across,
## like a real track's verges. Out over the runoff it eases back to the
## hills. Under road up in the air (a bridge, a loop, a jump's gap) it's just
## the hills. On a map a hill beside the road becomes a cutting and a valley
## an embankment, and the outer EDGE metres ease down to the map's lowest
## edge point, so a high side doesn't end in a cliff.
##
## It's a grid of heights CELL metres apart, drawn as one mesh on the studded
## baseplate, and karts drive on it like the flat grass. A flat course uses
## the plain flat grass instead, which is quicker to make.

const CELL := 4.0
## How far out from the road's edge the ground takes to go from the road's
## height to the hills'.
const BLEND := 30.0
## How far below the road the ground sits under it, out of sight.
const SINK := 0.03
## The same with a map, a little deeper, since the road's grade there can
## change more between the ground's points.
const MAP_SINK := 0.05
## On a theme with "drop" (see Scenery.THEMES) road up in the air runs along
## the top of a ridge: the ground comes up to LEDGE below the road's edge,
## where the theme's supports show as a cliff, and falls away CLIFF metres
## for every metre out, down into a valley that many metres below the hills.
## The valley reaches DROP_REACH past the road's edge, and stays clear of
## road on the ground by RUNOFF, easing back over DROP_BANK past that. Road
## DROP_FULL higher than the hills gets the whole drop, lower road less.
const DROP_REACH := 70.0
const DROP_FULL := 4.0
const DROP_BANK := 16.0
const CLIFF := 1.6
const LEDGE := 7.0
## How far the ground dips under the middle of painted water or lava, below
## its surface.
const BASIN := 1.2
## How far past a pit's width its sides slope up to the ground.
const PIT_RAMP := 5.0
## Crater landmarks dig a round bowl this many metres across at their size
## 1, with a raised rim, under their rocks (see _craters()). A theme with
## "craters" scatters that many small ones, CRATER_SMALL metres across or
## less, well clear of the road.
const CRATERS := {"crater": 40.0, "big_crater": 160.0}
const CRATER_SMALL := Vector2(8.0, 22.0)
## How deep a crater is for its radius, the most any is, and how high its
## rim stands for its depth.
const CRATER_DEPTH := 0.3
const CRATER_DEEPEST := 6.0
const CRATER_RIM := 0.4
## How far in from the grid's edge the ground of a map eases down to `rim`.
## The grid reaches 125 m past the road, so this leaves 45 m for the road's
## cut and fill, and a map 25 m top to bottom comes down at most about 45%.
const EDGE := 80.0

var track: TrackPath
## The corner of the grid, and how many points across and down it has.
var origin := Vector2.ZERO
var cols := 0
var rows := 0
var heights := PackedFloat32Array()
## The ground's normal at each point, for what's laid on it.
var normals := PackedVector3Array()
## How high each painted pool of water or lava sits, as square -> height (see
## PaintedAreas.surface_levels()).
var paint_levels := {}
## Where a theme with "pit" has dug the ground out under a jump split's gap:
## each is [the middle of the floor, which way the road runs, the width], and
## `dug` is how far each grid point is dug down. See _dig_pits().
var pits: Array = []
var dug := PackedFloat32Array()
## How high the edge of the grid is on a course with a map: the lowest the map
## gets along it. Scenery's far floor sits just under it.
var rim := 0.0
## Each crater as [x, z, radius] (see CRATERS).
var craters: Array = []


func _init(path: TrackPath, reach: float) -> void:
	track = path
	collision_layer = Kart.LAYER_WORLD
	var floor: String = "grass"
	if Scenery.THEMES.has(track.theme):
		floor = Scenery.THEMES[track.theme].get("floor", "grass")
	var grass: Array = track.offroad_grip_and_drag(floor)
	set_meta("offroad", true)
	set_meta("surface", floor)
	set_meta("grip", grass[0])
	set_meta("drag", grass[1])
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in track.points:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	origin = lo - Vector2.ONE * reach
	cols = int((hi.x - lo.x + reach * 2.0) / CELL) + 2
	rows = int((hi.y - lo.y + reach * 2.0) / CELL) + 2
	_work_out_heights()


## How high the ground is here, between the grid's points.
func height_at(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / CELL, 0.0, cols - 1.001)
	var fz := clampf((z - origin.y) / CELL, 0.0, rows - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var ax := fx - ix
	var az := fz - iz
	var h00 := heights[iz * cols + ix]
	var h10 := heights[iz * cols + ix + 1]
	var h01 := heights[(iz + 1) * cols + ix]
	var h11 := heights[(iz + 1) * cols + ix + 1]
	return lerpf(lerpf(h00, h10, ax), lerpf(h01, h11, ax), az)


func _point(x: int, z: int) -> Vector2:
	return origin + Vector2(x, z) * CELL


## Whether the road at this sample lies on the ground, rather than up in the
## air or leaning on a wall ride. The flat run in and out of a loop does, even
## though the whole loop is sticky, and so does a banked bend tilting around
## its middle (see _banked()).
func _on_ground(k: int) -> bool:
	return track.solids[k] and (track.ups[k].y > 0.985 or _banked(k)) \
		and track.points[k].y - track.grounds[k] < TrackBuilder.RAISED


## Whether the road at this sample is up in the air off the ground, for a
## theme's drop.
func _up_high(k: int) -> bool:
	return track.solids[k] and not track.stickies[k] and track.points[k].y - track.grounds[k] >= TrackBuilder.RAISED


## Whether the road at this sample is solid but not on the ground, like a
## wall ride, which the hills have to keep under.
func _off_ground(k: int) -> bool:
	return track.solids[k] and not _on_ground(k)


func _work_out_heights() -> void:
	var edge := track.width * 0.5 + TrackPath.KERB
	var flat := _spread(_on_ground)
	var leaning := _spread(_off_ground)
	var nearest: PackedInt32Array = flat[0]
	var gap: PackedFloat32Array = flat[1]
	var tilted: PackedInt32Array = leaning[0]
	var tilted_gap: PackedFloat32Array = leaning[1]
	var drop: float = Scenery.theme_named(track.theme).get("drop", 0.0)
	var high: Array = _spread(_up_high) if drop > 0.0 else []
	_find_craters(edge)
	# On an island the ground is just under the sea from ISLAND_WET inside the
	# shores out, and eases up to the road's kerbs from there. The rings inside
	# the shore, CELL apart, say how far in each point is.
	var rings: Array[PackedByteArray] = []
	var sea := 0.0
	if Scenery.theme_named(track.theme).get("island", false):
		var shores := Scenery.island_shores(track)
		sea = Scenery.island_level(track, shores) - 0.02
		if not shores.is_empty():
			for j in int(ceilf((Scenery.ISLAND_SHORE - Scenery.ISLAND_WET) / CELL)):
				var ring := Scenery.shrunk(shores, Scenery.ISLAND_WET + j * CELL)
				if ring.is_empty():
					break
				rings.append(Scenery.inside_all(ring, origin, cols, rows, CELL))
	# Beside a sea along one side the ground eases down to it the same way,
	# going by how far inland each point is.
	var side: Array = []
	if Scenery.theme_named(track.theme).get("sea", false):
		side = Scenery.sea_side(track)
		sea = Scenery.sea_level(track, side) - 0.02
	var mapped := track.ground != null
	if mapped:
		rim = _lowest_edge()
	heights.resize(cols * rows)
	# How far the edge easing lowers each point, for the lakes (see Waters.lift).
	var eased_by := PackedFloat32Array()
	if mapped:
		eased_by.resize(cols * rows)
	var banks := track.has_banks()
	var splits := track.has_splits
	var has_rings := not rings.is_empty()
	var direct_map: GroundMap = track.ground if not track.mirrored else null
	for z in rows:
		for x in cols:
			var i := z * cols + x
			var at := _point(x, z)
			var h := direct_map.height_at(at.x, at.y) if direct_map != null else track.ground_height(at.x, at.y)
			if mapped:
				var in_from := minf(minf(x, cols - 1 - x), minf(z, rows - 1 - z)) * CELL
				var eased := lerpf(rim, h, smoothstep(0.0, EDGE, in_from))
				eased_by[i] = maxf(h - eased, 0.0)
				h = eased
			if not high.is_empty() and high[0][i] >= 0:
				var up: int = high[0][i]
				var lift := clampf((track.points[up].y - track.grounds[up] - TrackBuilder.RAISED) / DROP_FULL, 0.0, 1.0)
				var near := 1.0 - smoothstep(edge, edge + DROP_REACH, high[1][i])
				var away := smoothstep(edge + Scenery.RUNOFF, edge + Scenery.RUNOFF + DROP_BANK, gap[i])
				var ridge := _low_edge(up, edge) - LEDGE - maxf(high[1][i] - edge, 0.0) * CLIFF
				h = maxf(h - drop * lift * near * away, ridge)
			if not craters.is_empty():
				h += _crater_dip(at)
			if not side.is_empty():
				var from := Scenery.BEACH + 6.0
				h = lerpf(sea, h, smoothstep(from, from + Scenery.ISLAND_RAMP, Scenery.inland_of(at, side)))
			# A split's road reaches further out than the road's width.
			var k := nearest[i]
			var reach := track.outer_half(k) + TrackPath.KERB if splits and k >= 0 else edge
			if not has_rings and gap[i] >= reach + BLEND and tilted_gap[i] >= edge + BLEND:
				# At full blend only rounding in the two lerps can change h.
				# Allow a nanometre either way before rounding to float32.
				var bounds := Vector2(h - 1e-9, h + 1e-9)
				if h == 0.0 or bounds.x == bounds.y:
					heights[i] = h
					continue
			# Beside road on the ground, the ground comes up to meet its lower
			# edge, which is the road's height unless it's starting to lean.
			# Beside a banked bend it follows the lean out to each edge, down
			# to the low one and up to the high one, so there's nothing to
			# drop off or wedge under.
			if k >= 0:
				var meet := _leaning_edge(k, reach, at) if banks and _banked(k) else _low_edge(k, reach, at)
				h = lerpf(meet, h, smoothstep(reach, reach + BLEND, gap[i]))
			# Under and beside other road that leans, like a wall ride, the
			# ground stays below its low edge.
			k = tilted[i]
			if k >= 0:
				h = minf(h, lerpf(_low_edge(k, edge, at), h, smoothstep(edge, edge + BLEND, tilted_gap[i])))
			# The island's shore comes after the road's blend, since it's
			# nearer the road than BLEND.
			if has_rings:
				var inside := 0
				while inside < rings.size() and rings[inside][i] == 1:
					inside += 1
				h = lerpf(sea, h, smoothstep(0.0, float(rings.size()), float(inside)))
			heights[i] = h
	_dig_pits()
	# Rivers carve their channels and lakes fill their hollows on the ground
	# as built (see Waters).
	if track.waters.has_real():
		track.waters.use_land(track)
		heights = track.waters.settle(origin, cols, rows, heights, Waters.blocked_grid(track, origin, cols, rows), eased_by)
	_basins(gap, edge)


## The craters from the course's crater landmarks, and on a theme with
## "craters" that many small ones at random spots well clear of any road,
## the same every time for a course of this name.
func _find_craters(edge: float) -> void:
	for mark in track.landmarks:
		var kind := str(mark.get("prop", ""))
		if not CRATERS.has(kind):
			continue
		var at: Array = mark.get("at", [0.0, 0.0])
		craters.append([float(at[0]), float(at[1]), CRATERS[kind] * 0.5 * float(mark.get("scale", 1.0))])
	var count: int = Scenery.theme_named(track.theme).get("craters", 0)
	if count <= 0:
		return
	var gap: PackedFloat32Array = _spread(func(_k: int) -> bool: return true)[1]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([track.name, "craters"])
	var tries := 0
	var wanted := craters.size() + count
	while craters.size() < wanted and tries < count * 40:
		tries += 1
		var x := rng.randi_range(0, cols - 1)
		var z := rng.randi_range(0, rows - 1)
		var r := rng.randf_range(CRATER_SMALL.x, CRATER_SMALL.y) * 0.5
		var at := _point(x, z)
		if gap[z * cols + x] < edge + Scenery.RUNOFF + r * 1.6:
			continue
		var free := true
		for c in craters:
			if at.distance_to(Vector2(c[0], c[1])) < c[2] * 1.3 + r * 1.3:
				free = false
				break
		if free:
			craters.append([at.x, at.y, r])


## How far the craters lower (or their rims raise) the ground here.
func _crater_dip(at: Vector2) -> float:
	var change := 0.0
	for c in craters:
		var r: float = c[2]
		var s := at.distance_to(Vector2(c[0], c[1])) / r
		if s > 1.8:
			continue
		var deep := minf(r * CRATER_DEPTH, CRATER_DEEPEST)
		var bowl := -deep * (1.0 - s * s) if s < 1.0 else 0.0
		change += bowl + deep * CRATER_RIM * exp(-pow((s - 1.0) / 0.25, 2.0))
	return change


## On a theme with "pit" (see Scenery.THEMES) the ground under the gap of a
## jump split's jump branch is dug that many metres down, with sloping sides,
## so a kart that doesn't make the jump falls in (see in_pit()).
func _dig_pits() -> void:
	var depth: float = Scenery.theme_named(track.theme).get("pit", 0.0)
	if depth <= 0.0 or not track.has_splits:
		return
	var spots := []
	for k in track.points.size():
		var piece: TrackPiece = track.pieces[track.piece_of[k]]
		if piece.type != "jump_split":
			continue
		for side in 2:
			if not piece.jump_branch(side) or track.branch_solid(k, side):
				continue
			var lane := track.branch_lefts[k] if side == 0 else track.branch_rights[k]
			var flat := Vector3(track.rights[k].x, 0.0, track.rights[k].z).normalized()
			var forward := Vector3(track.forwards[k].x, 0.0, track.forwards[k].z).normalized()
			var at := track.points[k] + flat * lane.x
			spots.append([Vector2(at.x, at.z), lane.y * 0.5 + 1.0, forward, at.y])
	if spots.is_empty():
		return
	dug.resize(cols * rows)
	for spot in spots:
		var reach: float = spot[1] + PIT_RAMP
		var cx := int(roundf((spot[0].x - origin.x) / CELL))
		var cz := int(roundf((spot[0].y - origin.y) / CELL))
		var span := int(ceilf(reach / CELL))
		for x in range(maxi(cx - span, 0), mini(cx + span + 1, cols)):
			for z in range(maxi(cz - span, 0), mini(cz + span + 1, rows)):
				var i := z * cols + x
				var away := smoothstep(spot[1], reach, _point(x, z).distance_to(spot[0]))
				dug[i] = maxf(dug[i], depth * (1.0 - away))
	for i in dug.size():
		heights[i] -= dug[i]
	for spot in spots:
		pits.append([Vector3(spot[0].x, height_at(spot[0].x, spot[0].y), spot[0].y), spot[2], spot[1] * 2.0 - 2.0])


## Whether the ground here is dug out as a pit, most of the way down.
func in_pit(x: float, z: float) -> bool:
	if dug.is_empty():
		return false
	var cx := clampi(int(roundf((x - origin.x) / CELL)), 0, cols - 1)
	var cz := clampi(int(roundf((z - origin.y) / CELL)), 0, rows - 1)
	return dug[cz * cols + cx] > Scenery.theme_named(track.theme).get("pit", 0.0) * 0.5


## The lowest the ground gets along the grid's edge, read every CELL.
func _lowest_edge() -> float:
	var low := INF
	for x in cols:
		for z in [0, rows - 1]:
			var at := _point(x, z)
			low = minf(low, track.ground_height(at.x, at.y))
	for z in rows:
		for x in [0, cols - 1]:
			var at := _point(x, z)
			low = minf(low, track.ground_height(at.x, at.y))
	return low


## Under painted water and lava the ground comes down from the hills, from
## where the field starts, to the pool's level at its deep line, then dips
## below it in the middle. Ground within a metre of the kerbs of road on the
## ground, which is `gap` away from it, is left alone.
func _basins(gap: PackedFloat32Array, edge: float) -> void:
	var paint := Scenery.paint_of(track)
	if not paint.has_deep():
		return
	paint_levels = paint.surface_levels(height_at)
	var lo := Vector2i(cols, rows)
	var hi := Vector2i(-1, -1)
	for square: Vector2i in paint_levels:
		var corner := Vector2(square) * PaintedAreas.CELL
		for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			var at := (paint.world_at(corner + offset * PaintedAreas.CELL) - origin) / CELL
			lo = lo.min(Vector2i(at.floor()) - Vector2i(2, 2))
			hi = hi.max(Vector2i(at.ceil()) + Vector2i(2, 2))
	lo = lo.max(Vector2i.ZERO)
	hi = hi.min(Vector2i(cols - 1, rows - 1))
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var at := _point(x, z)
			var field := paint.deep_field_at(at.x, at.y)
			var i := z * cols + x
			if field <= 0.0 or gap[i] < edge + 1.0:
				continue
			var level := paint.pool_level_at(paint_levels, at.x, at.y)
			var h := heights[i]
			if field < PaintedAreas.DEEP:
				h = lerpf(maxf(h, level), level, smoothstep(0.0, PaintedAreas.DEEP, field))
			else:
				h = minf(h, level) - BASIN * smoothstep(PaintedAreas.DEEP, 1.0, field)
			heights[i] = h


## How high the ground's drawn surface is here: the same triangles as the
## mesh, so something laid on it sits exactly on top.
func surface_at(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / CELL, 0.0, cols - 1.001)
	var fz := clampf((z - origin.y) / CELL, 0.0, rows - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var ax := fx - ix
	var az := fz - iz
	var i := iz * cols + ix
	if ax + az <= 1.0:
		return heights[i] + (heights[i + 1] - heights[i]) * ax + (heights[i + cols] - heights[i]) * az
	var d := heights[i + cols + 1]
	return d + (heights[i + cols] - d) * (1.0 - ax) + (heights[i + 1] - d) * (1.0 - az)


## Just under the lower edge of the road at this sample. With a map, given
## the grid point `at`, it's the road's height level with that point, since
## the nearest sample can be half a metre along on a 12% slope.
func _low_edge(k: int, edge: float, at := Vector2.INF) -> float:
	var y := track.points[k].y
	if track.ground != null and at != Vector2.INF:
		var flat := Vector2(track.forwards[k].x, track.forwards[k].z)
		if flat.length() > 0.1:
			var along := (at - Vector2(track.points[k].x, track.points[k].z)).dot(flat.normalized())
			y = track.point_at(track.distances[k] + clampf(along, -TrackPath.SAMPLE, TrackPath.SAMPLE)).y
	return y - edge * absf(track.rights[k].y) - (MAP_SINK if track.ground != null else SINK)


## Whether the road at this sample is a banked bend tilting around its
## middle with the middle on the ground (see TrackPiece.tilts()).
func _banked(k: int) -> bool:
	return track.pieces[track.piece_of[k]].tilts() and not track.stickies[k] \
		and track.points[k].y - track.grounds[k] < TrackBuilder.RAISED


## How high the leaning road is at `at`, or at its edge nearest `at` if
## that's beyond `edge`, just under its surface. It sits as much lower again
## as the road rises across half a CELL, since the grid's heights in between
## are drawn straight across and would poke through by the low edge.
func _leaning_edge(k: int, edge: float, at: Vector2) -> float:
	var p := track.points[k]
	var right := track.rights[k]
	var flat := Vector2(right.x, right.z)
	var across := 0.0
	if flat.length() > 0.01:
		across = (at - Vector2(p.x, p.z)).dot(flat.normalized()) / flat.length()
	return p.y + clampf(across, -edge, edge) * right.y - absf(right.y) * CELL * 0.5 - (MAP_SINK if track.ground != null else SINK)


## The nearest road sample that `use` picks to every point of the grid, and
## how far away it is, spread out across the grid in two sweeps from the
## points right beside the road (the usual trick for a distance map).
func _spread(use: Callable) -> Array:
	var count := cols * rows
	var nearest := PackedInt32Array()
	nearest.resize(count)
	nearest.fill(-1)
	var gap := PackedFloat32Array()
	gap.resize(count)
	gap.fill(INF)
	var samples := PackedVector2Array()
	samples.resize(track.points.size())
	var seeded := false
	for k in track.points.size():
		if not use.call(k):
			continue
		seeded = true
		var p := Vector2(track.points[k].x, track.points[k].z)
		samples[k] = p
		var cx := int(roundf((p.x - origin.x) / CELL))
		var cz := int(roundf((p.y - origin.y) / CELL))
		for z in range(maxi(cz - 2, 0), mini(cz + 3, rows)):
			for x in range(maxi(cx - 2, 0), mini(cx + 3, cols)):
				var d := (origin + Vector2(x, z) * CELL).distance_to(p)
				var i := z * cols + x
				if d < gap[i]:
					gap[i] = d
					nearest[i] = k
	if not seeded:
		return [nearest, gap]
	for step: int in [-1, 1]:
		# Keep the same order for ties. Only the first and last columns
		# need to skip neighbours across the end of a row.
		var row: int = step * cols
		var offsets := PackedInt32Array([step, row, row + step, row - step])
		var first := PackedInt32Array([row, row - step])
		var last := PackedInt32Array([step, row, row + step])
		var top := PackedInt32Array([step])
		for j in rows:
			var z := j if step < 0 else rows - 1 - j
			for t in cols:
				var x := t if step < 0 else cols - 1 - t
				var i := z * cols + x
				var best := nearest[i]
				var distance := gap[i]
				var here := origin + Vector2(x, z) * CELL
				var neighbours := offsets
				if j == 0:
					if t == 0:
						continue
					neighbours = top
				elif t == 0:
					neighbours = first
				elif t == cols - 1:
					neighbours = last
				for offset: int in neighbours:
					var k := nearest[i + offset]
					if k < 0 or k == best:
						continue
					var d := here.distance_to(samples[k])
					if d < distance:
						distance = d
						best = k
				if best != nearest[i]:
					nearest[i] = best
					gap[i] = distance
	return [nearest, gap]


func _ready() -> void:
	var vertices := PackedVector3Array()
	vertices.resize(cols * rows)
	normals.resize(cols * rows)
	for z in rows:
		for x in cols:
			var i := z * cols + x
			var at := _point(x, z)
			vertices[i] = Vector3(at.x, heights[i], at.y)
			var left := heights[z * cols + maxi(x - 1, 0)]
			var right := heights[z * cols + mini(x + 1, cols - 1)]
			var near := heights[maxi(z - 1, 0) * cols + x]
			var far := heights[mini(z + 1, rows - 1) * cols + x]
			normals[i] = Vector3(left - right, CELL * 2.0, near - far).normalized()
	var indices := PackedInt32Array()
	indices.resize(6 * (cols - 1) * (rows - 1))
	var index := 0
	for z in rows - 1:
		for x in cols - 1:
			var a := z * cols + x
			var b := a + 1
			var c := a + cols
			var d := c + 1
			indices[index] = a
			indices[index + 1] = b
			indices[index + 2] = c
			indices[index + 3] = b
			indices[index + 4] = d
			indices[index + 5] = c
			index += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var look := MeshInstance3D.new()
	look.mesh = mesh
	var theme := Scenery.theme_named(track.theme)
	look.material_override = TrackBuilder.ground_material(theme)
	Scenery.grass_patches(look.material_override, track)
	Scenery.field_lines(look.material_override, track)
	add_child(look)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	add_child(shape)
