extends SceneTree

## Supports under raised road never stand on a road or cut through one. Every
## shipped course is built in each layout, and every support box (pillar,
## coaster leg or brace, rock block) is checked against the deck of every bit
## of road and the room above it where karts drive. A support may only sink a
## little into the deck of the road it holds up.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . -s tests/support_clearance_test.gd
##   (add -- twister_pines to check one course and list where its clashes are,
##   or -- low_banks for only the made-up course of banked road on rock)

## How much room karts need above the road, and the 0.5 m past the kerbs, as
## in TrackBuilder.
const HEADROOM := 3.0
## How far a support can sink into the deck of its own road, near its top.
const SINK := 0.3
## Road this far along the lap either side of a support counts as its own.
const OWN := 12.0
## How big the cells are that road samples are sorted into, to find the near
## ones quickly.
const CELL := 8.0
## Banked bends low over the ground on a theme with rock under raised road,
## where a rock block would come out too short.
const LOW_BANKS := {
	"name": "Low banks", "theme": "canyon_mesa", "laps": 1,
	"pieces": [
		{"type": "straight", "length": 1},
		{"type": "ramp", "length": 1, "rise": 0.5},
		{"type": "arc", "turn": "right", "size": 4, "angle": 45, "bank": 15},
		{"type": "arc", "turn": "left", "size": 4, "angle": 45, "bank": 22},
		{"type": "arc", "turn": "right", "size": 3, "angle": 45, "bank": 25},
		{"type": "ramp", "length": 1, "rise": -0.5},
		{"type": "straight", "length": 1},
	],
}

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		only = arg
	var names: Array[String] = []
	for file in DirAccess.get_files_at("res://data/tracks"):
		if file.ends_with(".json") and (only == "" or file.get_basename() == only):
			names.append(file.get_basename())
	names.sort()
	if only == "" or only == "low_banks":
		_low_banks()
	var total := 0
	for course in names:
		for layout: Array in [[false, false], [false, true], [true, false], [true, true]]:
			var track := TrackPath.load_file("res://data/tracks/%s.json" % course)
			track.apply_layout(layout[0], layout[1])
			var builder := TrackBuilder.new(track)
			builder.scenery = "none"
			builder._prepare()
			builder._add_grass()
			builder._add_pillars()
			var found := clashes(track, builder.supports, builder.support_samples)
			var label := "%s%s%s" % [course, " mirrored" if layout[0] else "", " reversed" if layout[1] else ""]
			total += found.size()
			if not found.is_empty() or only != "":
				check(found.is_empty(), "%s: %d supports, %d on or through road" % [label, builder.supports.size(), found.size()])
				if only != "":
					for clash: Dictionary in found:
						print("        support at %s holds sample %d at %s, hits road sample %d at %s (%s)" % [clash.at, clash.held, track.points[clash.held].snapped(Vector3.ONE * 0.1), clash.road, clash.road_at, clash.how])
						print("          held %s up %.2f, road %s up %s" % [track.piece_type_at(track.distances[clash.held]), track.ups[clash.held].y, track.piece_type_at(track.distances[clash.road]), track.ups[clash.road].snapped(Vector3.ONE * 0.01)])
			builder.free()
	check(total == 0, "%d supports on or through road across %d courses in 4 layouts" % [total, names.size()])
	print("support clearance: %s" % ("passed" if failures == 0 else "%d failed" % failures))
	quit(1 if failures > 0 else 0)


## Rock under low banked road is left out rather than built inside out.
func _low_banks() -> void:
	var track := TrackPath.from_dict(LOW_BANKS)
	var builder := TrackBuilder.new(track)
	builder.scenery = "none"
	builder._prepare()
	builder._add_grass()
	builder._add_pillars()
	var flat := 0
	for box in builder.supports:
		var size := box.basis.get_scale()
		if minf(size.x, minf(size.y, size.z)) < 0.4 or box.basis.determinant() <= 0.0:
			flat += 1
	check(flat == 0, "low banked road on rock: %d supports, %d too thin or inside out" % [builder.supports.size(), flat])
	check(clashes(track, builder.supports, builder.support_samples).is_empty(), "low banked road on rock: none on or through road")
	builder.free()


## Each support that overlaps a road it shouldn't, once, with the first road
## sample it hits.
static func clashes(track: TrackPath, supports: Array[Transform3D], held: PackedInt32Array) -> Array[Dictionary]:
	var cells := {}
	for j in track.points.size():
		if not track.solids[j]:
			continue
		var key := Vector2i(floori(track.points[j].x / CELL), floori(track.points[j].z / CELL))
		if not cells.has(key):
			cells[key] = PackedInt32Array()
		cells[key].append(j)
	var found: Array[Dictionary] = []
	for s in supports.size():
		var box := supports[s]
		# Shrunk a touch, so boxes that only touch the road don't count.
		var half := box.basis.get_scale() * 0.5 - Vector3.ONE * 0.02
		var axes := [box.basis.x.normalized(), box.basis.y.normalized(), box.basis.z.normalized()]
		var reach := absf(axes[0].x) * half.x + absf(axes[1].x) * half.y + absf(axes[2].x) * half.z
		var reach_z := absf(axes[0].z) * half.x + absf(axes[1].z) * half.y + absf(axes[2].z) * half.z
		var lo := Vector2i(floori((box.origin.x - reach - 16.0) / CELL), floori((box.origin.z - reach_z - 16.0) / CELL))
		var hi := Vector2i(floori((box.origin.x + reach + 16.0) / CELL), floori((box.origin.z + reach_z + 16.0) / CELL))
		var hit := {}
		for cx in range(lo.x, hi.x + 1):
			for cz in range(lo.y, hi.y + 1):
				for j: int in cells.get(Vector2i(cx, cz), PackedInt32Array()):
					var k := held[s]
					var along := absf(track.distances[j] - track.distances[k])
					along = minf(along, track.length - along)
					var own := along < OWN
					var road := _road_box(track, j, own)
					if (road[0] as Vector3).distance_to(box.origin) > half.length() + (road[2] as Vector3).length():
						continue
					if _overlap(box.origin, axes, half, road[0], road[1], road[2]):
						var top := track.points[j].y
						hit = {
							"at": box.origin.snapped(Vector3.ONE * 0.1), "held": k, "road": j,
							"road_at": track.points[j].snapped(Vector3.ONE * 0.1),
							"how": "stands on road below" if top < box.origin.y + half.y - 1.0 else "pokes into road above",
						}
						break
				if not hit.is_empty():
					break
			if not hit.is_empty():
				break
		if not hit.is_empty():
			found.append(hit)
	return found


## The room a sample of road takes up, deck and headroom, as [centre, axes,
## half sizes]. Its own road is only the top of the deck.
static func _road_box(track: TrackPath, j: int, own: bool) -> Array:
	var p := track.points[j]
	var up := track.ups[j].normalized()
	var right := track.rights[j].normalized()
	var forward := track.forwards[j].normalized()
	var next := track.points[(j + 1) % track.points.size()]
	var long := minf(p.distance_to(next), 2.0) * 0.5 + 0.05
	var low := -SINK if own else -TrackBuilder.DECK
	var wide := track.outer_half(j) + TrackPath.KERB + 0.5
	var centre := p + up * (HEADROOM + low) * 0.5
	return [centre, [right, up, forward], Vector3(wide, (HEADROOM - low) * 0.5, long)]


## Whether two boxes overlap, each a centre, three unit axes and half sizes,
## by looking for an axis that separates them.
static func _overlap(ca: Vector3, a: Array, ha: Vector3, cb: Vector3, b: Array, hb: Vector3) -> bool:
	var tests: Array[Vector3] = []
	tests.append_array([a[0], a[1], a[2], b[0], b[1], b[2]])
	for i in 3:
		for j in 3:
			var c: Vector3 = (a[i] as Vector3).cross(b[j])
			if c.length_squared() > 1e-6:
				tests.append(c.normalized())
	var d := cb - ca
	for axis in tests:
		var ra := absf(axis.dot(a[0])) * ha.x + absf(axis.dot(a[1])) * ha.y + absf(axis.dot(a[2])) * ha.z
		var rb := absf(axis.dot(b[0])) * hb.x + absf(axis.dot(b[1])) * hb.y + absf(axis.dot(b[2])) * hb.z
		if absf(d.dot(axis)) > ra + rb:
			return false
	return true
