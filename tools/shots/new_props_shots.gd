extends Node3D

## Close-ups of the editor's newer props on flat ground, one picture each. It
## needs a screen, and saves in the folder after `--` (build/shots if left
## out). Name props after the folder to take only those.
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/new_props_shots.tscn -- /srv/downloads/temp/debug/snapracers/new-props

const PROPS := [
	"sheep", "well", "duck_pond", "beehives",
	"penguin_colony", "snowman_family", "ski_hut", "sled_dogs", "seals", "ice_fishing_hut", "polar_bear",
	"cactus_garden", "camels", "oasis", "rusty_car", "tumbleweed",
	"tree_house", "monkeys", "temple_stairs", "totem",
	"bus_stop", "fountain", "taxi_rank", "food_truck",
	"palm_hut", "surfboards", "deck_chairs", "ice_cream_van", "crabs", "pier_end",
	"satellite_dish", "astronauts", "rock_ring", "kites", "moon_flag",
	"swing_ride", "hot_dog_stand", "balloon_seller",
	"scoreboard", "podium", "start_lights", "camera_tower",
]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "res://build/shots"
	var only: Array = Array(args.slice(1)) if args.size() > 1 else PROPS
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(800, 600))
	var lights := SkyAndSun.add_to(self, 120.0, Color.TRANSPARENT, ["#6f9ed4", "#e6f0f8"], Color.TRANSPARENT, null, false)
	lights.sun.shadow_enabled = true
	var floor_mesh := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(400.0, 0.2, 400.0)
	floor_mesh.mesh = plane
	floor_mesh.position.y = -0.1
	var ground := StandardMaterial3D.new()
	ground.albedo_color = Color("#7f9a6a")
	ground.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor_mesh.material_override = ground
	add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.far = 1000.0
	camera.fov = 50.0
	add_child(camera)
	camera.make_current()
	var rng := RandomNumberGenerator.new()
	for entry: String in only:
		# "camels:side" looks from the side instead.
		var name := entry.get_slice(":", 0)
		var look := Vector3(1.0, 0.25, 0.05) if entry.ends_with(":side") else Vector3(0.55, 0.45, 0.85)
		var holder := Node3D.new()
		add_child(holder)
		var kit := SceneryKit.new()
		rng.seed = 7
		Props.add(kit, name, Vector3.ZERO, rng, 0)
		kit.build(holder)
		var box := kit.bounds(true)
		var reach := maxf(box.size.length() * 0.5, float(Props.ROOM.get(name, 3.0)) * 1.3)
		var middle := box.get_center()
		camera.global_position = middle + look.normalized() * reach * 1.7
		camera.look_at(middle)
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, entry.replace(":", "_")])
		print("saved ", name, " shapes ", kit.boxes.size() + kit.cylinders.size() + kit.cones.size() + kit.balls.size(), " balls ", kit.balls.size(), " movers ", kit.movers.size())
		holder.queue_free()
	get_tree().quit()
