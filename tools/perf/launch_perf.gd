extends Node

## Use a fresh XDG_DATA_HOME since Game.start saves settings. Run with a display.
## Godot --path . res://tools/perf/launch_perf.tscn -- peach_pit rain day 180
## The fourth argument caps racing time in seconds. Add a seed and then
## menu to stop at the menu, e.g. peach_pit rain day 180 12345 menu.
## Use effects in place of menu for two shockwaves at 6 and 10 seconds
## and two single-frame ghost draws at 14 and 18 seconds. Allow 20 seconds.
## All arguments are optional.

const EFFECTS := ["shockwave", "shockwave", "ghost", "ghost"]

var course := "peach_pit"
var limit := 180.0
var run_seed := ""
var menu_only := false
var effects := false
var next_effect := 0
var effect_start := 0
var effect_frame := 0
var spikes := 0
var startup_spikes := 0
var physics_at := 0
var physics_steps := 0
var pre_draw := 0
var post_draw := 0
var splash_drawn := false
var menu_drawn := false
var peak_ms := 0.0
var peak_detail := ""
var last_gadget := ""
var gadget_at := -10.0
var start := 0
var last := 0
var menu_at := 0
var racing_at := 0
var opening_frames := 0
var loading := false
var race: Race
var segment := ""
var frames: Array[float] = []
var memory_at := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		course = args[0]
	var weather := args[1] if args.size() > 1 else "rain"
	var daylight := args[2] if args.size() > 2 else "day"
	if args.size() > 3:
		limit = args[3].to_float()
	if args.size() > 4 and args[4].is_valid_int():
		run_seed = args[4]
		seed(run_seed.to_int())
		print("LAUNCH seed=", run_seed)
	menu_only = args.size() > 5 and args[5] == "menu"
	effects = args.size() > 5 and args[5] == "effects"
	print("LAUNCH %s %s %s high cap=%.1fs" % [course, weather, daylight, limit])
	Game.settings.set_value("app", "welcomed", true)
	Game.settings.set_value("display", "graphics", "high")
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.settings.set_value("race", "weather", weather)
	Game.settings.set_value("race", "time", daylight)
	Game.racing_alone = true
	start = Time.get_ticks_usec()
	print("LAUNCH setup %.2f ms since engine start" % (start / 1000.0))
	_memory(start, "start")
	get_tree().physics_frame.connect(_physics)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_after_draw)
	# Sample before the splash and race resume their process_frame awaits.
	get_tree().process_frame.connect(_frame)
	last = start
	Game.start(self)


func _physics() -> void:
	if physics_steps == 0:
		physics_at = Time.get_ticks_usec()
	physics_steps += 1


func _before_draw() -> void:
	pre_draw = Time.get_ticks_usec()


func _after_draw() -> void:
	post_draw = Time.get_ticks_usec()
	if menu_drawn:
		return
	var screen := Game._screen as Control
	if screen == null or not screen.is_visible_in_tree() or screen.modulate.a <= 0.0:
		return
	if screen is SplashScreen and not splash_drawn:
		splash_drawn = true
	elif screen is MainMenu:
		menu_drawn = true
	else:
		return
	print("LAUNCH first %s draw %.2f ms engine=%.2f ms" % [
		"menu" if menu_drawn else "splash", (post_draw - start) / 1000.0, post_draw / 1000.0])


# Wall time between process frames. Draw includes any waits inside the renderer.
func _detail(now: int) -> String:
	var physics := now - physics_at if physics_steps else 0
	var process := pre_draw - last if pre_draw else 0
	var draw := post_draw - pre_draw if post_draw and pre_draw else 0
	var other := now - last - physics - process - draw
	return "process=%.2f draw=%.2f other=%.2f physics=%.2f steps=%d end=%.2fms" % [
		process / 1000.0, draw / 1000.0, other / 1000.0, physics / 1000.0,
		physics_steps, (now - start) / 1000.0]


func _frame() -> void:
	var now := Time.get_ticks_usec()
	var phase := "loading"
	if Game._screen is SplashScreen:
		var splash := Game._screen as SplashScreen
		phase = "splash " + splash._status.text
		if splash._started and splash._scene == null:
			phase = "splash wait"
	elif Game._screen is MainMenu and not loading:
		phase = "menu"
		if menu_at == 0:
			menu_at = now
	elif Game._screen is Race:
		if race == null:
			race = Game._screen as Race
			if race.player.ai == null:
				var driver := AIDriver.new()
				driver.kart = race.player.kart
				driver.track = race.track
				driver.others.assign(race.racers.map(func(r): return r.kart))
				driver.crossings = race.builder.crossings
				if run_seed != "":
					driver.seed_line(run_seed.to_int())
				race.add_child(driver)
				race.player.ai = driver
				race.player.kart.controls = driver.controls
			for i in race.racers.size():
				race.racers[i].kart.gadget_used.connect(_gadget.bind(i))
			print("LAUNCH karts=%d conditions_seed=%d" % [race.racers.size(), race.conditions.seed])
			phase = "race load"
		elif Game._loading != null:
			phase = "race warm-up"
		elif race.started:
			phase = "racing"
			if racing_at == 0:
				racing_at = last
			if last - racing_at < 5000000:
				opening_frames += 1
		else:
			phase = "countdown"
	if phase != segment:
		_report()
		segment = phase
		_memory(now, phase)
	elif now - memory_at >= 5000000:
		_memory(now, phase)
	var ms := (now - last) / 1000.0
	frames.append(ms)
	if ms > peak_ms:
		peak_ms = ms
		peak_detail = _detail(now)
	if phase != "racing" and ms > 50 and startup_spikes < 25:
		startup_spikes += 1
		print("LAUNCH slow %s %.2f ms %s" % [phase, ms, _detail(now)])
	if phase == "racing" and ms > 50 and spikes < 25:
		spikes += 1
		var player := race.player
		print("LAUNCH spike %.2f ms time=%.2fs offset=%.1fm lap=%d fraction=%.3f draws=%.0f recent_gadget=%s %s" % [
			ms, race.time, player.offset, player.progress.current_lap(), player.offset / race.track.length,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			last_gadget if race.time - gadget_at <= 1.0 else "none", _detail(now)])
	physics_steps = 0
	pre_draw = 0
	post_draw = 0
	last = now
	if phase == "menu" and now - menu_at >= 1000000:
		if menu_only:
			_report()
			get_tree().quit()
			return
		loading = true
		if run_seed != "":
			seed(run_seed.to_int())
		Game.show_race(course if course.contains("/") else Game.TRACKS + "/" + course + ".json")
	if racing_at > 0:
		var done := not race.player.progress.lap_times.is_empty()
		if done or now - racing_at >= limit * 1000000:
			_report_effect()
			_report()
			_memory(now, "lap complete" if done else "cap reached")
			get_tree().quit()
		elif effects and phase == "racing":
			_effects(now)
	elif now - start > 300000000:
		_report()
		_memory(now, "launch timeout")
		get_tree().quit(1)


func _gadget(kind: String, index: int) -> void:
	last_gadget = kind
	gadget_at = race.time
	print("LAUNCH gadget %s kart=%d time=%.2fs at=%.2fms" % [
		kind, index, race.time, (Time.get_ticks_usec() - start) / 1000.0])


func _effects(now: int) -> void:
	if effect_start and now - effect_start >= 1000000:
		_report_effect()
	if effect_start or next_effect >= EFFECTS.size() or now - racing_at < (6 + 4 * next_effect) * 1000000:
		return
	var kind: String = EFFECTS[next_effect]
	next_effect += 1
	var kart := race.player.kart
	if kind == "ghost" and kart.ghost_left > 0.0:
		print("LAUNCH skipped ghost probe, player already a ghost")
		return
	effect_start = now
	effect_frame = frames.size()
	var at := Time.get_ticks_usec()
	if kind == "shockwave":
		var ring := ShockRing.new()
		ring.reach = Kart.SHOCK_REACH
		race.add_child(ring)
		ring.global_position = kart.global_position + Vector3.UP * 0.3
	else:
		# A detached kart holds the material swaps so the player's collisions
		# and ghost timer stay untouched. Restore before the next physics step.
		var sample := Kart.new()
		sample._add_ghost_looks(kart)
		sample._see_through(Kart.GHOST_SEE_THROUGH)
		RenderingServer.frame_post_draw.connect(func() -> void:
			sample._set_ghostly(false)
			sample.free(), CONNECT_ONE_SHOT)
	print("LAUNCH probe %d %s time=%.2fs at=%.2fms setup=%.2fms" % [
		next_effect, kind, race.time, (at - start) / 1000.0, (Time.get_ticks_usec() - at) / 1000.0])


func _report_effect() -> void:
	if effect_start:
		_stats("probe %d %s" % [next_effect, EFFECTS[next_effect - 1]], frames.slice(effect_frame))
		effect_start = 0


func _memory(now: int, phase: String) -> void:
	memory_at = now
	var video := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	print("LAUNCH %.1f ms %s static=%.1f video=%.1f MiB" % [
		(now - start) / 1000.0, phase, OS.get_static_memory_usage() / 1048576.0, video / 1048576.0])


func _report() -> void:
	if segment == "racing" and opening_frames < frames.size():
		_stats("racing first 5s", frames.slice(0, opening_frames))
		_stats("racing after 5s", frames.slice(opening_frames))
	_stats(segment, frames)
	if not frames.is_empty():
		print("LAUNCH peak %s %.2f ms %s" % [segment, peak_ms, peak_detail])
	peak_ms = 0.0
	frames.clear()


func _stats(phase: String, samples: Array[float]) -> void:
	var n := samples.size()
	if n == 0:
		return
	var elapsed := 0.0
	var over33 := 0
	var over50 := 0
	for ms in samples:
		elapsed += ms
		if ms > 33:
			over33 += 1
		if ms > 50:
			over50 += 1
	var first := samples[0]
	var peak := samples.find(samples.max()) + 1
	samples.sort()
	print("LAUNCH %s %.1f ms n=%d first=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.2f at frame %d >33=%d >50=%d" % [
		phase, elapsed, n, first, samples[ceili(n * 0.5) - 1], samples[ceili(n * 0.95) - 1],
		samples[ceili(n * 0.99) - 1], samples[-1], peak, over33, over50])
