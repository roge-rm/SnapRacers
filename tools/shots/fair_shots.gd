extends Node3D

## Close-ups of the Fairground Cup's props on flat ground at dusk. It needs a
## screen, and saves in the folder after `--` (build/shots if left out).
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/fair_shots.tscn -- /srv/downloads/temp/debug/snapracers/cups-2/fairground

## Each prop with how far the camera stands back and how high it looks from.
const PROPS := {
	"waltzer": [20.0, 6.0], "teacups": [22.0, 7.0], "helter_skelter": [34.0, 12.0], "big_top": [26.0, 8.0],
	"dodgems": [20.0, 5.0], "hoopla": [6.5, 2.0], "coconut_shy": [6.5, 2.0], "candyfloss_stall": [6.5, 2.2],
	"coaster_station": [24.0, 7.0], "bulb_arch": [22.0, 5.0], "fair_lamp": [10.0, 5.0],
}


func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "res://build/shots"
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var dusk := Conditions.clear_day()
	dusk.time = "dusk"
	var lights := SkyAndSun.add_to(self, 120.0, Color.TRANSPARENT, ["#3f78cc", "#f6dfc4"], Color.TRANSPARENT, dusk)
	lights.sun.shadow_enabled = true
	var floor_mesh := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(400.0, 0.2, 400.0)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -0.1
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color("#3d5c2c")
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
		if name == "fair_lamp":
			Props.fair_lamp(kit, Vector3.ZERO, 0)
		else:
			Props.add(kit, name, Vector3.ZERO, rng, 0)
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
