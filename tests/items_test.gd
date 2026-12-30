extends Node

## The items choice: Powerups.pick() from a set, the saved choice, a race with
## no items, cups keeping their items through files and codes, and the host's
## items in an online race's setup.
##
##   XDG_DATA_HOME=build/creations/items tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/items_test.tscn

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


## The draw as it was before the items choice, to check All items still
## draws exactly the same.
static func old_pick(place: int, field: int, rng: RandomNumberGenerator) -> String:
	var band := Powerups.band_of(place, field)
	var total := 0
	for kind in Powerups.ALL:
		total += int(Powerups.ALL[kind].odds[band])
	var roll := rng.randi_range(1, total)
	for kind in Powerups.ALL:
		roll -= int(Powerups.ALL[kind].odds[band])
		if roll <= 0:
			return kind
	return "turbo"


func _ready() -> void:
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "split", Game.SOLO)
	_pick()
	_choice()
	_cups()
	_online()
	await _race_without_items()
	Game.set_items_choice(Powerups.ALL_ITEMS)
	print("%d items checks passed." % checks if failures == 0 else "%d of %d items checks failed." % [failures, checks])
	get_tree().quit(1 if failures > 0 else 0)


func _pick() -> void:
	print("-- pick()")
	var same := true
	for seed in 200:
		var a := RandomNumberGenerator.new()
		var b := RandomNumberGenerator.new()
		var c := RandomNumberGenerator.new()
		a.seed = seed
		b.seed = seed
		c.seed = seed
		for i in 40:
			var place := 1 + (seed + i) % 8
			var was := old_pick(place, 8, a)
			if Powerups.pick(place, 8, b) != was or Powerups.pick(place, 8, c, Powerups.kinds()) != was:
				same = false
	check(same, "all items draws exactly what it did before, with or without the list")
	var some: Array[String] = ["shield", "turbo", "lightning"]
	var got := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 3000:
		got[Powerups.pick(1 + i % 8, 8, rng, some)] = true
	check(got.keys().all(func(k): return some.has(k)) and got.size() == 3, "a set only draws from itself (%s)" % ", ".join(got.keys()))
	# Brick wall and spike trap both have 0 odds for last place.
	var zero: Array[String] = ["wall", "spikes"]
	check(Powerups.band_of(8, 8) == 3 and Powerups.ALL.wall.odds[3] == 0 and Powerups.ALL.spikes.odds[3] == 0, "wall and spikes have no chance for last place")
	var counts := {}
	rng.seed = 11
	for i in 2000:
		var kind := Powerups.pick(8, 8, rng, zero)
		counts[kind] = counts.get(kind, 0) + 1
	check(counts.size() == 2 and counts.wall > 850 and counts.spikes > 850, "with their odds all 0, each has an even chance (%s)" % counts)
	var first := []
	var second := []
	for list in [first, second]:
		var r := RandomNumberGenerator.new()
		r.seed = 99
		for i in 50:
			list.append(Powerups.pick(8, 8, r, zero))
			list.append(Powerups.pick(1 + i % 8, 8, r, some))
	check(first == second, "the same seed draws the same")
	check(Powerups.pick(3, 8, rng, []) == "", "no items draws nothing")


func _choice() -> void:
	print("-- The saved choice")
	Game.set_items_choice(Powerups.ALL_ITEMS)
	check(Game.items() == Powerups.kinds(), "all items is every power-up")
	Game.set_items_choice(Powerups.NO_ITEMS)
	check(Game.items().is_empty(), "no items is none")
	Game.set_items_picked(["repair", "turbo", "nonsense", "turbo"])
	Game.set_items_choice(Powerups.SOME_ITEMS)
	check(Array(Game.items()) == ["turbo", "repair"], "some items is the ones picked, in order, once each (%s)" % [Game.items()])
	Game.set_items_picked([])
	check(Game.items().is_empty() and Powerups.choice_of(Game.items()) == Powerups.NO_ITEMS, "some items with none picked is no items")
	check(Powerups.choice_label(Powerups.SOME_ITEMS) == "Some items" and Powerups.choice_label("what") == "All items", "the choices have their names")
	Game.set_items_choice(Powerups.ALL_ITEMS)


func _cups() -> void:
	print("-- Cups keep their items")
	var cup := CupDesign.new()
	cup.name = "Items test cup"
	for id in ["peach_pit", "baseplate_bend"]:
		if FileAccess.file_exists(Tracks.path_of(id)):
			cup.add(Tracks.path_of(id))
	if cup.races.size() < 2:
		cup.add(Tracks.path_of("peach_pit"))
	cup.set_items(["shield", "cannon"])
	var path := cup.save()
	var back := CupDesign.load_file(path)
	check(back != null and back.items == ["cannon", "shield"], "a cup file keeps its items (%s)" % [back.items if back != null else "none"])
	cup.set_items([])
	cup.save(path)
	back = CupDesign.load_file(path)
	check(back.items is Array and back.items.is_empty() and back.items_on().is_empty(), "and no items")
	cup.set_items(Powerups.kinds())
	check(cup.items == null and not cup.to_dict().has("items"), "all items isn't written down")
	var old := cup.to_dict()
	old.erase("items")
	check(CupDesign.from_dict(old).items_on() == Powerups.kinds(), "an old cup file without items has all of them")
	cup.set_items(["ghost"])
	var played := cup.to_cup("mine_items_test")
	check(Array(played.get("items")) == ["ghost"], "the cup it races has them too")
	var found := Sharing.read(Sharing.code_for(Sharing.envelope_for(Sharing.CUP, cup.to_dict())))
	check(found.get("kind") == Sharing.CUP and found.data.get("items") == ["ghost"], "a sharing code keeps them (%s)" % [found.get("data", {}).get("items", found.get("why", ""))])
	var file_found := Sharing.read(JSON.stringify(Sharing.envelope_for(Sharing.CUP, cup.to_dict())))
	check(file_found.get("kind") == Sharing.CUP and file_found.data.get("items") == ["ghost"], "and so does a cup file sent on")
	var online := Lobby._your_cup(cup)
	check(online.get("items") == ["ghost"] and Sharing.cup_from_online(online).get("items") == ["ghost"], "and a cup sent to an online game, kept from there")
	Game.set_items_choice(Powerups.ALL_ITEMS)
	Game.start_grand_prix(played)
	check(Array(Game.grand_prix.items) == ["ghost"], "a cup of yours races with its own items")
	Game.grand_prix = null
	Game.set_items_choice(Powerups.NO_ITEMS)
	Game.start_grand_prix("baseplate")
	check(Game.grand_prix.items.is_empty(), "the game's cups race with the picked items")
	Game.grand_prix = null
	cup.set_items(null)
	var plain := cup.to_cup("mine_items_test")
	check(not plain.has("items"), "a cup of yours left on All items has no say")
	Game.start_grand_prix(plain)
	check(Game.grand_prix.items.is_empty(), "so it follows Race options No items")
	Game.grand_prix = null
	Game.start_grand_prix(CupDesign.from_dict(old).to_cup("mine_items_test"))
	check(Game.grand_prix.items.is_empty(), "and so does an old cup file without items")
	Game.grand_prix = null
	check(not Lobby._your_cup(cup).has("items"), "and online it leaves the lobby's items alone")
	cup.set_items(["ghost"])
	Game.start_grand_prix(cup.to_cup("mine_items_test"))
	check(Array(Game.grand_prix.items) == ["ghost"], "a cup with its own items keeps them over No items")
	Game.grand_prix = null
	cup.set_items([])
	Game.set_items_choice(Powerups.ALL_ITEMS)
	Game.start_grand_prix(cup.to_cup("mine_items_test"))
	check(Game.grand_prix.items.is_empty(), "and a cup made with No items keeps that over All items")
	Game.grand_prix = null
	Game.set_items_choice(Powerups.ALL_ITEMS)
	DirAccess.remove_absolute(path)
	Game.show_menu()


func _online() -> void:
	print("-- Online")
	var net := Game.net
	var was := net.settings
	net.settings = NetSession.default_settings()
	check(net.settings.items == Powerups.kinds(), "a new online game has all items")
	net.settings.merge({"items": ["homing", "turbo"], "ai": true}, true)
	var setup := net._setup()
	check(setup.get("items") == ["turbo", "homing"], "the host sends its items with the race (%s)" % [setup.get("items")])
	net.settings.items = []
	check(net._setup().get("items") == [], "or none")
	net.settings.erase("items")
	check(net._setup().get("items") == Array(Powerups.kinds()), "and all of them when it has no say")
	net.settings = was
	check(DedicatedServer.items_from("all") == Powerups.kinds() and DedicatedServer.items_from("none").is_empty() and Array(DedicatedServer.items_from("shield, turbo")) == ["turbo", "shield"], "the server's items setting reads all, none or a list")


func _race_without_items() -> void:
	print("-- A race with no items")
	for pick in [Powerups.NO_ITEMS, Powerups.ALL_ITEMS]:
		Game.set_items_choice(pick)
		Game.mode = Game.MODE_RACE
		Game.racing_alone = true
		Game.show_race(Tracks.path_of("peach_pit"))
		var race: Race = null
		while race == null:
			await get_tree().process_frame
			for child in host.get_children():
				if child is Race and not child.is_queued_for_deletion():
					race = child
		await frames(10)
		var slots := race.hud._slots
		if pick == Powerups.NO_ITEMS:
			check(race.items.is_empty() and race.boxes != null and race.boxes.spots.is_empty() and not race.has_items(), "no items puts out no boxes")
			check(not slots.visible, "and no power-up boxes in the HUD")
		else:
			check(race.items == Powerups.kinds() and race.boxes.spots.size() > 0 and race.has_items(), "all items puts the boxes out (%d)" % race.boxes.spots.size())
			check(slots.visible, "with the power-up boxes in the HUD")
			var kart := race.racers[0].kart
			race.boxes.spots[0] = kart.global_transform
			race.time = 0.0
			await frames(3)
			check(race.started and kart.pickups == 0 and race.boxes.there(0), "a box on the grid stays put after GO")
			kart.global_transform = race.track.place_at(2.0, 0.05)
			race.boxes.spots[0] = kart.global_transform
			await frames(3)
			check(kart.pickups == 1 and not race.boxes.there(0), "the kart can take a box just over the start line")
		Game.show_menu()
		await frames(3)
