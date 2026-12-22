class_name CupPicture
extends GridContainer

## A cup's first four course outlines in a 2x2, or fewer if it has fewer.
## The game's own courses are drawn from their files, and yours from the copy
## in the cup.

const GAP := 4
const SHOWN := 4


func _init(cup: CupDesign, tint := MenuStyle.ACCENT) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var races := cup.races.slice(0, SHOWN)
	columns = 1 if races.size() < 2 else 2
	add_theme_constant_override("h_separation", GAP)
	add_theme_constant_override("v_separation", GAP)
	for race in races:
		var from := str(race.from)
		var view := CourseOutlineView.new(from, tint) if from.begins_with(Tracks.FOLDER) and FileAccess.file_exists(from) else CourseOutlineView.of_data(race.course, tint)
		view.thickness = 2.6 if races.size() > 1 else 3.0
		view.size_flags_horizontal = SIZE_EXPAND_FILL
		view.size_flags_vertical = SIZE_EXPAND_FILL
		add_child(view)
