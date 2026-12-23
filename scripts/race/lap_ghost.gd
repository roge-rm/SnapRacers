class_name LapGhost
extends RefCounted

## One lap as it was driven, with the kart and driver that drove it, and the
## file it's kept in. There's one for each course and layout, keyed like the
## best times (see Records). A file that's damaged, too big or from another
## version of the format is ignored, and one for a course that's been changed
## since is deleted.

const MAGIC := "SRGL"
const VERSION := 1
## How many are kept. The oldest go first.
const KEEP := 200
## The biggest file it reads or writes, and the most it can unpack to.
const MOST_BYTES := 256 * 1024
const MOST_UNPACKED := 1024 * 1024
## The longest lap kept, in seconds.
const LONGEST := 600.0
## Further than this between two samples is a reset, so it isn't smoothed.
const LEAP := 8.0
const QUAT_SCALE := 32767.0

static var folder := "user://ghosts"

## The lap's time in seconds.
var time := 0.0
## Seconds between samples, and when the first one is in lap time. That's 0
## or just before the lap starts.
var step := 1.0 / 15.0
var first := 0.0
var points := PackedVector3Array()
## Each sample's rotation, as a quaternion.
var turns := PackedVector4Array()
var kart := {}
var driver := {}


## Where the kart is this many seconds into the lap. Past the end it carries
## on straight.
func pose(at: float) -> Transform3D:
	var along := (at - first) / step
	var last := points.size() - 1
	if along >= last:
		var on := points[last] - points[last - 1]
		if on.length() > LEAP:
			on = Vector3.ZERO
		return Transform3D(Basis(_turn(last)), points[last] + on * (along - last))
	along = maxf(along, 0.0)
	var i := int(along)
	var f := along - i
	var a := points[i]
	var b := points[i + 1]
	if a.distance_to(b) > LEAP:
		return Transform3D(Basis(_turn(i)), a)
	var before := points[maxi(i - 1, 0)]
	var after := points[mini(i + 2, last)]
	if before.distance_to(a) > LEAP:
		before = a
	if after.distance_to(b) > LEAP:
		after = b
	return Transform3D(Basis(_turn(i).slerp(_turn(i + 1), f)), a.cubic_interpolate(b, before, after, f))


func _turn(i: int) -> Quaternion:
	var q := turns[i]
	return Quaternion(q.x, q.y, q.z, q.w).normalized()


static func path_of(track_id: String, layout := "") -> String:
	return "%s/%s.lap" % [folder, Records._time_key(track_id, layout).md5_text()]


## What a lap depends on: where the road goes and what's on it. The name,
## scenery and colours can change without losing the ghost.
static func course_mark(track: TrackPath) -> String:
	var spots := PackedInt32Array()
	for p in track.points:
		for v in [p.x, p.y, p.z]:
			spots.append(roundi(v * 10.0))
	var road := [track.width, track.to_dict().pieces, track.paint.to_dict(), spots]
	return var_to_bytes(road).hex_encode().md5_text()


## Saves it for this course and layout. It's written beside the old one and
## then swapped in, so a crash halfway leaves the old one.
func save(track_id: String, layout: String, mark: String) -> bool:
	if not _sound():
		return false
	var packed := PackedByteArray()
	packed.resize(turns.size() * 8)
	for i in turns.size():
		for n in 4:
			packed.encode_s16(i * 8 + n * 2, roundi(clampf(turns[i][n], -1.0, 1.0) * QUAT_SCALE))
	var body := var_to_bytes({
		"key": Records._time_key(track_id, layout), "course": mark, "time": time, "step": step, "first": first,
		"points": points, "turns": packed, "kart": kart, "driver": driver,
	})
	var small := body.compress(FileAccess.COMPRESSION_ZSTD)
	if body.size() > MOST_UNPACKED or small.size() + 64 > MOST_BYTES:
		return false
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var path := path_of(track_id, layout)
	var temp := path + ".new"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(MAGIC.to_ascii_buffer())
	file.store_32(VERSION)
	file.store_32(body.size())
	file.store_buffer(small.hex_encode().md5_buffer())
	file.store_buffer(small)
	var written := file.get_error() == OK
	file.close()
	if not written or DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	_tidy(path)
	return true


## The ghost for this course and layout, or null.
static func load_for(track_id: String, layout: String, mark: String) -> LapGhost:
	var path := path_of(track_id, layout)
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 32 or file.get_length() > MOST_BYTES:
		return null
	if file.get_buffer(4) != MAGIC.to_ascii_buffer() or file.get_32() != VERSION:
		return null
	var size := file.get_32()
	var sum := file.get_buffer(16)
	var small := file.get_buffer(file.get_length() - file.get_position())
	file.close()
	if size < 8 or size > MOST_UNPACKED or small.hex_encode().md5_buffer() != sum:
		return null
	var body := small.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if body.size() != size:
		return null
	var data: Variant = bytes_to_var(body)
	if not data is Dictionary or str(data.get("key", "")) != Records._time_key(track_id, layout):
		return null
	if str(data.get("course", "")) != mark:
		DirAccess.remove_absolute(path)
		return null
	if not (data.get("points") is PackedVector3Array and data.get("turns") is PackedByteArray and data.get("kart") is Dictionary and data.get("driver") is Dictionary):
		return null
	var out := LapGhost.new()
	out.time = float(data.get("time", 0.0))
	out.step = float(data.get("step", 0.0))
	out.first = float(data.get("first", 0.0))
	out.points = data.points
	out.kart = data.kart
	out.driver = data.driver
	var packed: PackedByteArray = data.turns
	if packed.size() != out.points.size() * 8:
		return null
	for i in out.points.size():
		var q := Vector4()
		for n in 4:
			q[n] = packed.decode_s16(i * 8 + n * 2) / QUAT_SCALE
		out.turns.append(q)
	return out if out._sound() else null


## Whether the samples cover the lap and are all real numbers.
func _sound() -> bool:
	if not (is_finite(time) and is_finite(step) and is_finite(first)) or time <= 0.0 or time > LONGEST or step < 0.01 or step > 1.0:
		return false
	if points.size() < 2 or turns.size() != points.size() or first > 0.001 or first < -step * 2.0:
		return false
	if first + (points.size() - 1) * step < time - 0.001:
		return false
	for i in points.size():
		if not points[i].is_finite() or not turns[i].is_finite() or turns[i].length_squared() < 0.5:
			return false
	return not KartDesign.from_dict(kart).parts.is_empty()


## Deletes the oldest past KEEP, but never the one just saved.
static func _tidy(just_saved: String) -> void:
	var found := []
	for name in DirAccess.get_files_at(folder):
		var path := "%s/%s" % [folder, name]
		if name.ends_with(".lap") and path != just_saved:
			found.append([FileAccess.get_modified_time(path), path])
	found.sort()
	for i in maxi(found.size() - (KEEP - 1), 0):
		DirAccess.remove_absolute(found[i][1])
