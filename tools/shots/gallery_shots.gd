extends Node

## Takes Browse online into FOLDER as gallery-<what>-<width>x<height>.png:
## every tab, a big post open with a thing picked, a search, and the list
## loading, empty and out of reach. It browses a made-up gallery served from
## this computer, or another with --gallery-url. Use a separate XDG_DATA_HOME.
##   DISPLAY=:0 tools/godot/Godot_v4.7.2-stable_linux.x86_64 --windowed --path . res://tools/shots/gallery_shots.tscn -- FOLDER 1280 720

const TITLES := ["Weekend racers", "Mountain pack with a really long name for a post", "First try", "Club night", "Rainy day", "Holiday builds", "Speed week", "Odds and ends"]
const PEOPLE := ["Lee", "Sam", "Pat", "SomebodyWithALongName42", "Kim", "Zed", "Jo", "Fay"]

var folder := "res://build/shots"
var size := Vector2i(1280, 720)
var served := ""
var pid := -1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and not args[0].begins_with("--"):
		folder = args[0]
	if args.size() >= 3 and args[1].is_valid_int():
		size = Vector2i(int(args[1]), int(args[2]))
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().mode = Window.MODE_WINDOWED
	await _frames(5)
	get_window().size = size
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	await _frames(10)
	if not args.has("--gallery-url"):
		await _serve()
	Game.show_gallery(Sharing.DRIVER)
	var menu: GalleryMenu = Game._screen
	while not menu._loaded and menu._status.text == "":
		await get_tree().process_frame
	await _take("drivers")
	var biggest: Dictionary = menu._shown_posts[0]
	for post in menu._shown_posts:
		if GalleryMenu._count_of(post, Sharing.DRIVER) > GalleryMenu._count_of(biggest, Sharing.DRIVER):
			biggest = post
	menu._pick(biggest.id)
	await _take("drivers-post", 6.0)
	menu._select(menu._things[1].item.file)
	await _take("drivers-picked")
	menu._close_post()
	for which in [Sharing.KART, Sharing.COURSE, Sharing.CUP]:
		menu._tab(which)
		await _take(which + "s", 5.0)
	menu._tab(Sharing.COURSE)
	menu._pick(menu._shown_posts[0].id)
	menu._select(menu._things[0].item.file)
	await _take("courses-picked")
	menu._close_post()
	menu._search.text = "nothing like this"
	menu._search.text_changed.emit(menu._search.text)
	await _take("search")
	if pid > 0:
		await _states()
		OS.kill(pid)
	get_tree().quit()


## The list with no posts, waiting on a server that never answers, and with
## no server there.
func _states() -> void:
	var index := FileAccess.get_file_as_string(served.path_join("index.json"))
	_put("index.json", JSON.stringify({"version": 2, "posts": []}))
	Game.show_gallery()
	await _take("empty")
	_put("index.json", index)
	var silent := TCPServer.new()
	silent.listen(0, "127.0.0.1")
	GalleryMenu.url_override = "http://127.0.0.1:%d/" % silent.get_local_port()
	Game.show_gallery()
	await _take("loading")
	silent.stop()
	Game.show_menu()
	Game.show_gallery()
	await _take("error")


## Serves a made-up gallery of the game's own courses, cups, karts and
## drivers under other names.
func _serve() -> void:
	served = OS.get_user_data_dir().path_join("made_up_gallery")
	DirAccess.make_dir_recursive_absolute(served.path_join("items"))
	var stock := {
		Sharing.COURSE: Tracks.all().map(func(id): return CourseDesign.load_file(Tracks.path_of(id)).to_dict()),
		Sharing.KART: Game.stock_keys().map(func(key): return Game.stock_kart(key).to_dict()),
		Sharing.DRIVER: Array(DirAccess.get_files_at(Game.ROSTER)).filter(func(f): return f.ends_with(".json")).map(func(f): return CharacterDesign.load_file(Game.ROSTER.path_join(f)).to_dict()),
		Sharing.CUP: [],
	}
	for i in 8:
		var cup := CupDesign.new()
		cup.name = "Made up cup"
		for k in 4:
			cup.races.append({"from": "", "course": stock[Sharing.COURSE][(i * 4 + k) % stock[Sharing.COURSE].size()]})
		stock[Sharing.CUP].append(cup.to_dict())
	var posts := []
	for i in TITLES.size():
		var items := []
		for kind in stock:
			for k in (18 if i == 1 and kind == Sharing.DRIVER else 1 + (i + k_of(kind)) % 3):
				var data: Dictionary = stock[kind][(i * 5 + k) % stock[kind].size()].duplicate(true)
				data.name = "%s %d" % [["Zippy", "The very long named one", "Old faithful", "Bluebird"][(i + k) % 4], k + 1]
				var file := "items/%s_%d_%d.json" % [kind, i, k]
				_put(file, Sharing.file_for(Sharing.envelope_for(kind, data)))
				items.append({"kind": kind, "name": data.name, "about": "Built over a weekend, best with a light driver and no items on. Tell me how it goes for you and what you'd change about it." if k == 1 else "", "game": "99.0.0" if k == 2 else "1.0.0", "file": file, "size": 100})
		posts.append({"id": "p%d" % i, "title": TITLES[i], "by": PEOPLE[i], "posted": "2026-12-%02dT10:00:00Z" % (20 - i), "items": items})
	_put("index.json", JSON.stringify({"version": 2, "posts": posts}))
	var port := 20000 + randi() % 30000
	pid = OS.create_process("python3", ["-m", "http.server", str(port), "--bind", "127.0.0.1", "--directory", served])
	GalleryMenu.url_override = "http://127.0.0.1:%d/" % port
	await get_tree().create_timer(2.0).timeout


static func k_of(kind: String) -> int:
	return GalleryMenu.KINDS.find(kind)


func _put(name: String, text: String) -> void:
	FileAccess.open(served.path_join(name), FileAccess.WRITE).store_string(text)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Waits for the files and pictures to come in, then saves the screen.
func _take(name: String, seconds := 3.0) -> void:
	await get_tree().create_timer(seconds).timeout
	for i in 3:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("gallery-%s-%dx%d.png" % [name, size.x, size.y]))
