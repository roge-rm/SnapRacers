extends Node

## Run with an isolated XDG_DATA_HOME under build/creations.
var failures := 0


class FakeWeekly extends "res://scripts/net/weekly.gd":
	var calls := 0
	var offline := false
	var event := {
		"course": "peach_pit", "driver": "racer", "kart": "arrowhead", "rules": 1,
		"week": "2026-12-28", "laps": 3, "ends": 1800000000,
	}

	func board(previous := false, offset := 0) -> Dictionary:
		calls += 1
		if offline:
			return {"why": "Offline"}
		var rows := []
		for i in range(offset, mini(26, offset + 25)):
			rows.append({"name": "Blue Racer %d" % i, "time": 12000 + i * 10, "rank": i + 1})
		return {"event": event, "rows": rows, "total": 26, "mine": {} if previous else {"name": "Blue Racer 25", "time": 12250, "rank": 26, "gap": 10}}

	func compatible(_event: Dictionary) -> bool:
		return true

	func remaining(_event: Dictionary) -> int:
		return 76800

	func cached() -> Dictionary:
		return event


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	if not OS.get_user_data_dir().begins_with(ProjectSettings.globalize_path("res://build/creations/")):
		push_error("Use an isolated XDG_DATA_HOME inside build/creations.")
		get_tree().quit(1)
		return
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	var client := FakeWeekly.new()
	Game.weekly = client
	client.set_enabled(false)
	Game.show_single_player()
	var single := Game._screen as SinglePlayerMenu
	single._weekly.pressed.emit()
	await get_tree().process_frame
	var prompt := single.find_children("*", "ConfirmationDialog", true, false)[0] as ConfirmationDialog
	check(prompt.visible and client.calls == 0, "opt-in precedes any request")
	prompt.confirmed.emit()
	await get_tree().process_frame
	var page = Game._screen
	check(client.enabled() and client.calls == 1 and page._rows.get_child_count() == 25, "enabling opens the board")
	check(page._mine.text.contains("26 of 26") and page._mine.text.contains("+0:00.10"), "personal rank and gap appear off-page")
	Game.settings.set_value("player", "name", "rm")
	var first := preload("res://scripts/menus/racing_name.gd").new()
	page.add_child(first)
	first.open(false)
	await _check_buttons(first, "first post")
	first.hide()
	first.canceled.emit()
	page._later.pressed.emit()
	check(page._rows.get_child_count() == 1 and page._later.disabled, "next page")
	page._week.pressed.emit()
	check(page._previous and not page._race.visible and not page._post.visible, "last week is read-only")
	client.offline = true
	page._week.pressed.emit()
	check(page._race.visible and page._race.text == "Practice offline" and not page._post.visible, "offline practice clearly marked")
	PadFocus.using_pad = true
	page.go_back()
	await get_tree().process_frame
	check(Game._screen._weekly.has_focus(), "back focuses Weekly challenge")
	Game.show_settings()
	var toggles: Array = Game._screen._pages[0].find_children("*", "CheckButton", true, false)
	var switch := toggles[-1] as CheckButton
	check(switch.button_pressed, "Settings shows the same opt-in")
	var settings = Game._screen
	settings._racing_name.pressed.emit()
	var picker = settings.find_children("*", "ConfirmationDialog", true, false)[0]
	await _check_buttons(picker, "settings")
	check(picker.visible and picker._field.editable and picker._actions.get_child_count() == 1, "racing name opens with recovery available")
	picker._actions.get_child(0).pressed.emit()
	await _check_buttons(picker, "recovery")
	check(picker._field.secret and picker._field.visible, "recovery input stays private")
	picker.canceled.emit()
	switch.button_pressed = false
	check(not settings._racing_name.visible, "off hides racing names")
	check(not client.enabled(), "the switch disables online challenges")
	get_tree().quit(1 if failures else 0)


func _check_buttons(dialog: ConfirmationDialog, step: String) -> void:
	for i in 3:
		await get_tree().process_frame
	var screen := get_viewport().get_visible_rect()
	var button := dialog.get_ok_button()
	var rect := button.get_global_rect()
	rect.position += Vector2(dialog.position)
	check(button.is_visible_in_tree() and rect.has_area() and screen.encloses(rect), "%s confirmation fits on screen %s" % [step, rect])
	if OS.get_environment("WEEKLY_SHOTS") != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("WEEKLY_SHOTS").path_join(step + ".png"))
