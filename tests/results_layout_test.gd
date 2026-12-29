extends Node

var failures := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	_start_and_finish()
	for mode in [Game.MODE_RACE, Game.MODE_TIME_TRIAL, Game.MODE_GRAND_PRIX]:
		for width in [288.0, 340.0, 440.0]:
			await layout(mode, width, false)
	await layout(Game.MODE_RACE, 288.0, true)
	print("%d results layout checks passed, %d failed." % [checks - failures, failures])
	get_tree().quit(1 if failures else 0)


func _start_and_finish() -> void:
	var race := Race.new()
	var hud := RaceHud.new()
	hud.race = race
	add_child(hud)
	for n in [3, 2, 1]:
		hud._countdown(-float(n))
		check(hud._big.text == str(n) and hud._lit == 4 - n, "one more light at %d" % n)
	hud._countdown(0.0)
	check(hud._big.text == "GO!" and hud._big.get_theme_color("font_color") == UiKit.GREEN, "green at the start")
	hud._countdown(1.0)
	check(hud._big.text == "" and hud._lit == 0, "lights and GO leave together")
	hud.flash("1st place", true)
	check(hud._chequered and hud._message.has_theme_stylebox_override("normal"), "place has room for the chequers")
	hud.flash("Chase camera")
	check(not hud._chequered and not hud._message.has_theme_stylebox_override("normal"), "ordinary notes keep their usual width")
	hud.free()
	race.free()


func layout(mode: String, width: float, online: bool) -> void:
	var race := Race.new()
	race.mode = mode
	var session := NetSession.new()
	if online:
		race.net = NetRace.new(race, session)
	var hud := RaceHud.new()
	hud.race = race
	hud._build_results()
	var panel: PanelContainer = hud._results
	hud.remove_child(panel)
	var host := Control.new()
	host.theme = UiKit.theme()
	add_child(host)
	host.add_child(panel)
	panel.show()
	panel.size = Vector2(width, 400)
	if mode != Game.MODE_TIME_TRIAL:
		for i in 4:
			var racer := Race.Racer.new()
			racer.name = ["Me", "Dash", "Friend", "Flash"][i]
			racer.player = i == 0 or (i == 2 and not online)
			racer.cpu = i == 1 or i == 3
			racer.progress = RaceProgress.new(100.0, 3, 80.0 - i * 10.0)
			race.racers.append(racer)
		hud.me = race.racers[0]
		hud.me.progress.finished = true
		hud.me.progress.finish_time = 80.0
		hud._fill_results()
	for i in 3:
		await get_tree().process_frame
	var column := hud._results_column
	var actions: VBoxContainer = column.get_children().filter(func(child): return child is VBoxContainer)[0]
	var buttons := actions.find_children("*", "Button", true, false)
	var expected := 1 if online else (2 if mode == Game.MODE_GRAND_PRIX else 3)
	check(buttons.size() == expected and panel.size.x <= width + 0.1, "%s actions fit %.0f px card" % [mode, width])
	var inside := true
	for button: Button in buttons:
		inside = inside and panel.get_global_rect().encloses(button.get_global_rect())
	check(inside, "all action bounds stay inside the results card")
	var primary: Button = buttons[0]
	check(is_equal_approx(primary.size.x, column.size.x), "primary action fills the card's inner width")
	if expected == 3:
		var a: Button = buttons[1]
		var b: Button = buttons[2]
		check(b.position.y >= a.position.y + a.size.y and is_equal_approx(a.size.x, b.size.x), "secondary actions have evenly spaced full-width rows")
		check(is_equal_approx(a.global_position.x, primary.global_position.x) and is_equal_approx(b.global_position.x + b.size.x, primary.global_position.x + primary.size.x), "secondary row aligns with both primary edges")
	var pressed := [false]
	hud.again_pressed.connect(func() -> void: pressed[0] = true)
	if not online and mode == Game.MODE_RACE:
		primary.pressed.emit()
		check(pressed[0], "primary action keeps its race-again signal")
	if mode == Game.MODE_RACE and width == 440.0:
		hud.size = Vector2(1440, 900)
		hud._layout_results()
		await get_tree().process_frame
		var before := primary.global_position
		var height := panel.size.y
		race.racers[1].progress.finished = true
		race.racers[1].progress.finish_time = 81.0
		hud._fill_results()
		await get_tree().process_frame
		hud._layout_results()
		await get_tree().process_frame
		check(panel.size.y > height and primary.global_position.is_equal_approx(before), "Race again stays put as the wide card grows")
	if mode != Game.MODE_TIME_TRIAL and width == 288.0:
		var toggle := hud._show_ai
		var cells := visible_cells(hud)
		var columns := hud._results_list.columns
		check(toggle.visible and toggle.text == "Show 2 still racing" and panel.get_global_rect().encloses(toggle.get_global_rect()), "count fits the narrow card")
		check(cells.size() == 2 * columns and cells[columns] == "3rd" and cells[columns + 1] == "Friend", "players keep their places among hidden AI")
		if mode == Game.MODE_GRAND_PRIX:
			check(cells.back() == "+%d" % GrandPrix.POINTS[2], "points follow the full standings")
		check(PadFocus.first_button(panel) == primary, "the main action gets focus first")
		toggle.button_pressed = true
		hud._fill_results()
		check(visible_cells(hud).size() == 4 * columns, "show every racer")
		toggle.button_pressed = false
		hud._fill_results()
		check(visible_cells(hud) == cells, "collapse hides the extra rows")
		toggle.grab_focus()
		race.racers[1].progress.finished = true
		race.racers[1].progress.finish_time = 81.0
		hud._fill_results()
		cells = visible_cells(hud)
		check(not toggle.visible and primary.has_focus(), "focus returns when the count disappears")
		check(cells.size() == 4 * columns and cells[columns + 2] == RaceHud.clock(81.0) and cells.has("Flash"), "show the new finish time and the last AI")
	host.queue_free()
	hud.free()
	if race.net != null:
		race.net.free()
	race.free()
	session.free()
	await get_tree().process_frame


func visible_cells(hud: RaceHud) -> Array:
	return hud._results_list.get_children().filter(func(cell): return cell.visible).map(func(cell): return cell.text)
