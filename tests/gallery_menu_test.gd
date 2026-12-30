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
	var leap_day := "2024-02-29T23:59:59Z"
	check(GalleryMenu._stamp(leap_day) == leap_day, "accepts a leap day just before midnight")
	for bad in ["2025-02-29", "2026-00-01", "2026-13-01", "2026-01-00", "2026/01/01", "202x-01-01"]:
		check(GalleryMenu._stamp(bad + "T00:00:00Z") == "", "rejects " + bad)
	for bad in ["T24:00:00Z", "T12:60:00Z", "T12:00:60Z", "T12:00:00X"]:
		check(GalleryMenu._stamp("2026-01-01" + bad) == "", "rejects " + bad)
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
	posts[0].uploaded = "2026-12-06T09:00:00Z"
	posts[0].updated = "2026-12-07T09:00:00Z"
	posts[1].first_posted = "2026-12-04T10:00:00Z"
	posts[1].updated = "2026-12-08T10:00:00Z"
	posts[2].uploaded = 123
	posts[2].updated = "2026-02-31T10:00:00Z"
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
	await frames(8)
	await until(func(): return menu._fetching.is_empty() and not menu.is_processing())
	await frames()


## All the words on a card.
func card_text(card: Control) -> String:
	return " ".join(card.find_children("*", "Label", true, false).map(func(l): return l.text))


## True once a card has its picture, or for drivers and karts, which have no
## pictures with no screen, once it's been given the data for one.
func has_picture(card: MenuCard, type: String) -> bool:
	if type == "TextureRect" and card.has_meta("given"):
		return true
	var picture := PictureGrid.picture_of(card)
	return picture.texture != null or not picture.find_children("*", type, true, false).is_empty()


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
	get_window().size = Vector2i(1280, 720)
	await frames(4)
	check(ids(menu) == ["p1"] and menu._rows.size() == 1 and menu._rows[0] is MenuCard, "Courses shows the one post with courses as a card")
	var text := card_text(menu._rows[0])
	check(text.contains("Course pack") and text.contains("by Pat") and text.contains("2 courses"), "a post card has title, by and count (%s)" % text)
	check(text.contains("Posted 2026-12-01"), "bad optional dates fall back to Posted")
	check(not menu._status.visible and not menu._retry.visible and not menu._info.visible, "nothing under the post cards takes room when there's nothing to say")
	check(await until(func(): return has_picture(menu._rows[0], "CourseOutlineView")), "a post card shows its first course once its file is in")
	menu._tab(Sharing.CUP)
	check(ids(menu) == ["p2"] and card_text(menu._rows[0]).ends_with("1 cup"), "Cups shows the mixed post with 1 cup")
	check(await until(func(): return has_picture(menu._rows[0], "CupPicture")), "a cup post shows its cup's courses")
	menu._tab(Sharing.KART)
	check(ids(menu) == ["p2"], "Karts shows just the mixed post")
	menu._tab(Sharing.DRIVER)
	check(ids(menu) == ["p3", "p2"], "Drivers shows both posts, newest first")
	check(card_text(menu._rows[0]).ends_with("24 drivers") and card_text(menu._rows[1]).ends_with("1 driver"), "counts say 24 drivers and 1 driver")
	check(await until(func(): return menu._rows.all(func(r): return has_picture(r, "TextureRect"))), "driver post cards get their portrait's data")
	await settle(menu)
	var ahead := drivers.filter(func(d): return menu._cache.has(d.file)).size()
	check(ahead >= GalleryMenu.FEWEST_AHEAD and ahead <= GalleryMenu.MOST_AHEAD, "only a post's first few things are fetched ahead (%d of 24)" % ahead)
	check(not menu.opened, "no post is open to start")
	check(card_text(menu._rows[0]).contains("Uploaded 2026-12-06") and card_text(menu._rows[1]).contains("Posted 2026-12-04"), "cards distinguish uploads from older posts")
	var date: Label = menu._rows[0].content.get_child(3)
	var room := GalleryMenu.CARD_WIDTH - 2 * MenuCard.EDGE - 6
	var width := date.get_theme_font("font").get_string_size(date.text, HORIZONTAL_ALIGNMENT_LEFT, -1, date.get_theme_font_size("font_size")).x
	check(width <= room, "upload date fits the narrowest card (%d of %d)" % [width, room])
	menu._rows[0].grab_focus()
	menu._sort.pressed.emit()
	check(menu._choices.visible, "Sort opens the choices")
	menu._choices.get_child(1).pressed.emit()
	await frames(4)
	check(ids(menu) == ["p2", "p3"] and menu._rows[1].has_focus(), "sorting by update keeps focus on the same post")
	check(card_text(menu._rows[0]).contains("Updated 2026-12-08"), "cards show the change date")
	for key in GalleryMenu.SORTS:
		menu._change_sort(key)
		var want_first := ["p2", "p3"] if key == "Updated" else ["p3", "p2"]
		check(ids(menu) == want_first, "%s starts in order" % key)
		menu._change_sort("")
		want_first.reverse()
		check(ids(menu) == want_first, "%s reverses" % key)
	var tie := menu._shown_posts[0].duplicate()
	tie.id = "a"
	check(menu._before(tie, menu._shown_posts[0]) and not menu._before(menu._shown_posts[0], tie), "post ID breaks ties")
	menu._change_sort("Uploaded")
	await frames(4)
	# Pad around the post cards.
	menu._rows[0].grab_focus()
	check(menu._rows[0].find_valid_focus_neighbor(SIDE_RIGHT) == menu._rows[1], "right goes to the next post")
	var up := menu._rows[0].find_valid_focus_neighbor(SIDE_TOP)
	check(up in menu._tabs or up == menu._search, "up from the posts goes to the tabs or search")
	# Open the big post, with nothing fetched yet.
	await settle(menu)
	GalleryMenu._cache.clear()
	for name in GalleryMenu._saved_files()._used.keys():
		GalleryMenu._saved_files().forget(name)
	var most := [0]
	var watch := func(): most[0] = maxi(most[0], menu._fetching.size())
	get_tree().process_frame.connect(watch)
	menu._rows[0].tapped.emit()
	await frames()
	check(menu.opened and menu.selected == "p3" and menu._things.size() == 24, "picking a post shows its 24 drivers")
	check(menu._sort.visible and menu._post_by.text.contains("Uploaded 2026-12-06 · Updated 2026-12-07"), "open packs show both dates and Sort")
	check(menu._things.all(func(t): return t.card is MenuCard and t.card.is_ancestor_of(t.download)), "each thing is a card with its own Download")
	check(menu._post_bar.visible and menu._post_title.text == "Drivers galore" and not menu._download_all.disabled, "the post's title and Download all are shown")
	check(not has_picture(menu._things[23].card, "TextureRect"), "a card is blank until its file is in")
	check(menu._things[23].download.text == "Needs SnapRacers 99.0.0" and menu._things[23].download.disabled, "a newer game's driver says what it needs")
	await settle(menu)
	var fetched := menu._things.filter(func(t): return menu._cache.has(t.item.file)).size()
	check(fetched > 0 and fetched < 23, "only the cards in view are fetched (%d of 23)" % fetched)
	check(most[0] > 0 and most[0] <= GalleryMenu.MOST_FETCHES, "a few files are fetched at a time (%d)" % most[0])
	check(await until(func(): return has_picture(menu._things[0].card, "TextureRect") and menu._things[0].card.get_global_rect().size.x > 0), "a card in view gets its portrait's data")
	menu._grid.scroll_vertical = int(menu._grid.get_v_scroll_bar().max_value)
	await frames(4)
	await settle(menu)
	check(menu._cache.has(menu._things[22].item.file), "scrolling down fetches the rest")
	await _blank_cards(menu)
	_cache_cap()
	get_tree().process_frame.disconnect(watch)
	# Pad around a post's things.
	var first: MenuCard = menu._things[0].card
	first.grab_focus()
	var right := first.find_valid_focus_neighbor(SIDE_RIGHT)
	check(right == menu._things[1].card, "right goes to the next thing")
	var below := first.find_valid_focus_neighbor(SIDE_BOTTOM)
	check(below == menu._things[0].download, "down goes to its Download")
	menu.go_back()
	await frames(4)
	check(not menu.opened and menu._rows.size() == 2 and menu.get_viewport().gui_get_focus_owner() == menu._rows[0], "Back goes to the posts with the post's card focused")
	menu.next_tab(-1)
	check(menu.kind == Sharing.KART and menu.get_viewport().gui_get_focus_owner() == menu._tabs[2], "a shoulder switches tabs")
	menu.next_tab(1)
	# Search.
	menu._search.text = "SAM"
	menu._search.text_changed.emit("SAM")
	check(ids(menu) == ["p2"] and menu._rows.size() == 1, "search matches the poster, any case")
	menu._search.text = "galore"
	menu._search.text_changed.emit("galore")
	check(ids(menu) == ["p3"], "search matches the title")
	menu._search.text = "solo"
	menu._search.text_changed.emit("solo")
	check(ids(menu) == ["p2"] and menu._rows.size() == 1, "search matches a thing's name")
	menu._search.text = "driver 1"
	menu._search.text_changed.emit("driver 1")
	menu._pick("p3")
	var want := drivers.filter(func(d): return str(d.name).to_lower().contains("driver 1")).size()
	check(menu._things.size() == want and want > 1 and want < 24, "search narrows the post's drivers to the %d named like it (%d)" % [want, menu._things.size()])
	menu._change_sort("Name")
	menu._change_sort("")
	check(menu._things[0].item.name.begins_with("Gallery driver 19 "), "inside a post, Name reverses independently")
	menu._change_sort("Original")
	check(menu._things[0].item.file == drivers[1].file, "Original restores pack order")
	menu._search.text = "galore"
	menu._search.text_changed.emit("galore")
	check(menu.opened and menu._things.size() == 24, "a title match shows all of the post's drivers")
	menu._search.text = "nothing like this"
	menu._search.text_changed.emit("")
	check(not menu.opened and ids(menu).is_empty() and _list_text(menu) == "Nothing found.", "no match says so")
	menu._search.text = ""
	menu._search.text_changed.emit("")
	check(ids(menu) == ["p3", "p2"], "empty search shows all")
	menu._change_sort("Name")
	menu._change_sort("")
	# Pick a post, download one.
	menu._tab(Sharing.COURSE)
	menu._rows[0].tapped.emit()
	check(menu.selected == "p1" and menu._things.size() == 2, "picking a post shows its courses")
	check(menu._things[1].download.disabled and menu._things[1].download.text == "Needs SnapRacers 99.0.0", "a newer game's course says what it needs")
	menu._select("items/1.json")
	check(await until(func(): return menu._cache.has("items/1.json")), "a selected course is fetched")
	await frames()
	check(not menu._things[0].download.disabled and menu._preview_name.text.contains("Gallery course") and menu._preview_text.text.contains("About 1"), "Download is ready and the course says what it is")
	check(menu._preview_text.text.contains("pieces  About 1"), "with its size ahead of its about text, which can be cut short")
	check(has_picture(menu._things[0].card, "CourseOutlineView") and not has_picture(menu._things[1].card, "CourseOutlineView"), "the course has its outline and the too-new one stays blank")
	check(not menu._test_drive.visible, "a course must be added before driving")
	var before := Sharing.saved_paths(Sharing.COURSE).size()
	menu._things[0].download.pressed.emit()
	await until(func(): return menu._things[0].download.text == "You have this")
	check(Sharing.saved_paths(Sharing.COURSE).size() == before + 1, "Download on a card adds the course once")
	check(menu._things[0].download.disabled, "and it then says You have this")
	check(menu._download_all.disabled, "Download all has nothing left in the course post")
	check(menu._test_drive.visible and menu._drive_path != "", "the downloaded course offers Test drive")
	if menu._test_drive.visible:
		var drive_path := menu._drive_path
		menu._test_drive.pressed.emit()
		await frames(6)
		var race := screen() as Race
		check(race != null and race.mode == Game.MODE_PRACTICE and Game.track_path == drive_path, "Test drive starts practice on the downloaded copy")
		if race == null:
			return
		race.leave()
		await frames()
		menu = screen() as GalleryMenu
		check(menu != null and await until(func(): return menu._loaded), "leaving practice opens the gallery again")
		if menu == null:
			return
		check(GalleryMenu._sort_by == "Name" and GalleryMenu._reverse, "Test drive keeps sort and direction")
		check(menu.opened and menu.selected == "p1" and menu.selected_file == "items/1.json" and menu._test_drive.visible, "the same post and course stay selected")
	# Download all.
	menu._tab(Sharing.DRIVER)
	menu._pick("p3")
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
		menu._pick("p2")
		await settle(menu)
		var n := Sharing.saved_paths(pair[0]).size()
		menu._download_all.pressed.emit()
		await until(func(): return menu._status.text.begins_with("Added"))
		check(Sharing.saved_paths(pair[0]).size() == n + 1, "a %s downloads" % pair[0])
	menu.go_back()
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
	await frames()
	var said := down._status.get_global_rect()
	var again := down._retry.get_global_rect()
	check(not down._grid.visible and said.end.y <= again.position.y and again.end.y < down.size.y * 0.5 and absf(again.get_center().x - down.size.x * 0.5) < 2.0, "Try again is under the line, in the list's place")
	var error := down._status.text
	down._tab(Sharing.KART)
	check(down._status.text == error and _list_text(down) == "", "switching tabs keeps the error")
	down._tab(Sharing.COURSE)
	down._retry.grab_focus()
	pid = OS.create_process("python3", ["-m", "http.server", str(port), "--bind", "127.0.0.1", "--directory", folder])
	await _wait_for_server()
	down._retry.pressed.emit()
	var back_up: bool = await until(func(): return down._loaded)
	check(back_up and down._grid.visible and not down._retry.visible, "Try again loads once it's back")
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
	await until(func(): return menu._status.text != "" and not menu._busy)
	check(menu._status.text == "Added 2." and Sharing.saved_paths(Sharing.KART).size() == n + 2, "Download all adds just the narrowed 2 (%s)" % menu._status.text)
	# An updated file with the same size gets a new path from the bot.
	menu._close_post()
	check(menu._list_download.disabled and card_text(menu._rows[0]).contains("2 of 2 saved"), "the matching set is complete")
	menu._search.text = "Zed"
	menu._search.text_changed.emit("Zed")
	check(not menu._list_download.disabled and card_text(menu._rows[0]).contains("2 of 5 saved"), "the full pack is partly downloaded")
	var changed := kart_thing("1-1-0123456789abcdef", "Extra kart z")
	changed.previous = [menu._shown_posts[0].items[0].signature]
	posts[0].items[0] = changed
	put("index.json", JSON.stringify({"version": 2, "posts": posts}))
	Game.show_gallery(Sharing.KART, "", "", "extra kart")
	await frames()
	menu = screen()
	await until(func(): return menu._loaded)
	check(card_text(menu._rows[0]).contains("Update available"), "a downloaded post shows its update")
	menu._pick("q1")
	menu._select(changed.file)
	await settle(menu)
	check(menu._preview_name.text.contains("Extra kart z") and not menu._things[0].download.disabled, "the updated kart has a fresh preview and download")
	check(menu._things[0].download.text == "Update", "the changed file offers Update")
	menu._close_post()
	menu._list_download.pressed.emit()
	await until(func(): return not menu._busy)
	check(Sharing.saved_paths(Sharing.KART).size() == n + 3 and menu._list_download.disabled, "list Download all adds a same-size replacement and skips installed items")
	menu._pick("q1")
	# A failed fetch is shown, and picking again fetches again.
	menu._search.text = "zed"
	menu._search.text_changed.emit("zed")
	check(menu.opened and menu._things.size() == 5, "a poster match shows all 5 karts")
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
	menu._close_post()
	menu._search.text = "one"
	menu._search.text_changed.emit("one")
	check(ids(menu).size() == 2, "two packs match across the list")
	menu._list_download.pressed.emit()
	await until(func(): return not menu._busy)
	check(menu._list_download.disabled and menu._status.text == "Added 1.", "Download all across matched packs skips installed files and ignores other names")
	var gone := Sharing.yours_already(Sharing.KART, menu._cache["items/gone.json"].data)
	var renamed := CreationLibrary.rename(Sharing.KART, gone, "Renamed " + tag)
	check(renamed.has("path"), "rename the downloaded kart")
	if renamed.has("path"):
		menu._tab(Sharing.KART)
		check(menu._list_download.disabled, "a renamed download still counts")
		CreationLibrary.delete(Sharing.KART, renamed.path)
		menu._tab(Sharing.KART)
		check(not menu._list_download.disabled, "deleting a download makes it available again")


## Saved files that don't fit in the frame's time are read on later frames,
## until every card in view has its file.
func _blank_cards(menu: GalleryMenu) -> void:
	menu._grid.scroll_vertical = 0
	await frames(4)
	await settle(menu)
	GalleryMenu._cache.clear()
	menu._settling = 0
	menu._read_on = Engine.get_process_frames()
	menu._read_for = GalleryMenu.READ_BUDGET + 1
	menu.set_process(true)
	menu._process(0.0)
	var shown := menu._things.filter(func(t): return menu._grid.in_view(t.card) and t.item.game != "99.0.0")
	check(not shown.is_empty() and menu.is_processing(), "it keeps going when the saved files don't fit in a frame")
	check(await until(func(): return shown.all(func(t): return menu._cache.has(t.item.file))), "and every card in view gets its file")


func _cache_cap() -> void:
	var before := GalleryMenu._cache.duplicate()
	GalleryMenu._cache.clear()
	for i in GalleryMenu.MOST_CACHED + 10:
		GalleryMenu._keep("cap/%d" % i, {"why": "test"}, {"cap/0": {}})
	var cache := GalleryMenu._cache
	check(cache.size() == GalleryMenu.MOST_CACHED and cache.has("cap/0") and not cache.has("cap/1") and cache.has("cap/%d" % (GalleryMenu.MOST_CACHED + 9)), "the fetched things kept are capped, oldest out, but not ones in view")
	GalleryMenu._cache = before


func _list_text(menu: GalleryMenu) -> String:
	var texts: Array[String] = []
	for child in menu._grid._sections.get_children():
		if child is Label and not child.is_queued_for_deletion():
			texts.append(child.text)
	return " ".join(texts)
