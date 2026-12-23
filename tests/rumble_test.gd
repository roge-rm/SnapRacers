extends Node

## The controller's rumble: what shakes it and how hard, how often it calls the
## engine, that it's only this player's controller, the off switch, and
## stopping on a pause, at the finish, on leaving and when it's unplugged.
##
##   XDG_DATA_HOME=SCRATCH tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/rumble_test.tscn

var failures := 0
var checks := 0
var host: Node
## Each call, as [device, light, strong, seconds], and each stop's device.
var calls := []
var stops := []


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func strongest() -> float:
	return calls.map(func(c): return c[2]).max() if not calls.is_empty() else 0.0


func lightest() -> float:
	return calls.map(func(c): return c[1]).max() if not calls.is_empty() else 0.0


func listen(input: LocalPlayerInput) -> Rumble:
	var rumble: Rumble = input.get_children().filter(func(n): return n is Rumble)[0]
	rumble.start = func(device: int, light: float, strong: float, seconds: float) -> void: calls.append([device, light, strong, seconds])
	rumble.stop = func(device: int) -> void: stops.append(device)
	return rumble


func clear() -> void:
	calls.clear()
	stops.clear()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	host = Node.new()
	host.process_mode = PROCESS_MODE_PAUSABLE
	add_child(host)
	Game.start(host, false)
	await frames(3)
	await _events()
	await _race()
	print("%d rumble checks passed, %d failed." % [checks - failures, failures])
	get_tree().quit(1 if failures else 0)


## Puts the kart back on the open ground, going this fast.
func put_back(kart: Kart, rumble: Rumble, speed: float) -> void:
	kart.global_transform = Transform3D(Basis.IDENTITY, Vector3(80.0, 0.05, 110.0))
	kart.linear_velocity = Vector3(0, 0, -speed)
	kart.angular_velocity = Vector3.ZERO
	rumble._skip = true


func _events() -> void:
	print("-- What shakes it")
	check(Game.rumble(), "it's on to start with")
	var ground := TestTrack.new()
	host.add_child(ground)
	var input := LocalPlayerInput.new()
	var kart := Kart.new()
	kart.build(KartDesign.load_file("res://tests/data/legacy/starter.json"))
	kart.transform = Transform3D(Basis.IDENTITY, Vector3(80.0, 0.05, 110.0))
	kart.controls = input.controls
	input.kart = kart
	ground.add_child(input)
	ground.add_child(kart)
	var rumble := listen(input)
	# With no controller here the input would let go of it, so it's handed one
	# after its own step.
	input.set_physics_process(false)
	input.joypad = 3
	input.pad_in_use = true
	await frames(60)
	clear()
	await frames(60)
	check(calls.is_empty(), "standing still is quiet (%d)" % calls.size())
	var hits := []
	for speed in [3.0, 12.0]:
		clear()
		kart._shove = Vector3(speed, 0.0, 0.0)
		await frames(3)
		hits.append(strongest())
		check(calls.size() == 1 and calls[0][0] == 3 and calls[0][3] <= 0.25, "a %d m/s hit is one short shake of this player's controller (%s)" % [speed, calls])
		await frames(90)
	check(hits[0] > 0.0 and hits[1] > hits[0] and hits[1] <= Rumble.HIT + 0.001, "a harder hit is stronger (%.2f, %.2f)" % hits)
	var lands := []
	for high in [1.0, 4.0]:
		kart.global_position += Vector3.UP * high
		kart.linear_velocity = Vector3.ZERO
		await frames(10)
		clear()
		await frames(80)
		lands.append(strongest())
	check(lands[0] > 0.0 and lands[1] > lands[0] and lands[1] <= Rumble.HIT, "a longer drop lands harder (%.2f, %.2f)" % lands)
	await frames(60)
	clear()
	put_back(kart, rumble, 18.0)
	input.controls.throttle = 1.0
	input.controls.steer = 1.0
	input.controls.brake = 1.0
	await frames(8)
	input.controls.brake = 0.0
	clear()
	await frames(60)
	check(kart.sliding and lightest() > 0.0 and lightest() < 0.3 and strongest() < 0.2, "sliding is faint (%.2f, %.2f)" % [lightest(), strongest()])
	check(calls.size() <= 6 and calls.size() >= 4, "and calls the engine about five times a second (%d)" % calls.size())
	input.controls.steer = 0.0
	await frames(60)
	check(stops.size() == 1, "and stops once it's over (%d)" % stops.size())
	# The whole test ground is treated as off the road for this.
	clear()
	for body in ground.find_children("*", "StaticBody3D", true, false):
		body.set_meta("offroad", true)
	put_back(kart, rumble, 0.0)
	await frames(20)
	clear()
	await frames(100)
	check(kart.off_road > 0.0 and lightest() > 0.0 and lightest() <= 0.3 and strongest() < 0.2, "off the road is faint too (%.2f, %.2f)" % [lightest(), strongest()])

	print("-- When it stops")
	for way in ["the off switch", "another device used", "the player's menu", "the finish", "a new controller", "unplugged"]:
		input.controls.throttle = 1.0
		put_back(kart, rumble, 12.0)
		await frames(30)
		clear()
		var device := input.joypad
		match way:
			"the off switch": Game.set_setting("controls", "rumble", false)
			"another device used": input.pad_in_use = false
			"the player's menu": input.camera_controls_enabled = false
			"the finish": kart.controls = KartControls.new()
			"a new controller": input.joypad = 5
			"unplugged": input.joypad = -1
		await frames(1)
		var at_once := stops == [device]
		if way == "a new controller":
			await frames(30)
			check(at_once and calls.all(func(c): return c[0] == 5), "%s stops the old one at once" % way)
		else:
			kart._shove = Vector3(8, 0, 0)
			await frames(30)
			check(at_once and calls.is_empty(), "%s stops it at once, and it stays quiet (%s, %d)" % [way, stops, calls.size()])
		Game.set_setting("controls", "rumble", true)
		input.pad_in_use = true
		input.camera_controls_enabled = true
		kart.controls = input.controls
		input.joypad = 3
	put_back(kart, rumble, 12.0)
	await frames(30)
	clear()
	get_tree().paused = true
	await frames(1)
	check(stops == [3], "a pause stops it at once")
	get_tree().paused = false
	await frames(30)
	clear()
	kart.request_reset()
	await frames(3)
	check(calls.is_empty(), "being put back on the track isn't a hit (%s)" % [calls])
	put_back(kart, rumble, 12.0)
	await frames(30)
	clear()
	ground.queue_free()
	await frames(2)
	check(stops == [3], "leaving stops it")


## Hits and calls over a stretch of a real race, with the AI on the wheel.
func _race() -> void:
	print("-- In a race")
	Game.settings.set_value("race", "split", Game.SIDE_BY_SIDE)
	Game.start_race(Game.TRACKS + "/peach_pit.json")
	while not Game._screen is Race:
		await get_tree().process_frame
	var race: Race = Game._screen
	for i in 2:
		var input := race.humans[i].input
		listen(input)
		input.set_physics_process(false)
		input.joypad = i
		input.pad_in_use = true
	while not race.started:
		await frames(1)
	check(calls.is_empty(), "nothing before the start (%d)" % calls.size())
	var driver := AIDriver.new()
	driver.kart = race.humans[0].kart
	driver.track = race.track
	race.add_child(driver)
	race.humans[0].ai = driver
	driver.controls = race.humans[0].input.controls
	await frames(60 * 40)
	var mine := calls.filter(func(c): return c[0] == 0)
	var other := calls.filter(func(c): return c[0] == 1)
	print("        %d calls in 40 s for the driver, %d for the parked one, strongest %.2f, over 0.2 %d times" % [mine.size(), other.size(), strongest(), mine.filter(func(c): return c[2] > 0.2).size()])
	check(not mine.is_empty() and mine.size() <= 40 * 7, "a lap calls the engine at most a few times a second")
	check(calls.all(func(c): return c[1] <= 0.5 and c[2] <= Rumble.HIT + 0.001 and c[3] <= Rumble.STEADY_LASTS), "never too strong or long")
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.show_menu()
	await frames(3)
