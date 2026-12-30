class_name SinglePlayerMenu
extends Control

## Racing on your own. A Grand Prix is four races against the AI for points
## and a trophy, a single race is one of them on any course (yours too), a
## time trial is you against the clock, and practice is as many laps as you
## like with nobody else around.


var _weekly: Button


func _ready() -> void:
	var parts := MenuStyle.menu_parts(self, "Single player", RaceWindow.shortcut())
	var column: Container = parts.steps
	for item in [
		["Grand Prix", Game.show_cups, "Cups of four races each, for points and trophies", "trophy"],
		["Single race", Game.show_tracks.bind(Game.MODE_RACE, true), "One race against the AI on any course, yours too", "race"],
		["Time trial", Game.show_tracks.bind(Game.MODE_TIME_TRIAL), "Race the clock on any course, with your best times kept", "clock"],
		["Practice", Game.show_tracks.bind(Game.MODE_PRACTICE), "Drive any course on your own, for as long as you like", "loop"],
	]:
		column.add_child(MenuStyle.big_button(item[0], item[3], item[1], item[2]))
	_weekly = MenuStyle.link("Weekly challenge", _challenge)
	parts.top.add_child(_weekly)
	parts.top.add_child(MenuStyle.link("Back", go_back, "back"))


func _challenge() -> void:
	if Game.weekly.enabled():
		Game.show_weekly()
		return
	var prompt := ConfirmationDialog.new()
	prompt.theme = MenuStyle.theme()
	prompt.title = "Online challenges"
	prompt.dialog_text = "Connect to see this week's race and standings.\nPosting a time makes your racing name and time public."
	prompt.ok_button_text = "Enable"
	PadFocus.close_on_b(prompt)
	PadFocus.start_on_cancel(prompt)
	add_child(prompt)
	prompt.confirmed.connect(func() -> void:
		Game.weekly.set_enabled(true)
		Game.show_weekly())
	prompt.canceled.connect(prompt.queue_free)
	prompt.confirmed.connect(prompt.queue_free)
	prompt.popup_centered()


func go_back() -> void:
	Game.show_menu()
