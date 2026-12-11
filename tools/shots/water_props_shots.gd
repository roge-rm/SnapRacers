extends Node

## Pictures of boats on the water and an island in a lake, on the test
## course as tests/water_props_test.gd makes it, and with "devils_dust" the
## mud painted along that course's river. It needs a screen and its own
## XDG_DATA_HOME:
##   XDG_DATA_HOME=/tmp/x DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/water_props_shots.tscn
## They're saved in /srv/downloads/temp/debug/snapracers/water-props/.

const FOLDER := "/srv/downloads/temp/debug/snapracers/water-props"
const COURSE := "user://water_props_shots.json"
const ISLAND := Vector2(144.0, -280.0)

var race: Race


func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var args := OS.get_cmdline_user_args()
	var what: String = args[0] if not args.is_empty() else "lake"
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	var path := COURSE
	var data: Dictionary
	if what == "lake":
		data = preload("res://tests/water_props_test.gd").course_data()
		var waters := TrackPath.from_dict(data).waters
		var on_river := Vector2(60.0, -155.0)
		data.landmarks = [
			{"prop": "palm", "at": [ISLAND.x - 2.0, ISLAND.y + 1.0], "facing": 0, "angle": 0},
			{"prop": "beach_hut", "at": [ISLAND.x + 3.0, ISLAND.y - 2.0], "facing": 2, "angle": 180},
			{"prop": "pedalo", "at": [ISLAND.x - 18.0, ISLAND.y + 4.0], "facing": 1, "angle": 75},
			{"prop": "duck_family", "at": [ISLAND.x - 14.0, ISLAND.y - 10.0], "facing": 1, "angle": 60},
			{"prop": "buoy", "at": [ISLAND.x + 18.0, ISLAND.y + 6.0], "facing": 0, "angle": 0},
			{"prop": "jet_skis", "at": [ISLAND.x + 12.0, ISLAND.y + 16.0], "facing": 3, "angle": 255},
			{"prop": "windsurf", "at": [ISLAND.x - 4.0, ISLAND.y + 20.0], "facing": 0, "angle": 0},
			{"prop": "boats", "at": [on_river.x, on_river.y], "facing": 1, "angle": 90},
			{"prop": "ferry", "at": [140.0, -163.0], "facing": 1, "angle": 95},
		]
		var file := FileAccess.open(COURSE, FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
	else:
		path = Tracks.path_of(what)
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.settings.set_value("race", "weather", "clear")
	Game.settings.set_value("race", "time", "day")
	Game.racing_alone = true
	Game.show_race(path)
	while race == null:
		await get_tree().process_frame
		for child in host.get_children():
			if child is Race:
				race = child
	while not race.started:
		await get_tree().physics_frame
	race.hud.visible = false
	for mark: Dictionary in race.track.landmarks:
		print("%s afloat at %s" % [mark.prop, Props.afloat_height(mark, race.track.waters)])
	var at := func(x: float, z: float, up: float) -> Vector3:
		return Vector3(x, race.builder.ground_at(x, z) + up, z)
	var level: float = race.track.waters.levels[0] if not race.track.waters.levels.is_empty() else 0.0
	var views := []
	if what == "lake":
		var on := func(x: float, z: float, up: float) -> Vector3:
			return Vector3(x, level + up, z)
		views = [
			["island", on.call(ISLAND.x - 34.0, ISLAND.y + 30.0, 14.0), on.call(ISLAND.x, ISLAND.y, 0.0)],
			["island_low", on.call(ISLAND.x + 22.0, ISLAND.y - 20.0, 3.0), on.call(ISLAND.x, ISLAND.y, 0.5)],
			["pedalo_ducks", on.call(ISLAND.x - 26.0, ISLAND.y - 2.0, 3.0), on.call(ISLAND.x - 16.0, ISLAND.y - 4.0, 0.5)],
			["jet_skis_buoy", on.call(ISLAND.x + 24.0, ISLAND.y + 26.0, 4.0), on.call(ISLAND.x + 14.0, ISLAND.y + 10.0, 0.5)],
			["lake_above", on.call(ISLAND.x, ISLAND.y + 50.0, 60.0), on.call(ISLAND.x, ISLAND.y, 0.0)],
			["river_boats", at.call(40.0, -135.0, 8.0), at.call(60.0, -157.0, 0.0)],
			["river_ferry", at.call(110.0, -135.0, 12.0), at.call(140.0, -163.0, 0.0)],
		]
	else:
		views = [["%s_mud_river" % what, at.call(420.0, -60.0, 30.0), at.call(445.0, -110.0, 0.0)],
			["%s_mud_river_low" % what, at.call(480.0, -125.0, 8.0), at.call(440.0, -110.0, 0.0)]]
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 3000.0
	race.add_child(cam)
	cam.current = true
	for view: Array in views:
		cam.look_at_from_position(view[1], view[2], Vector3.UP)
		cam.near = 0.05
		for i in 45:
			await get_tree().process_frame
		await _save(view[0])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(COURSE))
	get_tree().quit()


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [FOLDER, name])
	print("saved ", name)
