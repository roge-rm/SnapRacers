extends Node3D

## Close-ups of the Polar Cup's props on flat snow, and the aurora sky. It
## needs a screen, and saves in the folder after `--` (build/shots if left
## out).
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/polar_shots.tscn -- /srv/downloads/temp/debug/snapracers/cups-2/polar

## Each prop with how far the camera stands back and how high it looks from.
const PROPS := {
	"igloo": [9.0, 3.0], "iceberg": [13.0, 4.0], "icebreaker": [34.0, 9.0], "ice_cave": [26.0, 8.0],
}


func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "res://build/shots"
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var night := Conditions.clear_day()
	night.time = "night"
	for look in ["day", "night"]:
		for child in get_children():
			child.queue_free()
		await get_tree().process_frame
		var lights := SkyAndSun.add_to(self, 120.0, Color.TRANSPARENT, ["#6f9ed4", "#e6f0f8"] if look == "day" else ["#16224a", "#3a4a78"], Color.TRANSPARENT, night if look == "night" else null, look == "night")
		lights.sun.shadow_enabled = true
		var floor_mesh := MeshInstance3D.new()
		var plane := BoxMesh.new()
		plane.size = Vector3(400.0, 0.2, 400.0)
		floor_mesh.mesh = plane
		floor_mesh.position.y = -0.1
		var snow := StandardMaterial3D.new()
		snow.albedo_color = Color("#8d98a6")
		snow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		floor_mesh.material_override = snow
		add_child(floor_mesh)
		var camera := Camera3D.new()
		camera.far = 1000.0
		add_child(camera)
		camera.make_current()
		if look == "night":
			camera.global_position = Vector3(0.0, 2.0, 0.0)
			camera.look_at(Vector3(40.0, 40.0, -60.0))
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/aurora_sky.png" % out)
			camera.global_position = Vector3(0.0, 2.0, 0.0)
			camera.look_at(Vector3(-60.0, 25.0, 40.0))
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/aurora_sky_2.png" % out)
			continue
		var rng := RandomNumberGenerator.new()
		for name in PROPS:
			var holder := Node3D.new()
			add_child(holder)
			var kit := SceneryKit.new()
			rng.seed = 7
			Props.add(kit, name, Vector3.ZERO, rng, 0)
			kit.build(holder)
			var back: float = PROPS[name][0]
			var high: float = PROPS[name][1]
			camera.global_position = Vector3(back * 0.7, high, back * 0.8)
			camera.look_at(Vector3(0.0, high * 0.3, 0.0))
			for i in 6:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/prop_%s.png" % [out, name])
			if name == "ice_cave":
				camera.global_position = Vector3(5.0, 3.0, 24.0)
				camera.look_at(Vector3(0.0, 3.0, 0.0))
				for i in 4:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/prop_ice_cave_end.png" % out)
			holder.queue_free()
	get_tree().quit()
