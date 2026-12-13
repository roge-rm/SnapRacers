class_name GalleryMenu
extends Control

## Browse online: shared courses, cups, karts and drivers from the gallery.

const GALLERY_URL := "https://play.hunke.ws/gallery/"
const KINDS := [Sharing.COURSE, Sharing.CUP, Sharing.KART, Sharing.DRIVER]
const TITLES := ["Courses", "Cups", "Karts", "Drivers"]
const MOST_INDEX_BYTES := 4 << 20

## Set by tests; empty means use the --gallery-url argument or GALLERY_URL.
static var url_override := ""

var kind := Sharing.COURSE
var selected := ""
var _base := ""
var _index: Array = []
var _loaded := false
var _loading := false
## Try again had focus, so focus moves into the list once the index loads.
var _refocus := false
var _items: Array[Dictionary] = []
var _rows: Array[Button] = []
var _tabs: Array[Button] = []
var _list_scroll: ScrollContainer
var _list: VBoxContainer
var _status: Label
var _preview_name: Label
var _preview_text: Label
var _outline: CourseOutlineView
var _download: Button
var _retry: Button
var _request: HTTPRequest
## What's shown for the selected item: {found} once it's fetched, or {why}.
var _shown := {}
var _fetching := ""


func _init(which := Sharing.COURSE) -> void:
	kind = which if which in KINDS else Sharing.COURSE


static func gallery_url() -> String:
	var url := url_override
	var args := OS.get_cmdline_user_args()
	var at := args.find("--gallery-url")
	if url == "" and at >= 0 and at + 1 < args.size():
		url = args[at + 1]
	if url == "":
		url = GALLERY_URL
	return url if url.ends_with("/") else url + "/"


func _ready() -> void:
	_base = gallery_url()
	var column := MenuStyle.page(self, "Browse online", go_back, 640.0)
	var page_scroll := column.get_parent().get_parent()
	column.reparent(page_scroll.get_parent())
	page_scroll.get_parent().remove_child(page_scroll)
	page_scroll.queue_free()
	column.custom_minimum_size.x = 0.0
	column.size_flags_vertical = SIZE_EXPAND_FILL
	var tabs := HBoxContainer.new()
	column.add_child(tabs)
	for i in KINDS.size():
		var button := MenuStyle.button(TITLES[i], _tab.bind(KINDS[i]))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		tabs.add_child(button)
		_tabs.append(button)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(body)
	_list_scroll = ScrollContainer.new()
	_list_scroll.follow_focus = true
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_list_scroll.size_flags_stretch_ratio = 1.2
	body.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	_list_scroll.add_child(_list)
	var preview := VBoxContainer.new()
	preview.size_flags_horizontal = SIZE_EXPAND_FILL
	preview.add_theme_constant_override("separation", 8)
	body.add_child(preview)
	_preview_name = Label.new()
	_preview_name.theme_type_variation = "AccentLabel"
	_preview_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_child(_preview_name)
	_outline = CourseOutlineView.new()
	_outline.custom_minimum_size = Vector2(0.0, 150.0)
	_outline.visible = false
	preview.add_child(_outline)
	_preview_text = Label.new()
	_preview_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_child(_preview_text)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	_download = MenuStyle.button("Download", _start_download)
	_download.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(_download)
	_retry = MenuStyle.button("Try again", _load_index)
	_retry.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(_retry)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.theme_type_variation = "DangerLabel"
	column.add_child(_status)
	_load_index()


func focus_key() -> String:
	return "gallery/" + kind


func next_tab(by: int) -> void:
	_tab(KINDS[posmod(KINDS.find(kind) + by, KINDS.size())])
	if PadFocus.using_pad:
		_tabs[KINDS.find(kind)].grab_focus()


func _tab(which: String) -> void:
	kind = which
	selected = ""
	if _loaded:
		_status.text = ""
	_show_list()


## Fetches the index, or uses the one already in memory when it's loaded.
func _load_index() -> void:
	if _loaded:
		_show_list()
		return
	if _retry.has_focus():
		_refocus = true
		_tabs[KINDS.find(kind)].grab_focus()
	_retry.visible = false
	_status.text = ""
	_loading = true
	_show_list()
	_fetch(_base + "index.json", MOST_INDEX_BYTES, _got_index)


func _fetch(url: String, most: int, done: Callable) -> void:
	# A request node that failed to connect keeps failing, so each fetch gets its own.
	if _request != null:
		_request.queue_free()
	var request := HTTPRequest.new()
	_request = request
	request.body_size_limit = most
	request.timeout = 20.0
	add_child(request)
	if request.request(url) != OK:
		done.call(false, PackedByteArray())
		return
	var result: Array = await request.request_completed
	# A newer fetch has taken over.
	if request != _request:
		return
	var ok: bool = result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200
	done.call(ok, result[3])


func _got_index(ok: bool, body: PackedByteArray) -> void:
	_loading = false
	var data = JSON.parse_string(body.get_string_from_utf8()) if ok else null
	if not data is Dictionary or not data.get("items") is Array:
		_refocus = false
		_show_list()
		_status.text = "Can't reach the gallery."
		_retry.visible = true
		_retry.grab_focus()
		return
	_loaded = true
	_index = data.items.filter(func(item) -> bool: return _good(item))
	_retry.visible = false
	_show_list()
	if _refocus:
		_refocus = false
		var focused := get_viewport().gui_get_focus_owner()
		if focused == null or focused in _tabs:
			if not _rows.is_empty():
				_rows[0].grab_focus()
			else:
				_tabs[KINDS.find(kind)].grab_focus()


func _good(item: Variant) -> bool:
	if not item is Dictionary:
		return false
	for key in ["id", "kind", "name", "by", "posted", "game", "file"]:
		if not item.get(key) is String:
			return false
	var file: String = item.file
	return item.kind in KINDS and file != "" and not file.contains("..") and not file.contains(":") and not file.begins_with("/")


func _clear_list(note: String) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_items.clear()
	if note != "":
		var label := Label.new()
		label.text = note
		_list.add_child(label)
	_set_preview({})


func _show_list() -> void:
	for i in _tabs.size():
		MenuStyle.mark_tab(_tabs[i], KINDS[i] == kind)
	# Until the index is in, the list says it's loading, or stays empty under the error.
	if not _loaded:
		_clear_list("Loading..." if _loading else "")
		_update_buttons()
		return
	_clear_list("")
	for item in _index:
		if item.kind == kind:
			_items.append(item)
	_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.posted) > str(b.posted))
	if _items.is_empty():
		var empty := Label.new()
		empty.text = "Nothing here yet."
		_list.add_child(empty)
		_update_buttons()
		return
	for item in _items:
		var button := MenuStyle.button("%s  by %s  %s" % [item.name, item.by, str(item.posted).substr(0, 10)], _select.bind(item.id))
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.set_meta("item", item.id)
		_rows.append(button)
		_list.add_child(button)
	if not _items.any(func(item: Dictionary) -> bool: return item.id == selected):
		selected = _items[0].id
	_select(selected)


func _item() -> Dictionary:
	for item in _items:
		if item.id == selected:
			return item
	return {}


func _select(id: String) -> void:
	selected = id
	_status.text = ""
	for button in _rows:
		MenuStyle.mark(button, button.get_meta("item", "") == id)
	var item := _item()
	_shown = {}
	_set_preview(item)
	if item.is_empty():
		return
	if _newer(str(item.game), GalleryCheck.game_version()):
		_shown = {"why": "Needs SnapRacers %s" % item.game}
		_set_preview(item)
		_status.text = _shown.why
		_update_buttons()
		return
	_fetching = id
	_fetch(_base + str(item.file), Sharing.MOST_BYTES, _got_file.bind(id))


func _got_file(ok: bool, body: PackedByteArray, id: String) -> void:
	if id != selected:
		return
	_fetching = ""
	if not ok:
		_shown = {"why": "Can't get that one."}
	elif body.size() > Sharing.MOST_BYTES:
		_shown = {"why": "That file is too large."}
	else:
		_shown = Sharing.read(body.get_string_from_utf8())
		if not _shown.has("why") and _shown.kind != _item().get("kind"):
			_shown = {"why": "That isn't the right kind."}
	_set_preview(_item())
	_update_buttons()


## True when version `a` is newer than `b`, comparing dotted numbers.
static func _newer(a: String, b: String) -> bool:
	var left := a.split(".")
	var right := b.split(".")
	for i in maxi(left.size(), right.size()):
		var x := int(left[i]) if i < left.size() else 0
		var y := int(right[i]) if i < right.size() else 0
		if x != y:
			return x > y
	return false


func _set_preview(item: Dictionary) -> void:
	_outline.visible = false
	if item.is_empty():
		_preview_name.text = ""
		_preview_text.text = ""
		_update_buttons()
		return
	_preview_name.text = str(item.name)
	var lines: Array[String] = ["By %s, %s" % [item.by, str(item.posted).substr(0, 10)]]
	if str(item.get("about", "")) != "":
		lines.append(str(item.about))
	if _shown.has("why"):
		lines.append(str(_shown.why))
	elif _shown.has("data"):
		var data: Dictionary = _shown.data
		match item.kind:
			Sharing.COURSE:
				lines.append("%d pieces" % (data.get("pieces", []) as Array).size())
				_outline.visible = true
				_outline.show_track(CourseDesign.from_dict(data).track())
			Sharing.CUP:
				lines.append("%d courses" % (data.get("races", []) as Array).size())
			Sharing.KART:
				lines.append("%d parts" % (data.get("parts", []) as Array).size())
	elif _fetching != "":
		lines.append("Loading...")
	_preview_text.text = "\n".join(lines)


func _update_buttons() -> void:
	var item := _item()
	var ready := not item.is_empty() and _shown.has("data") and not _shown.has("why")
	_download.disabled = not ready
	if ready:
		var have := Sharing.yours_already(_shown.kind, _shown.data)
		if have != "" or Sharing.is_the_games(_shown.kind, _shown.data):
			_download.disabled = true
			_status.text = "You have this already."
		else:
			_status.text = ""


func _start_download() -> void:
	if not _shown.has("data") or _item().is_empty():
		return
	var result := Sharing.add(_shown)
	if result.has("why"):
		_status.text = result.why
		return
	_status.text = result.said
	_download.disabled = true


func go_back() -> void:
	Game.show_creations(kind)
