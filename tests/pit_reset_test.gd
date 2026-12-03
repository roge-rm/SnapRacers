extends Node

## Drops a kart into the pit under Pumice Plunge's jump split and checks that it
## burns in the lava and is reset onto the road. It runs as a scene because the
## race uses the Game autoload.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/pit_reset_test.tscn

var failures := 0
var resets := 0
var splashes: Array[String] = []


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.show_race(Game.TRACKS + "/pumice_plunge.json")
	var race: Race = null
	while race == null:
		await get_tree().process_frame
		for child in host.get_children():
			if child is Race:
				race = child
	while not race.started:
		await get_tree().physics_frame
	var terrain: Terrain = race.builder.terrain
	check(terrain != null and not terrain.pits.is_empty(), "the course has a pit (%d spots)" % terrain.pits.size())
	var kart: Kart = race.player.kart
	kart.was_reset.connect(func() -> void: resets += 1)
	kart.splashed.connect(func(kind: String) -> void: splashes.append(kind))
	var spot: Array = terrain.pits[terrain.pits.size() / 2]
	var floor_y: float = spot[0].y
	kart.global_position = Vector3(spot[0].x, floor_y + 0.6, spot[0].z)
	kart.linear_velocity = Vector3.ZERO
	race.player.offset = race.track.offset_of(kart.global_position)
	check(terrain.in_pit(kart.global_position.x, kart.global_position.z) and kart.global_position.y - race.track.point_at(race.player.offset).y < -Race.FALLEN, "the kart starts in the pit, %.1f m below the road" % (race.track.point_at(race.player.offset).y - kart.global_position.y))
	var frames := 0
	while resets == 0 and frames < 900:
		await get_tree().physics_frame
		frames += 1
	check(splashes == ["lava"], "it burns in the lava (%s)" % ", ".join(splashes))
	check(resets > 0, "and it is reset (%d frames)" % frames)
	for i in 120:
		await get_tree().physics_frame
	var middle := race.track.point_at(race.player.offset)
	var away := kart.global_position.distance_to(middle)
	check(away < 14.0 and kart.global_position.y > -1.0, "onto the road (%.1f m from the middle of the split, %.1f high)" % [away, kart.global_position.y])
	print("pit reset test: %s" % ("passed" if failures == 0 else "%d failed" % failures))
	get_tree().quit()
