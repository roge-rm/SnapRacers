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
	var heading := MenuStyle.heading("Welcome to SnapRacers")
	(heading.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	# Broken by hand so the lines come out about the same length.
	var text := Label.new()
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.text = "\n".join([
		"Build and race karts made from bricks.",
		"Race computer locally or online",
		"against computer players or other people.",
		"Make your own courses, cups, and drivers,",
		"share with friends and import theirs too.",
	])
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
