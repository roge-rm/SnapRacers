extends Node

## A player who drops out while the host's race is still loading: their kart
## goes from the grid and the race starts without them. The player is only an
## entry in the host's list here, so it doesn't need a second copy of the game.
##
##   tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . res://tests/net_drop_test.tscn

const PORT := 47655

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	var host := Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("race", "kart", "kart_kid")
	var net := Game.net
	var peer := Connections.host_enet(PORT)
	check(peer != null, "a game can be hosted")
	net.host(peer)
	net.set_settings({"course": JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of("peach_pit"))), "laps": 1, "ai": true})
	net.members[99] = net.members[1].duplicate(true)
	net.members[99].players[0].name = "Leaver"
	net.start()
	check(net.setup.entries.any(func(e): return e.owner == 99) and net.race == null, "the race is loading with them in it")
	net._on_peer_disconnected(99)
	for i in 60:
		await get_tree().process_frame
		if net.race != null:
			break
	check(net.race != null and net.race.race == Game._screen and net._loading, "the network has the race while the grid is drawing")
	if net.race != null:
		var race := net.race.race
		for i in Race.FRAMES_BEFORE_COUNTDOWN:
			if race._frames_drawn >= Race.FRAMES_BEFORE_COUNTDOWN - 1:
				break
			await get_tree().process_frame
		check(not net._loaded.has(1) and not race.net_go, "the host waits for its covered draws before reporting ready")
		# A dedicated server has no players in the members list.
		var member: Dictionary = net.members[1]
		net.members.erase(1)
		net._maybe_go()
		check(not race.net_go, "an empty members list still waits for the server")
		net.members[1] = member
		await get_tree().process_frame
		check(net._loaded.has(1) and race.net_go and not net._loading, "the last covered frame starts the countdown and restores the normal timeout")
	for i in 600:
		await get_tree().process_frame
		if net.race != null and net.race.race.started:
			break
	check(net.race != null and net.race.race.started, "the race starts without them")
	if net.race != null:
		var names: Array = net.race.race.racers.map(func(r): return r.name)
		check(not net.race.owners.values().has(99) and not names.has("Leaver") and names.size() == 7, "and their kart isn't on the grid (%s)" % [names])
	net.leave()
	print("All net drop checks passed." if failures == 0 else "%d net drop checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)
