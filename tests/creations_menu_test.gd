extends Node

## Uses an empty isolated profile inside build/creations.

var failures := 0
var checks := 0
var host: Node


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n := 3) -> void:
	for i in n:
		await get_tree().process_frame


## Waits for the outlines being worked out on other threads, in real time,
## then a few frames for the views to take them.
func outlines_done() -> void:
	var from := Time.get_ticks_msec()
	while CourseOutline.busy() and Time.get_ticks_msec() - from < 20000:
		CourseOutline.collect()
		await get_tree().process_frame
		OS.delay_msec(2)
	await frames(5)


func screen() -> Node:
	return host.get_child(host.get_child_count() - 1)


func put(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(data if data is String else JSON.stringify(data))
	file.close()


func _ready() -> void:
	if not OS.get_user_data_dir().begins_with(ProjectSettings.globalize_path("res://build/creations/")):
		push_error("Set XDG_DATA_HOME to an isolated folder inside build/creations.")
		get_tree().quit(1)
		return
	PadFocus.using_pad = true
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	await frames()
	var button: Button = screen().find_children("*", "Button", true, false).filter(func(b): return b.text == "Creations")[0]
	button.pressed.emit()
	await frames()
	check(screen() is CreationsMenu, "Creations opens from the main menu")
	var menu: CreationsMenu = screen()
	get_window().size = Vector2i(960, 540)
	await frames()
	check(menu._tabs.all(func(b): return b.get_global_rect().end.x <= menu.size.x) and menu._actions.all(func(b): return b.get_global_rect().end.x <= menu.size.x), "tabs and actions fit narrow landscape")
	for window_size in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(2400, 1080), Vector2i(960, 540)]:
		get_window().size = window_size
		await frames()
		var row: HBoxContainer = menu._tabs[0].get_parent()
		var fits := row.get_combined_minimum_size().x <= row.size.x + 0.5 and row.get_global_rect().end.x <= menu.size.x
		check(fits and row.get_children().all(func(b): return b.size.x >= b.get_combined_minimum_size().x), "the tab row with Browse online fits at %s" % window_size)
	check(menu.kind == Sharing.COURSE and menu._entries.is_empty(), "the empty library starts on Courses without stock")
	check(menu._actions.all(func(b): return b.disabled), "empty tabs disable item actions")
	menu.next_tab(-1)
	check(menu.kind == Sharing.CUP and get_viewport().gui_get_focus_owner() == menu._tabs[0], "Cups is the tab before Courses")
	menu.next_tab(-1)
	check(menu.kind == Sharing.DRIVER and get_viewport().gui_get_focus_owner() == menu._tabs[3], "shoulders wrap between tabs with focus")
	var course := CourseDesign.new()
	course.name = "Zulu"
	var course_path := Sharing.path_for(Sharing.COURSE, course.name)
	put(course_path, course.to_dict())
	var alpha := course.to_dict()
	alpha.name = "alpha"
	var alpha_path := Sharing.path_for(Sharing.COURSE, alpha.name)
	put(alpha_path, alpha)
	put("user://courses/broken.json", "{broken")
	menu._tab(Sharing.COURSE)
	check(menu._entries.map(func(e): return e.name) == ["alpha", "broken", "Zulu"], "the manager alphabetises drafts and corrupt files")
	var outlined := menu._rows.filter(func(c): return PictureGrid.picture_of(c).get_children().any(func(v): return v is CourseOutlineView))
	check(outlined.size() == 2 and menu._list_scroll._pending.is_empty(), "readable courses get their outlines as the cards are built, with nothing queued")
	await _grid(menu, course_path, alpha_path)
	menu._select(course_path)
	menu._sort.pressed.emit()
	await frames()
	var choices := menu._sort.get_child(0) as PopupPanel
	check(choices.visible, "Sort opens the order choices")
	choices.get_child(0).get_child(1).pressed.emit()
	await frames()
	check(menu._entries[0].path == course_path and menu.selected == course_path and menu._rows[0].has_focus(), "Name Z to A keeps the selected course and focus")
	var load_window := EditorLoadWindow.new(Sharing.COURSE)
	menu.add_child(load_window)
	load_window.open_library([alpha_path, course_path], [Tracks.path_of("peach_pit")])
	await frames()
	check(load_window._scroll.cards[0].get_meta("creation") == course_path, "the editor opens in the same order")
	load_window._sort.pressed.emit()
	await frames()
	var load_choices := load_window._sort.get_child(0) as PopupPanel
	load_choices.get_child(0).get_child(0).pressed.emit()
	await frames()
	check(load_window.visible and load_window._scroll.cards[0].get_meta("creation") == alpha_path and load_window._scroll.cards[2].get_meta("creation") == Tracks.path_of("peach_pit"), "sorting saved courses leaves the stock section in place")
	load_window.hide()
	load_window.queue_free()
	menu.refresh()
	menu._select("user://courses/broken.json")
	check(menu._actions.size() == 5 and menu._actions.all(func(b): return b.disabled == (b.text != "Delete")), "corrupt files offer Delete only")
	check(menu._status.text != "", "corrupt files show their read error")
	menu._open_delete()
	check(menu._delete_dialog.dialog_text.contains("broken"), "delete confirmation names the saved item")
	await frames()
	check(menu._delete_dialog.gui_get_focus_owner() == menu._delete_dialog.get_cancel_button(), "and starts on Cancel")
	menu._delete_dialog.hide()
	check(FileAccess.file_exists("user://courses/broken.json"), "cancelling deletion leaves the file")
	menu._open_delete()
	menu._delete()
	await frames()
	check(not FileAccess.file_exists("user://courses/broken.json") and menu._entries.size() == 2, "confirmed deletion refreshes the list")
	check(get_viewport().gui_get_focus_owner() != null, "focus survives removing the selected item")
	menu._select(course_path)
	menu._share()
	check(menu._status.text != "" and menu.find_children("*", "ShareWindow", true, false).is_empty(), "sharing an unfinished course shows its validation error")
	var draft_play: IconButton = menu.find_children("*", "IconButton", true, false).filter(func(b): return b.get_meta("test_course", "") == course_path)[0]
	check(menu.find_children("*", "IconButton", true, false).size() == 2 and draft_play.picture == "play" and draft_play.tooltip_text.contains("Zulu"), "each course has a small labelled test-drive button")
	draft_play.pressed.emit()
	check(screen() == menu and menu.selected == course_path and menu._status.text.contains("start"), "test driving an unfinished course shows its validation problem")
	var playable := CourseDesign.load_file(Tracks.path_of("peach_pit"))
	playable.name = "Playable"
	var playable_path := Sharing.path_for(Sharing.COURSE, playable.name)
	put(playable_path, playable.to_dict())
	var playable_bytes := FileAccess.get_file_as_string(playable_path)
	var kept_draft := {"path": "unrelated", "course": CourseDesign.starter().to_dict()}
	put(TrackEditor.CURRENT, kept_draft)
	var draft_bytes := FileAccess.get_file_as_string(TrackEditor.CURRENT)
	menu.refresh()
	await frames()
	var play: IconButton = menu.find_children("*", "IconButton", true, false).filter(func(b): return b.get_meta("test_course", "") == playable_path)[0]
	var row: Button = menu._rows.filter(func(b): return b.get_meta("creation", "") == playable_path)[0]
	check(row.get_global_rect().encloses(play.get_global_rect()) and play.get_global_rect().end.x <= menu.size.x and play.focus_mode == Control.FOCUS_ALL, "test-drive buttons sit on their course's card and remain accessible in narrow landscape")
	play.grab_focus()
	play.pressed.emit()
	await frames(8)
	check(screen() is Race and Game.mode == Game.MODE_PRACTICE and Game.track_path == playable_path and not Game.came_from_editor and Game.race_split() == Game.SOLO, "the course play button starts solo practice directly")
	if screen() is Race:
		screen().leave()
	await frames()
	menu = screen()
	check(menu is CreationsMenu and menu.kind == Sharing.COURSE and menu.selected == playable_path and not Game.course_back.is_valid(), "leaving practice returns to the selected saved course and clears its return callback")
	check(get_viewport().gui_get_focus_owner().get_meta("creation", "") == playable_path, "returning from practice focuses the saved course")
	check(FileAccess.get_file_as_string(playable_path) == playable_bytes and FileAccess.get_file_as_string(TrackEditor.CURRENT) == draft_bytes, "test driving leaves the saved course and unrelated editor draft untouched")
	DirAccess.remove_absolute(playable_path)
	menu.refresh()
	menu._select(course_path)
	menu._open_rename()
	check(menu._rename_name.max_length == 32 and menu._rename_problem.text.contains("records"), "course rename limits names and explains records")
	menu._rename_name.text = "alpha"
	menu._rename()
	check(menu._rename_dialog.visible and menu._rename_problem.text.contains("already"), "duplicate names keep the rename dialog open with an error")
	menu._rename_name.text = "Bravo"
	menu._rename()
	await frames()
	course_path = Sharing.path_for(Sharing.COURSE, "Bravo")
	check(menu.selected == course_path and menu._entries[1].name == "Bravo", "rename preserves selection and refreshes order")
	check(get_viewport().gui_get_focus_owner().get_meta("creation", "") == course_path, "rename restores focus to the renamed item")
	var source_bytes := FileAccess.get_file_as_string(course_path)
	menu._open_duplicate()
	check(menu._rename_dialog.title == "Duplicate" and menu._rename_dialog.ok_button_text == "Duplicate" and menu._rename_name.text == "Bravo copy" and menu._rename_problem.text == "", "Duplicate opens with an editable free name and its own confirmation")
	menu._rename_dialog.hide()
	await frames()
	check(menu.selected == course_path and menu._entries.size() == 2 and FileAccess.get_file_as_string(course_path) == source_bytes, "cancelling Duplicate preserves the library and selection")
	menu._open_duplicate()
	menu._rename_name.text = "alpha"
	menu._rename()
	check(menu._rename_dialog.visible and menu._rename_problem.text.contains("already") and menu.selected == course_path, "an occupied copy name keeps confirmation open with an error")
	menu._rename_name.text = " "
	menu._rename()
	check(menu._rename_dialog.visible and menu._rename_problem.text.contains("name"), "a blank copy name stays in the dialog with an error")
	menu._rename_name.text = "My copy"
	menu._rename_dialog.confirmed.emit()
	await frames()
	var copied_path := Sharing.path_for(Sharing.COURSE, "My copy")
	check(menu.selected == copied_path and menu._entries.size() == 3 and FileAccess.get_file_as_string(course_path) == source_bytes, "confirming Duplicate saves the chosen name and selects the new copy")
	check(get_viewport().gui_get_focus_owner().get_meta("creation", "") == copied_path, "Duplicate focuses the new copy")
	menu._open_rename()
	check(menu._rename_dialog.title == "Rename" and menu._rename_dialog.ok_button_text == "Rename" and menu._rename_problem.text.contains("records"), "Rename restores its title, button and records warning after Duplicate")
	menu._rename_dialog.hide()
	menu._select(course_path)
	var kept_course := {"path": "unrelated", "course": CourseDesign.starter().to_dict()}
	put(TrackEditor.CURRENT, kept_course)
	var kept_course_text := FileAccess.get_file_as_string(TrackEditor.CURRENT)
	menu._edit()
	await frames()
	var editor: TrackEditor = screen()
	check(editor.course.pieces.is_empty() and editor.path == course_path, "Edit loads the selected empty course without replacing it with a starter")
	check(FileAccess.get_file_as_string(TrackEditor.CURRENT) == kept_course_text, "opening a saved course preserves the unrelated editor draft")
	var alpha_bytes := FileAccess.get_file_as_string(alpha_path)
	editor.course.name = "alpha"
	editor.save()
	check(editor.path == course_path and CreationLibrary.read(Sharing.COURSE, course_path).name == "alpha" and FileAccess.get_file_as_string(alpha_path) == alpha_bytes, "saving a renamed course updates its selected identity and preserves the other course")
	editor.load_course(Tracks.path_of("peach_pit"))
	editor.course.pieces.clear()
	editor.course.name = "alpha"
	check(editor.save() == "" and FileAccess.get_file_as_string(alpha_path) == alpha_bytes, "saving a stock course copy cannot overwrite an existing course")
	editor.undo()
	check(editor.path == course_path, "undoing a course load restores its saved identity")
	editor.ui.new_pressed.emit()
	editor.course.pieces.clear()
	editor.course.name = "Undo saved course"
	editor.add_piece({"type": "straight", "length": 1})
	var new_course_path := editor.save()
	editor.undo()
	check(editor.path == new_course_path and editor.save() == new_course_path, "content undo after a first course save keeps its new file")
	editor.undo()
	check(editor.path == course_path, "undoing New still restores the earlier course file")
	editor.redo()
	check(editor.path == new_course_path and editor.save() == new_course_path, "redoing New restores the newly saved course identity")
	editor.undo()
	editor.go_back()
	await frames()
	menu = screen()
	check(menu.kind == Sharing.COURSE and menu.selected == course_path, "leaving the course editor returns to the same tab and selection")
	for i in 20:
		var extra := course.to_dict()
		extra.name = "Extra %02d" % i
		put(Sharing.path_for(Sharing.COURSE, extra.name), extra)
	menu.refresh()
	await frames()
	check(menu._list_scroll.get_v_scroll_bar().max_value > menu._list_scroll.size.y and menu._actions.all(func(b): return b.get_global_rect().end.y <= menu.size.y), "a long library scrolls while its actions stay on screen")
	var back: Button = menu.find_children("*", "Button", true, false).filter(func(b): return b.text == "Back")[0]
	check(menu._list_scroll.size.y >= menu._rows[0].size.y and back.get_global_rect().position.y >= 0.0 and back.get_global_rect().end.y <= menu.size.y and menu._tabs.all(func(b): return b.get_global_rect().position.y >= 0.0 and b.get_global_rect().end.y <= menu.size.y), "narrow landscape keeps Back, tabs and a complete item row visible")
	menu._select(copied_path)
	menu._open_duplicate()
	check(menu._rename_name.text == "My copy copy", "a copy can also be duplicated")
	PadFocus.using_pad = false
	menu._rename_name.text = "Zzz copied draft"
	menu._rename_name.text_submitted.emit(menu._rename_name.text)
	await frames()
	var focused: Control = get_viewport().gui_get_focus_owner()
	check(focused != null and focused.get_meta("creation", "") == menu.selected and menu.selected == Sharing.path_for(Sharing.COURSE, "Zzz copied draft"), "keyboard confirmation focuses the new copy without a controller")
	check(menu._list_scroll.scroll_vertical > 0 and focused.get_global_rect().position.y >= menu._list_scroll.get_global_rect().position.y and focused.get_global_rect().end.y <= menu._list_scroll.get_global_rect().end.y, "Duplicate scrolls the new selected item fully into view")
	PadFocus.using_pad = true
	if DisplayServer.get_name() != "headless" and OS.has_environment("SNAPRACERS_CREATIONS_CAPTURE"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SNAPRACERS_CREATIONS_CAPTURE"))
	menu._open_import()
	await frames()
	var add: AddWindow = menu.find_children("*", "AddWindow", true, false)[0]
	var driver := CharacterDesign.load_file(Game.ROSTER + "/racer.json")
	driver.name = "Imported driver"
	add._add(Sharing.file_for(Sharing.envelope_for(Sharing.DRIVER, driver.to_dict())))
	check(menu.kind == Sharing.DRIVER and menu._entries.size() == 1, "global import switches to the imported driver's tab")
	check(menu.find_children("*", "IconButton", true, false).is_empty(), "other creation types have no course play buttons")
	var driver_path := menu.selected
	add.hide()
	await frames()
	check(get_viewport().gui_get_focus_owner().get_meta("creation", "") == driver_path, "closing import focuses the imported item")
	menu._share()
	await frames()
	var share: ShareWindow = menu.find_children("*", "ShareWindow", true, false)[0]
	check(Sharing.kind_of(share.data) == Sharing.DRIVER and Sharing.data_of(share.data).name == driver.name, "Share uses the saved driver's envelope")
	share.hide()
	await frames()
	var old_driver := Game.character.to_dict()
	Game.keep_character(Game.character)
	var old_driver_file := FileAccess.get_file_as_string(Game.CURRENT_DRIVER)
	menu._edit()
	await frames()
	var builder: DriverBuilder = screen()
	check(builder.design.name == driver.name, "Edit loads the selected saved driver")
	check(Game.character.to_dict() == old_driver and FileAccess.get_file_as_string(Game.CURRENT_DRIVER) == old_driver_file, "opening a driver leaves the unrelated current driver alone")
	var other_driver := driver.to_dict()
	other_driver.name = "Other driver"
	var other_driver_path := Sharing.path_for(Sharing.DRIVER, other_driver.name)
	put(other_driver_path, other_driver)
	var driver_bytes := FileAccess.get_file_as_string(other_driver_path)
	builder.design.name = other_driver.name
	builder._save()
	check(builder.saved_path == driver_path and CreationLibrary.read(Sharing.DRIVER, driver_path).name == other_driver.name and FileAccess.get_file_as_string(other_driver_path) == driver_bytes, "saving a renamed driver updates its selected identity and preserves the other driver")
	builder._new_driver()
	builder.design.name = other_driver.name
	builder._save()
	check(builder.saved_path == "" and FileAccess.get_file_as_string(other_driver_path) == driver_bytes, "a new driver cannot overwrite an existing driver's file")
	builder.undo()
	check(builder.saved_path == driver_path, "undoing New restores the driver's saved identity")
	builder._load(other_driver_path)
	check(builder.saved_path == other_driver_path, "loading a saved driver selects its file identity")
	builder.undo()
	check(builder.saved_path == driver_path, "undoing Load restores the previous driver's identity")
	builder._new_driver()
	builder.design.name = "Undo saved driver"
	builder.randomise()
	builder._save()
	var new_driver_path := builder.saved_path
	builder.undo()
	builder._save()
	check(new_driver_path != "" and builder.saved_path == new_driver_path, "content undo after a first driver save keeps its new file")
	builder.undo()
	check(builder.saved_path == driver_path, "undoing New after saving restores the earlier driver file")
	builder.go_back()
	await frames()
	check(screen() is CreationsMenu and screen().kind == Sharing.DRIVER, "Done returns from the driver to its tab")
	var kart := KartDesign.new()
	kart.name = "Empty kart"
	var kart_path := Sharing.path_for(Sharing.KART, kart.name)
	put(kart_path, kart.to_dict())
	Game.show_creations(Sharing.KART, kart_path)
	await frames()
	var old_kart := Game.design.to_dict()
	screen()._edit()
	await frames()
	var garage: Garage = screen()
	check(garage.design.name == kart.name and garage.design.parts.is_empty(), "Edit loads an unfinished saved kart")
	check(Game.design.to_dict() == old_kart, "opening a kart leaves the unrelated current kart alone")
	var other_kart := kart.to_dict()
	other_kart.name = "Other kart"
	var other_kart_path := Sharing.path_for(Sharing.KART, other_kart.name)
	put(other_kart_path, other_kart)
	var kart_bytes := FileAccess.get_file_as_string(other_kart_path)
	garage.design.name = other_kart.name
	garage._save()
	check(garage.saved_path == kart_path and CreationLibrary.read(Sharing.KART, kart_path).name == other_kart.name and FileAccess.get_file_as_string(other_kart_path) == kart_bytes, "saving a renamed kart updates its selected identity and preserves the other kart")
	garage._new_kart()
	garage.design.name = other_kart.name
	garage._save()
	check(garage.saved_path == "" and FileAccess.get_file_as_string(other_kart_path) == kart_bytes, "a new kart cannot overwrite an existing kart's file")
	garage.undo()
	check(garage.saved_path == kart_path, "undoing New restores the kart's saved identity")
	garage._load(other_kart_path)
	check(garage.saved_path == other_kart_path, "loading a saved kart selects its file identity")
	garage.undo()
	check(garage.saved_path == kart_path, "undoing Load restores the previous kart's identity")
	garage._new_kart()
	garage.design.name = "Undo saved kart"
	garage._remember()
	garage.design.about = "Edited"
	garage._save()
	var new_kart_path := garage.saved_path
	garage.undo()
	garage._save()
	check(new_kart_path != "" and garage.saved_path == new_kart_path, "content undo after a first kart save keeps its new file")
	garage.undo()
	check(garage.saved_path == kart_path, "undoing New after saving restores the earlier kart file")
	Game.keep_design(garage.design)
	Game.show_garage()
	await frames()
	garage = screen()
	garage._to_menu()
	await frames()
	check(screen() is CreationsMenu and screen().kind == Sharing.KART, "garage return context survives re-entry after a test drive")
	Game.show_creations(Sharing.COURSE, course_path)
	await frames()
	screen()._edit()
	await frames()
	Game.came_from_editor = true
	Game.show_track_editor()
	await frames()
	screen().go_back()
	await frames()
	check(screen() is CreationsMenu and screen().kind == Sharing.COURSE, "course return context survives re-entry after a race")
	var cup := CupDesign.new()
	cup.name = "Draft cup"
	var cup_path := cup.save()
	Game.show_creations(Sharing.CUP, cup_path)
	await frames()
	screen()._edit()
	await frames()
	var cup_builder: CupBuilder = screen()
	check(cup_builder.path == cup_path and cup_builder.cup.races.is_empty(), "Edit opens an unfinished saved cup")
	cup_builder.go_back()
	await frames()
	check(screen() is CreationsMenu and screen().kind == Sharing.CUP, "Back returns from the cup builder to its tab")
	await _cup_pictures(cup_path)
	screen()._edit()
	await frames()
	cup_builder = screen()
	cup_builder.cup.add(Tracks.path_of("peach_pit"))
	cup_builder.cup.add(Tracks.path_of("lemon_lake"))
	var other_cup := cup_builder.cup.to_dict()
	other_cup.name = "Other cup"
	var other_cup_path := Sharing.path_for(Sharing.CUP, other_cup.name)
	put(other_cup_path, other_cup)
	var cup_bytes := FileAccess.get_file_as_string(other_cup_path)
	cup_builder.cup.name = other_cup.name
	cup_builder.save()
	await frames()
	check(CreationLibrary.read(Sharing.CUP, cup_path).name == other_cup.name and FileAccess.get_file_as_string(other_cup_path) == cup_bytes, "saving a renamed cup preserves its selected identity and the other cup")
	check(screen() is CreationsMenu and screen().kind == Sharing.CUP and FileAccess.file_exists(cup_path), "saving a finished cup returns to the manager with the same saved identity")
	screen()._edit()
	await frames()
	cup_builder = screen()
	cup_builder._delete_dialog.confirmed.emit()
	await frames()
	check(screen() is CreationsMenu and screen().kind == Sharing.CUP and not FileAccess.file_exists(cup_path), "cup builder deletion returns to the manager and refreshes it")
	Game.show_editors()
	Game.show_driver()
	await frames()
	screen().go_back()
	await frames()
	check(screen() is EditorsMenu, "ordinary editors keep their default return route")
	await _split_course()
	await _background_fill()
	print("All %d creations menu checks passed." % checks if failures == 0 else "%d creations menu checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


## A course with a split comes in through Add and goes back out through Share.
func _split_course() -> void:
	Game.show_creations(Sharing.COURSE, "")
	await frames()
	var menu: CreationsMenu = screen()
	menu._open_import()
	await frames()
	var add: AddWindow = menu.find_children("*", "AddWindow", true, false)[0]
	var split := CourseDesign.load_file("res://tests/data/split_course.json")
	split.name = "Split import"
	split.pieces[1] = {"type": "adjustable_split", "metres": 64.0, "island": 13.5}
	add._add(Sharing.code_for(split.to_dict()))
	var path := Sharing.path_for(Sharing.COURSE, split.name)
	check(menu.kind == Sharing.COURSE and menu.selected == path and CourseDesign.load_file(path).pieces[1] == split.pieces[1], "a course with a split comes in through Add")
	add.hide()
	await frames()
	menu._share()
	await frames()
	var shares := menu.find_children("*", "ShareWindow", true, false)
	var shared: Dictionary = Sharing.read(Sharing.code_for(shares[0].data)) if not shares.is_empty() else {}
	check(shared.get("kind") == Sharing.COURSE and shared.data.pieces[1] == split.pieces[1], "and goes back out through Share the same")
	if not shares.is_empty():
		shares[0].hide()
	await frames()


## The saved courses are picture cards in a grid, picked by tapping, and a
## pad moves across and down it.
func _grid(menu: CreationsMenu, zulu: String, alpha: String) -> void:
	get_window().size = Vector2i(1280, 720)
	await frames(8)
	var cards: Array = menu._rows
	check(cards.size() == 3 and cards.all(func(c): return c is MenuCard) and menu._list_scroll.find_children("*", "GridContainer", true, false)[0].columns >= 3, "saved courses are picture cards in a grid")
	var zulu_card: MenuCard = menu._list_scroll.card_for(zulu)
	check(zulu_card.find_children("*", "CourseOutlineView", true, false).size() == 1, "a course card shows its outline")
	zulu_card.grab_focus()
	zulu_card.pressed.emit()
	check(menu.selected == zulu and zulu_card.get_theme_stylebox("normal") == PictureGrid._box("normal", true)
		and menu._list_scroll.card_for(alpha).get_theme_stylebox("normal") == PictureGrid._box("normal", false), "tapping a card picks it and lights it up")
	check(menu._actions[0].disabled == false, "the actions act on the picked card")
	var first: MenuCard = cards[0]
	var right := first.find_valid_focus_neighbor(SIDE_RIGHT)
	if right is IconButton and first.get_global_rect().encloses(right.get_global_rect()):
		right = right.find_valid_focus_neighbor(SIDE_RIGHT)
	check(right == cards[1], "right goes along the row, by way of a course's test drive button")
	check(first.find_valid_focus_neighbor(SIDE_BOTTOM) in menu._actions, "down from the last row goes to the actions")
	check(first.find_valid_focus_neighbor(SIDE_TOP) in menu._tabs, "up from the first row goes to the tabs")
	get_window().size = Vector2i(960, 540)
	await frames()


## A cup's card shows its first four courses' outlines.
func _cup_pictures(cup_path: String) -> void:
	var kept := FileAccess.get_file_as_string(cup_path)
	var cup := CupDesign.load_file(cup_path)
	for key in ["peach_pit", "lemon_lake", "peach_pit", "lemon_lake", "peach_pit"]:
		cup.add(Tracks.path_of(key))
	var own := CourseDesign.load_file(Tracks.path_of("peach_pit"))
	own.name = "Own in cup"
	cup.races[1] = {"from": "user://courses/gone.json", "course": own.to_dict()}
	var other := CupDesign.new()
	other.name = "One race cup"
	other.add(Tracks.path_of("lemon_lake"))
	var other_path := other.save()
	cup.save(cup_path)
	var menu: CreationsMenu = screen()
	menu.refresh()
	await frames(20)
	var picture: Array = menu._list_scroll.card_for(cup_path).find_children("*", "CupPicture", true, false)
	var views: Array = picture[0].get_children() if not picture.is_empty() else []
	check(views.size() == 4 and picture[0].columns == 2 and views.all(func(v): return v is CourseOutlineView), "a cup card shows a 2x2 of its first four courses")
	check(views.size() == 4 and views[0].path == Tracks.path_of("peach_pit") and views[1].path == "" and views[1]._text != "", "the game's courses come from their files and yours from the cup")
	await outlines_done()
	check(views.size() == 4 and not views[1]._outline.is_empty() and views[1]._outline.name == "Own in cup", "a course kept in the cup gets its outline")
	var single: Array = menu._list_scroll.card_for(other_path).find_children("*", "CupPicture", true, false)
	check(single.size() == 1 and single[0].get_child_count() == 1 and single[0].columns == 1, "a cup of one course shows just that one")
	DirAccess.remove_absolute(other_path)
	put(cup_path, kept)
	menu.refresh()
	await frames()


## The pictures made in the background read files lightly, skip ones that
## can't be read and remember what's made for the next launch.
func _background_fill() -> void:
	var pictures: CreationPictures = Game.get_node_or_null("CreationPictures")
	check(pictures != null, "the game has a background picture maker")
	if pictures == null:
		return
	CreationPictures.run_headless = true
	CreationPictures._jobs.clear()
	CreationPictures._queued.clear()
	CreationPictures._made.clear()
	CreationPictures._made_loaded = true
	var broken := Sharing.path_for(Sharing.CUP, "A broken cup")
	put(broken, "{not a cup")
	var cup := CupDesign.new()
	cup.name = "Fill cup"
	var own := CourseDesign.load_file(Tracks.path_of("peach_pit"))
	own.name = "Fill own course"
	cup.races.append({"from": "", "course": own.to_dict()})
	cup.add(Tracks.path_of("lemon_lake"))
	var cup_path := cup.save()
	CreationPictures.later_all()
	check(CreationPictures._jobs.any(func(job): return job[1] == broken), "the background fill asks for a cup that can't be read")
	# Outlines are worked out on other threads, so this waits in real time.
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 60000:
		if CreationPictures._jobs.is_empty() and pictures._outline_key == "":
			break
		pictures.run_jobs(null)
		await get_tree().process_frame
		OS.delay_msec(2)
	check(CreationPictures._jobs.is_empty() and CreationPictures._made.has(broken), "a cup that can't be read is skipped")
	var saved := CupDesign.load_file(cup_path)
	check(CreationPictures._made.has(cup_path) and CourseOutline.is_kept(CourseOutline.data_key(JSON.stringify(saved.races[0].course))) and CourseOutline.is_ready(Tracks.path_of("lemon_lake")), "a cup's courses get their outlines")
	CreationPictures.write_made()
	CreationPictures._made.clear()
	CreationPictures._made_loaded = false
	CreationPictures.later_all()
	check(CreationPictures._jobs.is_empty(), "the next launch has nothing to redo")
	DirAccess.remove_absolute(broken)
	DirAccess.remove_absolute(cup_path)
	CreationPictures.run_headless = false
