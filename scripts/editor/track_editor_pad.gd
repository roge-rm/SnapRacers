class_name TrackEditorPad
extends Node

## The track editor with a controller.
##
## - In the drawer, the d-pad moves round the pieces, A adds one to the end of
##   the road (or after the piece picked out), and LB and RB go to the tab
##   before or after. Y goes onto the road.
## - On the road, left and right step from piece to piece, A goes into its
##   buttons (surface, walls, add after), and X takes it out. B goes back to
##   the drawer.
## - Copying pieces, left and right take the run to the piece before or after,
##   then the spot it goes to. A goes on and places it, and B goes back.
## - On the Paint tab, with nothing in the drawer picked, the left stick moves
##   the brush, holding A paints, X is the eraser, Y is the brush size and B
##   leaves the tab. The d-pad goes into the drawer to pick a type, and B
##   comes back out.
## - The Ground tab works the same way: holding A sculpts, X flips between
##   Raise and Lower and Y is the brush size. With Lake, A on a lake picks it
##   (or puts a new one down) and the stick up and down moves its level while
##   A's held; with River, holding A and moving draws one; X picks water or
##   lava.
## - With a landmark in hand, the left stick moves it, X turns it, A puts it
##   down, Back takes it away and B puts it back.
##
## LT and RT undo and redo, Back is Close it up, the right stick turns the
## view and pressing it in fits the course in view, and Start opens the file
## menu. B from the drawer leaves the editor.

const PUSH := 0.6
## How fast the right stick turns the view, and the left stick moves a
## landmark, in pixels a second.
const ORBIT := 700.0
const SLIDE := 900.0
## How fast the stick moves a lake's level, in metres a second.
const LAKE_LIFT := 3.0

var editor: TrackEditor
## Stepping along the road rather than in the drawer.
var on_road := false

## Where the brush is on the screen.
var _brush := Vector2.ZERO
var _triggers := { JOY_AXIS_TRIGGER_LEFT: false, JOY_AXIS_TRIGGER_RIGHT: false }


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and _triggers.has(event.axis):
		var down: bool = event.axis_value > PUSH
		if down and not _triggers[event.axis]:
			PadFocus.using_pad = true
			editor.redo() if event.axis == JOY_AXIS_TRIGGER_RIGHT else editor.undo()
		_triggers[event.axis] = down
		return
	if event is InputEventJoypadButton and not event.pressed and event.button_index == JOY_BUTTON_A and editor._stroke:
		editor.paint_end()
		return
	if not (event is InputEventJoypadButton and event.pressed):
		return
	PadFocus.using_pad = true
	if _button(event.button_index):
		get_viewport().set_input_as_handled()


func _button(button: JoyButton) -> bool:
	if not editor._join_spec.is_empty():
		if button == JOY_BUTTON_B:
			editor.cancel_join()
			return true
		if button == JOY_BUTTON_A or button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
			return false
	if editor.ui.palette_popup_open() or editor.ui._close_failure.visible:
		return false
	if editor.copying():
		_copy_button(button)
		return true
	var holding := not editor._holding.is_empty()
	if _brush_free():
		match button:
			JOY_BUTTON_A:
				editor.paint_begin(editor._ground_point(_brush_screen()))
				return true
			JOY_BUTTON_X:
				if editor.water_tool():
					editor.ui.toggle_water_type()
				elif editor.ui.sculpting():
					editor.ui.flip_raise_lower()
				else:
					editor.ui.toggle_eraser()
				return true
			JOY_BUTTON_Y:
				if editor.ui.sculpting():
					editor.ui.cycle_ground_brush()
				else:
					editor.ui.cycle_brush()
				return true
			JOY_BUTTON_B:
				editor.ui._show_category(0)
				_focus_drawer.call_deferred(true)
				return true
	elif editor.ui.brushing() and button == JOY_BUTTON_B and editor.ui.palette_has_focus():
		_release_focus()
		return true
	var in_actions := _focus_in(editor.ui._actions)
	match button:
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			if on_road and not in_actions and not holding:
				_step(1 if button == JOY_BUTTON_DPAD_RIGHT else -1)
				return true
			return _focus_drawer() if not on_road and not holding else false
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			if on_road or holding:
				return false
			return _focus_drawer()
		JOY_BUTTON_A:
			if holding:
				editor.drop_landmark()
			elif on_road and not in_actions:
				var first := PadFocus.first_button(editor.ui._actions)
				if first != null:
					first.grab_focus()
			else:
				return false # the focused button takes it
		JOY_BUTTON_B:
			if holding:
				editor._drop_holding()
			elif in_actions:
				_release_focus()
			elif on_road:
				on_road = false
				editor._select(-1)
				_focus_drawer(true)
			else:
				editor.go_back()
		JOY_BUTTON_X:
			if holding:
				editor.ui.turn_landmark_pressed.emit()
			elif on_road:
				editor.delete_selected()
				if editor.course.pieces.is_empty():
					on_road = false
			elif not editor.pick_next_landmark():
				return false
		JOY_BUTTON_Y:
			if holding:
				editor.size_landmark()
				return true
			if editor.course.pieces.is_empty():
				return false
			on_road = true
			_release_focus()
			editor._select(editor.selected if editor.selected >= 0 else editor.course.pieces.size() - 1)
			editor._follow(editor.selected)
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			var ui := editor.ui
			editor.paint_end()
			ui._show_category(ui.next_tab(1 if button == JOY_BUTTON_RIGHT_SHOULDER else -1))
			on_road = false
			if ui.brushing():
				_release_focus()
			else:
				_focus_drawer.call_deferred(true)
		JOY_BUTTON_BACK:
			if holding:
				editor.remove_landmark()
			else:
				editor.close_up()
		JOY_BUTTON_START:
			editor.ui._file_menu.popup_centered(Vector2i(320, 0))
		JOY_BUTTON_RIGHT_STICK:
			editor.fit_view()
		_:
			return false
	return true


## What the buttons do while a run of pieces is being copied. The rest wait
## until it's done.
func _copy_button(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			editor.step_copy(1 if button == JOY_BUTTON_DPAD_RIGHT else -1)
			Sounds.play("fx/pick")
		JOY_BUTTON_A:
			editor.ui.copy_next_pressed.emit()
		JOY_BUTTON_B:
			editor.ui.copy_back_pressed.emit()
		JOY_BUTTON_RIGHT_STICK:
			editor.fit_view()


## Picks out the piece before or after along the road.
func _step(by: int) -> void:
	var count := editor.course.pieces.size()
	if count == 0:
		return
	var next := posmod((editor.selected if editor.selected >= 0 else count - 1) + by, count)
	editor._select(next)
	editor._follow(next)
	Sounds.play("fx/pick")


func _focus_in(panel: Control) -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused != null and panel.is_ancestor_of(focused)


func _focus_drawer(again := false) -> bool:
	if not again and editor.ui.palette_has_focus():
		return false
	return editor.ui.focus_palette()


func _release_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()


## Whether the stick moves the brush: the Paint or Ground tab's open and
## nothing in the drawer has the controller.
func _brush_free() -> bool:
	return editor.ui.brushing() and editor._holding.is_empty() and not editor.ui.palette_has_focus() and not on_road


func _brush_screen() -> Vector2:
	var rect := editor.get_viewport().get_visible_rect()
	if _brush == Vector2.ZERO:
		_brush = rect.size * 0.5
	return _brush


## The sticks: the right one turns the view and the left one moves a
## landmark in hand.
func _process(delta: float) -> void:
	var pads := Controllers.usable_joypads()
	if pads.is_empty() or editor == null:
		return
	var pad: int = pads[0]
	var right := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	if right.length() > 0.2:
		editor._orbit(right * ORBIT * delta)
	if _brush_free():
		slide_brush(Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y)), delta)
		return
	if editor._holding.is_empty():
		return
	var left := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
	if left.length() < 0.2:
		return
	var middle := get_viewport().get_visible_rect().size * 0.5
	var here := editor._camera.unproject_position(Vector3(float(editor._holding.at[0]), 0.0, float(editor._holding.at[1])))
	var to := editor._ground_point(here + left * SLIDE * delta)
	if not here.is_finite():
		to = editor._ground_point(middle)
	editor._holding.at = [to.x, to.z]
	editor._show_ghost()


## Moves the brush by the left stick's push. A plugged in controller leaves
## the brush to the mouse or finger until it's used.
func slide_brush(push: Vector2, delta: float) -> void:
	if push.length() > 0.2:
		PadFocus.using_pad = true
	if not PadFocus.using_pad:
		return
	if editor._stroke and editor.water_tool() and editor.ui.ground_tool == "lake":
		if absf(push.y) > 0.2:
			editor.water_lift(-push.y * LAKE_LIFT * delta)
		return
	var rect := editor.get_viewport().get_visible_rect()
	_brush = (_brush_screen() + (push * SLIDE * delta if push.length() > 0.2 else Vector2.ZERO)).clamp(Vector2.ZERO, rect.size)
	var at := editor._ground_point(_brush)
	if editor._stroke:
		editor.paint_to(at)
	else:
		editor.move_brush(at)
