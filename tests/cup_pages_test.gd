extends Node

## The cup screen's pages: Classic and World from data/grand_prix.json, then
## Your cups. LB/RB, Q/E, a swipe and the d-pad off the edge turn the page,
## Back from a cup comes back to its page, and the header still fits.
##
##   XDG_DATA_HOME=build/creations/cup_pages tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/cup_pages_test.tscn

const CLASSIC_IDS := ["baseplate", "sprocket", "gravel", "flywheel", "legends", "corkscrew", "axle", "chicane", "turbo", "hangar", "keystone", "gearbox"]
const WORLD_IDS := ["farm", "polar", "harbour", "fairground", "volcano", "canyon", "city", "alpine", "island", "jungle", "sky", "moon"]

var failures := 0
var host: Node


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func screen() -> Node:
	for i in range(host.get_child_count() - 1, -1, -1):
		var child := host.get_child(i)
		if not child.is_queued_for_deletion():
			return child
	return null


func focused() -> Control:
	return get_viewport().gui_get_focus_owner()


func pad(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)


## A finger sliding from `from` to `to`, on the screen's 1280 by 720 layout.
func swipe(from: Vector2, to: Vector2) -> void:
	# Touches come in window pixels, which the layout is scaled to.
	var window := get_tree().root.get_final_transform()
	from = window * from
	to = window * to
	var down := InputEventScreenTouch.new()
	down.position = from
	down.pressed = true
	Input.parse_input_event(down)
	await frames(1)
	var drag := InputEventScreenDrag.new()
	drag.position = to
	drag.relative = to - from
	Input.parse_input_event(drag)
	await frames(1)
	var up := InputEventScreenTouch.new()
	up.position = to
	up.pressed = false
	Input.parse_input_event(up)
	await frames(3)


func title_of(grid: CupGrid) -> String:
	return MenuStyle.ribbon_label(grid._header.get_child(0)).text


## Where the title, its arrows, the picks and Back are, rounded to a pixel.
func header_rects(grid: CupGrid) -> Array:
	var back: Control = grid._header.get_child(grid._header.get_child_count() - 1)
	var rects := []
	for c in [grid._header.get_child(0), grid._back_arrow, grid._next_arrow, grid._conditions_row, back]:
		var r: Rect2 = (c as Control).get_global_rect()
		rects.append(Rect2(r.position.round(), r.size.round()))
	return rects


func cup_ids(grid: CupGrid) -> Array:
	return grid._grid.get_children().filter(func(c): return c.has_meta("cup")).map(func(c): return str(c.get_meta("cup")))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.size = Vector2i(1280, 720)
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	await frames(2)
	_split()
	await _stock_outlines()
	await _most_on_a_page()
	await _turning()
	await _back_to_the_page()
	await _your_cups_scroll()
	await _not_ready()
	await _courses_not_ready()
	await _header_fits()
	print("cup pages: %s" % ("passed" if failures == 0 else "%d failed" % failures))
	get_tree().quit(1 if failures > 0 else 0)


func _split() -> void:
	print("-- Pages from the cups file")
	check(GrandPrix.cups_on("classic").map(func(c): return c.id) == CLASSIC_IDS, "Classic has the first twelve cups in order")
	check(GrandPrix.cups_on("world").map(func(c): return c.id) == WORLD_IDS, "World has the other twelve in order")


## Check before even one frame or a chance for background work.
func _stock_outlines() -> void:
	CourseOutlineView.warm_cups()
	var sheet := CourseOutlineView._cup_sheet
	var index := CourseOutlineView._cup_index
	var bounds := Rect2(Vector2.ZERO, sheet.get_size())
	var used := {}
	var grid := CupGrid.new()
	add_child(grid)
	for page in [CupGrid.CLASSIC, CupGrid.WORLD]:
		grid._turn(page)
		var maps := grid._grid.find_children("*", "CourseOutlineView", true, false)
		var missing := []
		for view: CourseOutlineView in maps:
			var id := Tracks.id_of(view.path)
			var entry: Array = index.courses.get(id, [])
			if not view._tile.has_area() or not bounds.encloses(view._tile) or used.has(view._tile) or view.is_processing():
				missing.append(id)
			elif entry[2] != FileAccess.get_md5(view.path) or entry[3] != view.colour.to_html():
				missing.append(id)
			used[view._tile] = true
		check(maps.size() == 48 and missing.is_empty(), "%s has 48 current outlines before the first frame. Rebuild tools/shots/cup_outlines.tscn if stale %s" % [page, missing])
	grid._turn(CupGrid.CLASSIC)
	await frames(2)
	grid.free()


func _most_on_a_page() -> void:
	print("-- Twelve at most")
	var was := GrandPrix._cups
	var more: Array = was.duplicate(true)
	for i in 6:
		var extra: Dictionary = was[0].duplicate(true)
		extra.id = "extra_%d" % i
		more.append(extra)
	GrandPrix._cups = more
	var grid := CupGrid.new(Game.MODE_TIME_TRIAL, true)
	add_child(grid)
	await frames(3)
	var cards := grid._grid.get_children()
	check(cards.size() == 12, "fourteen classic cups make twelve cards (%d)" % cards.size())
	check(cards[0].number == "01" and cards[11].number == "12", "numbered 01 to 12")
	check(not cards.any(func(c): return c.has_meta("yours")), "with no Your courses card among them")
	grid.free()
	# Twelve make 4 by 3, all on screen with the trophies a good size, on a
	# phone, a computer and a tablet.
	for screen_size in [Vector2i(1560, 720), Vector2i(1280, 720), Vector2i(1280, 768)]:
		get_tree().root.size = screen_size
		for two in [false, true]:
			grid = CupGrid.new(Game.MODE_RACE, not two)
			add_child(grid)
			await frames(4)
			var last: Control = grid._grid.get_child(11)
			var trophy: float = grid._pictures[0].size.y
			var label := "%s at %s" % ["two players" if two else "one player", screen_size]
			check(grid._grid.columns == 4, "%s: 4 across (%d)" % [label, grid._grid.columns])
			check(last.get_global_rect().end.y <= grid.size.y + 1.0, "%s: all three rows on screen (%d of %d)" % [label, last.get_global_rect().end.y, grid.size.y])
			check(trophy >= 70.0, "%s: trophies %d tall" % [label, trophy])
			_card_fits(grid, label)
			grid.free()
	get_tree().root.size = Vector2i(1280, 720)
	GrandPrix._cups = was
	# Twelve make three rows of 4.
	for which in [[CupGrid.CLASSIC, 3], [CupGrid.WORLD, 3]]:
		CupGrid._last_page[Game.MODE_PRACTICE] = which[0]
		grid = CupGrid.new(Game.MODE_PRACTICE, true)
		add_child(grid)
		await frames(3)
		var rows := ceili(grid._grid.get_child_count() / float(grid._grid.columns))
		check(grid._grid.columns == 4 and rows == which[1], "%s: 4 across in %d rows" % [which[0], rows])
		grid.free()
	CupGrid._last_page.erase(Game.MODE_PRACTICE)
	# Turning the page keeps the trophies the size they were.
	CupGrid._last_page[Game.MODE_PRACTICE] = CupGrid.WORLD
	grid = CupGrid.new(Game.MODE_PRACTICE, true)
	add_child(grid)
	await frames(3)
	var first: float = grid._pictures[0].size.y
	grid._turn(CupGrid.CLASSIC)
	await frames(3)
	var turned: float = grid._pictures[0].size.y
	grid._turn(CupGrid.WORLD)
	await frames(3)
	var back: float = grid._pictures[0].size.y
	check(absf(turned - first) < 1.0 and absf(back - first) < 1.0, "turning the page keeps the trophies %d tall (%d, then %d)" % [first, turned, back])
	grid.free()
	CupGrid._last_page.erase(Game.MODE_PRACTICE)


## Each cup's words, medals and layouts sit inside its card, with the layouts
## big enough to tell apart.
func _card_fits(grid: CupGrid, label: String) -> void:
	var outside := []
	var smallest := Vector2(INF, INF)
	for card: MenuCard in grid._grid.get_children():
		var inside := card.get_global_rect().grow(-4.0)
		var words: Label = card.content.get_node("Head").get_child(0)
		if not inside.encloses(words.get_global_rect()) or words.get_visible_line_count() < words.get_line_count():
			outside.append(words.text)
		var medals: CupGrid.Medals = card.get_meta("medals")
		if not inside.encloses(medals.get_global_rect()) or medals.colours.size() != Difficulty.LEVELS.size() or medals.size.x < 80.0:
			outside.append("%s's medals" % words.text)
		var trophy: TextureRect = card.get_meta("trophy")
		if not inside.encloses(trophy.get_global_rect()) or trophy.size.x < 80.0:
			outside.append("%s's trophy" % words.text)
		var maps := card.find_children("*", "CourseOutlineView", true, false)
		if maps.size() != 4:
			outside.append("%s has %d layouts" % [words.text, maps.size()])
		for view: Control in maps:
			smallest = smallest.min(view.size)
			if not inside.encloses(view.get_global_rect()):
				outside.append("%s's layouts" % words.text)
	check(outside.is_empty(), "%s: everything's inside its card (%s)" % [label, ", ".join(outside)])
	check(smallest.x >= 64.0 and smallest.y >= 56.0, "%s: course layouts are at least 64 by 56 (%s)" % [label, smallest])


func _turning() -> void:
	print("-- Turning the page")
	Game.show_cups()
	await frames(3)
	var grid: CupGrid = screen()
	check(grid.page == CupGrid.CLASSIC and cup_ids(grid) == CLASSIC_IDS, "the Grand Prix opens on Classic")
	check(title_of(grid) == "Classic cups", "titled Classic cups (%s)" % title_of(grid))
	check(grid._back_arrow.disabled and not grid._next_arrow.disabled, "with the arrow back faded on the first page")
	check(cup_ids(grid).size() == grid._grid.get_child_count(), "and no Your cups card among the cups")
	check(grid._grid.get_child(0).number == "01", "numbered from 01")
	var header_at := header_rects(grid)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(grid.page == CupGrid.WORLD and cup_ids(grid) == WORLD_IDS, "RB goes to World")
	check(header_rects(grid) == header_at, "with the title, arrows, picks and Back where they were")
	check(title_of(grid) == "World cups", "titled World cups")
	check(focused() != null and focused().get_meta("cup", "") == "farm", "with its first cup picked out")
	check(grid._grid.get_child(0).number == "01", "numbered from 01 again")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(grid.page == CupGrid.YOURS and title_of(grid) == "Your cups", "RB again goes to Your cups")
	check(grid._next_arrow.disabled and not grid._back_arrow.disabled, "with the arrow on faded on the last page")
	check(header_rects(grid) == header_at, "and the header still where it was")
	check(grid._grid.get_children().any(func(c): return c.has_meta("make")), "which has Make a cup")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(grid.page == CupGrid.CLASSIC, "and round to Classic")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(grid.page == CupGrid.YOURS, "LB goes back round to Your cups")
	await key(KEY_E)
	check(grid.page == CupGrid.CLASSIC, "E goes to the next page")
	await key(KEY_Q)
	check(grid.page == CupGrid.YOURS, "Q to the one before")
	grid._turn(CupGrid.CLASSIC)
	await frames(2)
	grid._next_arrow.pressed.emit()
	await frames(2)
	check(grid.page == CupGrid.WORLD, "the arrow on goes to the next page")
	grid._back_arrow.pressed.emit()
	grid._back_arrow.pressed.emit()
	await frames(2)
	check(grid.page == CupGrid.CLASSIC, "and the arrow back to the one before, stopping at the first")
	grid._next_arrow.pressed.emit()
	await frames(2)
	var middle := grid.size * 0.5
	await swipe(middle, middle + Vector2(300.0, 0.0))
	check(grid.page == CupGrid.CLASSIC, "a swipe to the right goes to the page before")
	await swipe(middle, middle - Vector2(300.0, 0.0))
	check(grid.page == CupGrid.WORLD, "and to the left the next")
	await swipe(middle, middle - Vector2(60.0, 0.0))
	check(grid.page == CupGrid.WORLD, "a short slide doesn't (%s, %s)" % [grid.page, screen()])
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(grid.page == CupGrid.YOURS, "back on Your cups")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	# The d-pad off the right of the top row.
	var across := grid._grid.columns
	for i in across - 1:
		await pad(JOY_BUTTON_DPAD_RIGHT)
	check(focused() == grid._grid.get_child(across - 1), "along to the end of the top row (%s, %d across)" % [focused(), across])
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(grid.page == CupGrid.WORLD and focused() != null and focused().get_meta("cup", "") == "farm", "the d-pad off the right goes to World's first cup (%s, %s)" % [grid.page, focused()])
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(grid.page == CupGrid.CLASSIC, "and off the left back to Classic")

	# Outside a Grand Prix the third page opens your courses.
	Game.show_tracks(Game.MODE_TIME_TRIAL, true)
	await frames(3)
	grid = screen()
	check(grid._page_title(CupGrid.YOURS) == "Your courses", "a time trial has Your courses for the third page")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(screen() == grid and grid.page == CupGrid.WORLD, "RB goes to World")
	grid._next_arrow.pressed.emit()
	await frames(3)
	check(screen() == grid and grid.page == CupGrid.YOURS and title_of(grid) == "Your courses", "and the arrow on from there turns to Your courses")
	check(grid._grid.get_children().any(func(c): return c.has_meta("add")), "which has Add a course")
	check(grid._next_arrow.disabled and not grid._back_arrow.disabled, "with the arrow back still there")
	grid._back_arrow.pressed.emit()
	await frames(3)
	check(screen() == grid and grid.page == CupGrid.WORLD, "and it goes back to World")
	Game.show_menu()
	await frames(2)


func _back_to_the_page() -> void:
	print("-- Back to the page")
	Game.show_cups()
	await frames(3)
	var grid: CupGrid = screen()
	if grid.page != CupGrid.WORLD:
		grid._turn(CupGrid.WORLD)
	await frames(2)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	var picked: String = focused().get_meta("cup", "") if focused() != null else ""
	check(picked == "harbour", "on World's third cup (%s)" % picked)
	await pad(JOY_BUTTON_A)
	await frames(3)
	check(not screen() is CupGrid, "opening it leaves the cups")
	await pad(JOY_BUTTON_B)
	await frames(3)
	grid = screen() as CupGrid
	check(grid != null and grid.page == CupGrid.WORLD, "Back comes back to World")
	check(focused() != null and focused().get_meta("cup", "") == "harbour", "with that cup picked out")
	Game.show_your_cups()
	await frames(3)
	check((screen() as CupGrid).page == CupGrid.YOURS, "show_your_cups opens on Your cups")
	# LB/RB and Q/E leave the page alone while a window is open over it.
	var add: MenuCard = screen()._grid.get_children().filter(func(c): return c.has_meta("add"))[0]
	add.tapped.emit()
	await frames(3)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await key(KEY_E)
	check((screen() as CupGrid).page == CupGrid.YOURS, "RB and E don't turn the page behind Add a cup")
	for window in screen().find_children("*", "Window", true, false):
		window.hide()
	await frames(2)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check((screen() as CupGrid).page == CupGrid.CLASSIC, "and do once it's closed")
	Game.show_menu()
	await frames(2)


func _your_cups_scroll() -> void:
	print("-- Thirteen cups of your own")
	var paths: Array[String] = []
	for i in 13:
		var mine := CupDesign.new()
		mine.name = "Pages test cup %02d" % i
		mine.add(Tracks.path_of("peach_pit"))
		mine.add(Tracks.path_of("lemon_lake"))
		paths.append(mine.save())
	Game.show_your_cups()
	await frames(4)
	var grid: CupGrid = screen()
	var mine_cards := grid._grid.get_children().filter(func(c): return str(c.get_meta("cup", "")).begins_with("mine_"))
	check(mine_cards.size() >= 13, "all thirteen are there (%d)" % mine_cards.size())
	check(grid._grid.get_child_count() == mine_cards.size() + 2, "with Make a cup and Add a cup after them")
	check(grid._sort.visible, "Your cups has Sort")
	grid._sort.pressed.emit()
	var choices := grid._sort.get_child(0).get_child(0)
	choices.get_child(1).pressed.emit()
	await frames(2)
	var ordered := grid._grid.get_children().map(func(c): return c.get_meta("sort_path", "")).filter(func(p): return p in paths)
	var reversed := paths.duplicate()
	reversed.reverse()
	check(ordered == reversed and grid._grid.get_child(-1).has_meta("add") and grid._grid.get_child(-2).has_meta("make"), "Z to A keeps Make and Add at the end")
	grid._sort.pressed.emit()
	grid._sort.get_child(0).get_child(0).get_child(0).pressed.emit()
	var scroll := grid._column.get_parent().get_parent() as ScrollContainer
	var bar := scroll.get_v_scroll_bar()
	check(bar.max_value > bar.page + 1.0, "and the page scrolls (%d of %d, screen %s, %d across)" % [bar.page, bar.max_value, grid.size, grid._grid.columns])
	var mine_trophy: float = grid._pictures[0].size.y
	var mine_width: float = grid._grid.get_child(0).size.x
	grid._turn(CupGrid.WORLD)
	await frames(3)
	check(not grid._sort.visible, "World cups keep their race order")
	check(grid._grid.columns == 4 and absf(grid._pictures[0].size.y - mine_trophy) < 1.0 and absf(grid._grid.get_child(0).size.x - mine_width) < 1.0, "your cups are the size of the game's (trophy %d and %d, card %d and %d)" % [mine_trophy, grid._pictures[0].size.y, mine_width, grid._grid.get_child(0).size.x])
	for path in paths:
		DirAccess.remove_absolute(path)
	Game.show_menu()
	await frames(2)


func _not_ready() -> void:
	print("-- A cup that isn't ready")
	# Forget earlier runs' checks, so these cups start unchecked.
	CupDesign.checks().forget()
	var ready := CupDesign.new()
	ready.name = "Pages test ready cup"
	ready.add(Tracks.path_of("peach_pit"))
	ready.races.append({"from": "", "course": CourseDesign.load_file(Tracks.path_of("lemon_lake")).to_dict()})
	var unfinished := CupDesign.new()
	unfinished.name = "Pages test unfinished cup"
	unfinished.add(Tracks.path_of("peach_pit"))
	# The road stops short of the start.
	var broken := CourseDesign.load_file(Tracks.path_of("lemon_lake")).to_dict()
	broken.pieces.resize(broken.pieces.size() - 3)
	unfinished.races.append({"from": "", "course": broken})
	var paths := [ready.save(), unfinished.save()]
	var ids := paths.map(func(p): return CupDesign.id_of(p))
	var shown := func() -> Array:
		return (screen() as CupGrid)._grid.get_children().map(func(c): return c.get_meta("cup", "")).filter(func(id): return id in ids)
	Game.show_your_cups()
	await frames(2)
	check(shown.call().size() == 2 and not (screen() as CupGrid)._unchecked.is_empty(), "both show straight away while they're checked (%s)" % [shown.call()])
	var from := Time.get_ticks_msec()
	while not (screen() as CupGrid)._unchecked.is_empty() and Time.get_ticks_msec() - from < 30000:
		await frames(1)
	await frames(1)
	check(shown.call() == [ids[0]], "the unfinished one goes once it's checked")
	var ready_card: Control = (screen() as CupGrid)._grid.get_children().filter(func(c): return c.get_meta("cup", "") == ids[0])[0]
	var views := ready_card.find_children("*", "CourseOutlineView", true, false)
	from = Time.get_ticks_msec()
	while views.any(func(v): return v._outline.is_empty()) and Time.get_ticks_msec() - from < 30000:
		await frames(1)
	await frames(3)
	check(views.size() == 2 and views[0].get_parent().modulate.a == 1.0 and (screen() as CupGrid)._waiting_maps.is_empty(), "the saved cup shows both layouts together")
	check(views.size() == 2 and not views.any(func(v): return v._outline.is_empty()), "a course that's only in the cup has its outline too")
	Game.show_menu()
	await frames(2)
	Game.show_your_cups()
	await frames(1)
	check(shown.call() == [ids[0]] and (screen() as CupGrid)._unchecked.is_empty(), "and it's left off straight away after that")
	# Checked here with no threads, as on the web.
	for path in paths:
		var file := FileAccess.open(path, FileAccess.READ_WRITE)
		file.seek_end()
		file.store_string("\n")
		file.close()
	CourseOutline.no_threads = true
	Game.show_menu()
	await frames(2)
	Game.show_your_cups()
	await frames(1)
	check(shown.call() == [ids[0]] and (screen() as CupGrid)._unchecked.is_empty(), "with no threads it's left off straight away")
	CourseOutline.no_threads = false
	for path in paths:
		DirAccess.remove_absolute(path)
	Game.show_menu()
	await frames(2)


func _courses_not_ready() -> void:
	print("-- A course of yours that isn't ready")
	# Forget earlier runs' checks, so these courses start unchecked.
	CourseDesign.checks().forget()
	var good := CourseDesign.load_file(Tracks.path_of("lemon_lake"))
	good.name = "Pages test ready course"
	var unfinished := CourseDesign.load_file(Tracks.path_of("lemon_lake"))
	unfinished.name = "Pages test unfinished course"
	# The road stops short of the start.
	unfinished.pieces.resize(unfinished.pieces.size() - 3)
	var paths := [good.save(), unfinished.save()]
	var shown := func() -> Array:
		return (screen() as CupGrid)._grid.get_children().map(func(c): return c.get_meta("track", "")).filter(func(p): return p in paths)
	var open := func() -> void:
		Game.show_tracks(Game.MODE_TIME_TRIAL, true)
		await frames(1)
		(screen() as CupGrid)._turn(CupGrid.YOURS)
	await open.call()
	check(shown.call().size() == 2 and not (screen() as CupGrid)._unchecked.is_empty(), "both show straight away while they're checked (%s)" % [shown.call()])
	var from := Time.get_ticks_msec()
	while not (screen() as CupGrid)._unchecked.is_empty() and Time.get_ticks_msec() - from < 30000:
		await frames(1)
	await frames(1)
	check(shown.call() == [paths[0]], "the unfinished one goes once it's checked")
	check(paths[0] in CourseGrid.your_courses() and not paths[1] in CourseGrid.your_courses(), "and your_courses() agrees")
	Game.show_menu()
	await frames(2)
	await open.call()
	check(shown.call() == [paths[0]] and (screen() as CupGrid)._unchecked.is_empty(), "and it's left off straight away after that")
	# Tapping one still being checked waits for it, and drops it if it isn't ready.
	for path in paths:
		var file := FileAccess.open(path, FileAccess.READ_WRITE)
		file.seek_end()
		file.store_string("\n")
		file.close()
	Game.show_menu()
	await frames(2)
	await open.call()
	var grid := screen() as CupGrid
	var cards := grid._grid.get_children().filter(func(c): return c.get_meta("track", "") == paths[1])
	if cards.size() == 1:
		(cards[0] as MenuCard).tapped.emit()
	await frames(1)
	check(screen() == grid and shown.call().size() <= 1 and not paths[1] in shown.call(), "tapping the unfinished one while it's checked drops it")
	# Checked here with no threads, as on the web.
	for path in paths:
		var file := FileAccess.open(path, FileAccess.READ_WRITE)
		file.seek_end()
		file.store_string("\n")
		file.close()
	CourseOutline.no_threads = true
	Game.show_menu()
	await frames(2)
	await open.call()
	check(shown.call() == [paths[0]] and (screen() as CupGrid)._unchecked.is_empty(), "with no threads it's left off straight away")
	CourseOutline.no_threads = false
	for path in paths:
		DirAccess.remove_absolute(path)
	Game.show_menu()
	await frames(2)


func _header_fits() -> void:
	print("-- Header fits")
	var was_versus := Game.versus
	Game.versus = false
	for screen_size in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		get_tree().root.size = screen_size
		for two in [false, true]:
			var cups := CupGrid.new(Game.MODE_RACE, not two)
			add_child(cups)
			await frames(4)
			var room := Rect2(Vector2.ZERO, cups.size)
			var outside := []
			var back: Control = cups._header.get_child(cups._header.get_child_count() - 1)
			var watch: Array = [back, cups._options, cups._reversed, cups._mirrored]
			watch.append_array([cups._back_arrow, cups._next_arrow])
			for c in watch:
				if c != null and not room.encloses(c.get_global_rect().grow(-1.0)):
					outside.append(c.text if c.text != "" else c.tooltip_text)
			if cups._grid.get_global_rect().end.x > cups.size.x + 1.0:
				outside.append("the cups")
			if cups._header.get_child(0).get_global_rect().intersects(cups._conditions_row.get_global_rect().grow(-1.0)):
				outside.append("title over the conditions")
			var label := "%s at %s" % ["two players" if two else "one player", screen_size]
			check(outside.is_empty(), "%s: everything's on screen (%s)" % [label, ", ".join(outside)])
			if not two and screen_size.x >= 1600:
				check(cups._conditions_row.get_parent() == cups._header, "%s: the picks stay in the title row" % label)
			cups.free()
	# A camera hole down the left side widens both margins, and the title
	# shortens so its arrows and Back still fit.
	get_tree().root.size = Vector2i(1280, 720)
	var scale := SafeArea.screen_size(get_viewport()) / get_viewport().get_visible_rect().size
	SafeArea.pretend = [Rect2(Vector2(0.0, 300.0) * scale, Vector2(230.0, 120.0) * scale)]
	for alone in [true, false]:
		var cups := CupGrid.new(Game.MODE_RACE, alone)
		add_child(cups)
		await frames(60)
		var room := Rect2(Vector2.ZERO, cups.size)
		var outside := []
		var back: Control = cups._header.get_child(cups._header.get_child_count() - 1)
		var title: Control = cups._header.get_child(0)
		var watch: Array = [title, back]
		watch.append_array([cups._back_arrow, cups._next_arrow])
		for c in watch:
			if not room.encloses(c.get_global_rect().grow(-1.0)):
				outside.append(c.get_class() if not c is Button else c.tooltip_text if c.text == "" else c.text)
		if title.get_global_rect().intersects(back.get_global_rect().grow(-1.0)):
			outside.append("overlapping")
		if not title.get_global_rect().grow(1.0).encloses(cups._next_arrow.get_global_rect()):
			outside.append("arrow off the title")
		var margin := MenuStyle.page_margin(cups._column)
		check(margin.get_theme_constant("margin_left") > 220, "the hole widens the margin (%d)" % margin.get_theme_constant("margin_left"))
		check(outside.is_empty(), "%s with a camera hole: title, arrows and Back fit (%s)" % [title_of(cups), ", ".join(outside)])
		# However little room there is, the title and its arrows keep inside it.
		var ribbon := title as PanelContainer
		MenuStyle.fit_ribbon(ribbon, "Classic cups", 320.0)
		check(ribbon.get_combined_minimum_size().x <= 321.0, "squeezed to 320, the title with its arrows fits (%d)" % ribbon.get_combined_minimum_size().x)
		cups.free()
	SafeArea.pretend = []
	Game.versus = was_versus
