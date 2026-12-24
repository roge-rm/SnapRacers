class_name PaintMesher
extends RefCounted

## Makes the meshes of a course's painted ground: the middle of each type and
## the edge band round it, cut from the field sampled every STEP metres (see
## PaintedAreas). Where two types meet, each takes the side where its field is
## stronger. Water and lava lie flat at their pool's level, over its whole
## edge on hills so the shore is where the ground comes up through it; the
## rest lies on the ground. Parts the shader draws the same way, like sand and
## the sandy edge of water, share one mesh with a colour on each corner.
##
## The blur is narrower than a square, so a cell between four samples only
## reaches the four squares round one corner of the squares' grid. The 4 by 4
## cells round a corner make a patch, and a patch's shape goes only by which
## of its squares have the type and which of the others are alike. Each shape
## is cut once and laid down wherever it turns up.

const STEP := 2.0
## Cells along a patch's side, as wide as a square.
const SIDE := 4
## Fields this close to a level are on it.
const NEAR := 0.00001
## How fine the places of corners are told apart, in steps a metre.
const FINE := 256.0
## The four squares round a corner of the grid.
const ROUND: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]


## One mesh being made, for one surface and grain of the shader.
class Draw:
	var name := ""
	var surface := 0
	var grain := 0
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var order := PackedInt32Array()

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = order
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out


## Triangles of a patch's shape. The corners the patches or strips beside it
## can have too come first, `shared` of them, with their places in `keys`.
class Part:
	var shared := 0
	var keys: Array[Vector2i] = []
	## From the middle of the patch, turned like the layout.
	var points := PackedVector3Array()
	var order := PackedInt32Array()


## A patch's shape: the band at the edge, the middle, and the whole cells of
## the middle as z * SIDE + x, which are joined up into strips.
class Shape:
	var band := Part.new()
	var middle := Part.new()
	var full := PackedInt32Array()


var paint: PaintedAreas
var terrain: Terrain
var water: DeepWater
var ground: Callable
## How far painted ground lies above the ground.
var lift := 0.0

var _to_world := Transform2D.IDENTITY
## Whether a triangle has to be turned over to face up, in a mirrored layout.
var _turned := false
## A patch's first sample from its middle. The samples line up with the hills'
## grid, so cells don't cross its triangles.
var _start := Vector2.ZERO
var _shapes := {}
var _heights := PackedFloat32Array()
var _normals := PackedVector3Array()


func _init(paint_: PaintedAreas, terrain_: Terrain, water_: DeepWater, ground_: Callable, lift_: float) -> void:
	paint = paint_
	terrain = terrain_
	water = water_
	ground = ground_
	lift = lift_


## The meshes for every type, given what each looks like: type ->
## [colour, edge colour, surface, edge surface, grain, edge grain].
func build(looks: Dictionary) -> Array[Draw]:
	var draws: Array[Draw] = []
	if paint.is_empty():
		return draws
	_to_world = paint.grid_to_world
	_turned = _to_world.determinant() < 0.0
	var base := Vector2.ZERO
	if terrain != null:
		base = _to_world * terrain.origin
		_heights = terrain.heights
		_normals = terrain.normals
	# The first sample whose cell still reaches the patch's own corner.
	var out := STEP + PaintedAreas.BLUR * 0.5
	_start = Vector2(ceilf((-out - base.x) / STEP) * STEP + base.x, ceilf((-out - base.y) / STEP) * STEP + base.y)
	# The patches each type is in, each with its shape (see _shape()).
	var patches := {}
	for square: Vector2i in paint.squares:
		var type: String = paint.squares[square]
		if not patches.has(type):
			patches[type] = {}
		var of_type: Dictionary = patches[type]
		for back in ROUND:
			of_type[square - back] = 0
	for type: String in patches:
		var look: Array = looks[type]
		var pool := PaintedAreas.effect_of(type) != ""
		_build_type(type, patches[type], pool,
			_draw_for(draws, look[2], look[4], "Paint %s" % type), look[0],
			_draw_for(draws, look[3], look[5], "Paint %s edge" % type), look[1])
	return draws.filter(func(draw: Draw) -> bool: return not draw.order.is_empty())


static func _draw_for(draws: Array[Draw], surface: int, grain: int, called: String) -> Draw:
	for draw in draws:
		if draw.surface == surface and draw.grain == grain:
			return draw
	var draw := Draw.new()
	draw.name = called
	draw.surface = surface
	draw.grain = grain
	draws.append(draw)
	return draw


func _build_type(type: String, patches: Dictionary, pool: bool, middle: Draw, colour: Color, band: Draw, edge_colour: Color) -> void:
	var hills := terrain != null
	# Where each shared corner went in each mesh, and the whole cells of the
	# middle by row and level.
	var middle_seen := {}
	var band_seen := {}
	var rows := {}
	for at: Vector2i in patches:
		# 1 for this type, 0 for nothing, and 2 on for the others in turn.
		var pattern := 0
		var others := []
		var level := lift
		for back in ROUND:
			var there: String = paint.squares.get(at + back, "")
			var code := 0
			if there == type:
				code = 1
				if pool:
					level = water.paint_tops.get(at + back, lift)
			elif there != "":
				code = others.find(there) + 2
				if code == 1:
					others.append(there)
					code = others.size() + 1
			pattern = pattern * 5 + code
		if pool and hills and _on_shore(at, level):
			# The edge lies on the ground wherever that comes up to the pool's
			# level, and the pool covers the rest.
			for cell in SIDE * SIDE:
				var beached := _on_shore(at, level, cell)
				var one := _shape(pattern, true, cell, beached)
				_lay(middle, middle_seen, one.middle, at, level, colour)
				_lay(band, band_seen, one.middle if beached else one.band, at, NAN, edge_colour)
				if not one.full.is_empty():
					_keep_full(rows, one.full, at, level)
			continue
		var shape := _shape(pattern, pool and hills, -1, hills and not pool)
		_lay(middle, middle_seen, shape.middle, at, level if pool else NAN, colour)
		_lay(band, band_seen, shape.band, at, NAN, edge_colour)
		if not shape.full.is_empty():
			_keep_full(rows, shape.full, at, level if pool else NAN)
	_lay_strips(middle, middle_seen, rows, colour)


## Whether the ground comes up to a pool's level in a patch, or in one of its
## cells.
func _on_shore(at: Vector2i, level: float, cell := -1) -> bool:
	var first := Vector2(at) * PaintedAreas.CELL + _start
	var size := SIDE
	if cell >= 0:
		first += Vector2(cell % SIDE, cell / SIDE) * STEP
		size = 1
	for z in size + 1:
		for x in size + 1:
			var spot := _to_world * (first + Vector2(x, z) * STEP)
			if terrain.surface_at(spot.x, spot.y) > level - lift - 0.05:
				return true
	return false


## Adds a part of the patch at `at`, at `level` or on the ground if that's NAN.
func _lay(draw: Draw, seen: Dictionary, part: Part, at: Vector2i, level: float, colour: Color) -> void:
	if part.order.is_empty():
		return
	var middle := _to_world * (Vector2(at) * PaintedAreas.CELL)
	var origin := Vector3(middle.x, level, middle.y)
	var places := PackedInt32Array()
	places.resize(part.shared)
	var from := at * roundi(PaintedAreas.CELL * FINE)
	for k in part.shared:
		var key := part.keys[k] + from
		var index: int = seen.get(key, -1)
		if index < 0:
			index = _add(draw, part.points[k] + origin, level, colour)
			seen[key] = index
		places[k] = index
	var next := draw.points.size() - part.shared
	for k in range(part.shared, part.points.size()):
		_add(draw, part.points[k] + origin, level, colour)
	for k in part.order:
		draw.order.append(places[k] if k < part.shared else k + next)


## Adds a corner and returns its index. On the hills it's on the triangles
## they're drawn with (see Terrain.surface_at()), with the normal of the
## nearest point of their grid.
func _add(draw: Draw, spot: Vector3, level: float, colour: Color) -> int:
	var normal := Vector3.UP
	if is_nan(level):
		if terrain == null:
			spot.y = float(ground.call(spot.x, spot.z)) + lift
		else:
			var cols := terrain.cols
			var fx := clampf((spot.x - terrain.origin.x) / Terrain.CELL, 0.0, cols - 1.001)
			var fz := clampf((spot.z - terrain.origin.y) / Terrain.CELL, 0.0, terrain.rows - 1.001)
			var ix := int(fx)
			var iz := int(fz)
			var ax := fx - ix
			var az := fz - iz
			var i := iz * cols + ix
			if ax + az <= 1.0:
				var h := _heights[i]
				spot.y = h + (_heights[i + 1] - h) * ax + (_heights[i + cols] - h) * az + lift
			else:
				var h := _heights[i + cols + 1]
				spot.y = h + (_heights[i + cols] - h) * (1.0 - ax) + (_heights[i + 1] - h) * (1.0 - az) + lift
			normal = _normals[(iz + int(az + 0.5)) * cols + ix + int(ax + 0.5)]
	draw.points.append(spot)
	draw.normals.append(normal)
	draw.colours.append(colour)
	return draw.points.size() - 1


func _keep_full(rows: Dictionary, full: PackedInt32Array, at: Vector2i, level: float) -> void:
	for cell in full:
		var row := at.y * SIDE + cell / SIDE
		if not rows.has(row):
			rows[row] = [PackedInt32Array(), {}]
		var x := at.x * SIDE + cell % SIDE
		rows[row][0].append(x)
		rows[row][1][x] = level


## Adds the whole cells in `rows` (row -> the cells in it and the level of
## each), each run of them at one level along a row as one strip.
func _lay_strips(draw: Draw, seen: Dictionary, rows: Dictionary, colour: Color) -> void:
	var fine := roundi(STEP * FINE)
	for z: int in rows:
		var xs: PackedInt32Array = rows[z][0]
		var levels: Dictionary = rows[z][1]
		xs.sort()
		var from := xs[0]
		for k in xs.size():
			var level: float = levels[xs[k]]
			if k + 1 < xs.size() and xs[k + 1] == xs[k] + 1 and (is_nan(level) or levels[xs[k + 1]] == level):
				continue
			var places := PackedInt32Array()
			for corner: Vector2i in [Vector2i(from, z), Vector2i(xs[k] + 1, z), Vector2i(xs[k] + 1, z + 1), Vector2i(from, z + 1)]:
				var index: int = seen.get(corner * fine, -1)
				if index < 0:
					var spot := _to_world * (Vector2(corner) * STEP + _start)
					index = _add(draw, Vector3(spot.x, level, spot.y), level, colour)
					seen[corner * fine] = index
				places.append(index)
			for i in ([0, 2, 1, 0, 3, 2] if _turned else [0, 1, 2, 0, 2, 3]):
				draw.order.append(places[i])
			if k + 1 < xs.size():
				from = xs[k + 1]


# Cutting a patch's shape.

## The shape of a patch, or of one of its cells. `pattern` has what's in the
## squares in ROUND as digits in base 5: 0 nothing, 1 the type, and 2 to 4 the
## others. `covers` puts the band in the middle too, for a pool on hills, and
## `solid` leaves the whole cells in with the rest.
func _shape(pattern: int, covers: bool, cell: int, solid: bool) -> Shape:
	var key := [pattern, covers, cell, solid]
	if _shapes.has(key):
		return _shapes[key]
	var fields := _sample(pattern)
	var band: Array = []
	var middle: Array = []
	var shape := Shape.new()
	for z in SIDE:
		for x in SIDE:
			if cell >= 0 and cell != z * SIDE + x:
				continue
			var n := z * (SIDE + 1) + x
			var corners: Array[Vector4] = [fields[n], fields[n + 1], fields[n + SIDE + 1], fields[n + SIDE + 2]]
			var low := minf(minf(corners[0].z, corners[1].z), minf(corners[2].z, corners[3].z))
			var apart := minf(minf(corners[0].w, corners[1].w), minf(corners[2].w, corners[3].w))
			if not solid and low >= PaintedAreas.DEEP and apart >= 0.0:
				shape.full.append(z * SIDE + x)
				continue
			for half in [[0, 1, 2], [1, 3, 2]]:
				var piece: Array[Vector4] = [corners[half[0]], corners[half[1]], corners[half[2]]]
				piece = _clip(_clip(piece, 2, PaintedAreas.EDGE, true), 3, 0.0, true)
				if piece.size() < 3:
					continue
				middle.append(piece if covers else _clip(piece, 2, PaintedAreas.DEEP, true))
				band.append(_clip(piece, 2, PaintedAreas.DEEP, false))
	_fill(shape.band, band, PackedInt32Array(), cell >= 0)
	_fill(shape.middle, middle, shape.full, cell >= 0)
	_shapes[key] = shape
	return shape


## A patch's samples, row by row, as (x, z, the type's field, how far it's
## ahead of the strongest other type's), from the middle of the patch.
func _sample(pattern: int) -> Array[Vector4]:
	var codes := [pattern / 125, pattern / 25 % 5, pattern / 5 % 5, pattern % 5]
	var half := PaintedAreas.BLUR * 0.5
	var out: Array[Vector4] = []
	for z in SIDE + 1:
		for x in SIDE + 1:
			var at := _start + Vector2(x, z) * STEP
			# How much of the blur's box is right of the middle and below it.
			var right := clampf((at.x + half) / PaintedAreas.BLUR, 0.0, 1.0)
			var below := clampf((at.y + half) / PaintedAreas.BLUR, 0.0, 1.0)
			var sums := [0.0, 0.0, 0.0, 0.0, 0.0]
			for k in 4:
				sums[codes[k]] += (right if k & 1 else 1.0 - right) * (below if k & 2 else 1.0 - below)
			var ahead: float = sums[1] - maxf(sums[2], maxf(sums[3], sums[4]))
			out.append(Vector4(at.x, at.y, _snapped(_snapped(sums[1], PaintedAreas.EDGE), PaintedAreas.DEEP), _snapped(ahead, 0.0)))
	return out


static func _snapped(value: float, level: float) -> float:
	return level if absf(value - level) < NEAR else value


## What's left of a flat polygon of samples (see _sample()) on one side of
## `cut` in component `which`: at or above it, or at or below.
static func _clip(piece: Array[Vector4], which: int, cut: float, above: bool) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var way := 1.0 if above else -1.0
	for i in piece.size():
		var a := piece[i]
		var b := piece[(i + 1) % piece.size()]
		var va := (a[which] - cut) * way
		var vb := (b[which] - cut) * way
		if va >= 0.0:
			out.append(a)
		# Always from the side that's kept, so two triangles with this line in
		# common get the same corner.
		if (va > 0.0 and vb < 0.0) or (va < 0.0 and vb > 0.0):
			var corner := a.lerp(b, va / (va - vb)) if va > 0.0 else b.lerp(a, vb / (vb - va))
			corner[which] = cut
			out.append(corner)
	return out


## Puts polygons in a part, each corner once. With `share` they're all shared.
func _fill(part: Part, pieces: Array, full: PackedInt32Array, share: bool) -> void:
	var spots := {}
	var triangles: Array[Vector2i] = []
	for piece: Array[Vector4] in pieces:
		for i in range(1, piece.size() - 1):
			var three := [piece[0], piece[i], piece[i + 1]]
			var a := Vector2(three[0].x, three[0].y)
			if absf((Vector2(three[1].x, three[1].y) - a).cross(Vector2(three[2].x, three[2].y) - a)) < 0.0001:
				continue
			if _turned:
				three.reverse()
			for corner: Vector4 in three:
				var spot := Vector2(corner.x, corner.y)
				var key := Vector2i(((spot - _start) * FINE).round())
				spots[key] = spot
				triangles.append(key)
	var side := roundi(PaintedAreas.CELL * FINE)
	var touching := {}
	for cell in full:
		for corner: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i.ONE]:
			touching[(Vector2i(cell % SIDE, cell / SIDE) + corner) * roundi(STEP * FINE)] = true
	var inside: Array[Vector2i] = []
	for key: Vector2i in spots:
		if share or key.x == 0 or key.y == 0 or key.x == side or key.y == side or touching.has(key):
			part.keys.append(key)
		else:
			inside.append(key)
	part.shared = part.keys.size()
	var places := {}
	for key: Vector2i in part.keys + inside:
		places[key] = places.size()
		var at := _to_world.basis_xform(spots[key])
		part.points.append(Vector3(at.x, 0.0, at.y))
	for key in triangles:
		part.order.append(places[key])
