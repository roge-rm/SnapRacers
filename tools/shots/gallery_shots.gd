extends Node

## Takes Browse online into FOLDER: the Drivers tab's post cards, its biggest
## post open, the Karts, Courses and Cups tabs and a search, at 1280 x 720. Give it a
## gallery to browse, like a local copy served with python3 -m http.server.
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --windowed --path . res://tools/shots/gallery_shots.tscn -- FOLDER --gallery-url http://127.0.0.1:PORT/

var folder := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if not args.is_empty() and not args[0].begins_with("--") else "res://build/shots"
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().mode = Window.MODE_WINDOWED
	for i in 5:
		await get_tree().process_frame
	get_window().size = Vector2i(1280, 720)
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	for i in 10:
		await get_tree().process_frame
	Game.show_gallery(Sharing.DRIVER)
	var menu: GalleryMenu = Game._screen
	while not menu._loaded and menu._status.text == "":
		await get_tree().process_frame
	await _take("gallery-drivers")
	var biggest: Dictionary = menu._shown_posts[0]
	for post in menu._shown_posts:
		if GalleryMenu._count_of(post, Sharing.DRIVER) > GalleryMenu._count_of(biggest, Sharing.DRIVER):
			biggest = post
	menu._pick(biggest.id)
	await _take("gallery-drivers-post", 6.0)
	menu._close_post()
	menu._tab(Sharing.KART)
	await _take("gallery-karts", 6.0)
	menu._tab(Sharing.COURSE)
	await _take("gallery-courses")
	menu._tab(Sharing.CUP)
	await _take("gallery-cups")
	menu._search.text = "star"
	menu._search.text_changed.emit(menu._search.text)
	await _take("gallery-search")
	get_tree().quit()


## Waits for the files and pictures to come in, then saves the screen.
func _take(name: String, seconds := 3.0) -> void:
	await get_tree().create_timer(seconds).timeout
	for i in 3:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(name + ".png"))
