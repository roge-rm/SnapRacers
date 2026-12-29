extends Node

# Godot compiles -s scripts before Game is available. Load the test once
# the autoloads are ready and the root can accept children.
func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var script := load(OS.get_environment("TREE_TEST")) as Script
	if script == null or not script.can_instantiate():
		tree.quit(1)
		return
	# Setting the script runs _init. Most tests use _initialize instead.
	tree.set_script(script)
	if tree.has_method("_initialize"):
		tree.call("_initialize")
