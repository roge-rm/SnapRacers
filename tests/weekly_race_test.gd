extends Node

## Run with --headless --fixed-fps 60 and a fresh profile in build/creations.
var failures := 0


class DelayedStart extends "res://scripts/net/weekly.gd":
	signal ready

	func start(event: Dictionary) -> Dictionary:
		await ready
		return {"attempt": "retry", "expires": event.ends}


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _loaded() -> Race:
	for i in 600:
		await get_tree().process_frame
		if Game._screen is Race and not Game.is_loading():
			return Game._screen
	push_error("Race failed to load")
	get_tree().quit(1)
	return null


## Run the race clock and lap checks without waiting three laps for a driver.
func _finish(race: Race) -> void:
	var p := race.player.progress
	var step := 1.0 / Engine.physics_ticks_per_second
	var ticks := Engine.physics_ticks_per_second * 40
	for i in ticks * race.laps + 1:
		race.time = 1.0 + i * step
		p.update(p.track_length * (i % ticks) / ticks, race.time)
		race.ghost_run.watch(step)
	check(p.finished, "all three laps count")
	race._player_finished(race.player)


func _ready() -> void:
	if not OS.get_user_data_dir().begins_with(ProjectSettings.globalize_path("res://build/creations/")):
		push_error("Use a fresh profile under build/creations")
		get_tree().quit(1)
		return
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	var client := DelayedStart.new()
	Game.weekly = client
	Game.weekly.url_override = "http://127.0.0.1:1/"
	Game.weekly.set_enabled(true)
	Game.settings.set_value("race", "kart", "volt")
	Game.settings.set_value("race", "driver", "stock:clutch")
	Game.settings.set_value("race", "reversed", true)
	Game.settings.set_value("race", "mirrored", true)
	Game.settings.set_value("race", "weather", "rain")
	var ends := int(Time.get_unix_time_from_system()) + 600
	var event := {"week": "2030-01-07", "course": "peach_pit", "laps": 3, "kart": "kart_kid", "driver": "brickley",
		"rules": 1, "ends": ends, "layout": "normal", "weather": "clear", "daytime": true, "slot": 0,
		"course_sha256": FileAccess.get_sha256(Tracks.path_of("peach_pit")),
		"kart_sha256": FileAccess.get_sha256(Game.STOCK + "/kart_kid.json"),
		"driver_sha256": FileAccess.get_sha256(Game.ROSTER + "/brickley.json")}
	Game.start_weekly(event, {"attempt": "local", "expires": ends})
	var race := await _loaded()
	check(race.racers.size() == 1 and race.laps == 3 and race.boxes == null, "one player and no boxes")
	check(race.player.kart.design.name == Game.stock_kart("kart_kid").name and race.player.kart.driver.name == "Brickley", "fixed kart and driver")
	check(not race.track.reversed and not race.track.mirrored and race.conditions.time == "day" and race.conditions.weather == "clear", "fixed layout and conditions")
	race.open_menu(race.player)
	race._restart()
	race.close_menu(race.player)
	client.ready.emit()
	check(not Game.is_loading() and not get_tree().paused and race.weekly_attempt.attempt == "local", "resuming cancels an outstanding restart")
	_finish(race)
	check(Game.weekly.best(event) == 12100 and race.hud._post.visible, "Go to finish includes the standing start and can be posted")
	check(Records.best_time("peach_pit") == 0 and Records.best_time(race.track_id) == 0, "no ordinary records")
	check(FileAccess.file_exists(LapGhost.path_of(race.track_id)) and not FileAccess.file_exists(LapGhost.path_of("peach_pit")), "separate weekly ghost")
	Game.start_weekly(event, {})
	race = await _loaded()
	check(race.ghost_run.ghost != null, "weekly ghost comes back")
	race.open_menu(race.player)
	race._restart()
	race = await _loaded()
	check(race.weekly_attempt.is_empty() and not get_tree().paused, "restarting practice keeps it unranked")
	_finish(race)
	check(not race.hud._post.visible and Game.weekly.best(event) == 12100, "practice has no post button")
	Game.weekly.set_enabled(false)
	race.leave()
	await get_tree().process_frame
	check(not Game._screen is Race and not Game.course_back.is_valid(), "leave clears the weekly return path")
	Game.start_course(Game.MODE_TIME_TRIAL, Tracks.path_of("peach_pit"))
	race = await _loaded()
	check(race.weekly_event.is_empty() and race.track.reversed and race.track.mirrored and race.player.kart.design.name == Game.stock_kart("volt").name, "ordinary trial restores the player's choices")
	check(race.ghost_run == null or race.ghost_run.ghost == null, "weekly ghost stays out of normal time trials")
	get_tree().quit(1 if failures else 0)
