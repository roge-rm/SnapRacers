extends Node

## Run with tools/weekly/test_client.py. Only the isolated loopback server
## accepts the test clock and the synthetic splits below.
var failures := 0
var clock_path: String
var client := Game.weekly
var notice := ""


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func clock(now: int) -> void:
	var file := FileAccess.open(clock_path, FileAccess.WRITE)
	file.store_string(str(now))
	file.close()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].begins_with("http://127.0.0.1:") or not OS.get_user_data_dir().begins_with(ProjectSettings.globalize_path("res://build/creations/")):
		get_tree().quit(1)
		return
	client.url_override = args[0]
	clock_path = args[1]
	await _trial()
	print("Weekly client failures: ", failures)
	get_tree().quit(int(failures > 0))


func _trial() -> void:
	check(not client.enabled() and (await client.board()).has("why"), "off by default")
	client.set_enabled(true)
	var board := await client.board()
	check(board.has("event") and client.compatible(board.event), "released course, driver and kart match the server")
	if not board.has("event"):
		return
	var event: Dictionary = board.event
	var wrong := event.duplicate()
	wrong.kart_sha256 = ""
	check(not client.compatible(wrong), "a different kart is incompatible")
	var attempt := await client.start(event)
	check(attempt.has("attempt") and client.has_identity(), "server issues a private attempt")
	if not attempt.has("attempt"):
		return
	var splits := []
	for i in int(event.laps):
		splits.append(40.0)
	var duration := 1.0 + 40.0 * splits.size()
	client.finish(event, attempt, duration, splits)
	check(client.can_post(event) and (await client.board()).total == 0, "finishing never posts a time")
	var racing_name: String = Game.settings.get_value(client._section(), "name")
	var failed := await client.post(event, racing_name)
	check(failed.has("why") and client.can_post(event), "failed upload keeps the run")
	clock(int(board.now) + int(duration) + 5)
	var changed := await client._request("shuffle", {})
	var mismatch := await client.post(event, racing_name)
	check(mismatch.has("why") and client.can_post(event) and (await client.board()).total == 0, "a delayed name change requires a new confirmation")
	racing_name = changed.name
	var panel := Control.new()
	add_child(panel)
	Game.settings.set_value("player", "name", "rm")
	client.post_prompt(panel, event, func(text: String): notice = text)
	var picker = panel.get_child(0)
	check(picker._field.text == "rm", "first post proposes the local name")
	var other := await client._request("name", {"suggest": true})
	check(other.has("name") and client.racing_name() == racing_name, "random suggestion leaves the public name unchanged")
	picker.get_ok_button().pressed.emit()
	for i in 600:
		await get_tree().process_frame
		if not is_instance_valid(picker):
			break
	racing_name = client.racing_name()
	check(racing_name == "rm" and client.rename_at() > 0, "name saved before posting")
	check((await client.claim_name("Other Name")).get("code") == "cooldown", "early change is refused")
	var dialog := panel.get_child(-1) as ConfirmationDialog
	check(dialog.dialog_text.contains(Game.settings.get_value(client._section(), "name")), "confirm the public name")
	dialog.confirmed.emit()
	for i in 600:
		if notice != "":
			break
		await get_tree().process_frame
	check(notice == "Rank 1 of 1" and not client.can_post(event), "confirmed time returns a rank")
	board = await client.board()
	check(board.total == 1 and board.mine.time == roundi(duration * 100), "only one posted time")
	var code := await client._request("code", {})
	var old_token := client._token()
	Game.settings.erase_section_key(client._section(), "token")
	var taken := await client.claim_name("RM")
	check(taken.get("taken") and not taken.suggestions.is_empty() and not client.has_identity(), "duplicate suggests available names")
	check((await client.recover("wrong")).get("code") == "bad_code", "invalid code fails")
	var recovery := await client.recover(code.code)
	check(recovery.name == racing_name and old_token != client._token() and (await client.board()).mine.rank == 1, "recovery keeps rank with a new credential")
	check((await client.recover(code.code)).get("code") == "bad_code", "code only works once")
	attempt = await client.start(event)
	splits[0] -= 1.0
	client.finish(event, attempt, duration - 1, splits)
	clock(int(event.ends))
	var late := await client.post(event, racing_name)
	check(late.get("code") == "ended", "server rejects a race posted on Monday")
	board = await client.board()
	check(board.event.week != event.week and board.event.course != event.course and board.total == 0, "new race and empty board after rollover")
	check((await client.board(true)).total == 1, "previous standings available")
	check((await client.remove()).get("removed", false) and not client.has_identity(), "remove times and identity")
	check((await client.board(true)).total == 0, "removed from last week too")
	var current: Dictionary = board.event
	attempt = await client.start(current)
	splits.resize(int(current.laps))
	splits.fill(40.0)
	client.finish(current, attempt, 1.0 + 40 * splits.size(), splits)
	clock(int(attempt.expires) + 1)
	await client.board()
	check(not client.can_post(current), "expired attempts cannot post")
	attempt = await client.start(current)
	client.finish(current, attempt, 1.0 + 40 * splits.size(), splits)
	check(client.can_post(current), "a fresh attempt replaces an expired one")
	_request_and_cancel()
	client.set_enabled(false)
	await get_tree().process_frame
	check(client._requests.is_empty() and client.pending_time() == 0 and client.has_identity(), "opt-out cancels requests and clears pending submissions")
	client.set_enabled(true)
	check(not client.can_post(current), "opting back in does not submit old runs")
	var backup := await client._request("code", {})
	var before := client._token()
	var destination := await client._request("prepare", {})
	Game.set_setting(client._section(), "destination", destination.token)
	await client._send("recover", {"code": backup.code, "destination": destination.token}, before)
	await client.board()
	check(client._token() == destination.token and client._token() != before, "lost recovery reply reconciles on the next board request")
	var refused := await client._send("remove", {}, before)
	check(refused.get("code") == "unauthorized", "an old device cannot report a successful removal")


func _request_and_cancel() -> void:
	var result := await client.board()
	check(result.has("why"), "cancelled request ends locally")
