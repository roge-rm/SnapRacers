class_name GalleryCheck
extends RefCounted

## The gallery bot's checker. Started with
##   godot --headless --main-pack snapracers.pck -- --check-gallery IN OUT
## it reads the file IN with Sharing.read. A good one is written to OUT as
## the clean file and one line of JSON is printed, exit code 0:
##   {"ok":true,"kind":..,"name":..,"about":..,"courses":N (cups only),"game":"1.3.1"}
## A bad one prints {"ok":false,"why":..,"game":..} and exits with 1, and
## nothing is written. It never opens a screen or touches saved data.


## The two paths after --check-gallery, or an empty array when not asked.
static func wanted() -> Array:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--check-gallery")
	if at < 0:
		return []
	if at + 2 >= args.size():
		return ["", ""]
	return [args[at + 1], args[at + 2]]


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## Checks the file at `path_in` and writes the clean one to `path_out`.
## Returns the result that gets printed.
static func check(path_in: String, path_out: String) -> Dictionary:
	var result := {"ok": false, "game": game_version()}
	if path_in == "" or path_out == "" or not FileAccess.file_exists(path_in):
		result.why = "Can't read the file."
		return result
	var file := FileAccess.open(path_in, FileAccess.READ)
	if file == null:
		result.why = "Can't read the file."
		return result
	# One byte over the limit is enough to turn it away.
	var bytes := file.get_buffer(Sharing.MOST_BYTES + 1)
	if bytes.size() > Sharing.MOST_BYTES:
		result.why = "That file or code is too large."
		return result
	var found := Sharing.read(bytes.get_string_from_utf8())
	if found.has("why") or not found.has("kind"):
		result.why = str(found.get("why", "That isn't a SnapRacers design."))
		return result
	var out := FileAccess.open(path_out, FileAccess.WRITE)
	if out == null:
		result.why = "Can't write the clean file."
		return result
	out.store_string(Sharing.file_for(found.data))
	out.close()
	var data: Dictionary = found.data
	result = {"ok": true, "kind": found.kind, "name": str(data.get("name", "")), "about": str(data.get("about", ""))}
	if found.kind == Sharing.CUP:
		result.courses = (data.get("races", []) as Array).size()
	result.signature = Sharing._signature_of(found.kind, data)
	result.game = game_version()
	return result


## Runs the check from the command line and quits.
static func run(host: Node, paths: Array) -> void:
	var result := check(paths[0], paths[1])
	print(JSON.stringify(result))
	host.get_tree().quit(0 if result.ok else 1)
