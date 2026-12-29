extends Node

## The time trial ghost. The AI drives a two lap trial, and the ghost of the
## best lap is saved and drives where the kart did in the next one. Then what's
## saved and what isn't, layouts kept apart, damaged files and changed courses,
## backing over the line, the off switch and the modes that have none.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . tests/ghost_test.tscn

const COURSE := "peach_pit"
const FOLDER := "user://ghost_test"
const RECORDS := "user://ghost_test_records.cfg"

var failures := 0
var host: Node
var race: Race


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _clear() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	for name in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + "/" + name)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RECORDS))
	Records.use_file(RECORDS)


func _ready() -> void:
	var saved_settings := Game.settings.encode_to_text()
	LapGhost.folder = FOLDER
	_clear()
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "kart", "kart_kid")
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.settings.set_value("race", "weather", "random")
	Game.settings.set_value("race", "time", "random")
	Game.settings.set_value("race", "reversed", false)
	Game.settings.set_value("race", "mirrored", false)
	Game.settings.set_value("race", "ghost", true)
	await _drive()
	await _files()
	await _backing()
	await _other_modes()
	await _options()
	_clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FOLDER))
	Game.settings.clear()
	Game.settings.parse(saved_settings)
	Game.save_settings()
	print("All ghost checks passed." if failures == 0 else "%d ghost checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _start(mode: String, course := COURSE) -> Race:
	var before := Game._screen
	Game.start_course(mode, Tracks.path_of(course))
	for i in 600:
		await get_tree().process_frame
		if not Game.is_loading() and Game._screen is Race and Game._screen != before:
			race = Game._screen as Race
			return race
	check(false, "%s finishes loading within 600 frames" % mode)
	race = null
	return null


## Has the AI drive the player's kart for this many laps.
func _autopilot(laps: int) -> void:
	race.laps = laps
	race.player.progress.laps_to_win = laps
	var ai := AIDriver.new()
	ai.kart = race.player.kart
	ai.track = race.track
	ai.crossings = race.builder.crossings
	race.add_child(ai)
	race.player.ai = ai
	race.player.input.set_physics_process(false)
	race.player.kart.controls = ai.controls


func _drive() -> void:
	print("-- Recording")
	await _start(Game.MODE_TIME_TRIAL)
	var run := race.ghost_run
	check(run != null and run.ghost == null, "the first trial on a course has no ghost")
	_autopilot(2)
	var p := race.player.progress
	# Where the kart was in each lap, by lap time.
	var laps := [[], []]
	var seen_first := false
	var off := 0.0
	for i in 60 * 400:
		await get_tree().physics_frame
		if p.finished:
			break
		if p.laps >= 0:
			var at := race.time - p.lap_started() + 1.0 / 60.0
			laps[p.laps].append([at, race.player.kart.global_position, race.player.kart.global_basis])
		if p.laps == 1 and run._model != null:
			seen_first = true
			var was: Array = laps[0][mini(laps[1].size() - 1, laps[0].size() - 1)]
			if laps[1].size() < laps[0].size():
				off = maxf(off, was[1].distance_to(run._model.global_position))
	check(p.finished, "the AI gets round twice (%s)" % [p.lap_times])
	check(seen_first, "the lap just done is the ghost for the second")
	check(off < 0.25, "and it's where the kart was, never more than %.3f m out" % off)
	await frames(3)
	var best: float = p.lap_times.min()
	var fastest: Array = laps[p.lap_times.find(best)]
	var path := LapGhost.path_of(COURSE)
	check(FileAccess.file_exists(path) and is_equal_approx(Records.best_lap(COURSE), best), "the best lap is saved with the best times")
	var bytes := FileAccess.get_file_as_bytes(path).size()
	check(bytes < 40000, "in %d bytes for %.1f s" % [bytes, best])
	check(run._models.values().all(func(m): return not m.visible), "it's gone once you've finished")

	print("-- Playing back")
	# The lap came from this kart, even with another one picked now.
	Game.settings.set_value("race", "kart", "quarter_mile")
	await _start(Game.MODE_TIME_TRIAL)
	run = race.ghost_run
	check(run.ghost != null and is_equal_approx(run.ghost.time, best), "the next trial starts with it")
	check(run.ghost.kart.name == Game.stock_kart("kart_kid").name, "in the kart the lap was driven in")
	check(race.find_children("*", "Kart", true, false).size() == 1 and run.find_children("*", "CollisionObject3D", true, false).is_empty() and run.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(), "with nothing to bump into and no sound")
	check(run.find_children("*", "GeometryInstance3D", true, false).all(func(n): return n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "and no shadows")
	_autopilot(2)
	p = race.player.progress
	off = 0.0
	var turned := 0.0
	var count := 0
	var early := false
	var before := 0.0
	for i in 60 * 60:
		await get_tree().physics_frame
		if p.laps < 0:
			early = early or run._model != null
			before = race.time
			continue
		if run._model == null or p.laps > 0:
			break
		if count < fastest.size():
			check(absf(fastest[count][0] - (race.time - p.lap_started() + 1.0 / 60.0)) < 0.002, "it starts when you cross the line") if count == 0 else null
			off = maxf(off, fastest[count][1].distance_to(run._model.global_position))
			turned = maxf(turned, rad_to_deg(run._model.global_basis.get_rotation_quaternion().angle_to(fastest[count][2].get_rotation_quaternion())))
		count += 1
	check(not early and before > 0.0, "not before then")
	check(count > 600 and off < 0.25, "it drives the saved lap, never more than %.3f m out over %d frames" % [off, count])
	check(turned < 12.0, "and turned the same way, within %.1f degrees" % turned)
	var view := race.player.camera
	run._model = run._model_for(run.ghost.kart, run.ghost.driver)
	var near := []
	for away in [1.8, 4.5, 30.0]:
		view.global_position = run.ghost.pose(1.0 + 1.0 / 60.0).origin + Vector3(0.0, 0.5, away)
		run._show(1.0 + 1.0 / 60.0)
		near.append(run._solid if run._model.visible else 0.0)
	check(near[0] == 0.0 and near[1] > 0.0 and near[1] < near[2] and is_equal_approx(near[2], GhostRun.SOLID), "it fades close to the camera %s" % [near])


func _lap(time: float, x := 0.0) -> LapGhost:
	var lap := LapGhost.new()
	lap.time = time
	lap.kart = Game.stock_kart("kart_kid").to_dict()
	lap.driver = Kart.default_driver().to_dict()
	for i in ceili(time / lap.step) + 1:
		lap.points.append(Vector3(x, 0.0, -i * 1.5))
		lap.turns.append(Vector4(0.0, 0.0, 0.0, 1.0))
	return lap


func _files() -> void:
	print("-- Files")
	_clear()
	var track := race.track
	var mark := LapGhost.course_mark(track)
	check(_lap(30.0, 1.0).save("a", "", mark) and _lap(31.0, 2.0).save("a", "reverse", mark) and _lap(32.0, 3.0).save("a", "mirrored", mark) and _lap(33.0, 4.0).save("mine_a", "", mark), "laps are saved")
	check(LapGhost.load_for("a", "", mark).points[3].x == 1.0 and LapGhost.load_for("a", "reverse", mark).points[3].x == 2.0 and LapGhost.load_for("a", "mirrored", mark).points[3].x == 3.0 and LapGhost.load_for("mine_a", "", mark).points[3].x == 4.0, "each course and layout has its own")
	check(LapGhost.load_for("a", "reverse mirrored", mark) == null, "and one without has none")
	var path := LapGhost.path_of("a")
	var good := FileAccess.get_file_as_bytes(path)
	var bad := []
	var cut := good.slice(0, good.size() / 2)
	bad.append(cut)
	var flipped := good.duplicate()
	flipped[60] = flipped[60] ^ 0xff
	bad.append(flipped)
	var newer := good.duplicate()
	newer[4] = 99
	bad.append(newer)
	bad.append(PackedByteArray())
	bad.append("not a lap at all, but long enough to look at".to_utf8_buffer())
	for bytes: PackedByteArray in bad:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		check(LapGhost.load_for("a", "", mark) == null, "a bad file of %d bytes is ignored" % bytes.size())
	check(_lap(30.0).save("a", "", mark) and LapGhost.load_for("a", "", mark) != null, "and saved over by the next one")
	var broken := _lap(30.0)
	broken.points[5] = Vector3(NAN, 0.0, 0.0)
	check(not broken.save("a", "", mark) and LapGhost.load_for("a", "", mark) != null, "a lap that isn't sound is never saved")
	check(not _lap(LapGhost.LONGEST + 5.0).save("a", "", mark), "nor one that's too long")
	for name in DirAccess.get_files_at(FOLDER):
		check(name.ends_with(".lap"), "nothing's left half written") if not name.ends_with(".lap") else null

	print("-- A changed course")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of(COURSE)))
	data.name = "Another name"
	data.about = "Something else"
	check(LapGhost.course_mark(TrackPath.from_dict(data)) == LapGhost.course_mark(TrackPath.load_file(Tracks.path_of(COURSE))), "a new name keeps the ghost")
	for piece in data.pieces:
		if piece.type == "straight":
			piece.surface = "ice"
			break
	var changed := LapGhost.course_mark(TrackPath.from_dict(data))
	check(changed != mark, "other road doesn't")
	check(LapGhost.load_for("a", "", changed) == null and not FileAccess.file_exists(path), "and its ghost is dropped")

	for i in LapGhost.KEEP + 3:
		var file := FileAccess.open("%s/%d.lap" % [FOLDER, i], FileAccess.WRITE)
		file.store_string("x")
		file.close()
	_lap(20.0).save("last", "", mark)
	check(DirAccess.get_files_at(FOLDER).size() == LapGhost.KEEP and LapGhost.load_for("last", "", mark) != null, "only so many are kept, the new one among them")


## Laps made up by moving the race's clock and count, to see what's kept.
func _backing() -> void:
	print("-- What's kept")
	_clear()
	Records.add_time(COURSE, 100.0, 5.0)
	await _start(Game.MODE_TIME_TRIAL)
	var run := race.ghost_run
	check(run.ghost == null and run.best == 0.0, "a best lap from before with no ghost has none")
	race.set_physics_process(false)
	run.set_physics_process(false)
	race.started = true
	var p := race.player.progress
	p.laps_to_win = 5
	race.time = 0.0
	p.laps = 0
	p.offset = 1.0
	# The recording starts before the line, as it does from the grid.
	run.watch(1.0 / 60.0)
	_pretend(p, 6.0)
	check(run.kept != null and absf(run.kept.time - 6.0) < 0.03, "your next lap gets one, even slower than the old record")
	_pretend(p, 4.0)
	check(run.kept != null and absf(run.kept.time - 4.0) < 0.03 and run.ghost == run.kept, "a faster one does")
	# Back over the line, and on again a while later.
	p.update(race.track.length - 1.0, race.time)
	run.watch(1.0 / 60.0)
	check(run.kept != null and absf(run.kept.time - 6.0) < 0.03 and p.lap_times.size() == 1, "backing over the line takes it away")
	for i in 30:
		_tick(run)
	p.update(1.0, race.time)
	run.watch(1.0 / 60.0)
	check(p.lap_times.size() == 2 and run.kept != null and absf(run.kept.time - p.lap_times[1]) < 0.001 and run.kept.time > 4.4, "and driving on gives the whole of it, %.2f s" % p.lap_times[1])
	p.finished = true
	p.finish_time = 90.0
	race._player_finished(race.player)
	check(LapGhost.load_for(COURSE, "", run.mark) != null and absf(LapGhost.load_for(COURSE, "", run.mark).time - Records.best_lap(COURSE)) < 0.001, "it's saved as the best lap")
	var was := FileAccess.get_file_as_bytes(LapGhost.path_of(COURSE))

	await _start(Game.MODE_TIME_TRIAL)
	check(race.ghost_run.ghost != null, "and there next time")
	race.set_physics_process(false)
	race.ghost_run.set_physics_process(false)
	race.started = true
	p = race.player.progress
	race.time = 0.0
	p.laps = 0
	p.offset = 1.0
	_pretend(p, 7.0)
	p.finished = true
	p.finish_time = 200.0
	race._player_finished(race.player)
	check(FileAccess.get_file_as_bytes(LapGhost.path_of(COURSE)) == was, "a slower race leaves it alone")
	Records.add_time(COURSE, 99.0, 1.0)
	await _start(Game.MODE_TIME_TRIAL)
	check(race.ghost_run.ghost != null, "a faster record with no recording doesn't hide it")
	Records.use_file(RECORDS)
	Game.set_reversed(true)
	await _start(Game.MODE_TIME_TRIAL)
	check(race.ghost_run.ghost == null and race.ghost_run.layout == "reverse" and race.ghost_run.best == 0.0, "reverse starts with none of its own")
	Game.set_reversed(false)


func _tick(run: GhostRun) -> void:
	race.time += 1.0 / 60.0
	run.watch(1.0 / 60.0)


## One lap of this many seconds.
func _pretend(p: RaceProgress, seconds: float) -> void:
	for i in roundi(seconds * 60.0) - 1:
		_tick(race.ghost_run)
	for q in range(1, RaceProgress.QUARTERS):
		p._quarters_seen[q] = true
	p.offset = race.track.length - 1.0
	race.time += 1.0 / 60.0
	p.update(1.0, race.time)
	race.ghost_run.watch(1.0 / 60.0)


func _other_modes() -> void:
	print("-- Where there's none")
	for mode in [Game.MODE_RACE, Game.MODE_PRACTICE]:
		await _start(mode)
		check(race.ghost_run == null, "%s has no ghost" % mode)
	Game.settings.set_value("race", "weather", "rain")
	await _start(Game.MODE_TIME_TRIAL)
	check(race.ghost_run == null, "nor a trial in the rain, which doesn't count for best times")
	Game.settings.set_value("race", "weather", "random")
	Game.set_time_trial_ghost(false)
	_clear()
	await _start(Game.MODE_TIME_TRIAL)
	_autopilot(2)
	var p := race.player.progress
	for i in 60 * 400:
		await get_tree().physics_frame
		if p.finished:
			break
	await frames(3)
	check(p.finished and race.ghost_run._model == null and race.ghost_run.get_child_count() == 0, "switched off, nothing shows")
	check(LapGhost.load_for(COURSE, "", race.ghost_run.mark) != null, "but the lap's kept for when it's on")
	Game.set_time_trial_ghost(true)


func _options() -> void:
	print("-- The switch")
	var trial := CupGrid.new(Game.MODE_TIME_TRIAL, true)
	add_child(trial)
	var window := trial.open_options()
	for i in 3:
		await get_tree().process_frame
	check(window._ghost != null and window._ghost.text == "On", "a time trial's options have it, on to start with")
	window._ghost.pressed.emit()
	check(window._ghost.text == "Off" and not Game.time_trial_ghost(), "tapping it turns it off")
	window._ghost.pressed.emit()
	check(Game.time_trial_ghost(), "and on again")
	window.hide()
	await get_tree().process_frame
	trial.free()
	var cups := CupGrid.new(Game.MODE_RACE, true)
	add_child(cups)
	var other := cups.open_options()
	for i in 3:
		await get_tree().process_frame
	check(other._ghost == null, "races don't")
	other.hide()
	await get_tree().process_frame
	cups.free()
