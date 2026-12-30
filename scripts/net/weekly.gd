extends RefCounted

## One client per game. The public racing name and private credential belong
## to this installation. Ordinary races and multiplayer never use them.
const URL := "https://play.hunke.ws/weekly/"
const RULES := 1
const ERRORS := {
	"ended": "This week's challenge has ended.",
	"expired": "This attempt has expired. Race again to post a time.",
	"limited": "Please wait a bit and try again.",
	"empty": "No challenge last week.",
	"cancelled": "This challenge was cancelled.",
	"rules": "Update SnapRacers to race this challenge.",
	"invalid": "This time couldn't be accepted.",
	"unauthorized": "Race again to get a new racing name.",
}
var url_override := ""
var _requests: Array[HTTPRequest] = []
var _epoch := 0
var _server_time := 0
var _ticks := 0
var _starting := false
var _posting := false


func enabled() -> bool:
	return Game.settings.get_value("player", "online_challenges", false) == true


func set_enabled(value: bool) -> void:
	Game.set_setting("player", "online_challenges", value)
	if value:
		return
	_epoch += 1
	_clear_pending()
	for request in _requests.duplicate():
		request.cancel_request()
		# cancel_request doesn't wake a caller waiting for request_completed.
		request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())


func _section() -> String:
	return "weekly" if url_override == "" else "weekly_test_" + url_override.md5_text()


func _token() -> String:
	return str(Game.settings.get_value(_section(), "token", ""))


func has_identity() -> bool:
	return not _token().is_empty()


func _now() -> int:
	if _server_time == 0:
		return int(Time.get_unix_time_from_system())
	return _server_time + int((Time.get_ticks_msec() - _ticks) / 1000.0)


func remaining(event: Dictionary) -> int:
	return maxi(0, int(event.get("ends", 0)) - _now())


func ended(event: Dictionary) -> bool:
	return remaining(event) == 0 or event.get("cancelled", false) == true


func compatible(event: Dictionary) -> bool:
	if event.get("rules") != RULES or event.get("layout") != "normal" or event.get("weather") != "clear" or event.get("daytime") != true or event.get("slot") != 0:
		return false
	if not event.get("course") in Tracks.all() or not event.get("driver") in Game.stock_driver_keys() or not event.get("kart") in Game.stock_keys():
		return false
	var path := Tracks.path_of(event.course)
	if FileAccess.get_sha256(path) != event.get("course_sha256") or FileAccess.get_sha256(Game.ROSTER + "/" + event.driver + ".json") != event.get("driver_sha256") or FileAccess.get_sha256(Game.STOCK + "/" + event.kart + ".json") != event.get("kart_sha256"):
		return false
	var course = JSON.parse_string(FileAccess.get_file_as_string(path))
	return course is Dictionary and course.get("laps", 3) == event.get("laps")


func _error(code: String) -> Dictionary:
	return {"code": code, "why": ERRORS.get(code, "Can't reach the weekly challenge. Try again.")}


func _request(path: String, data: Dictionary) -> Dictionary:
	if not enabled():
		return {"why": "Online challenges are off."}
	var epoch := _epoch
	var req := HTTPRequest.new()
	req.timeout = 12.0
	req.max_redirects = 0
	req.body_size_limit = 65536
	req.process_mode = Node.PROCESS_MODE_ALWAYS
	Game.add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if has_identity():
		headers.append("Authorization: Bearer " + _token())
	var url := URL if url_override == "" else url_override
	if req.request(url + path, headers, HTTPClient.METHOD_POST, JSON.stringify(data)) != OK:
		req.queue_free()
		return _error("unavailable")
	_requests.append(req)
	var response: Array = await req.request_completed
	_requests.erase(req)
	req.queue_free()
	if epoch != _epoch or not enabled():
		return {"why": "Online challenges are off."}
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return _error("unavailable")
	var body = JSON.parse_string(response[3].get_string_from_utf8())
	if not body is Dictionary:
		return _error("unavailable")
	if response[1] != 200 or body.has("error"):
		return _error(str(body.get("error", "unavailable")))
	if body.get("now") is float:
		_server_time = int(body.now)
		_ticks = Time.get_ticks_msec()
	return body


func cached() -> Dictionary:
	return Game.settings.get_value(_section(), "event", {})


func board(previous := false, offset := 0) -> Dictionary:
	var reply := await _request("board", {"previous": previous, "offset": offset})
	if reply.has("why"):
		return reply
	var event = reply.get("event")
	if not event is Dictionary or not event.get("week") is String or not event.get("ends") is float or not event.get("laps") is float or not reply.get("rows") is Array or not reply.get("mine") is Dictionary or not reply.get("total") is float:
		return _error("unavailable")
	for row in reply.rows + ([] if reply.mine.is_empty() else [reply.mine]):
		if not row is Dictionary or not row.get("name") is String or not row.get("time") is float or not row.get("rank") is float:
			return _error("unavailable")
	if not previous and compatible(event):
		if cached().get("week") != event.week:
			_clear_pending()
		Game.settings.set_value(_section(), "event", event)
		Game.set_setting(_section(), "posted", int(reply.mine.get("time", 0)))
	return reply


func start(event: Dictionary) -> Dictionary:
	if ended(event):
		return _error("ended")
	if not compatible(event):
		return _error("rules")
	var reply := await _request("start", {"week": event.week, "rules": RULES})
	if reply.has("why"):
		return reply
	if not reply.get("attempt") is String or not reply.get("expires") is float or not reply.get("name") is String or not reply.get("token", _token()) is String or reply.get("token", _token()) == "":
		return _error("unavailable")
	var section := _section()
	Game.settings.set_value(section, "token", reply.get("token", _token()))
	Game.settings.set_value(section, "name", reply.name)
	Game.set_setting(section, "locked", reply.get("name_locked", false))
	return {"attempt": reply.attempt, "expires": int(reply.expires), "epoch": _epoch}


func race_again(parent: Control, event: Dictionary, practice: bool, failed: Callable) -> void:
	if _starting:
		failed.call("Another race is starting.")
		return
	if not enabled() or not compatible(event):
		failed.call(ERRORS.rules)
		return
	_starting = true
	var screen := Game._screen
	var attempt := {} if practice else await start(event)
	_starting = false
	if screen != Game._screen or not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or not enabled():
		return
	if attempt.has("why"):
		failed.call(attempt.why)
	else:
		Game.start_weekly(event, attempt)


func best(event: Dictionary) -> int:
	return int(Game.settings.get_value(_section() + "_best", event.week, 0))


func _pending() -> Dictionary:
	return Game.settings.get_value(_section(), "pending", {})


func pending_time() -> int:
	return int(_pending().get("time", 0))


func _clear_pending() -> void:
	if Game.settings.has_section_key(_section(), "pending"):
		Game.settings.erase_section_key(_section(), "pending")
		Game.save_settings()


func can_post(event: Dictionary) -> bool:
	var pending := _pending()
	if not enabled() or ended(event) or pending.get("week") != event.week or int(pending.get("expires", 0)) <= _now():
		return false
	var posted := int(Game.settings.get_value(_section(), "posted", 0))
	return posted == 0 or int(pending.time) < posted


## The race clock starts at Go. Lap one starts at the first crossing.
func finish(event: Dictionary, attempt: Dictionary, seconds: float, laps: Array) -> Dictionary:
	var time := roundi(seconds * 100.0)
	var previous := best(event)
	var result := {"time": time, "previous": previous, "best": previous}
	if attempt.is_empty() or not enabled() or attempt.get("epoch", _epoch) != _epoch or laps.size() != int(event.laps):
		return result
	if previous == 0 or time < previous:
		result.best = time
		Game.set_setting(_section() + "_best", event.week, time)
	if ended(event) or int(attempt.expires) <= _now() or (can_post(event) and time >= int(_pending().time)):
		return result
	var durations: Array[int] = []
	var first := seconds
	for lap in laps:
		first -= lap
		durations.append(roundi(lap * 1000.0))
	Game.set_setting(_section(), "pending", {
		"week": event.week, "course": event.course, "rules": RULES,
		"attempt": attempt.attempt, "expires": attempt.expires, "time": time,
		"first_ms": roundi(first * 1000.0),
		"laps_ms": durations,
	})
	return result


func remove() -> Dictionary:
	var reply := await _request("remove", {})
	if reply.get("removed") == true and has_identity():
		Game.settings.erase_section_key(_section(), "token")
		_clear_pending()
		Game.set_setting(_section(), "posted", 0)
	elif not reply.has("why"):
		return _error("unavailable")
	return reply


func post(event: Dictionary, confirmed_name: String) -> Dictionary:
	if not can_post(event):
		return _error("ended" if ended(event) else "expired")
	var payload := _pending().duplicate()
	payload.erase("expires")
	payload.name = confirmed_name
	var reply := await _request("post", payload)
	if reply.get("status") == "name_changed" and reply.get("name") is String:
		Game.set_setting(_section(), "name", reply.name)
		return {"why": "Your racing name changed. Confirm it before posting."}
	if reply.get("status") in ["posted", "slower"] and (not reply.get("mine") is Dictionary or not reply.mine.get("rank") is float or not reply.mine.get("time") is float or not reply.get("total") is float):
		return _error("unavailable")
	if reply.get("status") in ["posted", "held", "slower"]:
		if _pending().get("attempt") == payload.attempt:
			_clear_pending()
		Game.settings.set_value(_section(), "locked", true)
		Game.set_setting(_section(), "posted", int(reply.get("mine", {}).get("time", 0)))
	elif not reply.has("why"):
		return _error("unavailable")
	return reply


func post_prompt(parent: Control, event: Dictionary, done: Callable) -> void:
	if _posting or not can_post(event):
		done.call(ERRORS.ended if ended(event) else ERRORS.expired)
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Post time"
	dialog.theme = MenuStyle.theme()
	dialog.ok_button_text = "Post time"
	dialog.dialog_hide_on_ok = false
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(dialog)
	PadFocus.close_on_b(dialog)
	PadFocus.start_on_cancel(dialog)
	_prompt_text(dialog)
	if not Game.settings.get_value(_section(), "locked", false):
		var shuffle := dialog.add_button("Change name", true)
		shuffle.pressed.connect(_shuffle.bind(dialog, shuffle))
	dialog.canceled.connect(func() -> void:
		dialog.queue_free()
		if done.is_valid():
			done.call(""))
	dialog.confirmed.connect(_confirm.bind(dialog, event, done))
	dialog.popup_centered()


func _prompt_text(dialog: ConfirmationDialog) -> void:
	var name: String = Game.settings.get_value(_section(), "name", "")
	dialog.set_meta("confirmed_name", name)
	dialog.dialog_text = "Post %s as %s?\nAnyone can see your racing name and time." % [RaceHud.clock(_pending().time / 100.0), name]


func _shuffle(dialog: ConfirmationDialog, button: Button) -> void:
	button.disabled = true
	dialog.get_ok_button().disabled = true
	var result := await _request("shuffle", {})
	if result.get("name") is String and enabled():
		Game.set_setting(_section(), "name", result.name)
	if not is_instance_valid(dialog) or not dialog.visible:
		return
	button.disabled = false
	if result.get("name") is String and not _pending().is_empty():
		_prompt_text(dialog)
		dialog.get_ok_button().disabled = false
	else:
		dialog.dialog_text = result.get("why", "Couldn't change your name.")


func _confirm(dialog: ConfirmationDialog, event: Dictionary, done: Callable) -> void:
	if _posting:
		return
	_posting = true
	dialog.hide()
	dialog.queue_free()
	var reply := await post(event, dialog.get_meta("confirmed_name"))
	_posting = false
	if not done.is_valid():
		return
	if reply.has("why"):
		done.call(reply.why)
	elif reply.status == "held":
		done.call("Time held for review.")
	else:
		done.call("Rank %d of %d" % [reply.mine.rank, reply.total])
