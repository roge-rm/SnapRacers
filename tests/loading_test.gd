extends Node

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	Game.start(self, false)
	Game.settings.set_value("race", "weather", "rain")
	Game.settings.set_value("race", "time", "dusk")
	Game.show_single_player()
	# Stand in for one picture waiting to be read back, even without a display.
	var parts := Game.part_pictures()
	parts.set_process(false)
	var studio := PictureStudio.new(PartThumbnails.SIZE)
	parts.add_child(studio)
	parts._views.append(studio)
	studio.key = "pending"
	Game.start_practice(Tracks.path_of("peach_pit"))
	parts._process(0.0)
	check(studio._frames == 0, "the loading screen holds pending part pictures")
	Game._go_back()
	check(Game._screen is SinglePlayerMenu and Game.is_loading(), "Back leaves the covered menu alone")
	var loading := Game._loading
	check(loading._photo != null, "the course photo goes up straight away")
	await get_tree().process_frame
	var footer := loading._footer
	check(footer.title == "PEACH PIT" and footer.weather == "Rain, dusk", "the course and conditions show before the scenery is built")
	var first := footer.progress
	await get_tree().process_frame
	await get_tree().process_frame
	var race := Game._screen as Race
	check(race.conditions.describe() == footer.weather, "the race uses the conditions shown")
	check(footer.progress > first and footer.progress < 1.0, "progress advances with the first race frames")
	check(loading._sample == null, "tests that skip the splash also skip the shader samples")
	var warmed := {}
	loading.warm_effects(race, 1, warmed)
	var sample := loading._sample
	var materials := Game.LoadingScreen._warm_materials.duplicate()
	if OS.get_name() in ["Linux", "Windows"]:
		var ring := loading._flash.get_parent() as ShockRing
		var shield := false
		for child in sample.get_children():
			if child is MeshInstance3D and child.mesh is SphereMesh and child.material_override in materials:
				shield = true
		check(materials.size() > 2 and shield and ring._flash.material_override in materials, "the desktop keeps the ghost, shield and shock ring materials")
	else:
		check(materials.is_empty(), "other platforms release the sample materials")
	check(sample != null and not loading._flash.visible and warmed.is_empty(), "effects first draw without the flash")
	check(loading._effects & loading.WATER and not (loading._effects & loading.SNOW), "rain draws puddles and leaves out snow")
	check(sample.find_children("*", "CollisionObject3D", true, false).is_empty() and race.player.kart.ghost_left == 0.0, "the samples have no physics and leave the racer solid")
	loading.warm_effects(race, 3, warmed)
	check(loading._flash.visible, "the flash lights the same effects")
	loading.warm_effects(race, 5, warmed)
	check(sample.is_queued_for_deletion() and warmed.size() == 1, "the sample goes away after both draws")
	loading.warm_effects(race, 1, warmed)
	check(loading._sample == null, "the same lighting and effects only need one run")
	race.go_back()
	check(not get_tree().paused and not race.menu_open(race.player), "Back cannot pause behind the loading screen")
	race.player.input.menu_pressed.emit()
	check(not get_tree().paused and not race.menu_open(race.player), "Start cannot pause behind the loading screen")
	for i in Race.FRAMES_BEFORE_COUNTDOWN:
		await get_tree().process_frame
	check(Game._loading == null, "the race is visible for the countdown")

	parts._process(0.0)
	check(studio._frames == 0, "part pictures stay on hold during the race")
	Game._go_back()
	check(get_tree().paused and race.menu_open(race.player), "Back pauses once the race is visible")
	Game._go_back()
	var preview := Game.LoadingScreen.new(Tracks.path_of("peach_pit"))
	preview.warm_effects(race, 1, {})
	check(Game.LoadingScreen._warm_materials == materials, "another warmup keeps the same set of materials")
	preview.warm_effects(race, 5, {})
	preview.show_course(race.track, Conditions.clear_day())
	check(preview._photo.self_modulate == Color.WHITE, "clear daylight keeps the photo's colours")
	preview.show_course(race.track, Conditions.resolve(race.track.theme, "rain", "night", 42))
	var night := preview._photo.self_modulate
	check(night.b > night.r and night.b < 1.0, "a rainy night cools and darkens the daylight photo")
	preview.free()

	Game.show_drive()
	await get_tree().process_frame
	check(Game._loading._photo == null and Game._loading._footer.title == "TEST COURSE", "the test course has its own title without a stock photo")
	await get_tree().process_frame
	check(Game._screen is TestDrive, "the test drive starts")
	for i in Race.FRAMES_BEFORE_COUNTDOWN + 1:
		await get_tree().process_frame
	check(Game._loading == null, "the test drive takes the overlay down")

	parts._process(0.0)
	check(studio._frames == 0, "part pictures stay on hold during a test drive")
	Game.start_practice(TestDrive.COURSE)
	await get_tree().process_frame
	check(Game._loading.find_children("*", "CourseOutlineView", true, false).size() == 1, "a race without a stock photo shows its layout")
	Game.show_menu()
	await get_tree().process_frame
	check(Game._loading == null and Game._screen is MainMenu, "leaving while loading cancels the race")
	parts._process(0.0)
	check(studio._frames == 1, "the menu resumes pending pictures")
	get_tree().quit(1 if failures else 0)
