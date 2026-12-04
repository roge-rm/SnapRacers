extends Node

## Pictures of the race as the player sees it, with the AI driving, in the
## weather and at the time of day asked for. It needs a screen, and saves in
## build/shots.
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/shots/race_shots.tscn -- peach_pit rain night [name] [seconds ...]
## SHOT_SIZE=1920x886 takes them at that size instead of 1280 x 720. The
## window can't be bigger than the screen, so pick a size that fits it.

const OUT := "res://build/shots"
## When to take them, in seconds of race time.
const AT := [8.0, 20.0, 35.0]

var host: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var course: String = args[0] if args.size() > 0 else "peach_pit"
	var weather: String = args[1] if args.size() > 1 else "rain"
	var time: String = args[2] if args.size() > 2 else "night"
	var name: String = args[3] if args.size() > 3 else "%s_%s_%s" % [course.get_file().get_basename(), weather, time]
	# The window ignores a new size until it has been shown.
	get_window().mode = Window.MODE_WINDOWED
	for i in 5:
		await get_tree().process_frame
	get_window().size = _size()
	for i in 5:
		await get_tree().process_frame
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 1)
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	# GRAPHICS=ultra takes them at that graphics level.
	if OS.has_environment("GRAPHICS"):
		Game.set_graphics(OS.get_environment("GRAPHICS"))
	# KART=redline DRIVER=hattie picks a stock kart and roster driver for the player.
	if OS.has_environment("KART"):
		Game.settings.set_value("race", "kart", OS.get_environment("KART"))
	if OS.has_environment("DRIVER"):
		Game.character = Game.roster_driver(OS.get_environment("DRIVER")).duplicate_design()
	# SPLIT=side races two players side by side, player 2 in KART2 if set.
	var split := OS.get_environment("SPLIT") if OS.has_environment("SPLIT") else Game.SOLO
	Game.settings.set_value("race", "split", split)
	if OS.has_environment("KART2"):
		Game.settings.set_value("race", "player_two", OS.get_environment("KART2"))
	# STEERING=stick shows the steering stick instead of the left and right
	# buttons, and STEERING2 does the same for player 2.
	var steering := OS.get_environment("STEERING") if OS.has_environment("STEERING") else "buttons"
	Game.settings.set_value("controls", "player_1", steering)
	Game.settings.set_value("controls", "player_2", OS.get_environment("STEERING2") if OS.has_environment("STEERING2") else steering)
	# CAMERA=tv takes them from that camera view (see RaceCamera.VIEWS).
	if OS.has_environment("CAMERA"):
		Game.settings.set_value("camera", "player_1", OS.get_environment("CAMERA"))
	# DIFFICULTY=easy lets the player's AI catch the pack.
	if OS.has_environment("DIFFICULTY"):
		Game.settings.set_value("race", "difficulty", OS.get_environment("DIFFICULTY"))
	Game.settings.set_value("race", "weather", weather)
	Game.settings.set_value("race", "time", time)
	Game.racing_alone = split == Game.SOLO
	# A path to a course file works too.
	Game.show_race(course if course.contains("/") else Game.TRACKS + "/" + course + ".json")
	var race: Race = null
	while race == null:
		await get_tree().process_frame
		for child in host.get_children():
			if child is Race:
				race = child
	for human in race.humans:
		var driver := AIDriver.new()
		driver.kart = human.kart
		driver.track = race.track
		race.add_child(driver)
		human.ai = driver
		human.kart.controls = driver.controls
		# On a computer the touch controls wait for a touch, so show them like on a phone.
		if human.hud != null and human.hud.touch != null:
			human.hud.touch.visible = true
	# BUILD_UP=1 shows the rain or snow as it is by the end of the race.
	if OS.has_environment("BUILD_UP"):
		race.build_up = float(OS.get_environment("BUILD_UP"))
	DirAccess.make_dir_recursive_absolute(OUT)
	var moments: Array = AT if args.size() <= 4 else Array(args.slice(4)).map(func(value): return float(value))
	# AIR=0.5 takes one every time the player's wheels have all been off the
	# ground that many seconds, up to the last moment's race time, instead.
	if OS.has_environment("AIR"):
		await _jumps(race, float(OS.get_environment("AIR")), moments.back(), name)
		get_tree().quit()
		return
	for i in moments.size():
		while race.time < moments[i]:
			await get_tree().process_frame
		await _save(name, i + 1)
	print("saved race_%s" % name)
	get_tree().quit()


func _jumps(race: Race, air: float, until: float, name: String) -> void:
	var kart := race.player.kart
	var off := 0.0
	var taken := 0
	var last := -10.0
	while race.time < until:
		await get_tree().process_frame
		if kart.wheels.any(func(w) -> bool: return w.grounded):
			off = 0.0
			continue
		off += get_process_delta_time()
		if off >= air and race.time - last > 1.5:
			last = race.time
			taken += 1
			await _save(name, taken)
	print("saved %d race_%s" % [taken, name])


func _save(name: String, i: int) -> void:
	# Also works with --disable-render-loop for fast software-rendered shots.
	RenderingServer.force_draw.call_deferred()
	await RenderingServer.frame_post_draw
	# On a big screen the window can come out bigger than asked; the UI
	# scales with it, so a smaller copy looks the same as 1280 x 720. A
	# window clamped to the screen comes out a different shape, so stop
	# rather than stretch it.
	var picture := get_viewport().get_texture().get_image()
	if picture.get_size() != _size():
		if picture.get_width() * _size().y != picture.get_height() * _size().x:
			push_error("The window came out %s, not %s" % [picture.get_size(), _size()])
			get_tree().quit(1)
			return
		picture.resize(_size().x, _size().y, Image.INTERPOLATE_LANCZOS)
	picture.save_png("%s/race_%s_%d.png" % [OUT, name, i])


func _size() -> Vector2i:
	if OS.has_environment("SHOT_SIZE"):
		var n := OS.get_environment("SHOT_SIZE").split("x")
		return Vector2i(int(n[0]), int(n[1]))
	return Vector2i(1280, 720)
