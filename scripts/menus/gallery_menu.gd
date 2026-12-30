class_name GalleryMenu
extends Control

## Browse online: shared courses, cups, karts and drivers from the gallery.

const GalleryDownloads = preload("res://scripts/modes/gallery_downloads.gd")
const GALLERY_URL := "https://play.hunke.ws/gallery/"
const KINDS := [Sharing.CUP, Sharing.COURSE, Sharing.KART, Sharing.DRIVER]
const TITLES := ["Cups", "Courses", "Karts", "Drivers"]
const SORTS := ["Uploaded", "Updated", "Uploader", "Name"]
static var _pack_sort := "Original"
static var _pack_reverse := false
static var _sort_by := "Uploaded"
static var _reverse := false

const MOST_INDEX_BYTES := 4 << 20
const MOST_ITEMS := 200
const MOST_POSTS := 500
const SINGULAR := {"cup": "cup", "course": "course", "kart": "kart", "driver": "driver"}

const CARD_WIDTH := 200.0
const PICTURE_HEIGHT := 110.0
## Files fetched at once for the cards in view, and ahead for the posts in
## view and a row below them.
const MOST_FETCHES := 3
## The most of a post's first things fetched ahead, as many as there are
## cards in view, so an open post's first screen is ready.
const MOST_AHEAD := 12
const FEWEST_AHEAD := 4
## Fetched things kept in memory, oldest out.
const MOST_CACHED := 300
## Fetched things are saved as read, so the pictures come straight away next
## time.
const SAVED := "user://pictures/gallery"
const LOOK := 1
const KEEP_SAVED := 300
## Microseconds a frame can spend reading saved files for new cards.
const READ_BUDGET := 8000

## Set by tests; empty means use the --gallery-url argument or GALLERY_URL.
static var url_override := ""

## A thing's file has been fetched, or failed to be.
signal fetched(file: String)

var kind := Sharing.COURSE
## The open (or last opened) post's id, and the picked thing's file in it.
var selected := ""
var selected_file := ""
## A post is open, showing its things.
var opened := false
var _base := ""
var _posts: Array = []
var _loaded := false
var _loading := false
## Try again had focus, so focus moves into the list once the index loads.
var _refocus := false
## The posts shown now, and their cards.
var _shown_posts: Array[Dictionary] = []
var _rows: Array[MenuCard] = []
## The things of this kind in the open post: {item, card, download}.
var _things: Array[Dictionary] = []
## The files the cards shown now need for their pictures: {file: {item, cards}}.
var _watched := {}
## Files being fetched now.
var _fetching := {}
var _tabs: Array[Button] = []
var _grid: PictureGrid
var _search: LineEdit
var _sort: Button
var _choices: HFlowContainer
var _last_focus := ""
var _post_bar: HBoxContainer
var _all_posts: Button
var _post_title: Label
var _post_by: Label
var _info: HBoxContainer
var _status: Label
var _preview_name: Label
var _preview_text: Label
var _download_all: Button
var _list_download: Button
var _listed: Array[Dictionary] = []
var _last_item := ""
var _test_drive: Button
var _drive_path := ""
var _return_search := ""
var _retry: Button
## Fetched things by file: {kind, data} or {why}, kept while the game runs
## for the gallery at _cache_base, the newest MOST_CACHED of them.
static var _cache := {}
static var _cache_base := ""
static var _saved: SavedFiles
## The frame saved files were last read for new cards on, and the time spent.
var _read_on := -1
var _read_for := 0
## Changes whenever the cards are rebuilt, so old Download alls stop.
var _token := 0
var _load_id := 0
var _busy := false
## Frames to keep looking for cards in view, while a new grid's laid out.
var _settling := 0
## Files fetched or read ahead while this screen's up, each only once.
var _tried := {}


func _init(which := Sharing.COURSE, post := "", file := "", search := "") -> void:
	selected = post
	selected_file = file
	_return_search = search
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
	set_process(false)
	_base = gallery_url()
	if _cache_base != _base:
		_cache.clear()
		_cache_base = _base
	var column := MenuStyle.page(self, "Browse online", go_back, 640.0)
	_sort = MenuStyle.link("Sort", _toggle_sort)
	MenuStyle.page_action(column, _sort)
	var page_scroll := column.get_parent().get_parent()
	column.reparent(page_scroll.get_parent())
	page_scroll.get_parent().remove_child(page_scroll)
	page_scroll.queue_free()
	column.custom_minimum_size.x = 0.0
	column.size_flags_vertical = SIZE_EXPAND_FILL
	var toolbar := HFlowContainer.new()
	column.add_child(toolbar)
	var tabs := HBoxContainer.new()
	tabs.size_flags_horizontal = SIZE_EXPAND_FILL
	toolbar.add_child(tabs)
	for i in KINDS.size():
		var button := MenuStyle.button(TITLES[i], _tab.bind(KINDS[i]))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		tabs.add_child(button)
		_tabs.append(button)
	_search = LineEdit.new()
	_search.placeholder_text = "Search"
	_search.clear_button_enabled = true
	_search.max_length = 40
	_search.custom_minimum_size.x = 220.0
	_search.size_flags_horizontal = SIZE_EXPAND_FILL
	PadKeyboard.attach(_search)
	_search.text = _return_search
	_search.text_changed.connect(_searched)
	var filters := HBoxContainer.new()
	filters.size_flags_horizontal = SIZE_EXPAND_FILL
	toolbar.add_child(filters)
	filters.add_child(_search)
	_list_download = MenuStyle.option("Download all", _start_all)
	_list_download.hide()
	toolbar.add_child(_list_download)
	_choices = HFlowContainer.new()
	_choices.hide()
	column.add_child(_choices)
	for key in SORTS + ["Original"]:
		_choices.add_child(MenuStyle.option(key, _change_sort.bind(key)))
	_choices.add_child(MenuStyle.option("Reverse order", _change_sort.bind("")))
	_sort_label()
	_post_bar = HBoxContainer.new()
	_post_bar.add_theme_constant_override("separation", 12)
	_post_bar.visible = false
	column.add_child(_post_bar)
	_all_posts = MenuStyle.button("All posts", _close_post)
	_post_bar.add_child(_all_posts)
	var named := VBoxContainer.new()
	named.size_flags_horizontal = SIZE_EXPAND_FILL
	named.add_theme_constant_override("separation", 0)
	_post_bar.add_child(named)
	_post_title = Label.new()
	_post_title.theme_type_variation = "AccentLabel"
	_post_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	named.add_child(_post_title)
	_post_by = Label.new()
	_post_by.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_post_by.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_post_by.max_lines_visible = 2
	named.add_child(_post_by)
	_download_all = MenuStyle.button("Download all", _start_all)
	_post_bar.add_child(_download_all)
	_grid = PictureGrid.new()
	_grid.card_width = CARD_WIDTH
	_grid.most_columns = 6
	_grid.picture_height = PICTURE_HEIGHT
	_grid.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_grid.tapped.connect(_tapped)
	_grid.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: set_process(true))
	_grid.resized.connect(_shown)
	column.add_child(_grid)
	_info = HBoxContainer.new()
	_info.add_theme_constant_override("separation", 12)
	_info.visible = false
	column.add_child(_info)
	_preview_name = Label.new()
	_preview_name.theme_type_variation = "AccentLabel"
	_preview_name.size_flags_vertical = SIZE_SHRINK_BEGIN
	_preview_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_preview_name.size_flags_horizontal = SIZE_EXPAND_FILL
	_info.add_child(_preview_name)
	_preview_text = Label.new()
	_preview_text.size_flags_horizontal = SIZE_EXPAND_FILL
	_preview_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_text.max_lines_visible = 2
	_preview_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_preview_text.size_flags_stretch_ratio = 2.0
	_info.add_child(_preview_text)
	_test_drive = MenuStyle.button("Test drive", _drive)
	_test_drive.hide()
	_info.add_child(_test_drive)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.theme_type_variation = "DangerLabel"
	_status.visible = false
	column.add_child(_status)
	_retry = MenuStyle.button("Try again", _load_index)
	_retry.size_flags_horizontal = SIZE_SHRINK_CENTER
	_retry.visible = false
	column.add_child(_retry)
	_load_index()


func focus_key() -> String:
	return "gallery/" + kind


func next_tab(by: int) -> void:
	_tab(KINDS[posmod(KINDS.find(kind) + by, KINDS.size())])
	if PadFocus.using_pad:
		_tabs[KINDS.find(kind)].grab_focus()


func _sort_label() -> void:
	var key := _pack_sort if opened else _sort_by
	var reverse := _pack_reverse if opened else _reverse
	var direction := "Z to A" if reverse else "A to Z"
	if key in ["Uploaded", "Updated"]:
		direction = "Oldest first" if reverse else "Newest first"
	elif key == "Original":
		direction = "Reversed" if reverse else "Original"
	_sort.text = "Sort"
	_sort.tooltip_text = direction if key == "Original" else "%s · %s" % [key, direction]
	for choice in _choices.get_children():
		choice.visible = choice.text in ["Name", "Reverse order"] or choice.text in (["Original"] if opened else SORTS)
		MenuStyle.mark(choice, reverse if choice.text == "Reverse order" else choice.text == key)


func _toggle_sort() -> void:
	_choices.visible = not _choices.visible
	if PadFocus.using_pad:
		if _choices.visible:
			var key := _pack_sort if opened else _sort_by
			_choices.get_child((SORTS + ["Original"]).find(key)).grab_focus()
		else:
			_sort.grab_focus()


func _change_sort(key: String) -> void:
	_choices.hide()
	if opened:
		if key == "":
			_pack_reverse = not _pack_reverse
		else:
			_pack_sort = key
			_pack_reverse = false
	elif key == "":
		_reverse = not _reverse
	else:
		_sort_by = key
		_reverse = false
	_show_list()
	if PadFocus.using_pad:
		var card := _grid.card_for(_last_item if opened else _last_focus)
		if card != null:
			_focus.call_deferred(card)
		else:
			_sort.grab_focus()


func _before(a: Dictionary, b: Dictionary) -> bool:
	var order := 0
	if _sort_by in ["Uploaded", "Updated"]:
		var key := "latest" if _sort_by == "Updated" else "first"
		if (a[key] == "") != (b[key] == ""):
			return b[key] == ""
		order = str(b[key]).casecmp_to(a[key])
	elif _sort_by == "Uploader":
		order = str(a.by).nocasecmp_to(b.by)
	else:
		order = str(a.title).nocasecmp_to(b.title)
	if order != 0:
		return order > 0 if _reverse else order < 0
	var title := str(a.title).nocasecmp_to(b.title)
	return title < 0 if title != 0 else a.id < b.id


func _tab(which: String) -> void:
	kind = which
	if _loaded:
		GalleryDownloads.refresh(kind)
		_say("")
	# An open post stays open if it has things of this kind.
	if opened and _count_of(_post(), kind) == 0:
		opened = false
	_show_list()


func _searched(_text: String) -> void:
	if opened and not _matches(_post(), _words()):
		opened = false
	_show_list()


func _words() -> String:
	return _search.text.strip_edges().to_lower()


## Fetches the index, or uses the one already in memory when it's loaded.
func _load_index() -> void:
	if _loaded:
		_show_list()
		return
	if _retry.has_focus():
		_refocus = true
		_tabs[KINDS.find(kind)].grab_focus()
	_show_failed(false)
	_say("")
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
		_say(failed)
		_show_failed(true)
		_retry.grab_focus()
		return
	_loaded = true
	GalleryDownloads.refresh(kind)
	_posts = []
	for post in data.posts:
		var clean := _clean(post)
		if not clean.is_empty():
			_posts.append(clean)
	# The cap keeps the newest messages whatever order the player chose.
	if _posts.size() > MOST_POSTS:
		_posts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a.posted > b.posted if a.posted != b.posted else a.id < b.id)
		_posts.resize(MOST_POSTS)
	opened = selected_file != "" and kind == Sharing.COURSE
	_show_list()
	if opened and not _thing(selected_file).is_empty():
		_select(selected_file)
		var card: MenuCard = _thing(selected_file).card
		if PadFocus.using_pad:
			_focus.call_deferred(card)
		else:
			_grid.ensure_control_visible.call_deferred(card)
		_refocus = false
	if _refocus:
		_refocus = false
		var focused := get_viewport().gui_get_focus_owner()
		if focused == null or focused in _tabs:
			if not _rows.is_empty():
				_rows[0].grab_focus()
			else:
				_tabs[KINDS.find(kind)].grab_focus()


## What went wrong and Try again take the empty list's place.
func _show_failed(on: bool) -> void:
	_grid.visible = not on
	_retry.visible = on
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if on else HORIZONTAL_ALIGNMENT_LEFT


## The post with only its good things, or {} when it has none.
func _clean(post: Variant) -> Dictionary:
	if not post is Dictionary or not post.get("items") is Array:
		return {}
	for key in ["id", "title", "by", "posted"]:
		if not post.get(key) is String:
			return {}
	var things: Array = []
	var by_name := {}
	for item in post.items.slice(0, MOST_ITEMS):
		if _good(item):
			item.erase("_stock")
			item.post = post.id
			var key := "%s/%s" % [item.kind, item.name.to_lower()]
			item._ambiguous = by_name.has(key)
			if item._ambiguous:
				by_name[key]._ambiguous = true
			by_name[key] = item
			things.append(item)
	if things.is_empty():
		return {}
	var posted := _stamp(post.posted)
	var first := _stamp(post.get("uploaded"))
	var label := "Uploaded"
	if first == "":
		label = "Posted"
		first = _stamp(post.get("first_posted"))
		if first == "":
			first = posted
	var updated := _stamp(post.get("updated"))
	if updated <= first:
		updated = ""
	return {"id": post.id, "title": post.title, "by": post.by, "posted": posted, "items": things,
		"first": first, "latest": updated if updated != "" else first,
		"date": label + " " + first.left(10) if first != "" else "",
		"change": "Updated " + updated.left(10) if updated != "" else ""}


static func _stamp(value: Variant) -> String:
	const FORMAT := "####-##-##T##:##:##Z"
	if not value is String or value.length() != FORMAT.length():
		return ""
	for i in FORMAT.length():
		if FORMAT[i] == "#":
			if value[i] < "0" or value[i] > "9":
				return ""
		elif value[i] != FORMAT[i]:
			return ""
	if int(value.substr(11, 2)) > 23 or int(value.substr(14, 2)) > 59 or int(value.substr(17, 2)) > 59:
		return ""
	var year := int(value.left(4))
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	var days := [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	var month := int(value.substr(5, 2))
	var day := int(value.substr(8, 2))
	return value if month >= 1 and month <= 12 and day >= 1 and day <= days[month - 1] else ""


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
	return post.items.any(func(item: Dictionary) -> bool: return item.kind == kind and _name_matches(item, words))


func _matching_items(post: Dictionary, words: String) -> Array[Dictionary]:
	var all_names := words == "" or _post_matches(post, words)
	var items: Array[Dictionary] = []
	for item: Dictionary in post.items:
		if item.kind == kind and (all_names or _name_matches(item, words)):
			items.append(item)
	return items


## Puts a line of words in place of the cards, or nothing if `note` is "".
func _clear_list(note: String) -> void:
	_token += 1
	_list_download.hide()
	_listed.clear()
	if _loaded:
		_say("")
	_grid.clear()
	_rows.clear()
	_things.clear()
	_watched.clear()
	_shown_posts.clear()
	_post_bar.visible = false
	_info.visible = false
	if note != "":
		_show_note(note)


func _show_note(note: String) -> void:
	_grid.show_empty(note).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Shows the post cards of this kind that match the search, or the open
## post's things.
func _show_list() -> void:
	for i in _tabs.size():
		MenuStyle.mark_tab(_tabs[i], KINDS[i] == kind)
	# Until the index is in, the list says it's loading, or stays empty under the error.
	if not _loaded:
		_clear_list("Loading..." if _loading else "")
		return
	var words := _words()
	var found: Array[Dictionary] = []
	for post in _posts:
		if _count_of(post, kind) > 0 and _matches(post, words):
			found.append(post)
	found.sort_custom(_before)
	var open := opened and found.any(func(post: Dictionary) -> bool: return post.id == selected)
	_clear_list("")
	_shown_posts = found
	opened = open
	_sort_label()
	_sort.visible = true
	if opened:
		_choices.hide()
		_show_post(_post())
		return
	if found.is_empty():
		_show_note("Nothing found." if words != "" else "Nothing here yet.")
		return
	var entries: Array[Dictionary] = []
	for post in found:
		var items := _matching_items(post, words)
		_listed.append({"items": items})
		var count := items.size()
		var notes := ["by %s" % post.by]
		var date: String = post.change if post.change != "" and (_sort_by != "Uploaded" or post.date == "") else post.date
		if date != "":
			notes.append(date)
		notes.append("%d %s%s" % [count, SINGULAR[kind], "" if count == 1 else "s"])
		entries.append({"kind": kind, "name": post.title, "id": post.id, "post": post.id, "notes": notes})
	_rows = _grid.add_section("", entries)
	for i in _rows.size():
		_rows[i].set_meta("post", found[i].id)
		# The full date has 166 pixels on the narrowest card.
		if entries[i].notes.size() == 3:
			var date := _rows[i].content.get_child(3) as Label
			date.add_theme_font_size_override("font_size", 15)
		var id: String = found[i].id
		_rows[i].focus_entered.connect(func() -> void: _last_focus = id)
		_rows[i].tooltip_text = "%s by %s" % [found[i].title, found[i].by]
		_listed[i].label = _rows[i].content.get_child(-1)
		_watch(_rows[i], _listed[i].items[0])
	_list_download.show()
	_update_list()
	_grid.pick(selected)
	_shown()


## The post card's picture or thing card's picture comes from this item's
## file, once it's fetched.
func _watch(card: MenuCard, item: Dictionary) -> void:
	var watched: Dictionary = _watched.get_or_add(item.file, {"item": item, "cards": []})
	watched.cards.append(card)
	if not _cache.has(item.file):
		_read_saved(item)
	var found: Dictionary = _cache.get(item.file, {})
	if found.has("data"):
		GalleryDownloads.inspect(_base, item, found)
		_grid.give(card, found.data)


func _shown() -> void:
	_grid.show_pictures.call_deferred()
	_settling = 5
	set_process(true)


## Fetches the files for the cards in view, a few at a time, and then the
## first few things of the posts in view and a row below, so opening one of
## them is quick. Keeps going until every card in view has its file.
func _process(_delta: float) -> void:
	# A card in view that's still waiting for its file, and not on a fetch,
	# which would start processing again once it's in (see _got()).
	var waiting := false
	for file: String in _watched:
		var item: Dictionary = _watched[file].item
		if _cache.has(file) or _fetching.has(file) or _newer(str(item.game), GalleryCheck.game_version()):
			continue
		if not _watched[file].cards.any(_grid.in_view):
			continue
		# Saved ones are read a few a frame, and the rest fetched.
		if _saved_files().has(_saved_name(item)):
			if _read_saved(item):
				_got(file)
			else:
				waiting = true
		elif _fetching.size() < MOST_FETCHES:
			_ensure(item)
		else:
			waiting = true
	_settling -= 1
	if _settling > 0:
		return
	var ahead := false if opened else _fetch_ahead()
	if not waiting and not ahead:
		set_process(false)


## Fetches or reads the first things of the posts near the view. Gives back
## whether there's more to do.
func _fetch_ahead() -> bool:
	var near := _rows.filter(func(card: MenuCard) -> bool: return _grid.near_view(card))
	var most := clampi(_rows.filter(_grid.in_view).size(), FEWEST_AHEAD, MOST_AHEAD)
	for card: MenuCard in near:
		var row := _listed[_rows.find(card)]
		var count := 0
		for item: Dictionary in row.items:
			count += 1
			if count > most:
				break
			if _cache.has(item.file) or _fetching.has(item.file) or _tried.has(item.file) or _newer(str(item.game), GalleryCheck.game_version()):
				continue
			if _saved_files().has(_saved_name(item)):
				# Read once this frame has time.
				if not _read_saved(item):
					return true
			elif _fetching.size() >= MOST_FETCHES:
				return true
			else:
				_ensure(item)
			_tried[item.file] = true
	return false


## Keeps a fetched thing, letting the oldest go past MOST_CACHED unless a
## card shown now needs it.
static func _keep(file: String, found: Dictionary, watched := {}) -> void:
	_cache.erase(file)
	_cache[file] = found
	if _cache.size() <= MOST_CACHED:
		return
	for old: String in _cache.keys():
		if _cache.size() <= MOST_CACHED:
			break
		if old != file and not watched.has(old):
			_cache.erase(old)


static func _saved_files() -> SavedFiles:
	if _saved == null:
		_saved = SavedFiles.at(SAVED, LOOK, KEEP_SAVED, ".json")
	return _saved


## What a thing's file is saved under: the gallery, the file and its size.
func _saved_name(item: Dictionary) -> String:
	return ("%s %s %s" % [_base, item.file, str(item.get("size", ""))]).md5_text()


## Reads a thing's saved file into the cache, if there's one and this frame
## has time. Gives back whether it did.
func _read_saved(item: Dictionary, budget := true) -> bool:
	var frame := Engine.get_process_frames()
	if _read_on != frame:
		_read_on = frame
		_read_for = 0
	if (budget and _read_for > READ_BUDGET) or not _saved_files().has(_saved_name(item)):
		return false
	var from := Time.get_ticks_usec()
	var found = JSON.parse_string(_saved_files().load_text(_saved_name(item)))
	_read_for += Time.get_ticks_usec() - from
	if not found is Dictionary or found.get("kind") != item.kind or not found.get("data") is Dictionary:
		# It's fetched again instead.
		_saved_files().forget(_saved_name(item))
		return false
	_keep(item.file, found, _watched)
	_ahead(item, found)
	return true


## A thing's file, read lightly, as the gallery's files have been checked.
## Adding one checks it in full.
static func _read_file(item: Dictionary, text: String) -> Dictionary:
	var found := Sharing.read(text, true)
	if not found.has("why") and found.kind != item.kind:
		found = {"why": "That isn't the right kind."}
	return found


## Makes the picture of a thing that has no card in view in the background.
func _ahead(item: Dictionary, found: Dictionary) -> void:
	if not found.has("data"):
		return
	var check_list := _list_download.visible and not _busy and GalleryDownloads.status(_base, item) != "have"
	GalleryDownloads.inspect(_base, item, found)
	if check_list and GalleryDownloads.status(_base, item) == "have":
		_update_list()
	if _watched.has(item.file) and _watched[item.file].cards.any(_grid.in_view):
		return
	CreationPictures.later_data(found.kind, found.data)


## Makes the pictures and Download states for a file that's just come in.
func _got(file: String) -> void:
	var found: Dictionary = _cache.get(file, {})
	if found.has("data") and _watched.has(file):
		for card: MenuCard in _watched[file].cards:
			if is_instance_valid(card):
				_grid.give(card, found.data)
	var thing := _thing(file)
	if not thing.is_empty():
		_refresh(thing)
		_download_all.disabled = _busy or not _things.any(func(t: Dictionary) -> bool: return not t.download.disabled)
	if selected_file == file:
		_set_preview(thing.get("item", {}))
	if not _fetching.is_empty() or _watched.keys().any(func(f: String) -> bool: return not _cache.has(f)):
		set_process(true)


func _post() -> Dictionary:
	for post in _posts:
		if post.id == selected:
			return post
	return {}


func _tapped(entry: Dictionary) -> void:
	if entry.has("post"):
		_pick(entry.post)
	else:
		_select(entry.id)


## Opens a post to show its things.
func _pick(id: String) -> void:
	selected = id
	selected_file = ""
	opened = true
	_say("")
	_show_list()
	if PadFocus.using_pad and not _things.is_empty():
		_focus.call_deferred(_things[0].card)


## Goes back from a post's things to the post cards.
func _close_post() -> void:
	opened = false
	selected_file = ""
	_say("")
	_show_list()
	if PadFocus.using_pad:
		_focus.call_deferred(_grid.card_for(selected))


func _focus(control: Control) -> void:
	if not is_instance_valid(control):
		return
	# The grid needs a layout pass before it can scroll to a new card.
	await get_tree().process_frame
	if is_instance_valid(control) and _grid.is_ancestor_of(control):
		control.grab_focus()
		_grid.ensure_control_visible(control)


## Shows the post's things of this kind as cards.
func _show_post(post: Dictionary) -> void:
	_post_bar.visible = true
	_info.visible = true
	_set_preview({})
	_post_title.text = str(post.title)
	var details := ["By %s" % post.by]
	for date in [post.date, post.change]:
		if date != "":
			details.append(date)
	_post_by.text = " · ".join(details)
	var items := _matching_items(post, _words())
	_sort.visible = items.size() > 1
	if _pack_sort == "Name":
		items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var order := str(a.name).nocasecmp_to(b.name)
			return order < 0 if order != 0 else a.file < b.file)
	if _pack_reverse:
		items.reverse()
	var entries: Array[Dictionary] = []
	for item in items:
		entries.append({"kind": kind, "name": item.name, "id": item.file})
	var cards := _grid.add_section("", entries)
	for i in cards.size():
		var item := items[i]
		cards[i].focus_entered.connect(func() -> void: _last_item = item.file)
		var download := MenuStyle.button("Download", _start_one.bind(item.file))
		download.custom_minimum_size.y = 40.0
		download.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		download.add_theme_font_size_override("font_size", 16)
		download.add_theme_stylebox_override("focus", UiKit.focus_ring(0.0, 3.0))
		for state in ["normal", "hover", "pressed", "disabled"]:
			download.add_theme_stylebox_override(state, UiKit.pad(UiKit.pill(state, 0.0, 40.0), 8, 4, 0.0, 40.0))
		cards[i].content.add_child(download)
		# Down from a card goes to its Download, which is inside it.
		cards[i].focus_neighbor_bottom = cards[i].get_path_to(download)
		download.focus_neighbor_top = download.get_path_to(cards[i])
		_things.append({"item": item, "card": cards[i], "download": download})
		_watch(cards[i], item)
	_update_all()
	_grid.pick(selected_file)
	_shown()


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
	else:
		match GalleryDownloads.status(_base, item):
			"have":
				button.text = "You have this"
				button.disabled = true
			"update":
				button.text = "Update"


func _update_list() -> void:
	var pending := false
	for row in _listed:
		var have := 0
		var updates := 0
		for item in row.items:
			var state := GalleryDownloads.status(_base, item)
			if state == "have":
				have += 1
			elif not _newer(item.game, GalleryCheck.game_version()):
				pending = true
				if state == "update":
					updates += 1
		var count: int = row.items.size()
		var label: Label = row.label
		if updates > 0:
			label.text = "Update available" if updates == 1 else "%d updates" % updates
			label.add_theme_color_override("font_color", UiKit.ACCENT)
		elif have > 0:
			label.text = "Downloaded" if count == 1 else "%d of %d saved" % [have, count]
			label.add_theme_color_override("font_color", UiKit.GREEN if count == have else UiKit.WHITE)
		else:
			continue
		label.add_theme_font_size_override("font_size", 15)
	_list_download.disabled = _busy or not pending


func _update_all() -> void:
	_test_drive.disabled = _busy
	if not opened:
		_update_list()
		return
	for thing in _things:
		_refresh(thing)
	_download_all.disabled = _busy or not _things.any(func(thing: Dictionary) -> bool: return not thing.download.disabled)


## The thing's file, read and checked: {kind, data} or {why}. A failed fetch is
## remembered with "again", and fetched again when asked for with `again`.
func _ensure(item: Dictionary, again := false) -> Dictionary:
	while _fetching.has(item.file):
		await fetched
	if _cache.has(item.file) and not (again and _cache[item.file].has("again")):
		return _cache[item.file]
	if not _cache.has(item.file) and _read_saved(item, false):
		_got(item.file)
		return _cache[item.file]
	_fetching[item.file] = true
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
		var text := body.get_string_from_utf8()
		found = _read_file(item, text)
		# Saved as read, so it needn't be read again. It's put through JSON
		# now so it's the same as when it's loaded, and so are the pictures'
		# keys.
		if not found.has("why"):
			var saved := JSON.stringify(found)
			found = JSON.parse_string(saved)
			_saved_files().save_text(_saved_name(item), saved)
	_keep(item.file, found, _watched)
	_ahead(item, found)
	_fetching.erase(item.file)
	fetched.emit(item.file)
	_got(item.file)
	return found


## Picks a thing's card to show what it says about itself.
func _select(file: String) -> void:
	selected_file = file
	_say("")
	_grid.pick(file)
	var thing := _thing(file)
	_set_preview(thing.get("item", {}))
	if thing.is_empty() or _newer(str(thing.item.game), GalleryCheck.game_version()):
		return
	if _cache.has(file) and not _cache[file].has("again"):
		return
	await _ensure(thing.item, true)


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


func _drive() -> void:
	if _busy or _drive_path == "":
		return
	var back := Game.show_gallery.bind(Sharing.COURSE, selected, selected_file, _search.text)
	Game.start_course(Game.MODE_PRACTICE, _drive_path, false, back)


func _set_preview(item: Dictionary) -> void:
	_test_drive.hide()
	_drive_path = ""
	if item.is_empty():
		_preview_name.text = ""
		_preview_text.text = ""
		return
	_preview_name.text = str(item.name)
	var lines: Array[String] = []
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
				var path := Sharing.yours_already(Sharing.COURSE, data)
				if path != "":
					var saved := CreationLibrary.read(Sharing.COURSE, path)
					if saved.has("data") and CourseDesign.from_dict(saved.data).problems().is_empty():
						_drive_path = path
						_test_drive.show()
			Sharing.CUP:
				lines.append("%d courses" % (data.get("races", []) as Array).size())
			Sharing.KART:
				lines.append("%d parts" % (data.get("parts", []) as Array).size())
	else:
		lines.append("Loading...")
	if str(item.get("about", "")) != "":
		lines.append(str(item.about))
	_preview_text.text = "  ".join(lines)


## Downloads one thing; returns {said} when added, {have} when you had it, or {why}.
func _add(item: Dictionary) -> Dictionary:
	if GalleryDownloads.status(_base, item) == "have":
		return {"have": true}
	var token := _token
	var found := await _ensure(item, true)
	if token != _token:
		return {}
	if found.has("why"):
		return {"why": found.why}
	if Sharing.yours_already(found.kind, found.data) != "" or Sharing.is_the_games(found.kind, found.data):
		GalleryDownloads.remember(_base, item, found)
		return {"have": true}
	var result := Sharing.add(found)
	if not result.has("why"):
		GalleryDownloads.remember(_base, item, found)
	return result


func _start_one(file: String) -> void:
	var thing := _thing(file)
	if thing.is_empty() or _busy:
		return
	_busy = true
	var token := _token
	selected_file = file
	_grid.pick(file)
	_set_preview(thing.item)
	_update_all()
	var result := await _add(thing.item)
	_busy = false
	_update_all()
	if token != _token:
		return
	_say(str(result.get("why", result.get("said", ""))))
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
	var pending: Array[Dictionary] = []
	if opened:
		for thing in _things:
			pending.append(thing.item)
	else:
		for row in _listed:
			pending.append_array(row.items)
	var done := 0
	for item in pending:
		done += 1
		if _newer(item.game, GalleryCheck.game_version()):
			continue
		if GalleryDownloads.status(_base, item) == "have":
			had += 1
			continue
		_say("Downloading %d of %d" % [done, pending.size()])
		var result := await _add(item)
		if result.has("why"):
			failed += 1
		elif result.has("have"):
			had += 1
		else:
			added += 1
		if token != _token:
			break
		await get_tree().process_frame
		if token != _token:
			break
	_busy = false
	_update_all()
	if token != _token:
		return
	if added > 0:
		if kind == Sharing.COURSE and not _things.is_empty():
			_select(selected_file if not _thing(selected_file).is_empty() else _things[0].item.file)
		_say("Added %d." % added + (" %d failed." % failed if failed > 0 else ""))
	elif failed > 0:
		_say("Couldn't get them." if had == 0 else "%d failed." % failed)
	elif had > 0:
		_say("You have these already.")
	else:
		_say("")


## Back from a post goes to the post cards, and from them to Your creations.
func go_back() -> void:
	if _choices.visible:
		_toggle_sort()
	elif opened:
		_close_post()
	else:
		Game.show_creations(kind)


## Shows a line under the cards, or hides it when there's nothing to say so
## the cards reach the bottom.
func _say(text: String) -> void:
	_status.text = text
	_status.visible = text != ""
