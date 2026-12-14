extends Node

## Times the picture cards in Your creations and Browse online: milliseconds
## from opening a screen until every card in view shows its picture. Each tab
## is opened from the title screen, then all of them again in the same run.
## Needs the GPU, so run it on the desktop, with its own XDG_DATA_HOME:
##   DISPLAY=:0 XDG_DATA_HOME=build/creations/timing tools/godot/Godot_v4.7.2-stable_linux.x86_64 --windowed --path . res://tools/shots/picture_timing.tscn -- LOG LABEL --gallery-url http://127.0.0.1:PORT/
## With --seed it saves 8 cups, courses, karts and drivers and quits once the
## title screen's up. With --forget it deletes the saved pictures first, with
## --only "creations cup" (say) it times only that screen, with --trace it
## prints what changes each frame, and with --shots FOLDER it saves a picture
## of each Your creations tab. With --title SECONDS it only stays on the title
## screen that long and logs its worst frame.

const KINDS := [Sharing.CUP, Sharing.COURSE, Sharing.KART, Sharing.DRIVER]
const EACH := 8
## The longest a screen's given, in milliseconds.
const LONGEST := 20000
## Time on the title screen before the first screen opens, and between screens.
const IDLE := 2.0
const BETWEEN := 0.5

var log_path := ""
var label := ""
var lines: Array[String] = []
var trace := false
## A folder to save a picture of each Your creations tab in, with --shots.
var shots := ""
var _last_trace := ""
## The longest frame since _worst_from, in microseconds.
var _worst := 0
var _frame_at := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	log_path = args[0] if args.size() > 0 else "res://build/picture_timing.log"
	label = args[1] if args.size() > 1 else "run"
	trace = "--trace" in args
	if "--shots" in args:
		shots = args[args.find("--shots") + 1]
	if "--forget" in args:
		_forget("user://pictures")
	if "--seed" in args:
		_seed()
	Game.settings.set_value("app", "welcomed", true)
	get_window().mode = Window.MODE_WINDOWED
	for i in 5:
		await get_tree().process_frame
	get_window().size = Vector2i(1280, 720)
	var host := Node.new()
	add_child(host)
	Game.start(host)
	while not Game._screen is MainMenu:
		await get_tree().process_frame
	var title := float(args[args.find("--title") + 1]) if "--title" in args else 0.0
	_worst = 0
	await get_tree().create_timer(title if title > 0.0 else IDLE).timeout
	var worst := "%s\ttitle\tworst frame %.0fs\t%.1f" % [label, title if title > 0.0 else IDLE, _worst / 1000.0]
	print("TIMING " + worst)
	lines.append(worst)
	if "--seed" in args or title > 0.0:
		if title > 0.0:
			_write()
		get_tree().quit()
		return
	var only := args[args.find("--only") + 1] if "--only" in args else ""
	for pass_name in ["open", "reopen"]:
		for kind in KINDS:
			if only == "" or only == "creations " + kind:
				await _creations(kind, pass_name)
		for kind in KINDS:
			if only == "" or only == "gallery " + kind:
				await _gallery(kind, pass_name)
	_write()
	get_tree().quit()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _frame_at > 0:
		_worst = maxi(_worst, now - _frame_at)
	_frame_at = now


func _write() -> void:
	var file := FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
	if file != null:
		file.seek_end()
		for line in lines:
			file.store_line(line)
		file.close()


## Logs how long a screen took, how many of its cards were ready and its
## worst frame in milliseconds.
func _note(screen: String, pass_name: String, ms: int, ready: int, total: int) -> void:
	var line := "%s\t%s\t%s\t%s\t%d/%d\tworst %.0f" % [label, pass_name, screen, str(ms) if ready == total else "over %d" % ms, ready, total, maxi(_worst, Time.get_ticks_usec() - _frame_at) / 1000.0]
	print("TIMING " + line)
	lines.append(line)


func _creations(kind: String, pass_name: String) -> void:
	Game.show_menu()
	await get_tree().create_timer(BETWEEN).timeout
	var from := Time.get_ticks_msec()
	Game.show_creations(kind)
	var menu: CreationsMenu = Game._screen
	var got := await _wait(menu._list_scroll, from)
	_note("creations " + kind, pass_name, Time.get_ticks_msec() - from, got[0], got[1])
	if shots != "" and pass_name == "open":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join("timing-creations-%s.png" % kind))


func _gallery(kind: String, pass_name: String) -> void:
	Game.show_menu()
	await get_tree().create_timer(BETWEEN).timeout
	var from := Time.get_ticks_msec()
	Game.show_gallery(kind)
	var menu: GalleryMenu = Game._screen
	while not menu._loaded and menu._status.text == "" and Time.get_ticks_msec() - from < LONGEST:
		await get_tree().process_frame
	if menu._shown_posts.is_empty():
		return
	var got := await _wait(menu._grid, from)
	_note("gallery " + kind, pass_name, Time.get_ticks_msec() - from, got[0], got[1])
	# The post with the most of this kind.
	var biggest: Dictionary = menu._shown_posts[0]
	for post in menu._shown_posts:
		if GalleryMenu._count_of(post, kind) > GalleryMenu._count_of(biggest, kind):
			biggest = post
	await get_tree().create_timer(BETWEEN).timeout
	from = Time.get_ticks_msec()
	menu._pick(biggest.id)
	got = await _wait(menu._grid, from)
	_note("gallery %s post" % kind, pass_name, Time.get_ticks_msec() - from, got[0], got[1])


## Waits for every card in view to have its picture; gives back [ready, total].
func _wait(grid: PictureGrid, from: int) -> Array:
	var counts := [0, 0]
	_worst = 0
	while Time.get_ticks_msec() - from < LONGEST:
		await get_tree().process_frame
		if grid.cards.is_empty():
			continue
		counts = [0, 0]
		if trace:
			_trace(grid, from)
		for card in grid.cards:
			if card.size.x <= 0.0 or not grid.in_view(card):
				continue
			counts[1] += 1
			if _has_picture(PictureGrid.picture_of(card)):
				counts[0] += 1
		if counts[1] > 0 and counts[0] == counts[1]:
			break
	return counts


## A picture's there once it has a texture, or every course outline on it is
## drawn from its picture.
static func _has_picture(picture: TextureRect) -> bool:
	if picture.texture != null:
		return true
	var views := picture.find_children("*", "CourseOutlineView", true, false)
	if views.is_empty():
		return false
	return views.all(func(view: CourseOutlineView) -> bool: return view._held != "")


## Prints what's changed this frame, for finding what's slow.
func _trace(grid: PictureGrid, from: int) -> void:
	var menu = Game._screen
	var views := grid.find_children("*", "CourseOutlineView", true, false)
	var worked := views.filter(func(v): return not v._outline.is_empty()).size()
	var held := views.filter(func(v): return v._held != "").size()
	var textures := grid.cards.filter(func(c): return PictureGrid.picture_of(c).texture != null).size()
	var line := "views %d worked %d held %d textures %d pending %d" % [views.size(), worked, held, textures, grid._pending.size()]
	if menu is GalleryMenu:
		line += " loaded %s cache %d fetching %d" % [menu._loaded, menu._cache.size(), menu._fetching.size()]
	if line != _last_trace:
		_last_trace = line
		print("TRACE %d %s" % [Time.get_ticks_msec() - from, line])


static func _forget(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder):
		_forget(folder.path_join(sub))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


## Saves EACH of every kind, from the game's own courses, karts and drivers.
func _seed() -> void:
	var tracks := Array(DirAccess.get_files_at(Tracks.FOLDER)).filter(func(f: String) -> bool: return f.ends_with(".json"))
	tracks.sort()
	var courses: Array[String] = []
	for i in EACH:
		var data = JSON.parse_string(FileAccess.get_file_as_string(Tracks.FOLDER.path_join(tracks[i * 3])))
		data.name = "My course %d" % (i + 1)
		var path := Sharing.path_for(Sharing.COURSE, data.name)
		_put(path, data)
		courses.append(path)
	for i in EACH:
		var cup := CupDesign.new()
		cup.name = "My cup %d" % (i + 1)
		for k in 4:
			# Half from your courses, half from the game's.
			if k % 2 == 0:
				cup.add(courses[(i + k) % EACH])
			else:
				cup.add(Tracks.FOLDER.path_join(tracks[(i * 4 + k) % tracks.size()]))
		_put(Sharing.path_for(Sharing.CUP, cup.name), cup.to_dict())
	var keys := Game.stock_keys()
	for i in EACH:
		var kart := Game.stock_kart(keys[i]).to_dict()
		kart.name = "My kart %d" % (i + 1)
		_put(Sharing.path_for(Sharing.KART, kart.name), kart)
	var drivers := Array(DirAccess.get_files_at(Game.ROSTER)).filter(func(f: String) -> bool: return f.ends_with(".json"))
	for i in EACH:
		var driver = JSON.parse_string(FileAccess.get_file_as_string(Game.ROSTER.path_join(drivers[i])))
		driver.name = "My driver %d" % (i + 1)
		_put(Sharing.path_for(Sharing.DRIVER, driver.name), driver)


static func _put(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
