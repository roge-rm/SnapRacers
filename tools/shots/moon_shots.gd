extends Node3D

## Close-ups of the Moon Cup's props on grey dust under the black sky. It needs a
## screen, and saves in the folder after `--` (build/shots if left out).
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/moon_shots.tscn -- /srv/downloads/temp/debug/snapracers/cups-2/moon

## Each prop with how far the camera stands back and how high it looks from.
const PROPS := {
	"glass_dome": [24.0, 9.0], "lander": [20.0, 7.0], "launch_gantry": [60.0, 20.0], "rocket": [60.0, 20.0],
	"moon_rover": [9.0, 3.0], "crater": [12.0, 4.0], "radar": [18.0, 6.0],
}


func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "res://build/shots"
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var day := Conditions.clear_day()
	day.time = "day"
	var lights := SkyAndSun.add_to(self, 120.0, Color.TRANSPARENT, ["#020309", "#0c0f1a", "#4a4842"], Color.TRANSPARENT, day, false, true)
	lights.sun.shadow_enabled = true
	var floor_mesh := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(400.0, 0.2, 400.0)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -0.1
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color("#8d8c88")
	grass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor_mesh.material_override = grass
	add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.far = 1000.0
	add_child(camera)
	camera.make_current()
	var rng := RandomNumberGenerator.new()
	for name in PROPS:
		var holder := Node3D.new()
		add_child(holder)
		var kit := SceneryKit.new()
		rng.seed = 7
		Props.add(kit, name, Vector3.ZERO, rng, 0)
		if name == "launch_gantry":
			Props.add(kit, "rocket", Vector3(-11.0, 0.0, 0.0), rng, 0)
		kit.build(holder)
		var back: float = PROPS[name][0]
		var high: float = PROPS[name][1]
		camera.global_position = Vector3(back * 0.6, high, back * 0.8)
		camera.look_at(Vector3(0.0, high * 0.4, 0.0))
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/prop_%s.png" % [out, name])
		holder.queue_free()
	get_tree().quit()
