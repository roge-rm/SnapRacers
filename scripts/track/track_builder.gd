class_name TrackBuilder
extends Node3D

## Builds the track you drive on from a TrackPath.
##
## Each piece becomes one static body with its road and the deck under it, all
## swept along the line down the middle, so hills and banking come for free.
## The road has white lines down its edges and runs out onto the grass, with
## bumpy curbs on the corners. Only where you'd fall off (raised road, loops,
## wall rides and banked bends) is there a shoulder and a low brick wall.
## Raised road gets pillars down to the ground, cut bends get a dirt patch
## inside, and there's a gantry over the start line.
##
## It's all made to look like it's built from bricks (see BrickShaders). The
## road is smooth tiles, the curbs and wall tops have studs, the walls and the
## road's edges are courses of bricks, the ground is a baseplate and brick
## trees stand around the outside.

const DECK := 0.6 # how thick the road is
const WALL_HEIGHT := 1.0
const WALL_THICKNESS := 0.5
const LIFT := 0.02 # keeps road at ground level just above the grass
## How far out of flat (in metres for each metre along) a strip of road can
## be before it's cut across into narrower strips (see _sweep()).
const TWIST_STEP := 0.05
const PILLAR_EVERY := 16.0
const PILLAR_SIZE := 1.5 # six studs square
## How wide the white lines down the road's edges are.
const LINE := 0.35
const LINE_COLOUR := Color("#f2f2f2")
## Road higher than this above the ground gets walls, so you can't drive off
## the edge of it.
const RAISED := 0.5
## Curbs. How tight a corner has to be to get them (one over its radius), how
## high their ridged top is, how long each red or white block is, and the
## shortest run of curb worth putting down.
const KERB_BEND := 1.0 / 150.0
const KERB_HEIGHT := 0.1
## How far the curb's outer edge slopes down to the grass, in metres, gentle
## enough that a kart sliding off sideways rolls down it instead of tripping.
const KERB_EASE := 0.8
const ISLAND_KERB_EASE := 0.2
const KERB_BLOCK := 1.2
const KERB_SHORTEST := 6
## How long the ramp up at each end of a curb is, in metres, so a kart that
## meets the end square on drives up it instead of hitting a step.
const KERB_RAMP := 2.0
## Curbs get less grip than the road, besides the bumping (see Kart).
const KERB_GRIP := 0.9

const COLOURS := {
	"asphalt": Color("#6c6e68"), # dark bluish grey, like the bricks
	"dirt": Color("#8a6a45"),
	"gravel": Color("#b39a74"),
	"concrete": Color("#a0a19c"),
	"grass": Color("#3d7a32"),
	"mud": Color("#6e5538"), # darker and browner than dirt
	"sand": Color("#d9c38c"),
	"ice": Color("#cfe8f2"),
	"shallows": Color("#1592a0"), # the water's tint, over a sandy bed
}
const DECK_COLOUR := Color("#7a7f87")
## The low edge down a rough split's dirt branch, like timber.
const DIRT_EDGE := ["#8a6a45", "#c2a272"]

const PILLAR_COLOUR := Color("#a3a2a4")
## Roller coaster supports: how thick each leg is and how far apart the
## braces between them are.
const LEG_SIZE := 0.6
const BRACE_EVERY := 3.0
## How far apart the blocks of a rock ridge under raised road are.
const ROCK_EVERY := 4.0
## Supports keep out of this much room above other road, for karts, and road
## this far along the lap from a support counts as the road it holds up.
const HEADROOM := 3.0
const OWN_ROAD := 12.0
## How big the squares are that road samples are sorted into to find the ones
## near a support.
const ROAD_CELL := 8.0
## Where a pillar goes across the road, in metres right of the middle, best
## first, so it can move over to clear a lower road.
const PILLAR_ACROSS := [0.0, -1.5, 1.5, -3.0, 3.0, -4.5, 4.5]
## How far a roller coaster leg moves in under the road at a time, and how
## many steps in each leg goes, [left, right], fewest steps first and the
## left leg first when it's a tie. A fixed order, so every device builds the
## same supports.
const LEG_STEP := 1.5
const LATTICE_INSETS := [
	[0, 0], [1, 0], [0, 1], [2, 0], [1, 1], [0, 2], [3, 0], [2, 1], [1, 2], [0, 3],
	[3, 1], [2, 2], [1, 3], [3, 2], [2, 3], [3, 3],
]
## Which surface each edge of the outline is, for the shader.
const KIND := {"road": 0.0, "kerb": 1.0, "deck": 2.0, "wall": 3.0, "walltop": 4.0, "line": 5.0, "mud": 6.0, "shallows": 7.0}
## How deep a wheel on shallows is, as a puddle's depth, for the spray.
const SHALLOWS_WADE := 0.5

var track: TrackPath
## How much scenery to put around it: "all", "landmarks" (only the ones put
## down by hand), "sea" (only the sea and beach of a seaside theme and the
## painted ground, which the track editor uses to stay quick) or "none".
var scenery := "all"
## Whether it brings its own sky and sun. The track editor has its own.
var sky := true
## The weather and time of day it's built for.
var conditions: Conditions
## Its sky and sun, once it's built, so they can change for a moment.
var lights: SkyAndSun.Lights
## The puddles on the road in the rain, or null when it's dry.
var puddles: Puddles
## The snow drifts on the road when it snows, or null.
var drifts: Drifts
## Where the water's too deep to drive (see Scenery).
var water := DeepWater.new()
var _material: ShaderMaterial
## The rolling ground, on a course with hills or a ground map.
var terrain: Terrain
## The level crossings, in the order they come around the lap.
var crossings: Array[LevelCrossing] = []
## The course's theme (see Scenery.THEMES), which sets the colours.
var _theme: Dictionary
var _kerb_road_hash: Dictionary = {}
## Every support under raised road as a scaled 1 m cube, and the sample of
## road each one holds up, for the tests.
var supports: Array[Transform3D] = []
var support_samples := PackedInt32Array()
## How far the room over a sample of road reaches from its middle at most,
## wider on a split.
var _road_reach := 0.0

# Each shader is made once and kept while the game runs, since the phone
# compiles a shader the first time it's drawn and a new Shader object counts as
# new even with the same code.
static var _road_shader: Shader
static var _grass_shader: Shader
## The ground's shader where it's more than plain (see make_fancy()).
static var _fancy_shader: Shader
static var _shared_material: ShaderMaterial


static func shader_for(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	return shader


func _init(path: TrackPath, race_conditions: Conditions = null) -> void:
	track = path
	conditions = race_conditions if race_conditions != null else Conditions.clear_day()


func _prepare() -> void:
	# The road has its own shader like the grass, since a plain standard
	# material comes out pale blue on the phone.
	if _road_shader == null:
		_road_shader = shader_for(BrickShaders.TRACK)
		_grass_shader = shader_for(BrickShaders.ground(false))
	_material = road_material()
	_theme = Scenery.theme_named(track.theme)


## The road's material. Every piece of road shares it.
static func road_material() -> ShaderMaterial:
	if _shared_material == null:
		if _road_shader == null:
			_road_shader = shader_for(BrickShaders.TRACK)
			_grass_shader = shader_for(BrickShaders.ground(false))
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = _road_shader
	return _shared_material


## What a surface is drawn as. Tarmac takes the course's road colour, which is
## baked into the road's vertices so the shared material stays the same.
func _surface_colour(surface: String) -> Color:
	return surface_colour(surface, track.road_colour)


static func surface_colour(surface: String, road_colour: String) -> Color:
	if surface == "asphalt":
		return TrackPath.ROAD_COLOURS[road_colour][1]
	return COLOURS.get(surface, COLOURS["asphalt"])


## One piece of road on its own, in its own space, as it would be built into
## a course of this width and theme. The track editor keeps these, so it can
## lay a course out again instantly after every change.
static func piece_mesh(spec: Dictionary, width: float, theme_id: String, road_colour := TrackPath.STOCK_ROAD) -> ArrayMesh:
	var one := TrackPath.from_dict({"theme": theme_id, "width": width, "road_colour": road_colour, "pieces": [spec]})
	var builder := TrackBuilder.new(one)
	builder._prepare()
	var mesh := builder._piece_mesh(0)
	builder.free()
	return mesh


func _ready() -> void:
	_build()
	# Drawing the shadows the cheap way, only the karts cast them, so nothing
	# here does. Everything here is built by now.
	if sky and Graphics.cheap_shadows():
		for node in find_children("*", "GeometryInstance3D", true, false):
			(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build() -> void:
	_prepare()
	if sky:
		# Indoors you see the dark of the hall behind everything, not the sky.
		var indoor: bool = _theme.get("indoor", false)
		lights = SkyAndSun.add_to(self, 80.0, Color(_theme.get("backdrop", "#00000000")), _theme.get("sky", []), Color(_theme.lights) if indoor else Color.TRANSPARENT, conditions, _theme.get("aurora", false), _theme.get("space_sky", false))
		if not Graphics.reflections():
			lights.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		if Graphics.cheap_shadows():
			SkyAndSun.cheapen(lights.sun)
		add_child(WeatherEffects.new(conditions, lights))
	var pending_puddles: Puddles
	if conditions.weather in ["rain", "storm"] and not conditions.indoor:
		pending_puddles = Puddles.new()
		pending_puddles.start_grid(track, conditions.seed, conditions.wet())
	_add_grass()
	if pending_puddles != null:
		pending_puddles.finish_grid()
		puddles = pending_puddles
		add_child(puddles)
	if conditions.snow() > 0.0:
		drifts = Drifts.new(track, conditions.seed, conditions.snow())
		add_child(drifts)
	for i in track.pieces.size():
		_add_piece(i)
	_add_kerbs()
	_add_islands()
	_add_pillars()
	_add_coaster()
	_add_tube()
	_add_gantry()
	var offsets := track.crossing_offsets()
	for i in offsets.size():
		var crossing := LevelCrossing.new(track, offsets[i], i, ground_at, conditions.seed)
		crossings.append(crossing)
		add_child(crossing)
	# A debug switch for checking the frame rate on a device. If there's a
	# file called noscenery in the app's data folder, the scenery is left out.
	if OS.is_debug_build() and FileAccess.file_exists("user://noscenery"):
		return
	if track.waters.has_real():
		track.waters.ensure(track)
		water.waters = track.waters
	if scenery == "none":
		return
	if scenery == "sea" and not (_theme.get("sea", false) or _theme.get("island", false)) and track.paint.is_empty() and track.waters.is_empty():
		return
	var dressing := Scenery.new(track, track.theme)
	dressing.ground = ground_at
	dressing.terrain = terrain
	dressing.only_landmarks = scenery == "landmarks"
	dressing.only_sea = scenery == "sea"
	dressing.water = water
	water.ground = ground_at
	# Keep the dirt inside cut bends clear, since you drive across it.
	for i in track.pieces.size():
		var piece := track.pieces[i]
		if piece.type == "curve" and piece.cut:
			dressing.keep_clear.append([_cut_centre(i, piece), piece.radius])
	# And the railways.
	for crossing in crossings:
		dressing.keep_off.append_array(crossing.clear_lines())
	add_child(dressing)
	# At night the lamps light the course around them.
	if conditions.dark():
		CourseLamps.light(dressing.lamps, dressing.lamp_colours)


## How high the ground is here: the hills or the map on a course with them,
## and 0 on a flat one.
func ground_at(x: float, z: float) -> float:
	return terrain.height_at(x, z) if terrain != null else 0.0


## Whether the course has a crater landmark to dig into the ground.
func _has_craters() -> bool:
	return track.landmarks.any(func(m: Dictionary) -> bool: return m.get("prop", "") in Terrain.CRATERS)


func _add_grass() -> void:
	# A sky course floats, with nothing under it.
	if _theme.get("void", false):
		return
	# A banked bend needs the ground shaped beside it, even on a flat course, and
	# so do a jump over a pit and craters.
	if track.has_relief() or track.has_banks() or (track.has_splits and _theme.get("pit", 0.0) > 0.0) or _theme.get("craters", 0) > 0 or _has_craters():
		terrain = Terrain.new(track, Scenery.REACH + 45.0)
		add_child(terrain)
		return
	var bounds := AABB(track.points[0], Vector3.ZERO)
	for p in track.points:
		bounds = bounds.expand(p)
	# Wide enough for the scenery and the big landmarks around the outside.
	bounds = bounds.grow(Scenery.REACH + 45.0)
	var centre := bounds.get_center()
	# Outdoors it's grass (or sand, snow, dirt), and indoors it's the hall.
	var grass: Array = track.offroad_grip_and_drag(_theme.get("floor", "grass"))

	var body := StaticBody3D.new()
	body.collision_layer = Kart.LAYER_WORLD
	body.set_meta("offroad", true)
	body.set_meta("surface", _theme.get("floor", "grass"))
	body.set_meta("grip", grass[0])
	body.set_meta("drag", grass[1])
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(bounds.size.x, 2.0, bounds.size.z)
	shape.shape = box
	shape.position = Vector3(centre.x, -1.0, centre.z)
	body.add_child(shape)

	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(bounds.size.x, bounds.size.z)
	mesh.mesh = plane
	mesh.position = Vector3(centre.x, 0.0, centre.z)
	mesh.material_override = ground_material(_theme)
	Scenery.grass_patches(mesh.material_override, track)
	Scenery.field_lines(mesh.material_override, track)
	body.add_child(mesh)
	add_child(body)


func _baseplate(colour: Color) -> ShaderMaterial:
	return baseplate(colour)


## The studded green baseplate the courses sit on, in a colour. A "mud" floor
## gets wet patches over it like a mud road. With `litter` it gets fallen
## leaves and bare dirt, like a jungle floor.
static func baseplate(colour: Color, floor_type: String = "grass", litter := false) -> ShaderMaterial:
	road_material()
	var material := ShaderMaterial.new()
	material.shader = _grass_shader
	material.set_shader_parameter("colour", colour)
	if floor_type == "mud" or litter:
		make_fancy(material)
		material.set_shader_parameter("mud_floor", 1.0 if floor_type == "mud" else 0.0)
		material.set_shader_parameter("litter", 1.0 if litter else 0.0)
	return material


## Gives the ground's material the shader that can draw a mud or jungle
## floor, patches of grass and a stadium's field.
static func make_fancy(material: ShaderMaterial) -> void:
	if _fancy_shader == null:
		_fancy_shader = shader_for(BrickShaders.ground(true))
	material.shader = _fancy_shader


## The baseplate as a theme (see Scenery.THEMES) has it.
static func ground_material(theme: Dictionary) -> ShaderMaterial:
	return baseplate(Color(theme.get("ground", "#4b9f4a")), theme.get("floor", "grass"), theme.get("litter", false))


## The outline of the road across, as edges to sweep along the track. Each
## edge is [from, to, colour, kind], in (right, up) metres, and faces out to the
## left of the way it runs. A side with a wall has a shoulder of road out to
## it. A side without one stops at the road's edge, which sits level with the
## grass, so there's nothing to catch on running off it.
func _profile(left_wall: bool, right_wall: bool, surface: String) -> Array:
	var road := _surface_colour(surface)
	var road_kind := road_kind_of(surface)
	var wall_colour := Color(_theme.wall) if left_wall or right_wall else Color.WHITE
	var half := track.width * 0.5
	var right := half + TrackPath.KERB if right_wall else half
	var left := half + TrackPath.KERB if left_wall else half
	var edges := [
		[Vector2(-half, 0.0), Vector2(-half + LINE, 0.0), LINE_COLOUR, KIND["line"]],
		[Vector2(-half + LINE, 0.0), Vector2(half - LINE, 0.0), road, road_kind],
		[Vector2(half - LINE, 0.0), Vector2(half, 0.0), LINE_COLOUR, KIND["line"]],
		[Vector2(right, -DECK), Vector2(-left, -DECK), DECK_COLOUR, KIND["deck"]],
	]
	if right_wall:
		var wall := right + WALL_THICKNESS
		edges.append([Vector2(half, 0.0), Vector2(right, 0.0), road, road_kind])
		edges.append([Vector2(right, 0.0), Vector2(right, WALL_HEIGHT), wall_colour, KIND["wall"]])
		edges.append([Vector2(right, WALL_HEIGHT), Vector2(wall, WALL_HEIGHT), wall_colour, KIND["walltop"]])
		edges.append([Vector2(wall, WALL_HEIGHT), Vector2(wall, -DECK), wall_colour, KIND["wall"]])
	else:
		edges.append([Vector2(right, 0.0), Vector2(right, -DECK), DECK_COLOUR, KIND["deck"]])
	if left_wall:
		var wall := left + WALL_THICKNESS
		edges.append([Vector2(-left, 0.0), Vector2(-half, 0.0), road, road_kind])
		edges.append([Vector2(-left, WALL_HEIGHT), Vector2(-left, 0.0), wall_colour, KIND["wall"]])
		edges.append([Vector2(-wall, WALL_HEIGHT), Vector2(-left, WALL_HEIGHT), wall_colour, KIND["walltop"]])
		edges.append([Vector2(-wall, -DECK), Vector2(-wall, WALL_HEIGHT), wall_colour, KIND["wall"]])
	else:
		edges.append([Vector2(-left, -DECK), Vector2(-left, 0.0), DECK_COLOUR, KIND["deck"]])
	return edges


## Whether the road at this sample is somewhere you could fall off: up in the
## air, on a loop or wall ride, or leaning on a banked bend.
func _raised(k: int) -> bool:
	return track.points[k].y - track.grounds[k] > RAISED or track.stickies[k] or track.ups[k].y < 0.985


## Which sides of a piece have walls between these two samples.
func _walls(piece: TrackPiece, a: int, b: int) -> Array:
	var wanted := piece.forced_walls() or _raised(a) or _raised(b)
	return [piece.wall_left and wanted, piece.wall_right and wanted]


func _add_piece(index: int) -> void:
	var piece := track.pieces[index]
	# A rough split's dirt branch is a body of its own, so it grips like dirt.
	if piece.type == "rough_split":
		var dirt := piece.odd_branch()
		_road_body(index, _piece_mesh(index, [1 - dirt]), piece.surface)
		_road_body(index, _piece_mesh(index, [dirt]), "dirt")
		return
	var body := _road_body(index, _piece_mesh(index), piece.surface)
	if body == null:
		return
	if piece.type == "curve" and piece.cut:
		_add_cut(index, piece)


## Which look the shader gives a road of this surface.
static func road_kind_of(surface: String) -> float:
	return KIND.get(surface, KIND["road"]) if surface in ["mud", "shallows"] else KIND["road"]


## A static body for a piece's road on this surface, or null with no mesh.
func _road_body(index: int, mesh: ArrayMesh, surface: String) -> StaticBody3D:
	if mesh == null:
		return null
	var piece := track.pieces[index]
	var body := StaticBody3D.new()
	body.collision_layer = Kart.LAYER_WORLD
	var feel: Array = track.grip_and_drag(surface)
	body.set_meta("grip", feel[0])
	body.set_meta("drag", feel[1])
	body.set_meta("surface", surface)
	if surface == "shallows":
		body.set_meta("wade", SHALLOWS_WADE)
	body.set_meta("sticky", piece.sticky)
	# Which piece it is, so the track editor can tell which one was tapped.
	body.set_meta("piece", index)
	var look := MeshInstance3D.new()
	look.mesh = mesh
	look.material_override = _material
	body.add_child(look)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)
	return body


## The road, curbs, deck and walls of one piece, swept along the line down
## its middle. On a split, `sides` says which branches (0 left, 1 right).
func _piece_mesh(index: int, sides := [0, 1]) -> ArrayMesh:
	var piece := track.pieces[index]
	# TrackPath samples the pieces in order, including on reversed courses.
	var first := track.piece_of.bsearch(index)
	var samples: Array[int] = []
	for k in range(first, track.piece_of.bsearch(index + 1)):
		samples.append(k)
	if samples.is_empty():
		return null
	# Join the next piece's first sample, or the start of a closed track.
	# Open tracks already include their final connector.
	var last_piece := index == track.pieces.size() - 1
	if not last_piece or track.closes:
		samples.append((samples[-1] + 1) % track.points.size())

	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if piece.is_split():
		var count := track.points.size()
		for n in samples.size() - 1:
			var before := samples[n - 1] if n > 0 else (samples[0] - 1 + count) % count
			var after := samples[n + 2] if n + 2 < samples.size() else (samples[-1] + 1) % count
			_split_segment(tool, [before, samples[n], samples[n + 1], after], piece, sides)
		# A raised split's outside walls are closed off where they start and
		# stop. Beside more walled road the end is hidden in the wall.
		if track.walled_splits.has(index):
			for side: int in sides:
				_wall_end(tool, samples[0], side == 1, -1.0)
				_wall_end(tool, samples[-1], side == 1, 1.0)
		return tool.commit()
	var had := [false, false]
	var profile := []
	for n in samples.size() - 1:
		var a := samples[n]
		var b := samples[n + 1]
		if not track.solids[a] or not track.solids[b]:
			had = [false, false]
			profile = []
			continue
		var walls := _walls(piece, a, b)
		# Close off the end of a wall where it starts or stops.
		for side in 2:
			if walls[side] != had[side]:
				_wall_end(tool, a, side == 1, -1.0 if walls[side] else 1.0)
		if profile.is_empty() or walls != had:
			profile = _profile(walls[0], walls[1], piece.surface)
		had = walls
		for edge in profile:
			_sweep(tool, a, b, edge[0], edge[1], edge[2], edge[3])
		# Close off the road where it stops for the jump's gap.
		var before := samples[n - 1] if n > 0 else (a - 1 + track.points.size()) % track.points.size()
		if not track.solids[before]:
			_cap(tool, a, -1.0)
		if n + 2 < samples.size() and not track.solids[samples[n + 2]]:
			_cap(tool, b, 1.0)
	return tool.commit()


func _at(k: int, across: Vector2) -> Vector3:
	return track.points[k] + track.rights[k] * across.x + track.ups[k] * (across.y + LIFT)


## One edge of the outline, from sample a to sample b. Where the road rolls,
## a wide strip between two samples is twisted, and its two triangles would
## lean opposite ways and make a sawtooth to drive over, so it's cut across
## into narrower strips that each lie nearly flat.
func _sweep(tool: SurfaceTool, a: int, b: int, from: Vector2, to: Vector2, colour: Color, kind: float) -> void:
	var af := _at(a, from)
	var bf := _at(b, from)
	var plane := (_at(a, to) - af).cross(bf - af)
	var twist := 0.0
	if plane.length_squared() > 0.0:
		twist = absf((_at(b, to) - af).dot(plane.normalized())) / maxf(af.distance_to(bf), 0.01)
	var pieces := clampi(ceili(twist / TWIST_STEP), 1, 24)
	var out := Vector2(-(to.y - from.y), to.x - from.x).normalized()
	for i in pieces:
		var start := from.lerp(to, float(i) / pieces)
		var end := from.lerp(to, float(i + 1) / pieces)
		_sweep_quad(tool, a, b, start, end, start, end, out, colour, kind)


## _sweep() for an edge that moves across from sample a to sample b, as
## [from at a, to at a, from at b, to at b]. A split's branches are made of
## these.
func _sweep_moving(tool: SurfaceTool, a: int, b: int, ends: Array, colour: Color, kind: float) -> void:
	var af := _at(a, ends[0])
	var bf := _at(b, ends[2])
	var plane := (_at(a, ends[1]) - af).cross(bf - af)
	var twist := 0.0
	if plane.length_squared() > 0.0:
		twist = absf((_at(b, ends[3]) - af).dot(plane.normalized())) / maxf(af.distance_to(bf), 0.01)
	var pieces := clampi(ceili(twist / TWIST_STEP), 1, 24)
	var from_a: Vector2 = ends[0]
	var to_a: Vector2 = ends[1]
	var out := Vector2(-(to_a.y - from_a.y), to_a.x - from_a.x).normalized()
	if out == Vector2.ZERO:
		var to_b: Vector2 = ends[3]
		var from_b: Vector2 = ends[2]
		out = Vector2(-(to_b.y - from_b.y), to_b.x - from_b.x).normalized()
	for i in pieces:
		var u := float(i) / pieces
		var v := float(i + 1) / pieces
		_sweep_quad(tool, a, b, from_a.lerp(to_a, u), from_a.lerp(to_a, v),
				(ends[2] as Vector2).lerp(ends[3], u), (ends[2] as Vector2).lerp(ends[3], v), out, colour, kind)


## One strip between samples a and b.
func _sweep_quad(tool: SurfaceTool, a: int, b: int, from: Vector2, to: Vector2,
		from_b: Vector2, to_b: Vector2, out: Vector2, colour: Color, kind: float) -> void:
	var normal_a := track.rights[a] * out.x + track.ups[a] * out.y
	var normal_b := track.rights[b] * out.x + track.ups[b] * out.y
	var af := _at(a, from)
	var at := _at(a, to)
	var bf := _at(b, from_b)
	var bt := _at(b, to_b)
	# The shader needs how far along the track this is, and how far across (on
	# flat edges) or up (on upright ones), in metres. The far end of the last
	# stretch is the full length of the lap, not back to 0.
	var along_a := track.distances[a]
	var along_b := track.distances[b] if b > a else track.length
	var upright := absf(out.x) > absf(out.y)
	var uv_from := from.y if upright else from.x
	var uv_to := to.y if upright else to.x
	var uv_from_b := from_b.y if upright else from_b.x
	var uv_to_b := to_b.y if upright else to_b.x
	tool.set_color(colour)
	tool.set_uv2(Vector2(kind, 0.0))
	tool.set_normal(normal_a)
	tool.set_uv(Vector2(along_a, uv_from))
	tool.add_vertex(af)
	tool.set_normal(normal_b)
	tool.set_uv(Vector2(along_b, uv_to_b))
	tool.add_vertex(bt)
	tool.set_normal(normal_a)
	tool.set_uv(Vector2(along_a, uv_to))
	tool.add_vertex(at)

	tool.set_uv(Vector2(along_a, uv_from))
	tool.add_vertex(af)
	tool.set_normal(normal_b)
	tool.set_uv(Vector2(along_b, uv_from_b))
	tool.add_vertex(bf)
	tool.set_uv(Vector2(along_b, uv_to_b))
	tool.add_vertex(bt)


## A split's two strips of road across sample k, each as Vector2(from, to)
## in metres right of the middle line, and how far apart they are. Where the
## branches overlap they meet halfway, so the road has no seam or overlap.
func _split_strips(k: int) -> Array:
	var left := track.branch_lefts[k]
	var right := track.branch_rights[k]
	var left_inner := left.x + left.y * 0.5
	var right_inner := right.x - right.y * 0.5
	var divide := (left_inner + right_inner) * 0.5
	return [
		Vector2(left.x - left.y * 0.5, minf(left_inner, divide)),
		Vector2(maxf(right_inner, divide), right.x + right.y * 0.5),
		right_inner - left_inner,
	]


## The road and deck of a split between samples a and b, given as
## [before a, a, b, after b], for the branches in `sides`: a strip for each
## branch, with white lines down the outside and, once they've parted, down
## the island's side too. A jump split's jump branch is lifted over its
## kicker and landing, with a gap between.
func _split_segment(tool: SurfaceTool, around: Array, piece: TrackPiece, sides: Array) -> void:
	var a: int = around[1]
	var b: int = around[2]
	var at_a := _split_strips(a)
	var at_b := _split_strips(b)
	var apart := maxf(at_a[2], at_b[2]) > 0.0
	var walled := track.walled_splits.has(track.piece_of[a])
	for side: int in sides:
		if not track.branch_solid(a, side) or not track.branch_solid(b, side):
			continue
		var surface := piece.branch_surface(side)
		var colour := _surface_colour(surface)
		var road_kind: float = road_kind_of(surface)
		var ya := track.branch_lift(a, side)
		var yb := track.branch_lift(b, side)
		var sa: Vector2 = at_a[side]
		var sb: Vector2 = at_b[side]
		# The island's line fades in as the branches part.
		var inner_a := LINE * clampf(at_a[2], 0.0, 1.0)
		var inner_b := LINE * clampf(at_b[2], 0.0, 1.0)
		var line_a := Vector2(LINE, inner_a) if side == 0 else Vector2(inner_a, LINE)
		var line_b := Vector2(LINE, inner_b) if side == 0 else Vector2(inner_b, LINE)
		var strips := [
			[sa.x, sa.x + line_a.x, sb.x, sb.x + line_b.x, LINE_COLOUR, KIND["line"]],
			[sa.x + line_a.x, sa.y - line_a.y, sb.x + line_b.x, sb.y - line_b.y, colour, road_kind],
			[sa.y - line_a.y, sa.y, sb.y - line_b.y, sb.y, LINE_COLOUR, KIND["line"]],
		]
		for strip in strips:
			if strip[1] - strip[0] <= 0.0 and strip[3] - strip[2] <= 0.0:
				continue
			_sweep_moving(tool, a, b, [Vector2(strip[0], ya), Vector2(strip[1], ya), Vector2(strip[2], yb), Vector2(strip[3], yb)], strip[4], strip[5])
		if walled:
			_split_wall(tool, a, b, sa, sb, side, colour, road_kind)
		var under_a := sa
		var under_b := sb
		# A walled branch's deck reaches out under its wall.
		if walled and side == 0:
			under_a.x -= TrackPath.KERB + WALL_THICKNESS
			under_b.x -= TrackPath.KERB + WALL_THICKNESS
		elif walled:
			under_a.y += TrackPath.KERB + WALL_THICKNESS
			under_b.y += TrackPath.KERB + WALL_THICKNESS
		_sweep_moving(tool, a, b, [Vector2(under_a.y, -DECK), Vector2(under_a.x, -DECK), Vector2(under_b.y, -DECK), Vector2(under_b.x, -DECK)], DECK_COLOUR, KIND["deck"])
		# The sides of the deck, outside, and by the island once they've parted.
		if (side == 0 and not walled) or (side == 1 and apart):
			_sweep_moving(tool, a, b, [Vector2(sa.x, -DECK), Vector2(sa.x, ya), Vector2(sb.x, -DECK), Vector2(sb.x, yb)], DECK_COLOUR, KIND["deck"])
		if (side == 1 and not walled) or (side == 0 and apart):
			_sweep_moving(tool, a, b, [Vector2(sa.y, ya), Vector2(sa.y, -DECK), Vector2(sb.y, yb), Vector2(sb.y, -DECK)], DECK_COLOUR, KIND["deck"])
		# Up off the ground the island has a deck under it too.
		if walled and side == 0 and apart:
			_sweep_moving(tool, a, b, [Vector2(at_a[1].x, -DECK), Vector2(at_a[0].y, -DECK), Vector2(at_b[1].x, -DECK), Vector2(at_b[0].y, -DECK)], DECK_COLOUR, KIND["deck"])
		# Close off the road where it stops for the jump's gap.
		if not track.branch_solid(around[0], side):
			_branch_cap(tool, a, sa, ya, -1.0)
		if not track.branch_solid(around[3], side):
			_branch_cap(tool, b, sb, yb, 1.0)


## The shoulder and wall down the outside edge of a raised split's branch
## `side` (0 left, 1 right) between samples a and b, where its road runs
## across `sa` and `sb`, like _profile()'s.
func _split_wall(tool: SurfaceTool, a: int, b: int, sa: Vector2, sb: Vector2, side: int, colour: Color, road_kind: float) -> void:
	var wall_colour := Color(_theme.wall)
	var s := -1.0 if side == 0 else 1.0
	var edge_a := sa.x if side == 0 else sa.y
	var edge_b := sb.x if side == 0 else sb.y
	# Each edge as [across from the branch's edge, up] at its two ends.
	var edges := [
		[Vector2(0.0, 0.0), Vector2(TrackPath.KERB, 0.0), colour, road_kind],
		[Vector2(TrackPath.KERB, 0.0), Vector2(TrackPath.KERB, WALL_HEIGHT), wall_colour, KIND["wall"]],
		[Vector2(TrackPath.KERB, WALL_HEIGHT), Vector2(TrackPath.KERB + WALL_THICKNESS, WALL_HEIGHT), wall_colour, KIND["walltop"]],
		[Vector2(TrackPath.KERB + WALL_THICKNESS, WALL_HEIGHT), Vector2(TrackPath.KERB + WALL_THICKNESS, -DECK), wall_colour, KIND["wall"]],
	]
	for edge: Array in edges:
		var from: Vector2 = edge[0]
		var to: Vector2 = edge[1]
		# Out to the left it runs the other way, so it still faces out.
		if side == 0:
			var swap := from
			from = to
			to = swap
		_sweep_moving(tool, a, b, [Vector2(edge_a + s * from.x, from.y), Vector2(edge_a + s * to.x, to.y), Vector2(edge_b + s * from.x, from.y), Vector2(edge_b + s * to.x, to.y)], edge[2], edge[3])


## A flat end across one branch, from `strip.x` to `strip.y` right of the
## middle line and up to `top`, facing along the track (1) or back (-1).
func _branch_cap(tool: SurfaceTool, k: int, strip: Vector2, top: float, facing: float) -> void:
	var corners := [Vector2(strip.x, top), Vector2(strip.y, top), Vector2(strip.y, -DECK), Vector2(strip.x, -DECK)]
	var points := corners.map(func(c): return _at(k, c))
	tool.set_color(DECK_COLOUR)
	tool.set_normal(track.forwards[k] * facing)
	tool.set_uv2(Vector2(KIND["deck"], 0.0))
	var order := [0, 1, 2, 0, 2, 3] if facing > 0.0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		tool.set_uv(corners[i])
		tool.add_vertex(points[i])


## The end of a wall where it starts or stops, facing along the track (1)
## or back (-1).
func _wall_end(tool: SurfaceTool, k: int, right: bool, facing: float) -> void:
	var inner := track.width * 0.5 + TrackPath.KERB
	var outer := inner + WALL_THICKNESS
	var s := 1.0 if right else -1.0
	var corners := [Vector2(s * inner, -DECK), Vector2(s * outer, -DECK), Vector2(s * outer, WALL_HEIGHT), Vector2(s * inner, WALL_HEIGHT)]
	var points := corners.map(func(c): return _at(k, c))
	var normal: Vector3 = track.forwards[k] * facing
	tool.set_color(Color(_theme.wall))
	tool.set_normal(normal)
	tool.set_uv2(Vector2(KIND["wall"], 0.0))
	var clockwise := (facing > 0.0) == right
	var order := [0, 1, 2, 0, 2, 3] if clockwise else [0, 2, 1, 0, 3, 2]
	for i in order:
		tool.set_uv(Vector2(corners[i].x, corners[i].y))
		tool.add_vertex(points[i])


## A flat end on the road where it stops, facing along the track (1) or back
## (-1).
func _cap(tool: SurfaceTool, k: int, facing: float) -> void:
	var kerb := track.width * 0.5 + TrackPath.KERB
	var corners := [Vector2(-kerb, 0.0), Vector2(kerb, 0.0), Vector2(kerb, -DECK), Vector2(-kerb, -DECK)]
	var points := corners.map(func(c): return _at(k, c))
	var normal: Vector3 = track.forwards[k] * facing
	tool.set_color(DECK_COLOUR)
	tool.set_normal(normal)
	tool.set_uv2(Vector2(KIND["deck"], 0.0))
	var order := [0, 1, 2, 0, 2, 3] if facing > 0.0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		tool.set_uv(corners[i])
		tool.add_vertex(points[i])


## The bend's centre stays on the driven inside when its direction is reversed.
func _cut_centre(index: int, piece: TrackPiece) -> Vector3:
	var driven_turn := -piece.turn if piece.inverted else piece.turn
	return track.piece_starts[index] * Vector3(driven_turn * piece.radius, 0.0, 0.0)


## The dirt patch inside a cut bend. It's a quarter circle from the corner of
## the bend out to the inside curb.
func _add_cut(index: int, piece: TrackPiece) -> void:
	var start := track.piece_starts[index]
	var reach := piece.radius - track.width * 0.5 - TrackPath.KERB
	var driven_turn := -piece.turn if piece.inverted else piece.turn
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(COLOURS["dirt"])
	tool.set_normal(Vector3.UP)
	var steps := 16
	# In rings, so on a hilly course it can follow the ground.
	var rings := 6
	var lift := LIFT * 0.6
	var spot := func(ring: int, step: int) -> Vector3:
		var a := float(step) / steps * PI * 0.5
		var r := reach * float(ring) / rings
		var v: Vector3 = start * Vector3(driven_turn * (piece.radius - r * cos(a)), 0.0, -r * sin(a))
		v.y = ground_at(v.x, v.z) + lift if terrain != null else v.y + lift
		return v
	for ring in rings:
		for i in steps:
			var quad := [spot.call(ring, i), spot.call(ring + 1, i), spot.call(ring + 1, i + 1), spot.call(ring, i + 1)]
			var tris := [quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]]
			if driven_turn < 0:
				tris = [quad[0], quad[2], quad[1], quad[0], quad[3], quad[2]]
			for v in tris:
				tool.add_vertex(v)
	var body := StaticBody3D.new()
	body.collision_layer = Kart.LAYER_WORLD
	var feel: Array = track.offroad_grip_and_drag("dirt")
	body.set_meta("offroad", true)
	body.set_meta("surface", "dirt")
	body.set_meta("grip", feel[0])
	body.set_meta("drag", feel[1])
	var mesh := tool.commit()
	var look := MeshInstance3D.new()
	look.mesh = mesh
	look.material_override = _baseplate(COLOURS["dirt"])
	body.add_child(look)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)


## The red and white curbs on the corners, one on the inside of each corner
## around its middle and one on the outside where it comes out. They're low
## with ridged tops, so you can drive over them, but at speed the ridges bounce
## the wheels into the air (see Kart).
##
## The corners are found from the line down the middle instead of from the
## pieces, so a slant's kinks get them and so does any course built in the
## editor. Road with walls gets none, and nor does the inside of a cut bend.
func _add_kerbs() -> void:
	var count := track.points.size()
	if count < 8:
		return
	# Which way the road's turning at each sample: 1 right, -1 left, 0 not
	# enough to count.
	var turning := PackedInt32Array()
	turning.resize(count)
	for k in count:
		var before := track.forwards[(k - 3 + count) % count]
		var after := track.forwards[(k + 3) % count]
		var up := track.ups[k]
		var angle := before.signed_angle_to(after, up)
		var rate := absf(angle) / (6.0 * TrackPath.SAMPLE)
		turning[k] = 0 if rate < KERB_BEND else (1 if angle < 0.0 else -1)
	# Each run of the same turning is a corner. It's walked from a sample that
	# isn't turning, so no corner is split across the start.
	var first := -1
	for k in count:
		if turning[k] == 0:
			first = k
			break
	if first < 0:
		return
	var inside: Array = []
	var outside: Array = []
	var k := 0
	while k < count:
		var i := (first + k) % count
		if turning[i] == 0:
			k += 1
			continue
		var run: Array[int] = []
		while k < count and turning[(first + k) % count] == turning[i]:
			run.append((first + k) % count)
			k += 1
		var n := run.size()
		# The inside around the middle half, and the outside from two thirds of
		# the way round to a little past the end.
		inside.append([run.slice(n / 4, n - n / 4), turning[i]])
		var out_run := run.slice(n * 2 / 3)
		for extra in mini(n / 4, 8):
			out_run.append((run[n - 1] + extra + 1) % count)
		outside.append([out_run, -turning[i]])
	for side: int in [1, -1]:
		# Curbs that meet or overlap are laid as one, with no ramps between.
		var kerbed := PackedByteArray()
		kerbed.resize(count)
		for kerb in inside + outside:
			if kerb[1] == side:
				_mark_kerb(kerb[0], side, kerbed)
		var from := maxi(kerbed.find(0), 0)
		var run: Array[int] = []
		for i in count + 1:
			var at := (from + i) % count
			if i < count and kerbed[at] == 1:
				run.append(at)
			elif not run.is_empty():
				_add_kerb(run, side)
				run = []


## Marks the samples of one corner's curb down one side (1 right, -1 left),
## where the road allows.
func _mark_kerb(samples: Array, side: int, kerbed: PackedByteArray) -> void:
	var usable: Array[int] = []
	for k in samples:
		var piece := track.pieces[track.piece_of[k]]
		var blocked: bool = not track.solids[k] or _raised(k) or piece.forced_walls() \
			or (piece.cut and side == piece.turn) or piece.is_split() or _kerb_crosses_road(k, side)
		if not blocked:
			usable.append(k)
	# Split where it's blocked, and drop bits too short to bother with.
	var pieces_of_run: Array = [[]]
	for n in usable.size():
		if n > 0 and usable[n] != (usable[n - 1] + 1) % track.points.size():
			pieces_of_run.append([])
		pieces_of_run[-1].append(usable[n])
	for run in pieces_of_run:
		if run.size() >= KERB_SHORTEST:
			for k in run:
				kerbed[k] = 1


## How much of its full height a curb has at each of a run of samples, from
## nothing at both ends up to 1 over KERB_RAMP.
func _kerb_rises(run: Array) -> PackedFloat32Array:
	var rises := PackedFloat32Array()
	rises.resize(run.size())
	var along := 0.0
	for n in run.size():
		if n > 0:
			along += _metres_between(run[n - 1], run[n])
		rises[n] = minf(along / KERB_RAMP, 1.0)
	along = 0.0
	for n in range(run.size() - 1, -1, -1):
		if n < run.size() - 1:
			along += _metres_between(run[n], run[n + 1])
		rises[n] = minf(along / KERB_RAMP, rises[n])
	return rises


func _metres_between(a: int, b: int) -> float:
	return (track.distances[b] if b > a else track.length) - track.distances[a]


## Leave a gap in the curbs where another stretch of road crosses them.
func _kerb_crosses_road(k: int, side: int) -> bool:
	var reach := track.width * 0.5 + TrackPath.KERB * 0.5 + TrackPath.SAMPLE
	if _kerb_road_hash.is_empty():
		for j in track.points.size():
			if not track.solids[j] or _raised(j):
				continue
			var point := track.points[j]
			var cell := Vector2i(floori(point.x / reach), floori(point.z / reach))
			if not _kerb_road_hash.has(cell):
				_kerb_road_hash[cell] = []
			_kerb_road_hash[cell].append(j)
	var at := track.points[k] + track.rights[k] * (track.width + TrackPath.KERB) * 0.5 * side
	var key := Vector2i(floori(at.x / reach), floori(at.z / reach))
	var cells := 1 if not track.has_splits else 3
	for dx in range(-cells, cells + 1):
		for dz in range(-cells, cells + 1):
			for j in _kerb_road_hash.get(key + Vector2i(dx, dz), []):
				var along := absf(track.distances[j] - track.distances[k])
				if minf(along, track.length - along) < reach * 2.0:
					continue
				var delta: Vector3 = at - track.points[j]
				# A split's branches reach further out than the road.
				var wider := reach + track.outer_half(j) - track.width * 0.5
				if absf(delta.dot(track.ups[j])) < 0.2 and Vector2(delta.x, delta.z).length_squared() < wider * wider:
					return true
	return false


func _add_kerb(run: Array, side: int) -> void:
	var half := track.width * 0.5
	var inner := half * side
	var outer := (half + TrackPath.KERB) * side
	var ramp := (half + 0.3) * side
	var top := (half + TrackPath.KERB - KERB_EASE) * side
	var rises := _kerb_rises(run)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in run.size() - 1:
		var a: int = run[n]
		var b: int = run[n + 1]
		var red := int(track.distances[a] / KERB_BLOCK) % 2 == 0
		var colour := Color(_theme.curbs[0] if red else _theme.curbs[1])
		# Across the curb, up a little ramp from the road, over the ridged top
		# and down to the grass, listed so each edge faces up and out.
		var high_a := KERB_HEIGHT * rises[n]
		var high_b := KERB_HEIGHT * rises[n + 1]
		var across_a := [Vector2(inner, 0.0), Vector2(ramp, high_a), Vector2(top, high_a), Vector2(outer, 0.0)]
		var across_b := [Vector2(inner, 0.0), Vector2(ramp, high_b), Vector2(top, high_b), Vector2(outer, 0.0)]
		if side < 0:
			across_a.reverse()
			across_b.reverse()
		for i in 3:
			_sweep_moving(tool, a, b, [across_a[i], across_a[i + 1], across_b[i], across_b[i + 1]], colour, KIND["kerb"])
	var mesh := tool.commit()
	var body := StaticBody3D.new()
	body.collision_layer = Kart.LAYER_WORLD
	body.set_meta("grip", KERB_GRIP)
	body.set_meta("drag", 1.0)
	body.set_meta("kerb", true)
	var look := MeshInstance3D.new()
	look.mesh = mesh
	look.material_override = _material
	body.add_child(look)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)


## The islands in the middle of splits, as grass you can drive over but
## slowly, with curbs down the outside of each split and along both sides of
## its island.
func _add_islands() -> void:
	var runs: Array = []
	for index in track.pieces.size():
		if not track.pieces[index].is_split():
			continue
		var samples: Array[int] = []
		for k in track.points.size():
			if track.piece_of[k] == index:
				samples.append(k)
		if samples.is_empty():
			continue
		if index < track.pieces.size() - 1 or track.closes:
			samples.append((samples[-1] + 1) % track.points.size())
		runs.append(samples)
	if runs.is_empty():
		return
	var floor: String = _theme.get("floor", "grass")
	var feel: Array = track.offroad_grip_and_drag(floor)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := Color(_theme.get("ground", "#4b9f4a"))
	for samples: Array[int] in runs:
		for n in samples.size() - 1:
			var a := samples[n]
			var b := samples[n + 1]
			var at_a := _split_strips(a)
			var at_b := _split_strips(b)
			if at_a[2] <= 0.0 and at_b[2] <= 0.0:
				continue
			# Just under the road, so the road wins where they meet.
			var y := -LIFT * 0.5
			_sweep_moving(tool, a, b, [Vector2(at_a[0].y, y), Vector2(at_a[1].x, y), Vector2(at_b[0].y, y), Vector2(at_b[1].x, y)], green, 0.0)
		var walled := track.walled_splits.has(track.piece_of[samples[0]])
		for side in [-1, 1]:
			# A raised split has walls down its outside instead of curbs.
			if not walled:
				_split_kerb(samples, side, false)
			_split_kerb(samples, side, true)
	var body := StaticBody3D.new()
	body.collision_layer = Kart.LAYER_WORLD
	body.set_meta("offroad", true)
	body.set_meta("surface", floor)
	body.set_meta("grip", feel[0])
	body.set_meta("drag", feel[1])
	var mesh := tool.commit()
	var look := MeshInstance3D.new()
	look.mesh = mesh
	look.material_override = ground_material(_theme)
	Scenery.grass_patches(look.material_override, track)
	Scenery.field_lines(look.material_override, track)
	body.add_child(look)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)


## A curb down one side of a split (1 right, -1 left), on the outside edge or
## on the island's edge. The island's curbs narrow to nothing at its noses so
## the two never overlap, and the outside ones rise from nothing at the
## split's ends so a kart running wide there rides up them instead of
## tripping on the end.
##
## A rough split's dirt branch gets a low brown edge instead, and a jump
## split's jump branch has none along its kicker, gap and landing.
func _split_kerb(samples: Array[int], side: int, island: bool) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made := false
	var branch := 0 if side < 0 else 1
	var piece := track.pieces[track.piece_of[samples[0]]]
	var dirt := piece.branch_surface(branch) == "dirt" and piece.surface != "dirt"
	var colours: Array = DIRT_EDGE if dirt else _theme.curbs
	var block := KERB_BLOCK * (2.0 if dirt else 1.0)
	# It ramps up at its own ends too, like _add_kerb()'s: the split's ends,
	# and where a jump's kicker and landing cut it off.
	var rises := PackedFloat32Array()
	rises.resize(samples.size())
	var stretch: Array[int] = []
	for n in samples.size() + 1:
		if n < samples.size() and track.branch_flat(samples[n], branch):
			stretch.append(samples[n])
		elif not stretch.is_empty():
			var part := _kerb_rises(stretch)
			for i in part.size():
				rises[n - part.size() + i] = part[i]
			stretch = []
	for n in samples.size() - 1:
		var a: int = samples[n]
		var b: int = samples[n + 1]
		if not track.branch_flat(a, branch) or not track.branch_flat(b, branch):
			continue
		var fade_a := 0.0 if not island and n == 0 else 1.0
		var fade_b := 0.0 if not island and n == samples.size() - 2 else 1.0
		var ends := [_split_kerb_across(a, side, island, false, fade_a, rises[n]), _split_kerb_across(b, side, island, false, fade_b, rises[n + 1])]
		if ends[0].is_empty() and ends[1].is_empty():
			continue
		for e in 2:
			if ends[e].is_empty():
				ends[e] = _split_kerb_across(a if e == 0 else b, side, island, true, fade_a if e == 0 else fade_b, rises[n + e])
		var red := int(track.distances[a] / block) % 2 == 0
		var colour := Color(colours[0] if red else colours[1])
		for i in 3:
			_sweep_moving(tool, a, b, [ends[0][i][0], ends[0][i][1], ends[1][i][0], ends[1][i][1]], colour, KIND["kerb"])
		made = true
	if not made:
		return
	var body := StaticBody3D.new()
	body.collision_layer = Kart.LAYER_WORLD
	body.set_meta("grip", KERB_GRIP)
	body.set_meta("drag", 1.0)
	body.set_meta("kerb", true)
	var mesh := tool.commit()
	var look := MeshInstance3D.new()
	look.mesh = mesh
	look.material_override = _material
	body.add_child(look)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)


## Across a split's curb at sample k, as three edges like _add_kerb()'s, or
## empty where there's no room for it. With `flat` a curb with no room comes
## out as a sliver, to close off one that ends between samples. `fade` scales
## its size, and at 0 it's a sliver. `rise` scales only its height.
func _split_kerb_across(k: int, side: int, island: bool, flat := false, fade := 1.0, rise := 1.0) -> Array:
	var strips := _split_strips(k)
	var edge: float
	var out := side
	var wide := TrackPath.KERB
	if island:
		# The left branch's island edge faces right, and the other way round.
		edge = strips[0].y if side < 0 else strips[1].x
		out = -side
		wide = minf(TrackPath.KERB, strips[2] * 0.5)
	else:
		edge = strips[0].x if side < 0 else strips[1].y
	if fade <= 0.0:
		flat = true
	wide *= fade
	if wide < 0.2:
		if not flat:
			return []
		wide = 0.0
	var scale := wide / TrackPath.KERB
	var height := KERB_HEIGHT * scale * rise
	var ramp := edge + 0.3 * scale * out
	# An island's curb keeps a short edge, so the island's grass starts
	# where karts are used to it.
	var ease := ISLAND_KERB_EASE if island else KERB_EASE
	var top := edge + (TrackPath.KERB - ease) * scale * out
	var across := [
		[Vector2(edge, 0.0), Vector2(ramp, height)],
		[Vector2(ramp, height), Vector2(top, height)],
		[Vector2(top, height), Vector2(edge + wide * out, 0.0)],
	]
	if out < 0:
		across = across.map(func(e): return [e[1], e[0]])
	return across


## Pillars under raised road, one every so often. Each one is moved in under
## its road to clear a lower road, or left out, so it never stands on another
## bit of road or pokes into one, and it stops at the underside of its road.
func _add_pillars() -> void:
	supports = []
	support_samples.clear()
	if _theme.get("void", false):
		return
	var body := StaticBody3D.new()
	body.collision_layer = Kart.LAYER_WORLD
	add_child(body)
	var spots: Array[Transform3D] = []
	# A theme can have roller coaster supports instead of solid pillars, or
	# a ridge of rock under the road all the way along, like a canyon rim.
	var lattice: bool = _theme.get("supports", "") == "lattice"
	var rock: bool = _theme.get("supports", "") == "rock"
	var rock_colours: Array[Color] = []
	var cells := _road_cells()
	var next := 0.0
	for k in track.points.size():
		# Nothing goes under loops, corkscrews and wall rides, because the road
		# isn't lying flat there, or soon won't be.
		if track.distances[k] < next or not track.solids[k] or track.ups[k].y < 0.9 or track.stickies[k]:
			continue
		var p := track.points[k]
		var ground := ground_at(p.x, p.z)
		var bottom := p.y - DECK - ground
		if bottom < 1.0:
			continue
		# Each way of building it, best first, made only when it's needed. Each
		# gives [box, solid] pairs, or nothing if it doesn't fit.
		var tries: Array[Callable] = []
		# Where a split's branches have parted, under both branches.
		var lanes := track.lanes_of(k)
		var parted := track.walled_split_sample(k) and lanes.size() > 1
		if rock:
			if parted:
				tries = [_rock.bind(k, ground, bottom, (lanes[0].x + lanes[1].y) * 0.5, lanes[1].y - lanes[0].x)]
			else:
				tries = [_rock.bind(k, ground, bottom)]
		elif lattice:
			if parted:
				tries.append(_lattice.bind(k, lanes[0].x + 0.5, lanes[1].y - 0.5))
			for legs in LATTICE_INSETS:
				tries.append(_lattice_inset.bind(k, legs[0], legs[1]))
		else:
			if parted:
				tries.append(_split_pillars.bind(k))
			for across: float in PILLAR_ACROSS:
				tries.append(_pillar.bind(k, across))
		var built := false
		for make in tries:
			var boxes: Array = make.call()
			if boxes.is_empty() or _hits_road(boxes, k, cells):
				continue
			for box: Array in boxes:
				var where: Transform3D = box[0]
				if box[1]:
					_solid_box(body, Transform3D(where.basis.orthonormalized(), where.origin), where.basis.get_scale())
				spots.append(where)
				support_samples.append(k)
			built = true
			break
		if not built:
			# Try a little further on.
			next = track.distances[k] + 2.0
			continue
		if rock:
			next = track.distances[k] + ROCK_EVERY
			rock_colours.append(Color(_theme.get("supports_colour", PILLAR_COLOUR)).darkened(0.08 * (k % 3)))
		else:
			next = track.distances[k] + PILLAR_EVERY
	supports = spots
	if spots.is_empty():
		return
	var colours: Array[Color] = []
	colours.resize(spots.size())
	colours.fill(Color(_theme.get("supports_colour", PILLAR_COLOUR)))
	if rock:
		colours = rock_colours
	_add_blocks(spots, colours, SceneryKit.PLAIN if rock else SceneryKit.BRICK)


func _solid_box(body: StaticBody3D, where: Transform3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = where
	body.add_child(shape)


## Where the underside of the road at sample k is, this far right of the
## middle, so a support there stops right under it even on a banked bend.
func _underside(k: int, across: float) -> Vector3:
	return track.points[k] + track.rights[k].normalized() * across - track.ups[k].normalized() * DECK


## A solid pillar this far right of the middle of the road at sample k, up
## to the road's underside, or nothing if that's off the road or too short.
func _pillar(k: int, across: float) -> Array:
	if absf(across) > track.width * 0.5 - PILLAR_SIZE * 0.5 - 0.5:
		return []
	return _pillar_at(k, across)


## A pillar under the middle of each branch of a raised split at sample k,
## and one under the island if it's wide enough, or nothing unless both
## branches get one.
func _split_pillars(k: int) -> Array:
	var lanes := track.lanes_of(k)
	var out := []
	for lane in lanes:
		var one := _pillar_at(k, (lane.x + lane.y) * 0.5)
		if one.is_empty():
			return []
		out.append_array(one)
	if lanes[1].x - lanes[0].y > PILLAR_SIZE + 4.0:
		out.append_array(_pillar_at(k, (lanes[0].y + lanes[1].x) * 0.5))
	return out


## A solid pillar this far right of the middle of the road at sample k, up
## to the road's underside, or nothing if it's too short.
func _pillar_at(k: int, across: float) -> Array:
	var top := _underside(k, across)
	# Lined up with the stud grid, like everything else built on the
	# baseplate.
	var x := snappedf(top.x, 0.25)
	var z := snappedf(top.z, 0.25)
	var ground := ground_at(x, z)
	var high := top.y - ground
	# On a banked bend the flat top's low corner can come up into the deck.
	# It sinks at most halfway in, so it's lowered when it would go further.
	var up := track.ups[k].normalized()
	var deepest := -INF
	for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
		var at := Vector3(x + corner.x * PILLAR_SIZE * 0.5, top.y, z + corner.y * PILLAR_SIZE * 0.5)
		deepest = maxf(deepest, (at - track.points[k]).dot(up))
	if deepest > -DECK * 0.5:
		high -= (deepest + DECK * 0.5) / up.y
	if high < 1.0:
		return []
	var where := Transform3D(Basis.IDENTITY, Vector3(x, ground + high * 0.5, z))
	return [[where.scaled_local(Vector3(PILLAR_SIZE, high, PILLAR_SIZE)), true]]


## A block of rock under raised road at point `k`, a little narrower than
## the road and long enough to meet the next one, so the road runs along the
## top of a ridge with a drop each side. It's tilted to the road's slope so
## neither end pokes up through the road, sits lower on a banked bend so its
## low side doesn't either, and reaches down far enough that the uphill end
## still meets the ground. Nothing if the banked road leaves too little room.
## Under a raised split it's `wide` across, centred `middle` right of the
## middle line.
func _rock(k: int, ground: float, bottom: float, middle := 0.0, wide := -1.0) -> Array:
	if wide < 0.0:
		wide = track.width
	var p := track.points[k] + track.rights[k] * middle
	var forward := track.forwards[k]
	var flat := Vector2(forward.x, forward.z).length()
	var slope := absf(forward.y) / maxf(flat, 0.01)
	var length := ROCK_EVERY + 1.5
	var basis := Basis.looking_at(forward.normalized(), Vector3.UP)
	var bank := (wide - 1.0) * 0.5 * absf(track.rights[k].normalized().y)
	if bottom - bank < 0.5:
		return []
	var height := bottom - bank + length * slope
	var top := Vector3(p.x, ground + bottom - bank, p.z)
	var size := Vector3(wide - 1.0, height, length)
	var where := Transform3D(basis, top - basis.y * height * 0.5)
	return [[where.scaled_local(size), true]]


## A roller coaster support at sample k with its left leg moved in `left`
## steps of LEG_STEP from under the road's edge and its right leg `right`
## steps, or nothing if the legs end up too close together.
func _lattice_inset(k: int, left: int, right: int) -> Array:
	var half := track.width * 0.5 - 0.5
	var a := -half + LEG_STEP * left
	var b := half - LEG_STEP * right
	if b - a < 4.0:
		return []
	return _lattice(k, a, b)


## A roller coaster support with its legs this far right of the middle of
## the road at sample k, each up to the underside of the road over it, or
## nothing if a leg would be too short.
func _lattice(k: int, left: float, right: float) -> Array:
	var feet: Array[Vector3] = []
	var highs: Array[float] = []
	for across in [left, right]:
		var top := _underside(k, across)
		var ground := ground_at(top.x, top.z)
		if top.y - ground < 0.5:
			return []
		feet.append(Vector3(top.x, ground, top.z))
		highs.append(top.y - ground)
	var boxes: Array = []
	for side in 2:
		var leg := Transform3D(Basis.IDENTITY, feet[side] + Vector3.UP * highs[side] * 0.5)
		boxes.append([leg.scaled_local(Vector3(LEG_SIZE, highs[side], LEG_SIZE)), true])
	var flat := feet[1] - feet[0]
	var across := Vector3(flat.x, 0.0, flat.z).normalized()
	var rungs := maxi(1, roundi(minf(highs[0], highs[1]) / BRACE_EVERY))
	for r in rungs:
		for way in 2:
			var a: Vector3 = feet[way] + Vector3.UP * highs[way] * r / rungs
			var b: Vector3 = feet[1 - way] + Vector3.UP * highs[1 - way] * (r + 1) / rungs
			var along := (b - a).normalized()
			var basis := Basis(across.cross(along).normalized(), along, across.cross(along).cross(along).normalized())
			boxes.append([Transform3D(basis, (a + b) * 0.5).scaled_local(Vector3(0.25, a.distance_to(b), 0.25)), false])
	return boxes


## The solid road samples sorted into squares ROAD_CELL across, to find the
## ones near a support quickly.
func _road_cells() -> Dictionary:
	var cells := {}
	_road_reach = 0.0
	for j in track.points.size():
		if not track.solids[j]:
			continue
		_road_reach = maxf(_road_reach, Vector3(track.outer_half(j) + TrackPath.KERB + 0.5, (HEADROOM + DECK) * 0.5, 0.6).length())
		var key := Vector2i(floori(track.points[j].x / ROAD_CELL), floori(track.points[j].z / ROAD_CELL))
		if not cells.has(key):
			cells[key] = PackedInt32Array()
		cells[key].append(j)
	return cells


## Whether any of these [box, solid] pairs, each a scaled 1 m cube, gets into
## the deck of another bit of road than sample k's or the room above it
## where karts drive, kerbs included. Road near k along the lap is its own,
## which the support is built to stop under.
func _hits_road(boxes: Array, k: int, cells: Dictionary) -> bool:
	for box: Array in boxes:
		var where: Transform3D = box[0]
		var axes: Array[Vector3] = [where.basis.x.normalized(), where.basis.y.normalized(), where.basis.z.normalized()]
		var half := where.basis.get_scale() * 0.5
		var size := half.length()
		var reach := size + _road_reach
		var lo := Vector2i(floori((where.origin.x - reach) / ROAD_CELL), floori((where.origin.z - reach) / ROAD_CELL))
		var hi := Vector2i(floori((where.origin.x + reach) / ROAD_CELL), floori((where.origin.z + reach) / ROAD_CELL))
		for cx in range(lo.x, hi.x + 1):
			for cz in range(lo.y, hi.y + 1):
				for j: int in cells.get(Vector2i(cx, cz), PackedInt32Array()):
					var along := absf(track.distances[j] - track.distances[k])
					if minf(along, track.length - along) < OWN_ROAD:
						continue
					var p := track.points[j]
					var up := track.ups[j].normalized()
					var wide := track.outer_half(j) + TrackPath.KERB + 0.5
					var centre := p + up * (HEADROOM - DECK) * 0.5
					var room := Vector3(wide, (HEADROOM + DECK) * 0.5, 0.6)
					if centre.distance_to(where.origin) > size + room.length():
						continue
					var road_axes: Array[Vector3] = [track.rights[j].normalized(), up, track.forwards[j].normalized()]
					if _boxes_overlap(where.origin, axes, half, centre, road_axes, room):
						return true
	return false


## Whether two boxes overlap, each a centre, three unit axes and half sizes:
## they don't if some axis separates them.
static func _boxes_overlap(ca: Vector3, a: Array[Vector3], ha: Vector3, cb: Vector3, b: Array[Vector3], hb: Vector3) -> bool:
	var tests: Array[Vector3] = [a[0], a[1], a[2], b[0], b[1], b[2]]
	for i in 3:
		for j in 3:
			var c := a[i].cross(b[j])
			if c.length_squared() > 1e-6:
				tests.append(c.normalized())
	var d := cb - ca
	for axis in tests:
		var ra := absf(axis.dot(a[0])) * ha.x + absf(axis.dot(a[1])) * ha.y + absf(axis.dot(a[2])) * ha.z
		var rb := absf(axis.dot(b[0])) * hb.x + absf(axis.dot(b[1])) * hb.y + absf(axis.dot(b[2])) * hb.z
		if absf(d.dot(axis)) > ra + rb:
			return false
	return true


## Draws boxes that look built from bricks, all in one go. Each transform
## scales a 1 m cube to size.
func _add_blocks(spots: Array[Transform3D], colours: Array[Color], surface := SceneryKit.BRICK) -> void:
	var kit := SceneryKit.new()
	for i in spots.size():
		kit.boxes.append([spots[i], colours[i], surface])
	kit.build(self).gravity = float(_theme.get("gravity", 1.0))


## How far apart along the road the coaster look's rails are cut, and its
## cross ties and posts.
const COASTER_STEP := 3
const COASTER_TIE_EVERY := 2
## A climb at least this steep gets a chain.
const COASTER_CHAIN_SLOPE := 0.05


## The roller coaster look for a theme with "coaster": on raised road, a rail
## along each edge on posts, a lower rail and cross ties under the deck, and
## a chain down the middle where the road climbs. It's only a look, nothing
## here is solid.
func _add_coaster() -> void:
	if not _theme.get("coaster", false) or _theme.get("void", false):
		return
	var rail := Color(_theme.get("supports_colour", PILLAR_COLOUR))
	var side_reach := track.width * 0.5 + TrackPath.KERB + WALL_THICKNESS * 0.5
	var spots: Array[Transform3D] = []
	var colours: Array[Color] = []
	var long := COASTER_STEP * TrackPath.SAMPLE + 0.3
	var count := track.points.size()
	for n in count / COASTER_STEP:
		var k := n * COASTER_STEP
		if not track.solids[k] or track.stickies[k] or not _raised(k):
			continue
		var p := track.points[k]
		var right := track.rights[k].normalized()
		var up := track.ups[k].normalized()
		var forward := track.forwards[k].normalized()
		var basis := Basis(right, up, -forward).orthonormalized()
		var add := func(offset: Vector3, size: Vector3, colour: Color) -> void:
			spots.append(Transform3D(basis, p + offset).scaled_local(size))
			colours.append(colour)
		# On a raised split the rails run along its branches' outside walls.
		var reaches := [side_reach, side_reach]
		if track.walled_split_sample(k):
			var lanes := track.lanes_of(k)
			var extra := side_reach - track.width * 0.5
			reaches = [-lanes[0].x + extra, lanes[-1].y + extra]
		for side in [-1.0, 1.0]:
			var out: Vector3 = right * side * reaches[0 if side < 0.0 else 1]
			add.call(out + up * (WALL_HEIGHT + 1.0), Vector3(0.35, 0.35, long), rail)
			add.call(out + right * side * 0.5 + up * (-DECK - 0.5), Vector3(0.5, 0.5, long), rail)
			if n % COASTER_TIE_EVERY == 0:
				add.call(out + up * (WALL_HEIGHT * 0.5 + 0.5), Vector3(0.25, WALL_HEIGHT + 1.2, 0.25), Props.WHITE)
		if n % COASTER_TIE_EVERY == 0:
			add.call(right * (reaches[1] - reaches[0]) * 0.5 + up * (-DECK - 0.55), Vector3(reaches[0] + reaches[1] + 1.4, 0.2, 0.35), Props.DARK_GREY)
		if track.forwards[k].y > COASTER_CHAIN_SLOPE:
			add.call(up * 0.07, Vector3(0.9, 0.14, long), Props.BLACK)
			add.call(up * 0.14, Vector3(1.3, 0.1, 0.4), Props.LIGHT_GREY)
	if not spots.is_empty():
		_add_blocks(spots, colours, SceneryKit.SMOOTH)


## The glass tube look for a theme with "tube": along road with walls all
## the way, clear glass stands TUBE_GLASS high on each wall and white arches
## go over the top every TUBE_ARCH_EVERY metres. It's only a look, nothing
## here is solid, and there's no glass over the top so the camera sees in.
const TUBE_GLASS := 3.2
const TUBE_RISE := 3.0
const TUBE_ARCH_EVERY := 6


func _add_tube() -> void:
	if not _theme.get("tube", false):
		return
	var reach := track.width * 0.5 + TrackPath.KERB + WALL_THICKNESS * 0.5
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spots: Array[Transform3D] = []
	var colours: Array[Color] = []
	var count := track.points.size()
	var walled := func(k: int) -> bool: return track.solids[k] and track.pieces[track.piece_of[k]].forced_walls()
	var has_glass := false
	for k in count:
		if not walled.call(k):
			continue
		var p := track.points[k]
		var right := track.rights[k].normalized()
		var up := track.ups[k].normalized()
		var next := (k + 1) % count
		if walled.call(next):
			var q := track.points[next]
			var right_q := track.rights[next].normalized()
			var up_q := track.ups[next].normalized()
			for side in [-1.0, 1.0]:
				var a: Vector3 = p + right * side * reach + up * WALL_HEIGHT
				var b: Vector3 = q + right_q * side * reach + up_q * WALL_HEIGHT
				var a_top := a + up * TUBE_GLASS
				var b_top := b + up_q * TUBE_GLASS
				for v in [a, b, b_top, a, b_top, a_top]:
					glass.add_vertex(v)
				has_glass = true
		if k % TUBE_ARCH_EVERY != 0:
			continue
		var forward := track.forwards[k].normalized()
		var steps := 8
		var last := Vector3.ZERO
		for n in steps + 1:
			var t := PI * n / steps
			var at := p + right * (-cos(t) * reach) + up * (WALL_HEIGHT + TUBE_GLASS + sin(t) * TUBE_RISE)
			if n > 0:
				var along := at - last
				var basis := Basis(along.normalized(), along.normalized().cross(forward).normalized() if absf(along.normalized().dot(forward)) < 0.99 else up, forward).orthonormalized()
				spots.append(Transform3D(basis, (at + last) * 0.5).scaled_local(Vector3(along.length() + 0.25, 0.3, 0.3)))
				colours.append(Props.WHITE)
			last = at
		for side in [-1.0, 1.0]:
			var post: Vector3 = p + right * side * reach + up * (WALL_HEIGHT + TUBE_GLASS * 0.5)
			spots.append(Transform3D(Basis(right, up, -forward).orthonormalized(), post).scaled_local(Vector3(0.3, TUBE_GLASS, 0.3)))
			colours.append(Props.WHITE)
	if not spots.is_empty():
		_add_blocks(spots, colours, SceneryKit.SMOOTH)
	if has_glass:
		glass.generate_normals()
		var look := MeshInstance3D.new()
		look.mesh = glass.commit()
		look.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.7, 0.9, 1.0, 0.16)
		material.roughness = 0.05
		material.metallic_specular = 0.9
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		look.material_override = material
		add_child(look)


## An arch of bricks over the start line.
func _add_gantry() -> void:
	var frame := track.frame_at(0.0)
	var reach := track.width * 0.5 + TrackPath.KERB + WALL_THICKNESS + 1.0
	var height := 5.1 # 17 bricks
	var body := StaticBody3D.new()
	body.collision_layer = Kart.LAYER_WORLD
	add_child(body)
	# Lined up with the stud grid, like the pillars.
	var flat := Vector3(frame.basis.z.x, 0.0, frame.basis.z.z).normalized()
	var turn := Basis(Vector3.UP, snappedf(atan2(flat.x, flat.z), PI * 0.5))
	var base := Vector3(snappedf(frame.origin.x, 0.25), frame.origin.y, snappedf(frame.origin.z, 0.25))
	var blocks := [
		[Vector3(-reach, height * 0.5, 0.0), Vector3(1.0, height, 1.0), Color(_theme.wall)],
		[Vector3(reach, height * 0.5, 0.0), Vector3(1.0, height, 1.0), Color(_theme.wall)],
		[Vector3(0.0, height + 0.45, 0.0), Vector3(reach * 2.0 + 1.0, 0.9, 1.0), Color("#f2cd37")],
	]
	var spots: Array[Transform3D] = []
	var colours: Array[Color] = []
	for block in blocks:
		var size: Vector3 = block[1]
		var where := Transform3D(turn, base + turn * (block[0] as Vector3))
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.transform = where
		body.add_child(shape)
		spots.append(where.scaled_local(size))
		colours.append(block[2])
	_add_blocks(spots, colours)
	if _theme.get("bulbs", false):
		var kit := SceneryKit.new()
		Props._bulb_span(kit, base, posmod(roundi(atan2(flat.x, flat.z) / (PI * 0.5)), 4), reach, height + 0.9, 2.5)
		kit.build(self)
	# Up in the sky each post stands on a little island, with nothing solid in
	# it. Fixed seed, as it's only looks.
	if _theme.get("void", false):
		var pads := SceneryKit.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		for side: float in [-1.0, 1.0]:
			Props.floating_island(pads, base + turn * Vector3(side * reach, 0.0, 0.0), 1.6, rng, 0, false)
		pads.solids.clear()
		pads.build(self)
	var line := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(track.width, 1.0)
	line.mesh = quad
	line.transform = frame.translated_local(Vector3(0.0, LIFT + 0.01, 0.0))
	line.material_override = PartVisuals.material(Color("#f2f2f2"))
	add_child(line)
