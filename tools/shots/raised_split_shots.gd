extends Node

## Pictures of a split up off the ground, from a kart's height and from
## above, with a tree on its island, and of a split on the ground with trees
## and a bush in its island. It needs a screen.
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/raised_split_shots.tscn
## They're saved in /srv/downloads/temp/debug/snapracers/splits.

const OUT := "/srv/downloads/temp/debug/snapracers/splits"
const COURSE := "res://tests/data/raised_split_course.json"

var _camera: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_camera = Camera3D.new()
	_camera.far = 1500.0
	add_child(_camera)
	_camera.current = true
	await _course(true, ["broadleaf"])
	await _course(false, ["broadleaf", "pine", "bush"])
	get_tree().quit()


func _course(raised: bool, props: Array) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COURSE))
	if not raised:
		data.pieces[1] = {"type": "straight", "length": 3}
		data.pieces[6] = {"type": "straight", "length": 3}
	var key := "raised" if raised else "ground"
	var plain := TrackPath.from_dict(data)
	var from := 0
	while not plain.split_sample(from):
		from += 1
	var start := plain.distances[from]
	var run := plain.pieces[plain.piece_of[from]].path_length()
	var middle := start + run * 0.5
	# The props down the middle of the island, a few metres apart.
	var marks := []
	for i in props.size():
		var at := plain.point_at(middle + (i - (props.size() - 1) * 0.5) * 9.0)
		marks.append({"prop": props[i], "at": [snappedf(at.x, 0.5), snappedf(at.z, 0.5)], "facing": 0})
	data.landmarks = marks
	var track := TrackPath.from_dict(data)
	var builder := TrackBuilder.new(track, Conditions.resolve(track.theme, "clear", "day", 7))
	add_child(builder)
	# A kart on each branch, for scale.
	var design := KartDesign.load_file("res://data/karts/stock/kart_kid.json")
	var karts: Array[Kart] = []
	for side in 2:
		var kart := Kart.new()
		kart.build(design)
		var at := start + run * 0.3
		var spot := track.place_at(at, 0.3)
		spot.origin += spot.basis.x * track.branch_centre_at(at, side)
		kart.transform = spot
		kart.locked = true
		add_child(kart)
		karts.append(kart)
	for i in 20:
		await get_tree().process_frame
	_camera.fov = 70.0
	_look(track, start - 14.0, 0.0, start + 30.0, 0.0, 1.6)
	await _shot(key, "coming")
	var lane := func(d: float) -> float: return track.branch_centre_at(d, 0)
	_look(track, start + run * 0.3, lane.call(start + run * 0.3), start + run * 0.65, lane.call(start + run * 0.65), 1.4)
	await _shot(key, "branch")
	# From above and to one side, to see the walls and what holds it up.
	_look(track, middle - 30.0, -45.0, middle, 0.0, 30.0)
	await _shot(key, "above")
	_look(track, middle - 20.0, -50.0, middle, 0.0, 4.0 if raised else 2.0)
	await _shot(key, "side")
	for kart in karts:
		kart.queue_free()
	builder.queue_free()
	await get_tree().process_frame


func _look(track: TrackPath, from: float, from_across: float, to: float, to_across: float, height: float) -> void:
	var eye := track.point_at(from) + track.right_at(from) * from_across + Vector3.UP * height
	var at := track.point_at(to) + track.right_at(to) * to_across + Vector3.UP * 0.5
	_camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP)


func _shot(key: String, what: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [OUT, key, what])
	print("saved ", key, " ", what)
