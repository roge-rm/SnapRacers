extends Node

## The stat changes the garage shows for the part in hand: they match what
## placing it does, with mirror, moves and spots it can't go covered, and go
## away when there's nothing to show. Run it with:
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/stat_changes_test.tscn

const SPOT := Vector3i(7, 3, 11)
const OLD_STARTER := "res://tests/data/old_starter.json"

var failures := 0
var checks := 0
var garage: Garage
var ui: GarageUI


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	Game.show_garage()
	await frames(3)
	garage = host.find_children("*", "Garage", true, false)[0]
	ui = garage.ui
	await _reset()
	await _new_part()
	await _mirrored()
	await _moving()
	await _nowhere()
	await _card()
	await _every_stock()
	print("%d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)


func _reset() -> void:
	garage._stop_placing()
	garage.set_mirror(false)
	garage.design = KartDesign.load_file(OLD_STARTER)
	garage._selected = -1
	garage._rebuild()
	await frames(8)


## What the kart's real stats are now.
func _now() -> Dictionary:
	return StatLines.numbers(KartStats.compute(garage.design, {}, null, Game.character.mass()))


## Whether the changes shown take `before` to `after`.
func _adds_up(before: Dictionary, changed: Dictionary, after: Dictionary) -> bool:
	for key in before:
		if not is_equal_approx(before[key] + changed.get(key, 0.0), after[key]):
			print("    %s: %s and %s isn't %s" % [key, before[key], changed.get(key, 0.0), after[key]])
			return false
	return true


func _strip() -> String:
	var words := PackedStringArray()
	for key in StatLines.MAIN:
		if ui._change_labels[key].visible:
			words.append(ui._change_labels[key].text)
	return "  ".join(words)


func _new_part() -> void:
	var before := _now()
	garage.start_placing("engine_small", Basis.IDENTITY, null, SPOT)
	await frames(8)
	var shown := ui._changed.duplicate()
	check(garage._ghost_ok and ui._change_strip.visible and not shown.is_empty(), "an engine in hand shows its changes (%s)" % _strip())
	check(shown.speed > 0.0 and shown.weight > 0.0 and _strip().begins_with("+") and " km/h" in _strip() and " kg" in _strip(), "with their signs and units")
	check(ui._change_labels.speed.get_theme_color("font_color") == UiKit.GREEN and ui._change_labels.weight.get_theme_color("font_color") == UiKit.SOFT, "more speed is better and weight is neither")
	check(_now() == before, "and the kart itself hasn't changed")
	garage.place()
	check(_adds_up(before, shown, _now()), "placing it changes the stats by just that")
	await frames(8)
	check(not garage._ghost_ok and ui._changed.is_empty() and not ui._change_strip.visible, "still in hand where it just went, it shows nothing")
	garage.undo()
	await frames(8)
	check(_now() == before and ui._changed.is_empty(), "undo leaves nothing shown")
	# The same spot isn't worked out twice.
	garage.start_placing("engine_small", Basis.IDENTITY, null, SPOT)
	await frames(8)
	garage._show_ghost()
	check(not garage._change_due, "the same spot isn't worked out again")
	garage.lift(3)
	check(garage._change_due, "and a new one is")
	# Dragged somewhere new every frame, it still catches up now and then.
	var worked := 0
	for i in 60:
		garage.lift(1 if i % 2 == 0 else -1)
		await frames(1)
		worked += 0 if garage._change_due else 1
	check(worked >= 2 and worked <= 6, "while it's dragged about it's only worked out now and then (%d in a second)" % worked)
	garage.cancel()
	check(ui._changed.is_empty() and not ui._change_strip.visible, "putting it away takes them off")


func _mirrored() -> void:
	await _reset()
	garage.start_placing("engine_small", Basis.IDENTITY, null, SPOT)
	await frames(8)
	var one := ui._changed.duplicate()
	var before := _now()
	var count := garage.design.parts.size()
	garage.set_mirror(true)
	await frames(8)
	var both := ui._changed.duplicate()
	check(both.weight == one.weight * 2.0, "with Mirror on it counts both (%s then %s)" % [one, both])
	garage.place()
	check(garage.design.parts.size() == count + 2 and _adds_up(before, both, _now()), "and placing both changes the stats by just that")
	# One under the floor lifts the kart when it goes down.
	await _reset()
	before = _now()
	garage.set_mirror(true)
	garage.start_placing("engine_small", Basis.IDENTITY, null, SPOT)
	var found := false
	for x in range(4, 16):
		for z in range(4, 28):
			for y in [-1, -2, -3]:
				garage._ghost_place = KartDesign.box_place(garage._holding, Basis.IDENTITY, Vector3i(x, y, z))
				garage._show_ghost()
				found = garage._ghost_ok and garage._ghost_lift > 0
				if found:
					break
			if found:
				break
		if found:
			break
	check(found, "a part goes on under the floor")
	await frames(8)
	both = ui._changed.duplicate()
	garage.place()
	check(not both.is_empty() and _adds_up(before, both, _now()), "and one that lifts the kart adds up too")


func _moving() -> void:
	await _reset()
	garage.start_placing("engine_small", Basis.IDENTITY, null, SPOT)
	garage.place()
	garage.cancel()
	await frames(8)
	var before := _now()
	var chip := ui._stats_chip.text
	garage.select(garage.design.parts.size() - 1)
	garage.move_selected()
	await frames(8)
	check(garage._ghost_ok and ui._changed.is_empty() and not ui._change_strip.visible, "a part picked up shows nothing where it was")
	check(ui._stats_chip.text == chip, "and the chip still has the kart from before")
	garage.lift(12)
	await frames(8)
	var shown := ui._changed.duplicate()
	check(garage._ghost_ok and not shown.has("weight"), "moved up, its weight isn't counted twice (%s)" % shown)
	garage.place()
	check(_adds_up(before, shown, _now()), "and putting it there changes the stats by just that")
	await frames(3)
	var parts := garage.design.parts.duplicate(true)
	garage.move_selected()
	await frames(8)
	garage.cancel()
	await frames(3)
	check(garage.design.parts == parts and ui._changed.is_empty(), "cancelling a move leaves the kart and shows nothing")
	garage.move_selected()
	await frames(2)
	garage._save()
	check(garage.design.parts == parts, "saving in the middle of a move puts the part back first")
	check(KartDesign.load_file(garage.saved_path if garage.saved_path != "" else Sharing.path_for(Sharing.KART, garage.design.name)).parts.size() == parts.size(), "and it's in the saved kart")
	garage.move_selected()
	await frames(2)
	var made_with := []
	garage.made = func(design: KartDesign) -> void: made_with.append(design.parts.duplicate(true))
	garage._to_menu()
	garage.made = Callable()
	check(made_with == [parts], "and so does leaving")


func _nowhere() -> void:
	await _reset()
	garage.start_placing("engine_small", Basis.IDENTITY, null, SPOT)
	await frames(8)
	check(ui._change_strip.visible, "it shows where it can go")
	var at: AABB = KartDesign.fine_box(garage.design.parts[0].id, KartDesign.place_of(garage.design.parts[0]))
	garage._ghost_place = KartDesign.box_place("engine_small", Basis.IDENTITY, Vector3i(at.get_center() / Grid.UNIT_FINE))
	garage._show_ghost()
	check(not garage._ghost_ok and ui._changed.is_empty() and not ui._change_strip.visible, "inside another part it shows no numbers, right away")
	await frames(8)
	check(ui._changed.is_empty(), "or later")
	garage.cancel()


func _card() -> void:
	await _reset()
	var plain := ui._stats_label.text
	garage.start_placing("engine_small", Basis.IDENTITY, null, SPOT)
	await frames(8)
	ui._stats_chip.pressed.emit()
	var speed: String = StatLines.change_text("speed", ui._changed.speed)
	check(not ui._change_strip.visible and "(%s)" % speed in ui._stats_label.text, "with the card open the changes are in it (%s)" % speed)
	garage.cancel()
	check(ui._stats_label.text == plain, "and come back out")
	ui._stats_card.find_children("*", "IconButton", true, false)[0].pressed.emit()
	check(ui._stats_chip.visible and not ui._change_strip.visible, "closing it with nothing in hand shows only the chip")


## The first few spots of a few parts on every stock kart add up, and the
## work for one stays small.
func _every_stock() -> void:
	var ok := true
	var tried := 0
	var most := 0
	var total := 0
	for file in DirAccess.get_files_at("res://data/karts/stock"):
		garage._stop_placing()
		garage.design = KartDesign.load_file("res://data/karts/stock/" + file)
		garage._rebuild()
		for id in ["engine_small", "w_moto", "wedge_2x2", "wing_small"]:
			if PartCatalog.get_part(id).is_empty():
				continue
			garage.start_placing(id)
			for spot in garage._spots.slice(0, 3):
				if not garage.snap_to(spot) or not garage._ghost_ok:
					continue
				garage.set_mirror(tried % 2 == 0)
				var before := _now()
				var began := Time.get_ticks_usec()
				garage._show_change()
				var took := Time.get_ticks_usec() - began
				most = maxi(most, took)
				total += took
				var shown := ui._changed.duplicate()
				garage.place()
				ok = _adds_up(before, shown, _now()) and ok
				tried += 1
				garage.undo()
				garage.start_placing(id)
	garage.set_mirror(false)
	check(ok and tried > 20, "it adds up on every stock kart (%d placed)" % tried)
	print("  they took %.1f ms each and the slowest %.1f ms" % [total / 1000.0 / maxi(tried, 1), most / 1000.0])
