extends Node

## Two copies of the game racing each other over the network: one hosts and
## the other joins, the way two phones on the same Wi-Fi would. It runs as two
## processes, started by tools/run-net-test.sh:
##
##   ... res://tests/net_test.tscn -- host
##   ... res://tests/net_test.tscn -- join
## Add same-name after the role to race both people as Brickley.
##
## Each lets the AI drive its own kart, and checks what it sees: the other
## player's kart moving, the AI karts, the lobby, the race starting for both
## at once, and everyone back in the lobby at the end with the same order.

## NET_PORT picks another, so more than one of these can run at once.
var PORT := int(OS.get_environment("NET_PORT")) if OS.has_environment("NET_PORT") else 27290

var failures := 0
var host: Node
var role := "host"
var same_name := false
var order: Array = []
## The puddles' sizes as they build up, by level, to compare with the other
## copy's (see tools/run-net-test.sh).
var puddle_sizes := {}


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + ("[%s] " % role) + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func screen() -> Node:
	return host.get_child(host.get_child_count() - 1)


## Waits up to `seconds` for this to be true.
func until(test: Callable, seconds: float) -> bool:
	var give_up := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not test.call():
		if Time.get_ticks_msec() > give_up:
			return false
		await get_tree().process_frame
	return true


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if not args.is_empty() else "host"
	same_name = args.size() > 1 and args[1] == "same-name"
	host = Node.new()
	add_child(host)
	Game.start(host, false)
	Game.settings.set_value("player", "name", "Brickley" if same_name else ("Host" if role == "host" else "Joiner"))
	Game.settings.set_value("race", "kart", "kart_kid")
	var net := Game.net
	net.race_begun.connect(func() -> void: order.clear())
	net.ended.connect(func(why: String) -> void: print("[%s] the game ended: %s" % [role, why]))

	if role == "host":
		var peer := Connections.host_enet(PORT)
		check(peer != null, "a game can be hosted")
		net.host(peer)
		var course = JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of("peach_pit")))
		net.set_settings({"course": course, "laps": 1, "ai": true, "difficulty": "expert", "weather": "rain", "time": "dusk", "items": ["turbo", "shield", "repair"]})
		Game.show_lobby()
		check(await until(func(): return net.members.size() == 2, 30.0), "the other player joins")
		check(await until(func(): return net.members.values().any(func(m): return m.players[0].driver.name == "Nova"), 30.0), "and their change of driver to Nova reaches the host")
		check(await until(func(): return net.can_start(), 30.0), "and says they're ready")
		net.start()
	else:
		net.join(Connections.join_enet("127.0.0.1", PORT))
		Game.show_lobby()
		check(await until(func(): return net.members.size() == 2, 30.0), "the lobby shows both of us")
		check(net.settings.course.name == "Peach Pit" and int(net.settings.laps) == 1, "with the host's course and laps")
		(screen() as Lobby).pick_driver("stock:nova")
		check(await until(func(): return net.members[net.my_id()].players[0].driver.name == "Nova", 30.0), "picking Nova on the lobby's driver card comes back from the host")
		net.set_ready(true)

	check(await until(func(): return screen() is Race, 30.0), "the race starts")
	if not screen() is Race:
		print("[%s] on %s instead, last problem: %s" % [role, screen().get_script().resource_path, net.last_problem])
		get_tree().quit(1)
		return
	var race: Race = screen()
	check(race.racers.size() == 8, "with both of us and six AI karts (%d)" % race.racers.size())
	check(race.racers.filter(func(r): return r.kart.driver.name == "Nova").size() == 1, "and only the joiner is Nova, no AI twin")
	if same_name:
		var names := race.racers.map(func(r): return r.name)
		check(names.all(func(n): return names.count(n) == 1), "matching online human and AI names have distinct race labels")
	# Whoever's hosting picks the weather, and everyone races in it with the
	# same puddles.
	var puddles := race.builder.puddles
	check(race.conditions.weather == "rain" and race.conditions.time == "dusk" and puddles != null, "in the host's rain at dusk, puddles and all (seed %d, %d puddles, the first at %s)" % [race.conditions.seed, puddles.spots.size() if puddles != null else 0, puddles.spots[0][0].snapped(Vector3.ONE * 0.1) if puddles != null and not puddles.spots.is_empty() else "none"])
	check(Array(race.items) == ["turbo", "shield", "repair"] and race.has_items(), "with the host's items (%s)" % [race.items])
	var remote := race.racers.filter(func(r): return r.kart.remote)
	check(remote.size() == (1 if role == "host" else 7), "and the karts driven elsewhere are remote here (%d)" % remote.size())
	# The AI drives our kart for us.
	var driver := AIDriver.new()
	driver.kart = race.player.kart
	driver.track = race.track
	driver.others.assign(race.racers.map(func(r): return r.kart))
	race.add_child(driver)
	race.player.ai = driver
	race.player.kart.controls = driver.controls
	check(await until(func(): return race.started, 30.0), "the countdown runs out and it's go")
	var other: Race.Racer = race.racers.filter(func(r): return not r.player and not r.cpu)[0]
	# From the start, as the other one can have its turn before we're ready.
	var rests := {}
	var knocked := {}
	_watch_drops(race, other, rests, knocked)
	var at := other.kart.global_position
	# The other copy can be a few seconds behind on a busy machine.
	var since := Time.get_ticks_msec()
	var moved := await until(func(): return other.kart.global_position.distance_to(at) > 20.0, 20.0)
	check(moved, "the other player's kart is seen moving (%.0f m in %.1f s)" % [other.kart.global_position.distance_to(at), (Time.get_ticks_msec() - since) / 1000.0])
	await _shockwaves(race, rests, knocked)
	# Keep the finishing order while the race is still here to ask.
	var race_ref: WeakRef = weakref(race)
	var back := await until(func():
		var active := race_ref.get_ref() as Race
		if active != null and screen() == active:
			order = active.standings().map(func(r): return r.name)
			var level := roundi(active.builder.puddles.level * 100.0)
			if level in [25, 50, 75, 100] and not puddle_sizes.has(level):
				puddle_sizes[level] = hash(active.builder.puddles.radius_now)
		return screen() is Lobby, 180.0)
	check(back, "when everyone's home, it's back to the lobby")
	check(order.size() == 8, "and the race had a finishing order")
	check(puddle_sizes.has(100) and puddle_sizes.size() >= 3, "the puddles built up to the end of the race (%s)" % [puddle_sizes.keys()])
	for level in puddle_sizes:
		print("[%s] puddles at %d%%: %d" % [role, level, puddle_sizes[level]])
	print("[%s] order: %s" % [role, ", ".join(order)])

	# A cup of two short races, with the standings in between.
	if role == "host":
		var courses := []
		for id in ["peach_pit", "lemon_lake"]:
			var course = JSON.parse_string(FileAccess.get_file_as_string(Tracks.path_of(id)))
			course.laps = 1
			courses.append(course)
		net.set_settings({"mode": NetSession.CUP, "cup": {"name": "Test Cup", "courses": courses}})
		check(await until(func(): return net.can_start(), 30.0), "back in the lobby, they're ready for a cup")
		net.start()
	else:
		check(await until(func(): return net.settings.mode == NetSession.CUP, 30.0), "the host picks a cup")
		net.set_ready(true)
	for round in 2:
		check(await until(func(): return screen() is Race, 30.0), "race %d of the cup starts" % (round + 1))
		var leg: Race = screen()
		if same_name:
			check(Game.grand_prix.people == [leg.player.name], "the local cup player uses their assigned race label")
		var ai := AIDriver.new()
		ai.kart = leg.player.kart
		ai.track = leg.track
		ai.others.assign(leg.racers.map(func(r): return r.kart))
		leg.add_child(ai)
		leg.player.ai = ai
		leg.player.kart.controls = ai.controls
		if round == 0:
			check(await until(func(): return screen() is GrandPrixStandings, 180.0), "then the standings")
		else:
			await _podium(leg)
		if same_name:
			check(Game.grand_prix.points.size() == 8 and Game.grand_prix.best_place() > 0, "same-name racers keep separate cup scores and a local place")
		print("[%s] points after race %d: %s" % [role, round + 1, Game.grand_prix.standings()])
		if role == "host":
			await get_tree().create_timer(1.0).timeout
			if round == 0:
				net.next_round()
			else:
				net.back_to_lobby()
	check(await until(func(): return screen() is Lobby, 30.0), "after the last race, it's back to the lobby")
	await frames(10)
	net.leave()
	print("All net checks passed." if failures == 0 else "%d net checks failed." % failures)
	get_tree().quit(1 if failures > 0 else 0)


## Each of us drops marbles, fires a cannonball and uses a shockwave on them.
## Both copies have to see both shots knocked away, and the marbles come to
## rest in the same places (see tools/run-net-test.sh).
func _shockwaves(race: Race, rests: Dictionary, knocked: Dictionary) -> void:
	var kart := race.player.kart
	# Away from the others, so nobody else's race is upset.
	await until(func(): return race.racers.all(func(r): return r.kart == kart or r.kart.global_position.distance_to(kart.global_position) > Kart.SHOCK_REACH + 1.0), 15.0)
	for kind in ["marbles", "cannon", "shockwave"]:
		kart.held[0] = kind
		kart.held_uses[0] = 1
		kart._gadget_wait[0] = 0.0
		kart.use_gadget(0)
	# Until the other one's turn is seen too, which can be late on a busy machine.
	var since := Time.get_ticks_msec()
	await until(func(): return knocked.size() == 2 and rests.size() == 2, 60.0)
	print("[%s] both turns seen after %.1f s" % [role, (Time.get_ticks_msec() - since) / 1000.0])
	# The second shockwave can slide the first marbles again, and the host has
	# the last word on where they stop.
	await get_tree().create_timer(4.0).timeout
	check(knocked.size() == 2, "a shockwave from either of us knocks a cannonball away here (%d)" % knocked.size())
	check(rests.size() == 2, "and slides marbles, which stop (%d)" % rests.size())
	for slot in rests:
		print("[%s] marbles %d rest at %s" % [role, slot, rests[slot].snapped(Vector3.ONE * 0.001)])


## Notes where each of our marbles stop and whose cannonballs are knocked
## away, for as long as the race is up.
func _watch_drops(race: Race, other: Race.Racer, rests: Dictionary, knocked: Dictionary) -> void:
	var traps := {}
	var shots := {}
	for one: Kart in [race.player.kart, other.kart]:
		# The first thing each has dropped and fired.
		traps[one.grid_slot] = one.grid_slot * 65536
		shots[one.grid_slot] = one.grid_slot * 65536
	while is_instance_valid(race) and race.is_inside_tree():
		for slot in traps:
			var trap := race.dropped.trap(traps[slot])
			if trap != null and trap.has_meta("slid") and not trap._moving:
				rests[slot] = trap.global_position
			elif trap != null and trap._slide != Vector3.ZERO:
				trap.set_meta("slid", true)
				rests.erase(slot)
			var shot := BrickShot.find(get_tree(), shots[slot])
			if shot != null and not shot._spared.is_empty():
				knocked[slot] = true
		await get_tree().process_frame


## After the cup's last race the podium goes up for everyone, with everyone
## in the standings on it and a tag only over our own player. The host
## watches it through and the joiner skips it, and then the standings come up
## over it, with the host's button to carry on and the joiner waiting.
func _podium(leg: Race) -> void:
	check(await until(func(): return is_instance_valid(leg) and leg.podium != null, 180.0), "after the last race the podium goes up")
	if not is_instance_valid(leg) or leg.podium == null:
		return
	var podium := leg.podium
	var names := Game.grand_prix.standings().map(func(s): return s[0])
	check(podium.order.map(func(e): return e[0]) == names and names.size() == 8, "with everyone in the standings' order (%d)" % podium.order.size())
	var me: String = Game.grand_prix.people[0] if same_name else ("Host" if role == "host" else "Joiner")
	var mine: int = names.find(me)
	check(podium.tags.keys() == ([mine] if mine >= 3 else []), "and a tag over just our own player, %s" % RaceHud.ordinal(mine + 1))
	check(screen() == leg and leg.net == null and Game.net.race == null, "on the race's course, with the race's network part gone")
	var started := Time.get_ticks_msec()
	if role == "join":
		await get_tree().create_timer(1.0).timeout
		leg.go_back()
	check(await until(func(): return is_instance_valid(leg) and leg.cup_standings != null, Podium.LENGTH + 5.0), "then the standings over it")
	var took := (Time.get_ticks_msec() - started) / 1000.0
	if role == "host":
		check(took > Podium.LENGTH - 1.0, "once the show's over (%.1f s)" % took)
	else:
		check(took < 3.0, "straight away when it's skipped (%.1f s)" % took)
	if not is_instance_valid(leg) or leg.cup_standings == null:
		return
	var standings := leg.cup_standings
	var buttons := standings.find_children("*", "Button", true, false).map(func(b): return b.text)
	var labels := standings.find_children("*", "Label", true, false).map(func(l): return l.text)
	if role == "host":
		check(buttons.has("Back to the lobby"), "with the host's button to go back to the lobby (%s)" % [buttons])
	else:
		check(labels.has("Waiting for the host to carry on") and not buttons.has("Back to the lobby"), "and the joiner waits for the host")
