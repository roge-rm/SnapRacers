extends CanvasLayer

## The course photo stays up while the track is built and the first frames draw.
var _root := Control.new()
var _footer := Footer.new()
var _photo: TextureRect
var _sample: Node3D
var _flash: OmniLight3D
var _lighting: Array
var _effects := 0

# Godot frees each shared shader when its last material goes away.
static var _warm_materials: Array[Material] = []

const COMMON := 1
const WATER := 2
const SNOW := 4
const BEAMS := 8


func _init(course: String) -> void:
	layer = 100
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if course.begins_with(Tracks.FOLDER + "/"):
		var still := RaceWindow.still_path(Tracks.id_of(course))
		if ResourceLoader.exists(still):
			_photo = TextureRect.new()
			_photo.texture = load(still)
			_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			_root.add_child(_photo)
			_photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _photo == null:
		var back := MenuStyle.backdrop()
		_root.add_child(back)
		back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shade := GradientTexture2D.new()
	shade.gradient = Gradient.new()
	shade.gradient.colors = PackedColorArray([Color(UiKit.INK, 0), UiKit.INK])
	shade.fill_from = Vector2(0.5, 0.52)
	shade.fill_to = Vector2(0.5, 0.97)
	var shadow := TextureRect.new()
	shadow.texture = shade
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_root.add_child(shadow)
	shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	_root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiKit.GAP_XXL)
	margin.add_child(_footer)
	var safe := SafeArea.new()
	_root.add_child(safe)
	safe.pad(margin)


# Keep the keys and controller off the buttons on the previous screen.
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()


func show_course(track: TrackPath, conditions: Conditions) -> void:
	_footer.title = track.name.strip_edges().replace("\n", " ").to_upper()
	_footer.weather = conditions.describe()
	_footer.progress = 0.33
	_footer.queue_redraw()
	if _photo != null:
		_photo.self_modulate = _tint(track, conditions)
	else:
		var outline := CourseOutlineView.new()
		outline.thickness = 6.0
		_root.add_child(outline)
		outline.anchor_left = 0.14
		outline.anchor_right = 0.86
		outline.anchor_top = 0.09
		outline.anchor_bottom = 0.59
		outline.show_track(track)


## The stills use daylight unless the course has its own lighting.
func _tint(track: TrackPath, conditions: Conditions) -> Color:
	if conditions.indoor or conditions.time_fixed or Conditions.CLIMATE_OF.get(track.theme) in ["space", "lunar"]:
		return Color.WHITE
	var tint := Color.WHITE
	match conditions.time:
		"dusk":
			tint = Color("#ffbba8")
		"night":
			tint = Color("#849fde")
	match conditions.weather:
		"rain":
			tint *= Color("#becfe1")
		"storm":
			tint *= Color("#9cabca")
	return tint


## Draw effects on the grid, first as it is and then with a flash. The
## camera owns the sample so leaving the race takes it away too.
func warm_effects(race: Race, frame: int, warmed: Dictionary) -> void:
	if frame == 1:
		if race.camera == null:
			return
		var lights := race.builder.lights
		_lighting = [lights.environment.fog_enabled, lights.sun.shadow_enabled, Graphics.level]
		_effects = COMMON
		if race.builder.puddles != null:
			_effects |= WATER
		if race.builder.drifts != null:
			_effects |= SNOW
		if race.conditions.beams():
			_effects |= BEAMS
		_effects &= ~int(warmed.get(_lighting, 0))
		if _effects == 0:
			return
		_sample = Node3D.new()
		_sample.process_mode = Node.PROCESS_MODE_DISABLED
		_sample.position = Vector3(0, -0.7, -5)
		race.camera.add_child(_sample)
		var ring := ShockRing.new()
		if _effects & COMMON:
			_common_effects(ring)
		if _effects & WATER:
			_sample.add_child(Puddles.water_sample(1.5))
		if _effects & SNOW:
			_sample.add_child(Drifts.sample(Vector3(3.0, 0.4, 4.0)))
		if _effects & BEAMS:
			_sample.add_child(HeadlightPool.new(0.0, 0.0))
		_sample.add_child(ring)
		ring.global_position = _sample.global_position
		_flash = ring._light
		_flash.visible = false
	elif frame == 3 and _sample != null:
		_flash.visible = true
	elif frame == 5 and _sample != null:
		_sample.queue_free()
		_sample = null
		warmed[_lighting] = int(warmed.get(_lighting, 0)) | _effects


func _common_effects(ring: ShockRing) -> void:
	# Only the looks enter the tree. The kart stays out of physics, the
	# crowd's list of racers and the sound mixer.
	var kart := Kart.new()
	kart.design = Game.stock_kart(Game.DEFAULT_STOCK)
	kart.driver = Kart.default_driver()
	var model := KartModel.make(kart.design, kart.driver)
	_sample.add_child(model)
	kart._add_ghost_looks(model)
	kart._see_through(Kart.GHOST_SEE_THROUGH)
	var ghost := GhostRun.sample(kart)
	ghost.position.x = 1.5
	_sample.add_child(ghost)
	kart._show_bubble()
	if _warm_materials.is_empty() and OS.get_name() in ["Linux", "Windows"]:
		_warm_materials.assign(kart._ghost_copies.values())
		_warm_materials.append(ring._flash.material_override)
		_warm_materials.append(kart._bubble.material_override)
	var dots := DriftFx.new(kart)
	dots.show_sample(_sample.global_position)
	for dot in dots.get_children():
		dots.remove_child(dot)
		_sample.add_child(dot)
	dots.free()
	_take_looks(kart)

	_sample.add_child(RoadArrows.sample())
	_sample.add_child(WorldDamage.far_sample())
	CannonFx.muzzle(_sample, _sample.global_position, Vector3.FORWARD)
	var zap := ZapFx.new()
	_sample.add_child(zap)
	zap._drop_light()
	var shot := BrickShot.new()
	shot._dress()
	_take_looks(shot)
	_take_looks(BrickPile.new())
	for kind in ["marbles", "spikes"]:
		_take_looks(BrickTrap.new(kind))


func _take_looks(body: CollisionObject3D) -> void:
	for child: Node3D in body.get_children():
		if child is CollisionShape3D:
			continue
		body.remove_child(child)
		child.top_level = false
		child.visible = true
		_sample.add_child(child)
	body.free()


func drawn(frame: int, total: int) -> void:
	_footer.progress = lerpf(0.66, 1.0, float(frame) / (total - 1))
	_footer.queue_redraw()


class Footer extends Control:
	var title := ""
	var weather := ""
	var progress := 0.0

	func _draw() -> void:
		var font := UiKit.font("heading")
		var y := size.y - 32.0
		var label := "LOADING"
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.LEAD).x + 44.0
		UiKit.draw_slant(self, Rect2(0, y - 29, width, 40), UiKit.ACCENT)
		draw_string(font, Vector2(0, y), label, HORIZONTAL_ALIGNMENT_CENTER, width, UiKit.LEAD, UiKit.INK)
		draw_string(font, Vector2(width + 16, y), weather, HORIZONTAL_ALIGNMENT_LEFT, size.x - width - 16, UiKit.LEAD)
		var px := UiKit.TITLE
		var wide := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if wide > size.x:
			px = maxi(UiKit.LEAD, floori(px * size.x / wide))
		var base := Vector2(0, y - 50)
		draw_string_outline(font, base, title, HORIZONTAL_ALIGNMENT_LEFT, size.x, px, 8, UiKit.INK)
		draw_string(font, base, title, HORIZONTAL_ALIGNMENT_LEFT, size.x, px)
		var bar := Rect2(0, size.y - 7, size.x, 7)
		UiKit.draw_slant(self, bar, UiKit.FADED)
		if progress > 0.0:
			bar.size.x *= progress
			UiKit.draw_slant(self, bar, UiKit.ACCENT)
