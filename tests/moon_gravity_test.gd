extends Node

## Checks low gravity on the Moon: a kart and what it throws fall slower off
## the ground on a moon course, the AI aims its cannon for it, and on any
## other course it's all whole gravity. It runs as a scene because the race
## uses the Game autoload.
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/moon_gravity_test.tscn

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "split", Game.SOLO)
	print("-- On the Moon")
	var moon := Scenery.gravity_of("moon_leap")
	check(moon > 0.2 and moon < 0.8, "the moon themes have low gravity (%.2f)" % moon)
	await _drop_on("lunar_leap", moon)
	print("-- On a normal course")
	check(Scenery.gravity_of("orchard") == 1.0 and Scenery.gravity_of("volcano_night") == 1.0, "other themes have whole gravity")
	await _drop_on("peach_pit", 1.0)
	print("moon gravity test: %s" % ("passed" if failures == 0 else "%d failed" % failures))
	get_tree().quit(1 if failures > 0 else 0)


## Starts a race on the course, lifts the player's kart into the air, lets it
## fall for half a second and checks how fast it's going down, then fires a
## cannonball and drops a pile of bricks from it.
func _drop_on(course: String, expected: float) -> void:
	var before: Array = host_children()
	Game.show_race(Game.TRACKS + "/%s.json" % course)
	var race: Race = null
	while race == null:
		await get_tree().process_frame
		for child in host_children():
			if child is Race and not child in before and not child.is_queued_for_deletion():
				race = child
	while not race.started:
		await get_tree().physics_frame
	var kart: Kart = race.player.kart
	check(is_equal_approx(kart.air_gravity, expected), "%s: the kart's air gravity is %.2f" % [course, kart.air_gravity])
	var start := kart.global_transform
	kart.global_position = start.origin + Vector3.UP * 20.0
	kart.linear_velocity = Vector3.ZERO
	kart.angular_velocity = Vector3.ZERO
	await get_tree().physics_frame
	var from := kart.linear_velocity.y
	for i in 30:
		await get_tree().physics_frame
	var fall := (from - kart.linear_velocity.y) / (30.0 / Engine.physics_ticks_per_second) / KartStats.gravity()
	check(absf(fall - expected) < 0.06, "%s: in the air it falls at %.2f g" % [course, fall])
	var shot := BrickShot.fire(kart)
	check(is_equal_approx(shot.gravity_scale, BrickShot.DROP * expected), "%s: a cannonball falls at %.3f of gravity" % [course, shot.gravity_scale])
	shot.free()
	var bricks := BrickPile.drop_behind(kart)
	check(bricks.all(func(b: BrickPile) -> bool: return is_equal_approx(b.gravity_scale, expected)), "%s: dropped bricks fall at %.2f" % [course, bricks[0].gravity_scale])
	for b in bricks:
		b.free()
	var wall := BrickWall.drop_behind(kart)
	check(is_equal_approx(wall.gravity, expected), "%s: a brick wall falls at %.2f" % [course, wall.gravity])
	wall.free()
	var trap := BrickTrap.drop_behind(kart)
	check(is_equal_approx(trap.gravity, expected), "%s: marbles fall at %.2f" % [course, trap.gravity])
	trap.free()
	kart.global_transform = start


func host_children() -> Array:
	return get_child(0).get_children()
