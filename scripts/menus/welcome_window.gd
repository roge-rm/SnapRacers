class_name WelcomeWindow
extends PopupPanel

## The welcome shown the first time the main menu opens.

const WIDTH := 560.0

var button: Button


func _ready() -> void:
	theme = MenuStyle.theme()
	# It only closes with its button, Back or B, never on losing focus.
	popup_window = false
	exclusive = true
	PadFocus.close_on_b(self)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(WIDTH, 0.0)
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	column.add_child(MenuStyle.heading("Welcome to SnapRacers"))
	var text := Label.new()
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.text = "Build karts from bricks in the garage, then race the AI in the Grand Prix cups.\nRace a friend on the same screen or online, or make your own courses."
	text.custom_minimum_size.x = WIDTH
	column.add_child(text)
	button = MenuStyle.button("Let's race", hide)
	column.add_child(button)
	popup_hide.connect(queue_free)


## Opens it over `parent`, clear of any camera hole.
static func open(parent: Node) -> void:
	var window := WelcomeWindow.new()
	parent.add_child(window)
	window.popup_centered(Vector2i(1, 1))
	# Once the text has wrapped, shrink to fit and centre again.
	await parent.get_tree().process_frame
	window.reset_size()
	window.move_to_center()
	var rect := Rect2(window.position, window.size)
	for hole in SafeArea.holes_in(parent.get_viewport()):
		var clear := hole.grow(SafeArea.CLEAR)
		if rect.intersects(clear):
			window.position.y = int(clear.end.y)
			rect = Rect2(window.position, window.size)
	PadFocus.focus_first.call_deferred(window)
	if not PadFocus.using_pad:
		window.button.grab_focus.call_deferred()
