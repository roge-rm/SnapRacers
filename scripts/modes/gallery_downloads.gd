extends RefCounted

## Match the gallery against the actual saved designs, including renamed files.
## Older indexes have no design signatures, so remember matches as files arrive.
const HISTORY := "user://gallery_downloads.json"
static var _installed := {}
static var _history := {}
static var _loaded := false


static func refresh(kind: String) -> void:
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(HISTORY):
			var saved = JSON.parse_string(FileAccess.get_file_as_string(HISTORY))
			if saved is Dictionary:
				_history = saved
	var signatures := {}
	for path in Sharing.saved_paths(kind):
		var signature := Sharing._signature(kind, path)
		if signature != "":
			signatures[signature] = true
	Sharing._write_signatures()
	_installed[kind] = signatures


static func _key(base: String, item: Dictionary) -> String:
	var identity: String = item.file if item.get("_ambiguous", false) else item.name.to_lower()
	return JSON.stringify([base, item.post, item.kind, identity]).md5_text()


static func status(base: String, item: Dictionary) -> String:
	var mine: Dictionary = _installed.get(item.kind, {})
	var signature: String = item.get("signature", "") if item.get("signature") is String else ""
	if mine.has(signature) or item.get("_stock", false) == true:
		return "have"
	if item.get("previous") is Array:
		for prior in item.previous:
			if prior is String and mine.has(prior):
				return "update"
	var old = _history.get(_key(base, item))
	if old is Dictionary and old.get("signature") is String and mine.has(old.signature):
		if signature == "" and old.get("file") == item.file:
			return "have"
		return "update"
	return ""


static func inspect(base: String, item: Dictionary, found: Dictionary) -> void:
	if not found.has("data") or found.kind != item.kind:
		return
	if not item.get("signature") is String:
		item.signature = Sharing._signature_of(found.kind, found.data)
	if _installed.get(item.kind, {}).has(item.signature):
		_record(base, item)
	elif Sharing.is_the_games(found.kind, found.data):
		item._stock = true


static func remember(base: String, item: Dictionary, found: Dictionary) -> void:
	item.signature = Sharing._signature_of(found.kind, found.data)
	if Sharing.is_the_games(found.kind, found.data):
		item._stock = true
		return
	_installed.get_or_add(item.kind, {})[item.signature] = true
	_record(base, item)


static func _record(base: String, item: Dictionary) -> void:
	var key := _key(base, item)
	var entry := {"file": item.file, "signature": item.signature}
	if _history.get(key) == entry:
		return
	_history[key] = entry
	var file := FileAccess.open(HISTORY, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_history))
