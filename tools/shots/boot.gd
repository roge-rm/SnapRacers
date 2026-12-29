extends Node

## Rebuild after changing the splash layout or logo.
##   DISPLAY=:0 godot --windowed --path . res://tools/shots/boot.tscn
## Use Skip for boot.png. Godot already exports the raw splash PNG.


func _ready() -> void:
	var view := SubViewport.new()
	view.disable_3d = true
	view.size = Vector2i(1280, 720)
	add_child(view)
	var cover := Control.new()
	view.add_child(cover)
	var column := MenuStyle.screen(cover)
	column.add_child(MenuStyle.title())

	# Keep the space SplashScreen uses for progress so the logo stays put.
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 36.0)
	column.add_child(gap)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 8.0)
	bar.modulate.a = 0.0
	column.add_child(bar)
	var status := Label.new()
	status.theme_type_variation = "NoteLabel"
	status.text = " "
	status.modulate.a = 0.0
	column.add_child(status)

	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	if image.save_png("res://art/ui/boot.png") != OK:
		get_tree().quit(1)
		return
	get_tree().quit()
