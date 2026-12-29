extends Node

## Rebuild after changing a shipped course, cup colour or outline drawing.
##   DISPLAY=:0 godot --windowed --path . res://tools/shots/cup_outlines.tscn
## Import the PNG before checking the cup pages.

const TILE := Vector2i(144, 128)
const COLUMNS := 12


func _ready() -> void:
	var jobs := []
	var index := {}
	for cup in GrandPrix.cups():
		var tint := Color(cup.colour).lightened(0.3)
		for id in cup.tracks:
			var path := Tracks.path_of(id)
			var at := Vector2i(jobs.size() % COLUMNS, jobs.size() / COLUMNS) * TILE
			index[id] = [at.x, at.y, FileAccess.get_md5(path), tint.to_html()]
			jobs.append([CourseOutline.of(path), tint, Vector2(at)])
	var sheet := SubViewport.new()
	sheet.transparent_bg = true
	sheet.disable_3d = true
	sheet.size = TILE * Vector2i(COLUMNS, ceili(jobs.size() / float(COLUMNS)))
	var painter := Node2D.new()
	painter.draw.connect(func() -> void:
		for job in jobs:
			CourseOutlineView._paint(painter, job[0], Vector2(TILE) / 2.0, 2.0, CupGrid.ROAD, job[1], job[2]))
	sheet.add_child(painter)
	add_child(sheet)
	sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := sheet.get_texture().get_image()
	if image.save_png("res://art/ui/cup_outlines.png") != OK:
		get_tree().quit(1)
		return
	var file := FileAccess.open("res://data/cup_outlines.json", FileAccess.WRITE)
	if file == null:
		get_tree().quit(1)
		return
	file.store_line(JSON.stringify({"width": TILE.x, "height": TILE.y, "courses": index}))
	file.close()
	print("Saved %d outlines" % jobs.size())
	get_tree().quit()
