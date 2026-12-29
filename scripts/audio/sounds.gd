class_name Sounds
extends RefCounted

## Everything to do with playing sound: one shots in the menus or out in the
## world, the music, and the Music and Effects volumes.
##
## Effects and loops are made by tools/sound/make_sounds.py. Audio lives in
## sound/, as sound/fx/<name>.wav, sound/engine/<name>.wav,
## sound/loop/<name>.wav and sound/music/<name>.ogg. A sound is asked for by
## its folder and name, like "fx/crash".
##
## It's all static, with no autoload, so karts and tests can use it without
## the game's screens around.

const MUSIC_BUS := "Music"
const EFFECTS_BUS := "Effects"
const ENGINES_BUS := "Engines"
const BOOSTS_BUS := "Boosts"
const SLIDING_BUS := "Sliding"
const WIND_BUS := "Wind"
const ROAD_BUS := "Road"
const CRASHES_BUS := "Crashes"
const POWERUPS_BUS := "Power-ups"
const CUES_BUS := "Race cues"
const MENUS_BUS := "Menus"
## The buses under Effects, in the order the Sound page lists them, each with
## a sound of its own kind for the slider to play.
const SUB_BUSES := {
	"Engines": "engine/engine_small_high",
	"Boosts": "fx/boost_air_2_1",
	"Sliding": "loop/drift_tarmac_hard",
	"Wind": "loop/wind",
	"Road": "loop/rumble",
	"Crashes": "fx/crash",
	"Power-ups": "fx/powerup",
	CUES_BUS: "fx/lap",
	"Menus": "fx/click",
}
## How long one tune takes to fade into the next.
const CROSSFADE := 1.2
## Each race tune plays twice, then both tunes share one crossfade.
const RACE_PLAYS := 2
const RACE_FADE := 3.0
const MENU_TUNES := ["race_farm", "race_beach", "race_harbour", "race_alpine", "race_sky"]
## How loud the music plays at full volume. The tunes are mixed loud, and
## under the karts they want to sit back a little.
const MUSIC_LEVEL := -6.0

## While this is on nothing plays, for a race set up behind the splash screen
## to get its shaders ready.
static var hushed := false

## Whether there's anything to hear. The headless tests run with no sound
## card, and there anything still playing when they quit gets reported as a
## leak, so nothing is played at all.
static func audible() -> bool:
	return AudioServer.get_driver_name() != "Dummy"


## Every sound the game has, so they can all be loaded up front.
const ALL := [
	"fx/bump", "fx/crash", "fx/bricks", "fx/powerup", "fx/beep", "fx/go", "fx/lap", "fx/final_lap",
	"fx/finish", "fx/win", "fx/reset", "fx/splash", "fx/sizzle", "fx/rope", "fx/wall", "fx/shockwave", "fx/marbles", "fx/spikes", "fx/drop", "fx/cannon", "fx/hit", "fx/homing_warning",
	"fx/repair", "fx/shield", "fx/ghost", "fx/lightning", "fx/thunder", "fx/ram", "fx/crossing_bell", "fx/train_horn", "fx/click", "fx/back", "fx/snap", "fx/unsnap",
	"fx/pick", "fx/nope", "fx/podium", "fx/cheer",
	"engine/engine_small_low", "engine/engine_small_high", "engine/engine_small_off",
	"engine/engine_micro_low", "engine/engine_micro_high", "engine/engine_micro_off",
	"engine/engine_big_low", "engine/engine_big_high", "engine/engine_big_off",
	"engine/engine_twin_low", "engine/engine_twin_high", "engine/engine_twin_off",
	"engine/engine_diesel_low", "engine/engine_diesel_high", "engine/engine_diesel_off",
	"engine/engine_v8_low", "engine/engine_v8_high", "engine/engine_v8_off",
	"engine/engine_rotary_low", "engine/engine_rotary_high", "engine/engine_rotary_off",
	"engine/engine_flat4_low", "engine/engine_flat4_high", "engine/engine_flat4_off",
	"engine/electric_motor_low", "engine/electric_motor_high", "engine/electric_motor_off",
	"engine/electric_big_low", "engine/electric_big_high", "engine/electric_big_off",
	"engine/engine_hybrid_low", "engine/engine_hybrid_high", "engine/engine_hybrid_off",
	"engine/pedals_low", "engine/pedals_high", "engine/pedals_off",
	"engine/jet",
	"loop/skid", "loop/drift_tarmac_soft", "loop/drift_tarmac_hard", "loop/drift_dirt_soft", "loop/drift_dirt_hard", "loop/drift_snow_soft", "loop/drift_snow_hard", "loop/drift_water_soft", "loop/drift_water_hard", "fx/boost_air_1_1", "fx/boost_air_1_2", "fx/boost_air_1_3", "fx/boost_air_2_1", "fx/boost_air_2_2", "fx/boost_air_2_3", "fx/boost_air_3_1", "fx/boost_air_3_2", "fx/boost_air_3_3", "fx/boost_roar_1", "fx/boost_roar_2", "fx/boost_roar_3", "fx/boost_thump_1", "fx/boost_thump_2", "loop/rumble", "loop/wind", "loop/wind_low", "loop/rain", "loop/storm", "loop/gale",
]
const TUNES := ["menu", "race_one", "race_two", "race_three", "race_four", "race_indoor", "race_rally", "race_coaster", "race_legends", "race_beach", "race_alpine", "race_canyon", "race_jungle", "race_city", "race_sky", "race_sprocket", "race_flywheel", "race_chicane", "race_turbo", "race_farm", "race_harbour", "race_polar", "race_fairground", "race_volcano", "race_moon"]

static var _preview: AudioStreamPlayer
static var _music: AudioStreamPlayer
static var _music_fade: Tween
static var _music_name := ""
static var _shuffling := false
## Whether the shuffle is a race's, which loops each tune RACE_PLAYS times.
static var _racing := false
## How many times the race tune has come back round to its start.
static var _race_loops := 0
static var _race_last_position := 0.0
## What music() was last asked for.
static var _asked := ""
static var _menu_started := false
static var _menu_bag: Array[String] = []
static var _race_bag: Array[String] = []
static var _menu_last := ""
static var _last_browse := ""
static var _menu_rng := RandomNumberGenerator.new()
static var _host: SoundHost


## The sound with this name. Godot keeps a loaded sound while anything's
## using it, so asking again is quick.
static func stream(name: String) -> AudioStream:
	var path := "res://sound/%s.%s" % [name, "ogg" if name.begins_with("music/") else "wav"]
	return load(path) if ResourceLoader.exists(path) else null


## Lets go of every sound and the music, when the game closes.
static func forget() -> void:
	_music = null
	_music_fade = null
	_music_name = ""
	_shuffling = false
	_asked = ""
	_menu_started = false
	_preview = null
	_menu_bag.clear()
	_race_bag.clear()
	_menu_last = ""
	_last_browse = ""
	_host = null


## Loads every effect, so the first crash doesn't wait on the disk.
static func load_all() -> void:
	var host := _host_node()
	if host != null:
		for name in ALL:
			host.kept.append(stream(name))


## Makes the Music and Effects buses if they aren't there, at these volumes
## (0 to 1), and starts listening for button presses to click.
static func setup(music_volume: float, effects_volume: float, sub_volumes := {}) -> void:
	var buses := [MUSIC_BUS, EFFECTS_BUS]
	buses.append_array(SUB_BUSES.keys())
	for bus in buses:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, EFFECTS_BUS if SUB_BUSES.has(bus) else "Master")
	set_volume(MUSIC_BUS, music_volume)
	set_volume(EFFECTS_BUS, effects_volume)
	for bus in SUB_BUSES:
		set_volume(bus, sub_volumes.get(bus, 1.0))
	_host_node()


## Sets a bus's volume, 0 to 1. At 0 it's muted.
static func set_volume(bus: String, volume: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		return
	AudioServer.set_bus_mute(index, volume <= 0.001)
	# Squared, so the slider feels even and halfway sounds about half as loud.
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume * volume, 0.0001)))


## The bus a sound plays on when none is given: the sound's own group, else
## Menus for sounds the same everywhere and Power-ups for ones out in the world.
static func bus_for(name: String, in_world: bool) -> String:
	if name.begins_with("fx/boost_"):
		return BOOSTS_BUS
	match name:
		"fx/beep", "fx/go", "fx/lap", "fx/final_lap", "fx/finish", "fx/win", "fx/podium", "fx/cheer":
			return CUES_BUS
		"fx/homing_warning":
			return POWERUPS_BUS
		"fx/crash", "fx/bump", "fx/reset", "fx/bricks":
			return CRASHES_BUS
		"fx/splash", "fx/sizzle", "fx/crossing_bell", "fx/train_horn":
			return ROAD_BUS
		"fx/thunder":
			return WIND_BUS
	return POWERUPS_BUS if in_world else MENUS_BUS


## Plays a sound once, the same wherever you are, for the menus and for
## things that happen to you in a race.
static func play(name: String, volume_db := 0.0, pitch := 1.0, bus := "") -> void:
	var sound := stream(name)
	var host := _host_node()
	if sound == null or host == null or hushed:
		return
	var player := AudioStreamPlayer.new()
	player.stream = sound
	player.bus = bus if bus != "" else bus_for(name, false)
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	# It starts once it's in the tree, which the host might not be quite yet.
	player.autoplay = audible()
	host.add_child(player)
	if not audible():
		player.queue_free()


## A low latch then a sharper snap. The menu can close between them.
static func confirm_race() -> void:
	var host := _host_node()
	if host == null or hushed:
		return
	play("fx/click", -6.0, 0.78, MENUS_BUS)
	var cue := host.create_tween().set_ignore_time_scale(true)
	cue.tween_interval(0.065)
	cue.tween_callback(func() -> void: play("fx/snap", -3.0, 1.08, MENUS_BUS))


## Plays a bus's sample sound on that bus for under a second, for its slider.
static func sample(bus: String) -> void:
	if is_instance_valid(_preview):
		if _preview.bus == bus and _preview.playing:
			return
		_preview.stop()
		_preview.queue_free()
	var sound := stream(SUB_BUSES.get(bus, "fx/click"))
	var host := _host_node()
	if sound == null or host == null or hushed or not audible():
		return
	var player := AudioStreamPlayer.new()
	player.stream = sound
	player.bus = bus
	_preview = player
	player.autoplay = true
	host.add_child(player)
	host.get_tree().create_timer(0.8).timeout.connect(func() -> void:
		if is_instance_valid(player):
			player.queue_free())


## Plays a sound once out in the world, following `where` around, so it's
## quieter the further away it is.
static func play_at(name: String, where: Node3D, volume_db := 0.0, pitch := 1.0, bus := "") -> void:
	var sound := stream(name)
	if sound == null or where == null or not where.is_inside_tree() or hushed:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = sound
	player.bus = bus if bus != "" else bus_for(name, true)
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.unit_size = 8.0
	player.max_distance = 90.0
	player.finished.connect(player.queue_free)
	player.autoplay = audible()
	where.add_child(player)
	if not audible():
		player.queue_free()


## Plays this tune, fading out whatever was playing. Asking for the tune
## that's already playing leaves it going. "" fades the music out.
## "menu" plays the menu tune once, then shuffles through the race tunes.
## With `shuffle` any other tune plays once and the shuffle follows too.
## With `racing` too, each tune plays RACE_PLAYS times through before the next.
static func music(name: String, shuffle := false, racing := false) -> void:
	shuffle = shuffle or name == "menu"
	racing = racing and shuffle
	if shuffle == _shuffling and racing == _racing and name == _asked:
		return
	var host := _host_node()
	if host == null:
		return
	_shuffling = shuffle
	_racing = racing
	_asked = name
	if shuffle and not _menu_started:
		_menu_started = true
		_menu_rng.randomize()
	elif name == "menu":
		name = _next_menu_tune()
	if shuffle:
		_menu_last = name
	_start_music(name, host)


static func _start_music(name: String, host: SoundHost, fade_out := CROSSFADE, fade_in := CROSSFADE) -> void:
	_music_name = name
	_race_loops = 0
	_race_last_position = 0.0
	if _music_fade != null:
		_music_fade.kill()
		_music_fade = null
	var old := _music
	_music = null
	host.set_process(false)
	var tree := host.get_tree() if host.is_inside_tree() else Engine.get_main_loop() as SceneTree
	if old != null:
		var out := tree.create_tween().bind_node(old)
		out.tween_property(old, "volume_linear", 0.001, fade_out).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		out.tween_callback(old.queue_free)
	var tune := stream("music/" + name) if name != "" else null
	if tune == null:
		return
	if _shuffling and not _racing:
		# The imported tunes loop. Only this player ends.
		tune = tune.duplicate()
		(tune as AudioStreamOggVorbis).loop = false
	_music = AudioStreamPlayer.new()
	_music.stream = tune
	_music.bus = MUSIC_BUS
	_music.volume_db = -60.0
	_music.autoplay = audible()
	if _shuffling and not _racing:
		_music.finished.connect(_menu_finished.bind(_music))
	host.add_child(_music)
	_music_fade = tree.create_tween().bind_node(_music)
	_music_fade.tween_property(_music, "volume_linear", db_to_linear(MUSIC_LEVEL if _racing else MUSIC_LEVEL - 2.0), fade_in).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	host.set_process(_shuffling and _music.autoplay)


static func update_menu_music() -> void:
	if _music != null and _music.playing:
		_menu_near_end(_music.get_playback_position())


## Start the next tune while the current one can still fade out.
static func _menu_near_end(position: float) -> void:
	if not _shuffling or _music == null:
		return
	var length := _music.stream.get_length()
	if _racing:
		# The race player loops, so count each time it jumps back to the start.
		if position < _race_last_position - length * 0.5:
			_race_loops += 1
		_race_last_position = position
		var fade := minf(RACE_FADE, length * 0.5)
		var remaining := length - position
		if _race_loops < RACE_PLAYS - 1 or remaining > fade or fade <= 0.0:
			return
		var host := _host_node()
		if host != null:
			var overlap := maxf(remaining, 0.01)
			_start_music(_next_menu_tune(), host, overlap, overlap)
		return
	if length > CROSSFADE and position >= length - CROSSFADE:
		_menu_finished(_music)


static func _menu_finished(player: AudioStreamPlayer) -> void:
	if not _shuffling or player != _music:
		return
	var host := _host_node()
	if host != null:
		_start_music(_next_menu_tune(), host)


static func _next_menu_tune() -> String:
	var bag := _race_bag if _racing else _menu_bag
	if bag.is_empty():
		for name in (TUNES if _racing else MENU_TUNES):
			if name != "menu":
				bag.append(name)
		for i in range(bag.size() - 1, 0, -1):
			var j := _menu_rng.randi_range(0, i)
			var swap := bag[i]
			bag[i] = bag[j]
			bag[j] = swap
		# Keep a different tune first when coming back from a race.
		for i in range(bag.size() - 1, -1, -1):
			if bag[i] != _menu_last and (_racing or bag[i] != _last_browse):
				var first := bag[i]
				bag[i] = bag.back()
				bag[-1] = first
				break
	var name: String = bag.pop_back()
	if name == _menu_last and not bag.is_empty():
		bag.push_front(name)
		name = bag.pop_back()
	if not _racing:
		_last_browse = name
	_menu_last = name
	return name


## The tune that's playing, or "".
static func music_playing() -> String:
	return _music_name


## The race tune for a course, which is its cup's "music" (see
## data/grand_prix.json). A course that isn't in a cup gets the first.
static func race_tune(track_id: String) -> String:
	for cup in GrandPrix.cups():
		if track_id in cup.get("tracks", []):
			return cup.get("music", "race_one")
	return "race_one"


## The node the menu sounds and the music play from, made the first time
## it's wanted, at the top of the scene tree so it lasts from screen to
## screen.
static func _host_node() -> SoundHost:
	if _host != null and is_instance_valid(_host):
		return _host
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	_host = SoundHost.new()
	_host.name = "Sounds"
	tree.root.add_child.call_deferred(_host)
	return _host
