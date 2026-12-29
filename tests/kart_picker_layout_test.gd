extends Node

## The kart picker: its two sections, 7 cards to a row or as many as fit, with
## their words inside them and a whole row of stock ones on screen, the same on
## the driver picker, the stats panel, everything fitting with and without a
## camera hole, the New kart round trip, racing a saved kart and
## falling back when it's gone.
##
##   XDG_DATA_HOME=SCRATCH tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/kart_picker_layout_test.tscn

var failures := 0
var checks := 0
var host: Node


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func screen() -> Node:
	return Game._screen


func wait_for(kind: Variant) -> Node:
	var before := screen()
	for i in 300:
		await frames(1)
		if is_instance_of(screen(), kind) and screen() != before:
			return screen()
	return null


func _ready() -> void:
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	await frames(5)
	var was_kart := Game.kart_choice()
	var was_two := Game.player_two_kart()
	for path in KartDesign.saved_paths():
		DirAccess.remove_absolute(path)
	await _sections()
	await _starting_driver()
	await _layout()
	get_tree().root.size = Vector2i(1280, 720)
	await frames(2)
	var saved := await _new_kart()
	await _saved_kart_races(saved)
	await _deleted_falls_back(saved)
	Game.set_kart_choice(was_kart)
	Game.set_setting("race", "player_two", was_two)
	SafeArea.pretend.assign([])
	print("%d kart picker checks passed, %d failed." % [checks - failures, failures])
	get_tree().quit(1 if failures else 0)


func _sections() -> void:
	print("-- Sections")
	Game._swap(KartPicker.new(Game.show_menu, Game.show_menu, true))
	await frames(4)
	var picker := screen() as KartPicker
	var headings := picker.find_children("*", "Label", true, false).filter(func(l): return l.text.to_upper() in ["YOUR KARTS", "STOCK KARTS"]).map(func(l): return l.text.to_upper())
	check(headings == ["YOUR KARTS", "STOCK KARTS"], "your karts then stock karts (%s)" % [headings])
	var yours: Array = picker.yours.get_children()
	check(yours.size() == 2 and yours[0].get_meta("kart", "") == Game.OWN_KART and yours[1] == picker.new_card, "with no saved karts it's the garage kart and New kart")
	var name: Label = yours[0].find_child("Name", true, false)
	check(name.text == Game.design.name, "the garage kart goes by its own name (%s)" % name.text)
	check(picker.stock.get_child_count() == Game.stock_keys().size(), "every stock kart in its own section")
	var room := MenuStyle.page_room(picker._column)
	check(picker.yours.columns == DriverGrid.across(room) and picker.stock.columns == DriverGrid.across(room), "as many to a row as the driver cards")
	var weight: Label = picker._cards[Game.DEFAULT_STOCK].find_child("Weight", true, false)
	check(weight != null and weight.text.ends_with(" kg"), "each card says its weight (%s)" % (weight.text if weight else ""))
	picker._cards["scrambler"].tapped.emit()
	var picked: Dictionary = picker.amounts_for(Game.stock_kart("scrambler"))
	check(Game.kart_choice() == "scrambler" and is_equal_approx(picker._bars["speed"].amount, picked.speed), "picking a kart shows its bars")
	var other: String = Game.stock_keys().filter(func(k): return k != "scrambler" and not is_equal_approx(picker.amounts_for(Game.stock_kart(k)).speed, picked.speed))[0]
	picker._cards[other].grab_focus()
	await frames(1)
	check(is_equal_approx(picker._bars["speed"].reference, picked.speed) and picker._kart_name.text == Game.stock_kart(other).name, "the preview names the kart and compares it to the selected one")
	check(is_equal_approx(picker._bars["speed"].amount, picker.amounts_for(Game.stock_kart(other)).speed), "moving onto a card shows its bars")
	picker._race.grab_focus()
	await frames(1)
	check(is_equal_approx(picker._bars["speed"].amount, picked.speed), "and moving off goes back to the picked kart's")
	# A saved copy of the garage kart is only shown once, as the garage card.
	var copy_path := Game.design.duplicate_design().save()
	Game.set_kart_choice(KartDesign.key_for(copy_path))
	Game._swap(KartPicker.new(Game.show_menu, Game.show_menu, true))
	await frames(4)
	picker = screen() as KartPicker
	check(picker.yours.get_child_count() == 2 and picker.chosen() == Game.OWN_KART, "a saved copy of the garage kart isn't shown twice (%d cards, %s)" % [picker.yours.get_child_count(), picker.chosen()])
	DirAccess.remove_absolute(copy_path)


func _starting_driver() -> void:
	var original := Game.character
	Game.character = Game.roster_driver("racer")
	var picked := []
	Game._swap(DriverPicker.new(func(k): picked.append(k), Game.show_menu, "stock:racer", "stock:racer", 2))
	await frames(4)
	var grid := (screen() as DriverPicker).grid
	var own: Button = grid.cards[CharacterDesign.OWN_KEY]
	check(not grid.cards.has("stock:racer") and grid.marked_card() == own, "the unchanged Racer has one card, marked for either pick")
	check(own.find_children("*", "Label", true, false).any(func(l): return l.text == "P1"), "both keys share the P1 tag")
	own.pressed.emit()
	check(picked == ["stock:racer"], "confirming the same driver keeps the stock pick")
	Game.character = Game.character.duplicate_design()
	Game.character.name = "Custom"
	Game._swap(DriverPicker.new(func(_k): pass, Game.show_menu))
	await frames(4)
	grid = (screen() as DriverPicker).grid
	check(grid.cards.has("stock:racer") and grid.cards.has(CharacterDesign.OWN_KEY), "a renamed driver and Racer both have cards")
	Game.character = original


func _layout() -> void:
	print("-- Layout")
	var stock := Game.stock_keys()
	for entry in [["Red Rocket", 0], ["A kart with a very long name yes", 4]]:
		var kart := Game.stock_kart(stock[entry[1]])
		kart.name = entry[0]
		kart.save()
	for size in [Vector2i(1600, 720), Vector2i(1280, 720)]:
		get_tree().root.size = size
		await frames(2)
		for holes in [[], [Rect2(0, 320, 70, 80)]]:
			SafeArea.pretend.assign(holes)
			for setup in [[true, 0], [true, 1], [false, 2]]:
				await _kart_layout(size, holes.size(), setup)
			for player in 3:
				await _driver_layout(size, holes.size(), player)
	SafeArea.pretend.assign([])


func _kart_layout(size: Vector2i, holes: int, setup: Array) -> void:
	Game.set_kart_choice(Game.OWN_KART)
	Game.set_setting("race", "player_two", Game.OWN_KART)
	Game._swap(KartPicker.new(Game.show_menu, Game.show_menu, setup[0], setup[1]))
	await frames(6)
	var picker := screen() as KartPicker
	var what := "player %d, %d holes at %s" % [setup[1], holes, size]
	var wide := get_viewport().get_visible_rect().size.x
	var back: Control = picker.find_children("*", "Button", true, false).filter(func(b): return b.text == "Back")[0]
	check(back.get_global_rect().end.x <= wide + 0.5 and picker._race.get_global_rect().end.x <= wide + 0.5, "Back and %s fit, %s" % [picker._race.text, what])
	var title := MenuStyle.ribbon_label(MenuStyle.page_margin(picker._column).find_children("*", "PanelContainer", true, false)[0])
	var words := title.get_theme_font("font").get_string_size(title.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x
	check(title.size.x >= words, "the whole title shows, %s (%d of %d)" % [what, title.size.x, words])
	check(picker.find_children("*", "Button", true, false).filter(func(b): return b.text == "Back").size() == 1, "with one Back, %s" % what)
	var panel: Control = picker._stats_grid.get_parent().get_parent()
	var inside := panel.get_global_rect()
	var fits := true
	for bar in picker._bars.values():
		var label: Label = bar.get_parent().get_node("Name")
		fits = fits and inside.encloses(bar.get_global_rect()) and bar.size.x >= 60.0 and bar.size.y >= 10.0
		fits = fits and inside.encloses(label.get_global_rect()) and label.get_theme_font_size("font_size") >= 18
	check(fits and inside.end.x <= picker._race.get_global_rect().position.x, "the stats fit in their panel, %s" % what)
	check(panel.size.y <= DriverCard.SIZE.y + 0.5, "which is no taller than the driver's card, %s (%d)" % [what, panel.size.y])
	check(picker.yours.get_child_count() == 4, "saved karts sit between the garage kart and New kart")
	_cards_fit(picker._cards.values() + [picker.new_card], what)
	_rows_show(picker, picker.yours, picker.stock, what, size.x)


func _driver_layout(size: Vector2i, holes: int, player: int) -> void:
	Game._swap(DriverPicker.new(func(_k): pass, Game.show_menu, CharacterDesign.OWN_KEY, "stock:nova" if player == 2 else "", player))
	await frames(6)
	var picker := screen() as DriverPicker
	var what := "driver picker, player %d, %d holes at %s" % [player, holes, size]
	_cards_fit(picker.grid.find_children("*", "ScrollButton", true, false), what)
	var grid := picker.grid._grid
	var scroll: ScrollContainer = picker.find_children("*", "ScrollContainer", true, false)[0]
	var seen := scroll.get_global_rect().grow(0.5)
	check(grid.columns == DriverGrid.across(MenuStyle.page_room(picker.grid.get_parent())), "as many driver cards as fit, %s" % what)
	check(grid.get_children().slice(0, grid.columns * 3).all(func(c): return seen.encloses(c.get_global_rect())), "three rows of drivers in view, %s" % what)


## A whole row of stock cards is on screen, with the top of the next.
func _rows_show(picker: Control, yours: GridContainer, stock: GridContainer, what: String, wide: int) -> void:
	var scroll: ScrollContainer = picker.find_children("*", "ScrollContainer", true, false)[0]
	var seen := scroll.get_global_rect().grow(0.5)
	var across := stock.columns
	if wide == 1600:
		check(across == 7 and yours.columns == 7, "7 cards to a row, %s (%d)" % [what, across])
	else:
		check(across >= 5, "%d cards to a row, %s" % [across, what])
	var row := stock.get_children().slice(0, across)
	check(row.all(func(c): return seen.encloses(c.get_global_rect())), "a whole row of stock cards shows, %s (to %d of %d)" % [what, row[0].get_global_rect().end.y, seen.end.y])
	var next: Rect2 = (stock.get_child(across) as Control).get_global_rect()
	check(next.position.y <= seen.end.y - 16.0, "and the top of the next, %s (%d)" % [what, seen.end.y - next.position.y])


## Every card's name and weight are whole and inside the card, under a picture
## with a fair size left.
func _cards_fit(cards: Array, what: String) -> void:
	var worst := ""
	for card: Button in cards:
		var inside := card.get_global_rect().grow(-4.0)
		var picture: Control = card.get_node("Box/Picture")
		if picture.size.y < 60.0:
			worst += " %s (picture %d tall)" % [card.get_node("Box/Name").text, picture.size.y]
		for label: Label in card.get_node("Box").find_children("*", "Label", false, false):
			var rect := label.get_global_rect()
			if not inside.encloses(rect) or label.get_visible_line_count() < label.get_line_count() or label.size.y < label.get_minimum_size().y:
				worst += " %s (%s in %s, %d of %d lines)" % [label.text, rect, inside, label.get_visible_line_count(), label.get_line_count()]
	check(worst == "", "names and weights are whole and inside their cards, %s%s" % [what, worst])


## New kart opens the garage with an empty kart, and leaving it with parts
## saves it, picks it and comes back here.
func _new_kart() -> String:
	print("-- New kart")
	for path in KartDesign.saved_paths():
		DirAccess.remove_absolute(path)
	Game.show_race_setup(func(): pass, Game.show_menu, true, false, true)
	await frames(3)
	var picker := screen() as KartPicker
	picker.new_card.tapped.emit()
	await frames(3)
	var garage := screen() as Garage
	check(garage != null and garage.design.parts.is_empty() and garage.design.name == "New kart", "New kart opens the garage with an empty kart")
	if garage == null:
		return ""
	var built := Game.stock_kart("scrambler")
	built.name = "Mud Hopper"
	garage.design = built
	garage.go_back()
	await frames(3)
	picker = screen() as KartPicker
	var saved := KartDesign.saved_paths()
	check(saved.size() == 1 and saved[0].ends_with("mud_hopper.json"), "leaving saves it with your karts (%s)" % [saved])
	var key := KartDesign.key_for(saved[0]) if not saved.is_empty() else ""
	check(picker != null and picker._cards.has(key) and picker.yours.get_child(1) == picker._cards[key], "back on the kart picker with it after the garage kart")
	check(Game.kart_choice() == key and picker != null and picker.chosen() == key, "and it's picked (%s)" % Game.kart_choice())
	# Leaving an empty new kart saves nothing.
	picker.new_card.tapped.emit()
	await frames(3)
	(screen() as Garage).go_back()
	await frames(3)
	check(screen() is KartPicker and KartDesign.saved_paths().size() == 1 and Game.kart_choice() == key, "an empty new kart isn't saved")
	return key


func _saved_kart_races(key: String) -> void:
	print("-- Racing a saved kart")
	Game.set_kart_choice(key)
	Game.settings.set_value("race", "split", Game.SOLO)
	Game.racing_alone = false
	Game.start_race(Tracks.path_of("peach_pit"))
	var race := await wait_for(Race) as Race
	check(race != null and race.player.kart.design.name == "Mud Hopper", "a picked saved kart is the one raced (%s)" % (race.player.kart.design.name if race else "no race"))
	Game.set_setting("race", "player_two", key)
	check(Game.player_two_kart() == key and Game.player_two_design().name == "Mud Hopper", "player 2 can pick a saved kart too")
	Game.show_menu()
	await frames(3)


func _deleted_falls_back(key: String) -> void:
	print("-- Deleted saved kart")
	DirAccess.remove_absolute(KartDesign.path_for_key(key))
	Game.set_kart_choice(key)
	var fallback := Game.OWN_KART if Game.design.problems().is_empty() else Game.DEFAULT_STOCK
	check(Game.kart_choice() == fallback and Game.chosen_design().name == Game.kart_design(fallback).name, "your pick falls back once it's deleted (%s)" % Game.kart_choice())
	check(Game.kart_design(key).name == Game.stock_kart(Game.DEFAULT_STOCK).name, "a cup started in it races the default stock kart")
	Game.set_setting("race", "player_two", key)
	check(Game.player_two_kart() == Game.PLAYER_TWO_STOCK, "player 2's pick falls back too")
	Game._swap(KartPicker.new(Game.show_menu, Game.show_menu))
	await frames(3)
	check(not (screen() as KartPicker)._cards.has(key) and (screen() as KartPicker).chosen() == fallback, "the picker marks the fallback")
