extends Node

## Browse online against a fake gallery served from a local folder.

var failures := 0
var host: Node
var pid := -1
var port := 0
var folder := ""
var tag := str(Time.get_ticks_usec())


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n := 3) -> void:
	for i in n:
		await get_tree().process_frame


func until(condition: Callable, seconds := 10.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true


func screen() -> Node:
	return host.get_child(host.get_child_count() - 1)


func put(name: String, text: String) -> void:
	var file := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func item(id: String, kind: String, data: Dictionary, posted: String, game: String) -> Dictionary:
	put("items/%s.json" % id, Sharing.file_for(Sharing.envelope_for(kind, data)))
	return {"id": id, "kind": kind, "name": data.name, "about": "About " + id, "by": "Pat", "posted": posted, "added": posted, "game": game, "file": "items/%s.json" % id, "size": 100}


func _ready() -> void:
	if not OS.get_user_data_dir().begins_with(ProjectSettings.globalize_path("res://build/creations/")):
		push_error("Set XDG_DATA_HOME to an isolated folder inside build/creations.")
		get_tree().quit(1)
		return
	folder = OS.get_user_data_dir().path_join("fake_gallery")
	DirAccess.make_dir_recursive_absolute(folder.path_join("items"))
	var split := CourseDesign.load_file("res://tests/data/split_course.json")
	split.name = "Gallery course " + tag
	var newer := CourseDesign.load_file("res://tests/data/split_course.json")
	newer.name = "Gallery newer " + tag
	var cup := CupDesign.new()
	cup.name = "Gallery cup " + tag
	cup.add(Tracks.path_of("lemon_lake"))
	cup.races.append({"from": "", "course": split.to_dict()})
	var kart := KartDesign.new()
	kart.name = "Gallery kart " + tag
	kart.parts.append(KartDesign.grid_entry("brick_2x2", Vector3i(8, 3, 10), 0, Color("#cd2345")))
	var driver := CharacterDesign.load_file("%s/racer.json" % Game.ROSTER)
	driver.name = "Gallery driver " + tag
	var items := [
		item("1", Sharing.COURSE, split.to_dict(), "2026-12-01T10:00:00Z", "1.0.0"),
		item("2", Sharing.COURSE, newer.to_dict(), "2026-12-05T10:00:00Z", "99.0.0"),
		item("3", Sharing.CUP, cup.to_dict(), "2026-12-03T10:00:00Z", "1.0.0"),
		item("4", Sharing.KART, kart.to_dict(), "2026-12-04T10:00:00Z", "1.0.0"),
		item("5", Sharing.DRIVER, driver.to_dict(), "2026-12-02T10:00:00Z", "1.0.0"),
	]
	put("index.json", JSON.stringify({"version": 1, "items": items}))
	port = 20000 + randi() % 30000
	pid = OS.create_process("python3", ["-m", "http.server", str(port), "--bind", "127.0.0.1", "--directory", folder])
	check(pid > 0, "the fake gallery server starts")
	await _wait_for_server()
	GalleryMenu.url_override = "http://127.0.0.1:%d/" % port
	PadFocus.using_pad = true
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	await frames()
	await _run()
	if pid > 0:
		OS.kill(pid)
	var any := false
	for kind in Sharing.KINDS:
		for path in Sharing.saved_paths(kind):
			if path.contains(tag):
				DirAccess.remove_absolute(path)
				any = true
	check(any, "downloaded designs were saved")
	print("All gallery menu checks passed." if failures == 0 else "%d gallery menu checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _wait_for_server() -> void:
	# Time runs fast under --fixed-fps, so wait by the real clock.
	var end := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < end:
		var request := HTTPRequest.new()
		add_child(request)
		if request.request("http://127.0.0.1:%d/index.json" % port) == OK:
			var result: Array = await request.request_completed
			if result[0] == HTTPRequest.RESULT_SUCCESS:
				request.queue_free()
				return
		request.queue_free()
		OS.delay_msec(100)
		await get_tree().process_frame


func _run() -> void:
	Game.show_creations()
	await frames()
	var creations: CreationsMenu = screen()
	var browse: Button = creations.find_children("*", "Button", true, false).filter(func(b): return b.text == "Browse online")[0]
	browse.pressed.emit()
	await frames()
	var menu: GalleryMenu = screen()
	check(menu is GalleryMenu, "Browse online opens from Your creations")
	if not menu._loaded:
		menu._tab(Sharing.CUP)
		check(_list_text(menu) == "Loading...", "switching tabs while loading still says Loading")
		menu._tab(Sharing.COURSE)
	check(await until(func(): return menu._loaded), "the list loads")
	check(menu._items.size() == 2 and menu._rows.size() == 2, "Courses lists the two courses")
	check(menu._items[0].id == "2" and menu._items[1].id == "1", "newest first")
	check(menu._rows[0].text.contains("Pat") and menu._rows[0].text.contains("2026-12-05"), "a row has name, by and date")
	menu._tab(Sharing.CUP)
	check(menu._items.size() == 1 and menu._items[0].id == "3", "Cups lists just the cup")
	menu._tab(Sharing.KART)
	check(menu._items.size() == 1 and menu._items[0].id == "4", "Karts lists just the kart")
	menu._tab(Sharing.DRIVER)
	check(menu._items.size() == 1 and menu._items[0].id == "5", "Drivers lists just the driver")
	menu._tab(Sharing.COURSE)
	# The newer game's course is first and can't be downloaded.
	check(menu.selected == "2" and menu._download.disabled and menu._status.text == "Needs SnapRacers 99.0.0", "a newer game's item says what it needs and disables Download")
	menu._select("1")
	check(await until(func(): return menu._shown.has("data")), "a selected course is fetched")
	check(not menu._download.disabled and menu._outline.visible, "Download is ready and the course is shown")
	var before := Sharing.saved_paths(Sharing.COURSE).size()
	menu._start_download()
	check(Sharing.saved_paths(Sharing.COURSE).size() == before + 1 and menu._download.disabled, "Download adds the course once")
	menu._select("2")
	menu._select("1")
	await until(func(): return menu._shown.has("data"))
	check(menu._download.disabled and menu._status.text == "You have this already.", "the second time says you have it")
	check(Sharing.saved_paths(Sharing.COURSE).size() == before + 1, "nothing was added twice")
	for pair in [[Sharing.CUP, "3"], [Sharing.KART, "4"], [Sharing.DRIVER, "5"]]:
		menu._tab(pair[0])
		await until(func(): return menu._shown.has("data"))
		var count := Sharing.saved_paths(pair[0]).size()
		menu._start_download()
		check(Sharing.saved_paths(pair[0]).size() == count + 1, "a %s downloads" % pair[0])
	menu.go_back()
	await frames()
	check(screen() is CreationsMenu and screen().kind == Sharing.DRIVER, "Back returns to Your creations on that tab")
	var back: CreationsMenu = screen()
	check(back._entries.any(func(e): return e.name.contains(tag)), "Your creations shows the download")
	# The server being down.
	OS.kill(pid)
	pid = -1
	OS.delay_msec(300)
	Game.show_gallery()
	await frames()
	var down: GalleryMenu = screen()
	check(await until(func(): return down._retry.visible), "a server that's down shows Try again")
	check(down._status.text != "" and down._items.is_empty(), "with one short line and no list")
	var error := down._status.text
	down._tab(Sharing.KART)
	check(down._status.text == error and _list_text(down) == "", "switching tabs keeps the error")
	down._tab(Sharing.COURSE)
	down._retry.grab_focus()
	pid = OS.create_process("python3", ["-m", "http.server", str(port), "--bind", "127.0.0.1", "--directory", folder])
	await _wait_for_server()
	down._retry.pressed.emit()
	var back_up: bool = await until(func(): return down._loaded)
	check(back_up, "Try again loads once it's back")
	await frames()
	var focused := down.get_viewport().gui_get_focus_owner()
	check(not down._rows.is_empty() and focused == down._rows[0], "focus moves to the first item after Try again")


func _list_text(menu: GalleryMenu) -> String:
	var texts: Array[String] = []
	for child in menu._list.get_children():
		if child is Label and not child.is_queued_for_deletion():
			texts.append(child.text)
	return " ".join(texts)
