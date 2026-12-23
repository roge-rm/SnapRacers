class_name RoadArrows
extends Node3D

## Soft, pale chevrons that fade in on the road when a player's been facing
## backwards for a few seconds, pointing the right way, and fade out once
## they've turned round. They lie on the road like worn paint, and there are
## no words or sounds. Each player has their own, on the render layer their
## power-up boxes use in split screen.

## Seconds facing backwards before they start to show, and how long the fades
## take.
const WAIT := 3.0
const FADE_IN := 1.6
const FADE_OUT := 1.0
## How much the kart faces along the road, from 1 the right way to -1. Below
## BACK counts as backwards, over WOBBLE starts the wait again, and over
## TURNED it's turned round.
const BACK := -0.5
const WOBBLE := -0.2
const TURNED := 0.0
## In the air or spinning for longer than this, in seconds, they go.
const LOOSE := 0.6
## Turning faster than this is a spin, in radians a second.
const SPIN := 2.6
## Metres between chevrons, about, and how far they reach ahead of the kart
## and behind it. Each fades over the last EDGE metres.
const EVERY := 11.0
const AHEAD := 62.0
const BEHIND := 16.0
const EDGE := 10.0
## A chevron's size in metres: half its width, how far its point sticks out
## and how thick it is along the road.
const HALF := 3.9
const POINT := 4.2
const THICK := 2.6
const LIFT := 0.05
const ACROSS_STEPS := 12
const ALONG_STEPS := 4
## Road steeper across or along than this has none.
const FLAT := 0.85

const LOOK := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
uniform float fade = 0.0;
uniform vec3 paint : source_color = vec3(0.93, 0.94, 0.90);
uniform float glow = 0.1;
void fragment() {
	float along = min(UV.y, 1.0 - UV.y);
	float across = 1.0 - abs(UV.x);
	float inside = smoothstep(0.0, 0.34, along) * smoothstep(0.0, 0.16, across);
	float core = smoothstep(0.35, 0.8, inside);
	ALBEDO = mix(vec3(0.10, 0.11, 0.13), paint, core);
	ROUGHNESS = 1.0;
	EMISSION = paint * glow * core;
	ALPHA = fade * mix(inside * 0.3, 0.52, core);
}
"""

## Pale paint, warmer under the lamps at night, and a soft blue-grey on roads
## lighter than LIGHT_ROAD, where pale wouldn't show.
const PAINT := Color("#eef0e6")
const PAINT_NIGHT := Color("#efe2c4")
const PAINT_ON_LIGHT := Color("#3d6a86")
const LIGHT_ROAD := 0.6
## How much they light up by themselves, by day and in the dark, where the
## lamps only light the road.
const GLOW := 0.1
const GLOW_DARK := 0.5

static var _shader: Shader

var race: Race
var racer: Race.Racer
## How far they've faded in, from 0 to 1.
var shown := 0.0
var _backwards := 0.0
var _loose := 0.0
var _wanted := false
var _spacing := EVERY
var _slots := 1
var _layer := 1
## The chevrons, by where they are around the lap. Null where the road has
## none.
var _chevrons := {}


func _init(for_race: Race, who: Race.Racer) -> void:
	race = for_race
	racer = who
	_slots = maxi(roundi(race.track.length / EVERY), 1)
	_spacing = race.track.length / _slots
	if race.humans.size() > 1:
		_layer = 1 << (PowerupField.layer_of(race.humans.find(racer)) - 1)


func _physics_process(delta: float) -> void:
	if not race.humans.has(racer) or not is_instance_valid(racer.kart):
		queue_free()
		return
	_look(delta)
	var before := shown
	shown = move_toward(shown, 1.0 if _wanted else 0.0, delta / (FADE_IN if _wanted else FADE_OUT))
	if shown > 0.0 or _backwards > WAIT * 0.5:
		_place()
	elif before > 0.0 or not _chevrons.is_empty():
		for slot in _chevrons:
			if _chevrons[slot] != null:
				_chevrons[slot].queue_free()
		_chevrons.clear()


## Works out whether they should show.
func _look(delta: float) -> void:
	var kart := racer.kart
	if not race.started or racer.progress.finished or kart.slowdown_left > 0.0 or kart.sinking_left > 0.0 or not _plain_road(racer.offset):
		_forget()
		return
	var down := kart.wheels.any(func(w: Kart.Wheel) -> bool: return w.grounded)
	if not down or absf(kart.angular_velocity.dot(kart.global_basis.y)) > SPIN or kart.global_basis.y.dot(race.track.up_at(racer.offset)) < 0.5:
		_loose += delta
		if _loose > LOOSE:
			_forget()
		return
	_loose = 0.0
	var facing := -kart.global_basis.z.dot(race.track.forward_at(racer.offset))
	if facing > TURNED:
		_forget()
	elif facing > WOBBLE and not _wanted:
		_backwards = 0.0
	elif facing < BACK:
		_backwards += delta
		if _backwards >= WAIT:
			_wanted = true


func _forget() -> void:
	_backwards = 0.0
	_wanted = false


## Whether the road here is ordinary: solid, and no loop, corkscrew or wall.
func _plain_road(offset: float) -> bool:
	var track := race.track
	return track.up_at(offset).y >= FLAT and not TrackPiece.turns_over(track.piece_type_at(offset))


## Makes and fades the chevrons near the kart, one new one a frame.
func _place() -> void:
	var near := {}
	var made := false
	var here := racer.offset / _spacing
	for n in range(floori(here - AHEAD / _spacing), ceili(here + BEHIND / _spacing) + 1):
		var slot := posmod(n, _slots)
		var back := racer.offset - n * _spacing
		var amount := smoothstep(0.0, EDGE, AHEAD - back) * smoothstep(0.0, EDGE, BEHIND + back)
		if amount <= 0.0 or near.has(slot):
			continue
		near[slot] = true
		if not _chevrons.has(slot):
			if made:
				continue
			made = true
			_chevrons[slot] = _make(slot * _spacing)
		var chevron: MeshInstance3D = _chevrons[slot]
		if chevron != null:
			chevron.visible = shown * amount > 0.004
			(chevron.material_override as ShaderMaterial).set_shader_parameter("fade", shown * shown * (3.0 - 2.0 * shown) * amount)
	for slot in _chevrons.keys():
		if not near.has(slot):
			if _chevrons[slot] != null:
				_chevrons[slot].queue_free()
			_chevrons.erase(slot)


## A chevron on the road at `offset`, on the branch the kart's nearer on a
## split, or null where it doesn't fit.
func _make(offset: float) -> MeshInstance3D:
	var track := race.track
	var side := track.branch_of(offset, (racer.kart.global_position - track.point_at(racer.offset)).dot(track.right_at(racer.offset)))
	var half := HALF
	for along: float in [0.0, POINT * 0.5, POINT + THICK]:
		var at := offset + along
		var k := track._index_before(at)
		if not _plain_road(at) or not track.branch_solid(k, side):
			return null
		var middle := track.branch_centre_at(at, side)
		for lane in track.lanes_at(at):
			if middle >= lane.x and middle <= lane.y:
				half = minf(half, (lane.y - lane.x) * 0.35)
	var rows := []
	for j in ALONG_STEPS + 1:
		var v := float(j) / ALONG_STEPS
		var row := []
		for i in ACROSS_STEPS + 1:
			var u := float(i) / ACROSS_STEPS * 2.0 - 1.0
			var at := offset + POINT * (1.0 - absf(u)) * half / HALF + v * THICK
			var up := track.up_at(at)
			var middle := track.point_at(at) + up * (LIFT + track.branch_lift(track._index_before(at), side))
			row.append([middle + track.right_at(at) * (track.branch_centre_at(at, side) + u * half), up, Vector2(u, v)])
		rows.append(row)
	var draw := _draw(rows)
	draw.layers = _layer
	var look: ShaderMaterial = draw.material_override
	var dark := race.conditions.dark()
	var surface := track.branch_surface(track._index_before(offset), side)
	var on_light := TrackBuilder.surface_colour(surface, track.road_colour).get_luminance() > LIGHT_ROAD
	look.set_shader_parameter("paint", PAINT_ON_LIGHT if on_light else PAINT_NIGHT if dark else PAINT)
	look.set_shader_parameter("glow", GLOW_DARK if dark else GLOW)
	add_child(draw)
	return draw


static func _draw(rows: Array) -> MeshInstance3D:
	if _shader == null:
		_shader = TrackBuilder.shader_for(LOOK)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows:
		for spot in row:
			tool.set_normal(spot[1])
			tool.set_uv(spot[2])
			tool.add_vertex(spot[0])
	var wide: int = rows[0].size()
	for j in rows.size() - 1:
		for i in wide - 1:
			var a := j * wide + i
			for n in [a, a + wide, a + 1, a + 1, a + wide, a + wide + 1]:
				tool.add_index(n)
	var draw := MeshInstance3D.new()
	draw.mesh = tool.commit()
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := ShaderMaterial.new()
	look.shader = _shader
	look.set_shader_parameter("fade", 0.0)
	draw.material_override = look
	return draw


## One to draw while the game loads, so its shader's ready.
static func sample() -> MeshInstance3D:
	var draw := _draw([
		[[Vector3(-1.0, 0.0, 0.0), Vector3.UP, Vector2(-1.0, 0.0)], [Vector3(1.0, 0.0, 0.0), Vector3.UP, Vector2(1.0, 0.0)]],
		[[Vector3(-1.0, 0.0, -1.0), Vector3.UP, Vector2(-1.0, 1.0)], [Vector3(1.0, 0.0, -1.0), Vector3.UP, Vector2(1.0, 1.0)]],
	])
	(draw.material_override as ShaderMaterial).set_shader_parameter("fade", 1.0)
	return draw
