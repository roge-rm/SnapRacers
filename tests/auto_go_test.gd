extends Node

## Automatic GO: off to start with, saved for each player, and driving the
## kart after GO by itself. The brake slows, stops and reverses it, a tap of
## it while steering slides, and it backs up when it's stuck. It waits before the
## start, while paused, sinking and just after a reset, and stops at the
## finish. The touch controls leave out GO and keep everything else.
##
##   XDG_DATA_HOME=SCRATCH tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/auto_go_test.tscn

var failures := 0
var checks := 0
var host: Node


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func start_race(split := Game.SOLO) -> Race:
	Game.settings.set_value("race", "split", split)
	Game.racing_alone = false
	var before := Game._screen
	Game.start_race(Game.TRACKS + "/peach_pit.json")
	while not Game._screen is Race or Game._screen == before:
		await get_tree().process_frame
	return Game._screen


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	host = Node.new()
	host.process_mode = PROCESS_MODE_PAUSABLE
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "kart", Game.OWN_KART)
	_setting()
	_touch()
	await _on_the_flat()
	await _race()
	await _two()
	Game.set_auto_go(0, false)
	print("%d automatic GO checks passed, %d failed." % [checks - failures, failures])
	get_tree().quit(1 if failures else 0)


func _setting() -> void:
	print("-- Setting")
	check(not Game.auto_go(0) and not Game.auto_go(1), "it's off for both players to start with")
	Game.set_auto_go(1, true)
	check(not Game.auto_go(0) and Game.auto_go(1), "each player has their own")
	var saved := ConfigFile.new()
	saved.load(Game.SETTINGS)
	check(saved.get_value("controls", "auto_go_2", false) == true and not saved.get_value("controls", "auto_go_1", false), "it's saved")
	var was := Game.settings
	Game.settings = saved
	check(Game.auto_go(1) and not Game.auto_go(0), "and loaded")
	Game.settings = was
	Game.set_auto_go(1, false)


func _touch() -> void:
	print("-- Touch controls")
	for shape in [Vector2(1600, 720), Vector2(1280, 720), Vector2(640, 720)]:
		for steering in TouchControls.STEERING:
			for control_size in TouchControls.SIZES:
				var touch := TouchControls.new()
				add_child(touch)
				touch.set_anchors_preset(Control.PRESET_TOP_LEFT)
				touch.size = shape
				touch.steering = steering
				touch.control_size = control_size
				var gas: Array = touch._buttons(true).gas
				touch.auto_go = true
				var now := touch._buttons(true)
				var circles := now.duplicate()
				if steering == "stick":
					circles["stick"] = touch._stick()
				if not (not now.has("gas") and now.has_all(["brake", "gadget0", "gadget1", "look", "reset"]) and touch._overlaps(circles).is_empty()) or (control_size != "large" and now.brake != gas):
					check(false, "the brake takes GO's place with the rest around it, %s %s %s" % [shape, steering, control_size])
				touch.free()
	check(true, "the brake takes GO's place with the rest around it at every size")
	var touch := TouchControls.new()
	add_child(touch)
	touch.set_anchors_preset(Control.PRESET_TOP_LEFT)
	touch.size = Vector2(1280, 720)
	touch.visible = true
	touch.auto_go = true
	touch.gadget_names = ["Turbo", "Shield"]
	var at := touch._buttons()
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = at.brake[0]
	touch._input(press)
	check(touch.brake == 1.0 and touch.throttle == 0.0, "a thumb on it only brakes")
	var drag := InputEventScreenDrag.new()
	drag.position = at.gadget0[0]
	touch._input(drag)
	check(touch.take_gadget_tap(0) and touch.brake == 0.0, "slid onto a gadget it uses it and lets go of the brake")
	touch._input(drag)
	check(not touch.take_gadget_tap(0), "once")
	drag.position = at.look[0]
	touch._input(drag)
	check(touch.look_back and touch.brake == 0.0, "slid onto look back it looks behind")
	drag.position = at.brake[0]
	touch._input(drag)
	check(touch.brake == 1.0 and not touch.look_back, "and back onto the brake it brakes")
	press.pressed = false
	touch._input(press)
	press.pressed = true
	press.position = at.gadget1[0]
	touch._input(press)
	check(touch.take_gadget_tap(1), "and a tap on a gadget still uses it")
	touch.auto_go = false
	check(touch._buttons().has("gas") and not touch.touched(), "turned off, GO's back")
	touch.free()


## A kart on the test ground with its own controls.
func _driver(at: Vector3) -> LocalPlayerInput:
	var input := LocalPlayerInput.new()
	input.use_keyboard = true
	var kart := Kart.new()
	kart.build(KartDesign.load_file("res://tests/data/legacy/starter.json"))
	kart.transform = Transform3D(Basis.IDENTITY, at)
	kart.controls = input.controls
	input.kart = kart
	kart.add_child(input)
	return input


func _on_the_flat() -> void:
	print("-- On the flat")
	Game.show_menu()
	await frames(3)
	var ground := TestTrack.new()
	host.add_child(ground)
	var input := _driver(Vector3(80.0, 0.05, 110.0))
	var kart := input.kart
	ground.add_child(kart)
	await frames(60)
	check(input.controls.throttle == 0.0 and kart.linear_velocity.length() < 0.5, "turned off, it stays put")
	Game.set_auto_go(0, true)
	kart.locked = true
	await frames(30)
	check(input.controls.throttle == 0.0, "it waits while the kart's held for the start")
	kart.locked = false
	await frames(120)
	check(input.controls.throttle == 1.0 and kart.forward_speed > 6.0, "then it drives by itself (%.1f m/s)" % kart.forward_speed)
	kart.linear_velocity = Vector3(0, 0, -18)
	key(KEY_D, true)
	key(KEY_S, true)
	await frames(8)
	check(kart.sliding, "a tap of the brake while steering starts a slide")
	key(KEY_S, false)
	await frames(30)
	check(kart.sliding and not kart.slide_kick, "which holds with the brake let go")
	key(KEY_S, true)
	await frames(30)
	check(not kart.sliding and input.controls.throttle == 0.0, "held longer, the brake wins")
	var slowed := kart.forward_speed
	await frames(150)
	check(kart.forward_speed < slowed and kart.forward_speed < 0.5, "and stops it, still steering (%.1f then %.1f m/s)" % [slowed, kart.forward_speed])
	key(KEY_D, false)
	await frames(60)
	check(kart.forward_speed < -1.0, "then reverses (%.1f m/s)" % kart.forward_speed)
	key(KEY_S, false)
	await frames(90)
	check(kart.forward_speed > 1.0, "and lets go it drives again")
	kart.request_reset()
	await frames(3)
	check(input.controls.throttle == 0.0, "it waits a moment after being put back")
	await frames(40)
	check(input.controls.throttle == 1.0, "then drives")
	kart.sinking_left = 0.5
	await frames(2)
	check(input.controls.throttle == 0.0, "it doesn't drive while sinking")
	kart.sinking_left = 0.0
	input.camera_controls_enabled = false
	await frames(2)
	check(input.controls.throttle == 0.0, "or with this player's menu up online")
	input.camera_controls_enabled = true
	kart.queue_free()

	for steer in [KEY_NONE, KEY_A, KEY_D]:
		input = _driver(Vector3(80.0, 0.05, 110.0))
		kart = input.kart
		ground.add_child(kart)
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(12, 3, 1)
		wall.add_child(shape)
		wall.position = Vector3(80, 1.5, 102)
		ground.add_child(wall)
		await frames(120)
		if steer != KEY_NONE:
			key(steer, true)
		var backed := false
		var out := -1
		for i in 1200:
			await frames(1)
			backed = backed or input._auto_go.backing_up()
			if kart.position.distance_to(Vector3(80, 0, 105)) > 11.0:
				out = i
				break
		if steer == KEY_NONE:
			check(backed, "stuck nose first against a wall, it backs up by itself")
		else:
			check(out >= 0, "and just steering %s it comes away from the wall (%.1f s)" % ["left" if steer == KEY_A else "right", out / 60.0])
			key(steer, false)
		wall.queue_free()
		kart.queue_free()
		await frames(2)
	ground.queue_free()


func _race() -> void:
	print("-- In a race")
	Game.set_auto_go(0, true)
	var race := await start_race()
	var input := race.player.input
	var kart := race.player.kart
	var early := 0.0
	var from := kart.global_position
	while not race.started:
		early = maxf(early, input.controls.throttle)
		await frames(1)
	check(early == 0.0 and Vector2(kart.global_position.x - from.x, kart.global_position.z - from.z).length() < 0.5, "it stays put through the countdown")
	await frames(120)
	check(input.controls.throttle == 1.0 and kart.forward_speed > 4.0, "and goes at GO (%.1f m/s)" % kart.forward_speed)
	check(race.player.hud.touch.auto_go, "with no GO on the touch controls")
	race.open_menu(race.player)
	await frames(2)
	var at := kart.global_position
	await frames(60)
	check(get_tree().paused and kart.global_position == at, "paused, it stays where it is")
	Game.set_auto_go(0, false)
	race.close_menu(race.player)
	await frames(5)
	check(input.controls.throttle == 0.0 and not race.player.hud.touch.auto_go, "turned off from the menu it stops driving")
	Game.set_auto_go(0, true)
	await frames(5)
	race.player.progress.finished = true
	race.player.progress.finish_time = race.time
	race._player_finished(race.player)
	await frames(5)
	check(kart.controls != input.controls and input.controls.throttle == 0.0, "past the finish it lets go")


func _two() -> void:
	print("-- Two players")
	Game.set_auto_go(0, false)
	Game.set_auto_go(1, true)
	var race := await start_race(Game.SIDE_BY_SIDE)
	while not race.started:
		await frames(5)
	await frames(90)
	check(race.humans[0].input.controls.throttle == 0.0 and race.humans[1].input.controls.throttle == 1.0, "only the player who has it on")
	check(not race.humans[0].hud.touch.auto_go and race.humans[1].hud.touch.auto_go, "on their half of the screen too")
	Game.set_auto_go(1, false)
	Game.settings.set_value("race", "split", Game.SOLO)
