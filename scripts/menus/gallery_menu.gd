class_name GalleryMenu
extends Control

## Browse online: shared courses, cups, karts and drivers from the gallery.

const GALLERY_URL := "https://play.hunke.ws/gallery/"
const KINDS := [Sharing.CUP, Sharing.COURSE, Sharing.KART, Sharing.DRIVER]
const TITLES := ["Cups", "Courses", "Karts", "Drivers"]
const MOST_INDEX_BYTES := 4 << 20
const MOST_ITEMS := 200
const MOST_POSTS := 500
const SINGULAR := {"cup": "cup", "course": "course", "kart": "kart", "driver": "driver"}

## Set by tests; empty means use the --gallery-url argument or GALLERY_URL.
static var url_override := ""

var kind := Sharing.COURSE
## The selected post's id, and the selected thing's file in it.
var selected := ""
var selected_file := ""
var _base := ""
var _posts: Array = []
var _loaded := false
var _loading := false
## Try again had focus, so focus moves into the list once the index loads.
var _refocus := false
## The posts in the list now, and their buttons.
var _shown_posts: Array[Dictionary] = []
var _rows: Array[Button] = []
## The things of this kind in the selected post: {item, pick, download}.
var _things: Array[Dictionary] = []
## The search words the things list was built for.
var _things_words := ""
var _tabs: Array[Button] = []
var _list_scroll: ScrollContainer
var _list: VBoxContainer
var _search: LineEdit
var _post_title: Label
var _post_by: Label
var _thing_list: VBoxContainer
var _status: Label
var _preview_name: Label
var _preview_text: Label
var _outline: CourseOutlineView
var _download_all: Button
var _retry: Button
## Fetched things by file: {kind, data} or {why}.
var _cache := {}
## Changes whenever the things list is rebuilt, so old fetches stop.
var _token := 0
var _load_id := 0
var _busy := false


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
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.1
	body.add_child(left)
	_search = LineEdit.new()
	_search.placeholder_text = "Search"
	_search.clear_button_enabled = true
	_search.max_length = 40
	PadKeyboard.attach(_search)
	_search.text_changed.connect(func(_text: String) -> void: _show_list())
	left.add_child(_search)
	_list_scroll = ScrollContainer.new()
	_list_scroll.follow_focus = true
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	_list_scroll.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)
	_post_title = Label.new()
	_post_title.theme_type_variation = "AccentLabel"
	_post_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_post_title)
	_post_by = Label.new()
	right.add_child(_post_by)
	var thing_scroll := ScrollContainer.new()
	thing_scroll.follow_focus = true
	thing_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	thing_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	thing_scroll.size_flags_stretch_ratio = 1.4
	right.add_child(thing_scroll)
	_thing_list = VBoxContainer.new()
	_thing_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_thing_list.add_theme_constant_override("separation", 4)
	thing_scroll.add_child(_thing_list)
	_download_all = MenuStyle.button("Download all", _start_all)
	right.add_child(_download_all)
	_preview_name = Label.new()
	_preview_name.theme_type_variation = "AccentLabel"
	_preview_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_preview_name)
	_outline = CourseOutlineView.new()
	_outline.custom_minimum_size = Vector2(0.0, 110.0)
	_outline.visible = false
	right.add_child(_outline)
	_preview_text = Label.new()
	_preview_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_preview_text)
	_retry = MenuStyle.button("Try again", _load_index)
	column.add_child(_retry)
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
	_load_id += 1
	var mine := _load_id
	var got := await _fetch(_base + "index.json", MOST_INDEX_BYTES)
	if mine == _load_id:
		_got_index(got[0], got[1])


## Fetches a file; returns [ok, body, result], the result being the HTTPRequest one.
func _fetch(url: String, most: int) -> Array:
	# A request node that failed to connect keeps failing, so each fetch gets its own.
	var request := HTTPRequest.new()
	request.body_size_limit = most
	request.timeout = 20.0
	add_child(request)
	if request.request(url) != OK:
		request.queue_free()
		return [false, PackedByteArray(), HTTPRequest.RESULT_CANT_CONNECT]
	var result: Array = await request.request_completed
	request.queue_free()
	return [result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200, result[3], result[0]]


func _got_index(ok: bool, body: PackedByteArray) -> void:
	_loading = false
	var data = JSON.parse_string(body.get_string_from_utf8()) if ok else null
	var failed := ""
	if not data is Dictionary:
		failed = "Can't reach the gallery."
	elif data.get("version") != 2.0 or not data.get("posts") is Array:
		failed = "Update SnapRacers to browse."
	if failed != "":
		_refocus = false
		_show_list()
		_status.text = failed
		_retry.visible = true
		_retry.grab_focus()
		return
	_loaded = true
	_posts = []
	for post in data.posts:
		var clean := _clean(post)
		if not clean.is_empty():
			_posts.append(clean)
	_posts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.posted) > str(b.posted))
	_posts = _posts.slice(0, MOST_POSTS)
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


## The post with only its good things, or {} when it has none.
func _clean(post: Variant) -> Dictionary:
	if not post is Dictionary or not post.get("items") is Array:
		return {}
	for key in ["id", "title", "by", "posted"]:
		if not post.get(key) is String:
			return {}
	var things: Array = []
	for item in post.items.slice(0, MOST_ITEMS):
		if _good(item):
			things.append(item)
	if things.is_empty():
		return {}
	return {"id": post.id, "title": post.title, "by": post.by, "posted": post.posted, "items": things}


func _good(item: Variant) -> bool:
	if not item is Dictionary:
		return false
	for key in ["kind", "name", "game", "file"]:
		if not item.get(key) is String:
			return false
	var file: String = item.file
	return item.kind in KINDS and file != "" and not file.contains("..") and not file.contains(":") and not file.begins_with("/")


static func _count_of(post: Dictionary, which: String) -> int:
	return post.items.filter(func(item: Dictionary) -> bool: return item.kind == which).size()


func _name_matches(item: Dictionary, words: String) -> bool:
	return str(item.name).to_lower().contains(words)


func _post_matches(post: Dictionary, words: String) -> bool:
	return str(post.title).to_lower().contains(words) or str(post.by).to_lower().contains(words)


func _matches(post: Dictionary, words: String) -> bool:
	if words == "":
		return true
	if _post_matches(post, words):
		return true
	return post.items.any(func(item: Dictionary) -> bool: return _name_matches(item, words))


func _clear_list(note: String) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_shown_posts.clear()
	if note != "":
		var label := Label.new()
		label.text = note
		_list.add_child(label)
	_show_post({})


func _show_list() -> void:
	for i in _tabs.size():
		MenuStyle.mark_tab(_tabs[i], KINDS[i] == kind)
	# Until the index is in, the list says it's loading, or stays empty under the error.
	if not _loaded:
		_clear_list("Loading..." if _loading else "")
		return
	var words := _search.text.strip_edges().to_lower()
	_clear_list("")
	var found: Array[Dictionary] = []
	for post in _posts:
		if _count_of(post, kind) > 0 and _matches(post, words):
			found.append(post)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.posted) > str(b.posted))
	_shown_posts = found
	if found.is_empty():
		var empty := Label.new()
		empty.text = "Nothing found." if words != "" else "Nothing here yet."
		_list.add_child(empty)
		return
	for post in found:
		var count := _count_of(post, kind)
		var line := "%s  %s  %d %s%s" % [post.by, str(post.posted).substr(0, 10), count, SINGULAR[kind], "" if count == 1 else "s"]
		var button := MenuStyle.button(post.title, _pick.bind(post.id), line)
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.set_meta("post", post.id)
		_rows.append(button)
		_list.add_child(button)
	if not found.any(func(post: Dictionary) -> bool: return post.id == selected):
		selected = found[0].id
	_pick(selected)


func _post() -> Dictionary:
	for post in _shown_posts:
		if post.id == selected:
			return post
	return {}


func _pick(id: String) -> void:
	var changed := id != selected or _things.is_empty() or _things_words != _search.text.strip_edges().to_lower()
	selected = id
	_status.text = ""
	for button in _rows:
		MenuStyle.mark(button, button.get_meta("post", "") == id)
	if changed:
		selected_file = ""
		_show_post(_post())


## Fills the right side with the post's things of this kind.
func _show_post(post: Dictionary) -> void:
	_token += 1
	for child in _thing_list.get_children():
		_thing_list.remove_child(child)
		child.queue_free()
	_things.clear()
	_things_words = _search.text.strip_edges().to_lower()
	_set_preview({})
	_download_all.disabled = true
	if post.is_empty():
		_post_title.text = ""
		_post_by.text = ""
		return
	_post_title.text = str(post.title)
	_post_by.text = "By %s, %s" % [post.by, str(post.posted).substr(0, 10)]
	# Names that match the search narrow the list, unless the post itself matched.
	var words := _things_words
	var only_named: bool = words != "" and not _post_matches(post, words) and post.items.any(func(item: Dictionary) -> bool: return item.kind == kind and _name_matches(item, words))
	for item in post.items:
		if item.kind != kind or (only_named and not _name_matches(item, words)):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_thing_list.add_child(row)
		var pick := MenuStyle.button(str(item.name), _select.bind(item.file))
		pick.size_flags_horizontal = SIZE_EXPAND_FILL
		pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(pick)
		var download := MenuStyle.button("Download", _start_one.bind(item.file))
		download.custom_minimum_size.x = 150.0
		row.add_child(download)
		_things.append({"item": item, "pick": pick, "download": download})
	for thing in _things:
		_refresh(thing)
	_update_all()
	_prefetch(_token)


func _thing(file: String) -> Dictionary:
	for thing in _things:
		if thing.item.file == file:
			return thing
	return {}


func _refresh(thing: Dictionary) -> void:
	var item: Dictionary = thing.item
	var button: Button = thing.download
	var cached: Dictionary = _cache.get(item.file, {})
	button.disabled = _busy
	button.text = "Download"
	if _newer(str(item.game), GalleryCheck.game_version()):
		button.text = "Needs SnapRacers %s" % item.game
		button.disabled = true
	elif cached.has("why") and not cached.has("again"):
		button.text = "Can't use"
		button.disabled = true
	elif cached.has("data") and (Sharing.yours_already(cached.kind, cached.data) != "" or Sharing.is_the_games(cached.kind, cached.data)):
		button.text = "You have this"
		button.disabled = true


func _update_all() -> void:
	for thing in _things:
		_refresh(thing)
	_download_all.disabled = _busy or not _things.any(func(thing: Dictionary) -> bool: return thing.download.text == "Download")


## Reads the post's files one at a time so each row knows if you have it.
func _prefetch(token: int) -> void:
	for thing in _things.duplicate():
		if token != _token:
			return
		var item: Dictionary = thing.item
		if _cache.has(item.file) or _newer(str(item.game), GalleryCheck.game_version()):
			continue
		await _ensure(item)
		if token != _token:
			return
		_refresh(thing)
		if selected_file == item.file:
			_set_preview(item)
	if token == _token:
		_update_all()


## The thing's file, read and checked: {kind, data} or {why}. A failed fetch is
## remembered with "again", and fetched again when asked for with `again`.
func _ensure(item: Dictionary, again := false) -> Dictionary:
	if _cache.has(item.file) and not (again and _cache[item.file].has("again")):
		return _cache[item.file]
	var got := await _fetch(_base + str(item.file), Sharing.MOST_BYTES)
	var body: PackedByteArray = got[1]
	var found: Dictionary
	if got[2] == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
		found = {"why": "That file is too large."}
	elif not got[0]:
		found = {"why": "Can't get that one.", "again": true}
	elif body.size() > Sharing.MOST_BYTES:
		found = {"why": "That file is too large."}
	else:
		found = Sharing.read(body.get_string_from_utf8())
		if not found.has("why") and found.kind != item.kind:
			found = {"why": "That isn't the right kind."}
	_cache[item.file] = found
	return found


func _select(file: String) -> void:
	selected_file = file
	_status.text = ""
	for thing in _things:
		MenuStyle.mark(thing.pick, thing.item.file == file)
	var thing := _thing(file)
	_set_preview(thing.get("item", {}))
	if thing.is_empty() or _newer(str(thing.item.game), GalleryCheck.game_version()):
		return
	if _cache.has(file) and not _cache[file].has("again"):
		return
	var token := _token
	await _ensure(thing.item, true)
	if token == _token:
		_refresh(thing)
		if selected_file == file:
			_set_preview(thing.item)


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
		return
	_preview_name.text = str(item.name)
	var lines: Array[String] = []
	if str(item.get("about", "")) != "":
		lines.append(str(item.about))
	var found: Dictionary = _cache.get(item.file, {})
	if _newer(str(item.game), GalleryCheck.game_version()):
		lines.append("Needs SnapRacers %s" % item.game)
	elif found.has("why"):
		lines.append(str(found.why))
	elif found.has("data"):
		var data: Dictionary = found.data
		match item.kind:
			Sharing.COURSE:
				lines.append("%d pieces" % (data.get("pieces", []) as Array).size())
				_outline.visible = true
				_outline.show_track(CourseDesign.from_dict(data).track())
			Sharing.CUP:
				lines.append("%d courses" % (data.get("races", []) as Array).size())
			Sharing.KART:
				lines.append("%d parts" % (data.get("parts", []) as Array).size())
	else:
		lines.append("Loading...")
	_preview_text.text = "\n".join(lines)


## Downloads one thing; returns {said} when added, {have} when you had it, or {why}.
func _add(item: Dictionary) -> Dictionary:
	var found := await _ensure(item, true)
	if found.has("why"):
		return {"why": found.why}
	if Sharing.yours_already(found.kind, found.data) != "" or Sharing.is_the_games(found.kind, found.data):
		return {"have": true}
	return Sharing.add(found)


func _start_one(file: String) -> void:
	var thing := _thing(file)
	if thing.is_empty() or _busy:
		return
	_busy = true
	_update_all()
	var result := await _add(thing.item)
	_status.text = str(result.get("why", result.get("said", "")))
	_busy = false
	_update_all()
	_refresh(thing)
	if selected_file == file:
		_set_preview(thing.item)


func _start_all() -> void:
	if _busy:
		return
	_busy = true
	_update_all()
	var token := _token
	var added := 0
	var had := 0
	var failed := 0
	for thing in _things.duplicate():
		if _newer(str(thing.item.game), GalleryCheck.game_version()):
			continue
		var result := await _add(thing.item)
		if result.has("why"):
			failed += 1
		elif result.has("have"):
			had += 1
		else:
			added += 1
		if token != _token:
			break
	_busy = false
	_update_all()
	if token != _token:
		return
	if added > 0:
		_status.text = "Added %d." % added + (" %d failed." % failed if failed > 0 else "")
	elif failed > 0:
		_status.text = "Couldn't get them." if had == 0 else "%d failed." % failed
	elif had > 0:
		_status.text = "You have these already."
	else:
		_status.text = ""


func go_back() -> void:
	Game.show_creations(kind)
