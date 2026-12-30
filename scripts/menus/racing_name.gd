extends ConfirmationDialog

signal saved

enum Step { NAME, ISSUE, SHOW, RECOVER }
var _mode := Step.NAME
var _field := LineEdit.new()
var _notice := Label.new()
var _actions := HBoxContainer.new()
var _random_button: Button
var _choices := VBoxContainer.new()
var _busy := false


func open(settings: bool) -> void:
	theme = MenuStyle.theme()
	title = "Racing name"
	process_mode = Node.PROCESS_MODE_ALWAYS
	dialog_hide_on_ok = false
	ok_button_text = "Save name"
	PadFocus.close_on_b(self)
	PadFocus.start_on_cancel(self)
	canceled.connect(queue_free)
	confirmed.connect(_submit)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 510
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.placeholder_text = "Racing name"
	_field.max_length = maxi(16, Game.weekly.racing_name().length())
	_field.text = Game.weekly.proposed_name()
	PadKeyboard.attach(_field)
	row.add_child(_field)
	_random_button = MenuStyle.link("Random", _random)
	row.add_child(_random_button)
	_notice.theme_type_variation = "NoteLabel"
	# The dialog measures wrapped text before the container lays out its children.
	_notice.size.x = box.custom_minimum_size.x
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_notice)
	_notice.text = "You can change your public name once a week."
	var until := Game.weekly.rename_at()
	if until > 0:
		_field.text = Game.weekly.racing_name()
		_field.editable = false
		_random_button.hide()
		_notice.text = "Next change on %s UTC." % Time.get_datetime_string_from_unix_time(until, true).left(16)
		get_ok_button().hide()
		get_cancel_button().text = "Close"
	box.add_child(_choices)
	box.add_child(_actions)
	_actions.visible = settings
	if settings:
		if Game.weekly.has_identity():
			_actions.add_child(MenuStyle.link("Get recovery code", _switch.bind(Step.ISSUE)))
		_actions.add_child(MenuStyle.link("Use code", _switch.bind(Step.RECOVER)))
	popup_centered()


func _switch(step: Step) -> void:
	if _busy:
		return
	_mode = step
	title = "Recovery code"
	_choices.hide()
	_actions.hide()
	_random_button.hide()
	_field.text = ""
	_field.max_length = 64
	get_cancel_button().text = "Cancel"
	get_ok_button().show()
	if step == Step.ISSUE:
		_field.hide()
		ok_button_text = "Get code"
		_notice.text = "A new code replaces your previous code."
	else:
		_field.editable = true
		_field.placeholder_text = "Recovery code"
		_field.secret = true
		ok_button_text = "Recover"
		_notice.text = "This device will take over the recovered name and times."
		if Game.weekly.has_identity():
			_notice.text += "\nSave a code for your current name first or you may lose access."
	reset_size()
	get_cancel_button().grab_focus()


func _random() -> void:
	if _busy:
		return
	_set_busy(true)
	var reply := await Game.weekly._request("name", {"suggest": true})
	if not visible:
		return
	_set_busy(false)
	if reply.has("name"):
		_pick(reply.name)
	else:
		_notice.text = reply.get("why", "Couldn't get a name.")


func _pick(value: String) -> void:
	_field.text = value
	_choices.hide()
	_notice.text = "You can change your public name once a week."
	reset_size()
	get_ok_button().grab_focus()


func _set_busy(value: bool) -> void:
	_busy = value
	_random_button.disabled = value
	get_ok_button().disabled = value
	_field.editable = not value
	_choices.visible = false


func _submit() -> void:
	if _busy:
		return
	if _mode == Step.SHOW:
		queue_free()
		return
	_set_busy(true)
	var reply: Dictionary
	match _mode:
		Step.NAME:
			reply = await Game.weekly.claim_name(_field.text)
		Step.RECOVER:
			reply = await Game.weekly.recover(_field.text)
		Step.ISSUE:
			reply = await Game.weekly._request("code", {})
	if not visible:
		return
	_set_busy(false)
	if reply.has("why"):
		_notice.text = reply.why
	elif reply.get("taken") == true:
		_notice.text = "That name is taken. Try another."
		for old in _choices.get_children():
			_choices.remove_child(old)
			old.queue_free()
		for suggestion in reply.suggestions:
			_choices.add_child(MenuStyle.link(suggestion, _pick.bind(suggestion)))
		_choices.show()
	elif _mode == Step.ISSUE:
		if not reply.get("code") is String:
			_notice.text = "Couldn't get a recovery code."
			return
		_mode = Step.SHOW
		_notice.text = "Keep this one-use code private. It gives access to your racing name and times."
		var code: String = reply.code
		_notice.text += "\n\n" + code.left(19) + "\n" + code.right(19)
		_notice.get_parent().add_child(MenuStyle.link("Copy code", func() -> void: DisplayServer.clipboard_set(code)))
		get_cancel_button().hide()
		ok_button_text = "Done"
		get_ok_button().grab_focus()
	else:
		hide()
		saved.emit()
		queue_free()
		return
	reset_size()
