class_name ShareWindow
extends PopupPanel

## Sends a design to someone else, as a share code to paste in a
## message or as a file (see Sharing). On a phone both go through Android's
## share sheet. Elsewhere the code's copied, and the file's downloaded (the
## web) or saved where you pick (a computer).

var data: Dictionary
var _said: Label


func _init(what: Dictionary) -> void:
	data = what.duplicate(true)


func _ready() -> void:
	theme = MenuStyle.theme()
	# It stays open while Android's share sheet or file picker is in front,
	# and closes with Close. Nothing behind it can be tapped meanwhile.
	popup_window = false
	exclusive = true
	PadFocus.close_on_b(self)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(480.0, 0.0)
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	var payload := Sharing.data_of(data)
	column.add_child(MenuStyle.heading("Share %s" % str(payload.get("name", "this"))))
	var title := "Share %s" % str(payload.get("name", ""))
	var output := Sharing.outgoing(data)
	if output.message != "":
		if ShareSheet.can_send_text():
			column.add_child(MenuStyle.button("Send the code", func() -> void: _say(ShareSheet.send_text(output.message, title))))
		column.add_child(MenuStyle.button("Copy the code", func() -> void: _say(ShareSheet.copy(output.message))))
	if output.file != "":
		var file_words := "Send the file" if Game.plugin.has() else "Download the file" if OS.has_feature("web") else "Save the file"
		column.add_child(MenuStyle.button(file_words, func() -> void:
			_say(ShareSheet.send_file(Sharing.file_name_for(data), output.file, title, self))))
	if output.message == "" or output.file == "":
		var warning := Label.new()
		warning.theme_type_variation = "DangerLabel"
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if output.message != "":
			warning.text = "The file is over 3 MB. Share the code instead."
		elif output.file != "":
			warning.text = "The code is over 3 MB. Share the file instead."
		else:
			warning.text = "Over the 3 MB limit. Try sharing fewer courses." if Sharing.kind_of(data) == Sharing.CUP else "Over the 3 MB limit. Try a smaller design."
		column.add_child(warning)
	_said = Label.new()
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_said.theme_type_variation = "AccentLabel"
	column.add_child(_said)
	column.add_child(MenuStyle.link("Close", hide, "close"))
	popup_hide.connect(queue_free)


func _say(text: String) -> void:
	_said.text = text


## Opens a share window for this design over `parent`.
static func open(what: Dictionary, parent: Node) -> ShareWindow:
	var window := ShareWindow.new(what)
	parent.add_child(window)
	window.popup_centered()
	PadFocus.focus_first(window)
	return window
