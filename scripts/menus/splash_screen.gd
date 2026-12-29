class_name SplashScreen
extends Control

## The loading screen when the game starts.
##
## The Compatibility renderer compiles shaders on their first draw. Draw the
## editors behind the splash on the real screen, since offscreen
## views use different shader variants.
const WARM_FRAMES := 6
## The last two batches of trophies take three frames each on the first launch.
const TROPHY_FRAMES := 8
const AT_LEAST := 0.8

var _stages: Array[Callable] = []
var _scene: Node
var _frames := 0
var _began := 0
var _started := false
var _done := false
var _bar: ProgressBar
var _status: Label


func _ready() -> void:
	# The splash sits on a layer above everything, so the scenes being warmed
	# up underneath (HUDs and all) never show.
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	var cover := Control.new()
	layer.add_child(cover)
	var column := MenuStyle.screen(cover)
	column.add_child(MenuStyle.title())
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 36.0)
	column.add_child(gap)

	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0.0, 8.0)
	column.add_child(_bar)

	_status = Label.new()
	_status.text = "Loading sounds and courses"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.theme_type_variation = "NoteLabel"
	column.add_child(_status)

	_stages = [_warm_garage, _warm_driver]
	_began = Time.get_ticks_msec()
	for cup in GrandPrix.cups():
		Game.trophy_pictures().take(cup.get("trophy", {}), Color(cup.get("colour", "#a3a2a4")), TrophyModel.finish_for(CupGrid.best_place(cup.id)))
	Sharing.warm_game_courses()
	# The editors are only here to get things ready, so nobody should
	# hear them.
	Sounds.hushed = true
	# Let the splash itself get on screen first, so there's something to look
	# at while the sounds load and the first warm up frames stall. On the web
	# the page's own loading screen stays up until then.
	await get_tree().process_frame
	await get_tree().process_frame
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.snapracersShown && window.snapracersShown()")
	CourseOutlineView.warm_cups()
	Sounds.load_all()
	_started = true
	_next_stage()


func _warm_garage() -> Node:
	_status.text = "Preparing the garage"
	_bar.value = 40
	var garage := Garage.new()
	add_child(garage)
	# Pick one part out (highlighted) and hold another (the see through ghost).
	garage.select(0)
	garage.start_placing("brick_2x2")
	return garage


func _warm_driver() -> Node:
	_status.text = "Preparing drivers"
	_bar.value = 75
	var builder := DriverBuilder.new()
	add_child(builder)
	return builder


func _next_stage() -> void:
	if _scene != null:
		_scene.queue_free()
		_scene = null
	_frames = 0
	if not _stages.is_empty():
		var stage: Callable = _stages.pop_front()
		_scene = stage.call()
	else:
		_bar.value = 100
		_status.text = "Opening the menu"


func _process(_delta: float) -> void:
	if not _started or _done:
		return
	_frames += 1
	if _scene != null and _frames >= WARM_FRAMES:
		_next_stage()
	elif _scene == null and Time.get_ticks_msec() - _began >= AT_LEAST * 1000:
		if _frames <= TROPHY_FRAMES and Game.trophy_pictures().is_processing() and not PictureStudio.paused(self):
			return
		_done = true
		print("Warm-up took %d ms" % (Time.get_ticks_msec() - _began))
		Sounds.hushed = false
		Game.show_menu()
		# The kart picker's pictures and your creations' are made in the
		# background from here.
		KartPicker.warm_pictures()
		CreationPictures.later_all()


func go_back() -> void:
	pass # nothing to go back to yet
