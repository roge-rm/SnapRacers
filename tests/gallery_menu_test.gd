extends Node

## Browse online against a fake gallery served from a local folder.

var failures := 0
var host: Node
var pid := -1
var port := 0
var folder := ""
var tag := str(Time.get_ticks_usec())
var drivers := []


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


func thing(id: String, kind: String, data: Dictionary, game: String) -> Dictionary:
	put("items/%s.json" % id, Sharing.file_for(Sharing.envelope_for(kind, data)))
	return {"kind": kind, "name": data.name, "about": "About " + id, "game": game, "file": "items/%s.json" % id, "size": 100}


func post(id: String, title: String, by: String, posted: String, items: Array) -> Dictionary:
	return {"id": id, "title": title, "by": by, "posted": posted, "added": posted, "items": items}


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

	for i in 24:
		var d := driver.to_dict()
		d.name = "Gallery driver %d %s" % [i, tag]
		d.torso.color = "#%02x%02x%02x" % [i * 10, 200 - i * 5, 40 + i * 3]
		drivers.append(thing("d%d" % i, Sharing.DRIVER, d, "99.0.0" if i == 23 else "1.0.0"))
	var single := driver.to_dict()
	single.name = "Gallery solo " + tag
	var posts := [
		post("p3", "Drivers galore", "Lee", "2026-12-06T10:00:00Z", drivers),
		post("p2", "Mixed bag", "Sam", "2026-12-05T10:00:00Z", [
			thing("3", Sharing.CUP, cup.to_dict(), "1.0.0"),
			thing("4", Sharing.KART, kart.to_dict(), "1.0.0"),
			thing("5", Sharing.DRIVER, single, "1.0.0")]),
		post("p1", "Course pack", "Pat", "2026-12-01T10:00:00Z", [
			thing("1", Sharing.COURSE, split.to_dict(), "1.0.0"),
			thing("2", Sharing.COURSE, newer.to_dict(), "99.0.0")]),
	]
	put("index.json", JSON.stringify({"version": 2, "posts": posts}))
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


func ids(menu: GalleryMenu) -> Array:
	return menu._shown_posts.map(func(p): return p.id)


func settle(menu: GalleryMenu) -> void:
	await until(func(): return menu._things.all(func(t): return menu._cache.has(t.item.file) or t.download.disabled))
	await frames()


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
	check(ids(menu) == ["p1"] and menu._rows.size() == 1, "Courses lists the one post with courses")
	check(menu._rows[0].text.contains("Course pack") and menu._rows[0].text.contains("Pat") and menu._rows[0].text.contains("2026-12-01") and menu._rows[0].text.contains("2 courses"), "a row has title, by, date and count")
	menu._tab(Sharing.CUP)
	check(ids(menu) == ["p2"] and menu._rows[0].text.contains("1 cup\n") == false and menu._rows[0].text.ends_with("1 cup"), "Cups lists the mixed post with 1 cup")
	menu._tab(Sharing.KART)
	check(ids(menu) == ["p2"], "Karts lists just the mixed post")
	menu._tab(Sharing.DRIVER)
	check(ids(menu) == ["p3", "p2"], "Drivers lists both posts, newest first")
	check(menu._rows[0].text.ends_with("24 drivers") and menu._rows[1].text.ends_with("1 driver"), "counts say 24 drivers and 1 driver")
	check(menu.selected == "p2" and menu._things.size() == 1, "the post you had stays picked across tabs")
	menu._rows[0].tapped.emit()
	check(menu.selected == "p3" and menu._things.size() == 23 + 1, "picking a post lists its 24 drivers")
	# Search.
	menu._search.text = "SAM"
	menu._search.text_changed.emit("SAM")
	check(ids(menu) == ["p2"], "search matches the poster, any case")
	menu._search.text = "galore"
	menu._search.text_changed.emit("galore")
	check(ids(menu) == ["p3"], "search matches the title")
	menu._search.text = "solo"
	menu._search.text_changed.emit("solo")
	check(ids(menu) == ["p2"] and menu.selected == "p2", "search matches a thing's name and picks that post")
	menu._search.text = "driver 1"
	menu._search.text_changed.emit("driver 1")
	menu._pick("p3")
	var want := drivers.filter(func(d): return str(d.name).to_lower().contains("driver 1")).size()
	check(menu._things.size() == want and want > 1 and want < 24, "search narrows the post's drivers to the %d named like it (%d)" % [want, menu._things.size()])
	menu._search.text = "galore"
	menu._search.text_changed.emit("galore")
	check(menu.selected == "p3" and menu._things.size() == 24, "a title match shows all of the post's drivers")
	menu._search.text = "nothing like this"
	menu._search.text_changed.emit("")
	check(ids(menu).is_empty() and _list_text(menu) == "Nothing found.", "no match says so")
	menu._search.text = ""
	menu._search.text_changed.emit("")
	check(ids(menu) == ["p3", "p2"], "empty search shows all")
	# Pick a post, download one.
	menu._tab(Sharing.COURSE)
	check(menu.selected == "p1" and menu._things.size() == 2, "picking a post lists its courses")
	check(menu._things[1].download.disabled and menu._things[1].download.text == "Needs SnapRacers 99.0.0", "a newer game's course says what it needs")
	menu._select("items/1.json")
	check(await until(func(): return menu._cache.has("items/1.json")), "a selected course is fetched")
	await frames()
	check(not menu._things[0].download.disabled and menu._outline.visible and menu._preview_text.text.contains("About 1"), "Download is ready and the course is shown")
	var before := Sharing.saved_paths(Sharing.COURSE).size()
	menu._things[0].download.pressed.emit()
	await until(func(): return menu._things[0].download.text == "You have this")
	check(Sharing.saved_paths(Sharing.COURSE).size() == before + 1, "Download adds the course once")
	check(menu._download_all.disabled, "Download all has nothing left in the course post")
	# Download all.
	menu._tab(Sharing.DRIVER)
	await settle(menu)
	var count := Sharing.saved_paths(Sharing.DRIVER).size()
	menu._things[3].download.pressed.emit()
	await until(func(): return menu._things[3].download.text == "You have this")
	check(Sharing.saved_paths(Sharing.DRIVER).size() == count + 1, "one driver downloads")
	menu._download_all.pressed.emit()
	await until(func(): return menu._status.text.begins_with("Added"))
	check(menu._status.text == "Added 22.", "Download all adds the other 22, skipping the too-new one (%s)" % menu._status.text)
	check(Sharing.saved_paths(Sharing.DRIVER).size() == count + 23, "23 drivers were saved in all")
	check(menu._download_all.disabled, "Download all is off once nothing is left")
	menu._start_all()
	check(Sharing.saved_paths(Sharing.DRIVER).size() == count + 23, "a second Download all adds nothing")
	# Cup and kart.
	for pair in [[Sharing.CUP, "items/3.json"], [Sharing.KART, "items/4.json"]]:
		menu._tab(pair[0])
		await settle(menu)
		var n := Sharing.saved_paths(pair[0]).size()
		menu._download_all.pressed.emit()
		await until(func(): return menu._status.text.begins_with("Added"))
		check(Sharing.saved_paths(pair[0]).size() == n + 1, "a %s downloads" % pair[0])
	menu.go_back()
	await frames()
	check(screen() is CreationsMenu and screen().kind == Sharing.KART, "Back returns to Your creations on that tab")
	var back: CreationsMenu = screen()
	back.kind = Sharing.DRIVER
	# A v1 index is refused.
	var good_index := FileAccess.get_file_as_string(folder.path_join("index.json"))
	put("index.json", JSON.stringify({"version": 1, "items": []}))
	Game.show_gallery()
	await frames()
	var old: GalleryMenu = screen()
	check(await until(func(): return old._retry.visible), "a v1 index shows Try again")
	check(old._status.text == "Update SnapRacers to browse." and old._shown_posts.is_empty(), "and says to update, with no list")
	put("index.json", good_index)
	# The server being down.
	OS.kill(pid)
	pid = -1
	OS.delay_msec(300)
	Game.show_gallery()
	await frames()
	var down: GalleryMenu = screen()
	check(await until(func(): return down._retry.visible), "a server that's down shows Try again")
	check(down._status.text != "" and down._shown_posts.is_empty(), "with one short line and no list")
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
	check(not down._rows.is_empty() and focused == down._rows[0], "focus moves to the first post after Try again")
	await _more()


func kart_thing(id: String, name: String) -> Dictionary:
	var kart := KartDesign.new()
	kart.name = "%s %s" % [name, tag]
	kart.parts.append(KartDesign.grid_entry("brick_2x2", Vector3i(8, 3, 10), 0, Color.from_hsv(float(name.hash() % 997) / 997.0, 0.8, 0.9)))
	return thing(id, Sharing.KART, kart.to_dict(), "1.0.0")


func missing(id: String, name: String) -> Dictionary:
	return {"kind": Sharing.KART, "name": "%s %s" % [name, tag], "about": "", "game": "1.0.0", "file": "items/%s.json" % id, "size": 100}


func start_server() -> void:
	pid = OS.create_process("python3", ["-m", "http.server", str(port), "--bind", "127.0.0.1", "--directory", folder])
	await _wait_for_server()


## Narrowed Download all, failures, retries, big files and the post cap.
func _more() -> void:
	var posts := [
		post("q1", "Extras", "Zed", "2026-12-02T10:00:00Z", [
			kart_thing("ka", "Extra kart a"), kart_thing("kb", "Extra kart b"), kart_thing("kc", "Plain kart"),
			missing("gone", "Gone kart"), missing("huge", "Huge kart")]),
		post("q3", "Offline pack", "Kim", "2026-11-03T10:00:00Z", [
			kart_thing("o1", "Offline one"), missing("o2", "Offline two"), kart_thing("o3", "Offline three")]),
	]
	put("items/huge.json", " ".repeat(Sharing.MOST_BYTES + 5000))
	for i in 510:
		posts.append(post("f%d" % i, "Filler %d" % i, "Fay", "2026-01-01T%02d:%02d:00Z" % [i / 60, i % 60], [kart_thing("fill", "Filler kart")]))
	put("index.json", JSON.stringify({"version": 2, "posts": posts}))
	Game.show_gallery()
	await frames()
	var menu: GalleryMenu = screen()
	await until(func(): return menu._loaded)
	check(menu._posts.size() == GalleryMenu.MOST_POSTS, "only the newest %d posts are kept (%d)" % [GalleryMenu.MOST_POSTS, menu._posts.size()])
	check(menu._posts.any(func(p): return p.id == "q1") and not menu._posts.any(func(p): return p.id == "f0"), "the oldest posts are the ones dropped")
	menu._tab(Sharing.KART)
	menu._search.text = "extra kart"
	menu._search.text_changed.emit("extra kart")
	menu._pick("q1")
	check(menu._things.size() == 2, "the search narrows the kart post to its 2 matching karts")
	await settle(menu)
	var n := Sharing.saved_paths(Sharing.KART).size()
	menu._download_all.pressed.emit()
	await until(func(): return menu._status.text != "")
	check(menu._status.text == "Added 2." and Sharing.saved_paths(Sharing.KART).size() == n + 2, "Download all adds just the narrowed 2 (%s)" % menu._status.text)
	# A failed fetch is shown, and picking again fetches again.
	menu._search.text = "zed"
	menu._search.text_changed.emit("zed")
	check(menu._things.size() == 5, "a poster match shows all 5 karts")
	await settle(menu)
	menu._select("items/gone.json")
	await frames()
	check(menu._preview_text.text.contains("Can't get that one") and not menu._preview_text.text.contains("Loading"), "a failed fetch is shown, not Loading")
	check(not menu._thing("items/gone.json").download.disabled, "its Download stays ready to try again")
	kart_thing("gone", "Gone kart")
	menu._select("items/gone.json")
	check(await until(func(): return menu._cache.get("items/gone.json", {}).has("data")), "picking it again fetches it again")
	await frames()
	check(menu._preview_text.text.contains("parts"), "and it's shown")
	menu._select("items/huge.json")
	await until(func(): return menu._cache.has("items/huge.json"))
	await frames()
	check(menu._preview_text.text.contains("too large"), "a file past the size limit says it's too large (%s)" % menu._preview_text.text)
	# Download all with the server down, then back up with one file missing.
	OS.kill(pid)
	pid = -1
	OS.delay_msec(300)
	menu._search.text = ""
	menu._search.text_changed.emit("")
	menu._pick("q3")
	await settle(menu)
	menu._download_all.pressed.emit()
	await until(func(): return menu._status.text != "" and not menu._busy)
	check(menu._status.text == "Couldn't get them.", "offline, Download all says it couldn't (%s)" % menu._status.text)
	await start_server()
	menu._download_all.pressed.emit()
	await until(func(): return menu._status.text != "" and not menu._busy)
	check(menu._status.text == "Added 2. 1 failed.", "back up, Download all reports the partial failure (%s)" % menu._status.text)
	menu._start_all()
	await until(func(): return not menu._busy)
	check(menu._status.text == "Couldn't get them." or menu._status.text.ends_with("1 failed."), "and a missing file keeps failing (%s)" % menu._status.text)


func _list_text(menu: GalleryMenu) -> String:
	var texts: Array[String] = []
	for child in menu._list.get_children():
		if child is Label and not child.is_queued_for_deletion():
			texts.append(child.text)
	return " ".join(texts)
