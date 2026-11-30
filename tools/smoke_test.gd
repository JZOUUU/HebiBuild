extends SceneTree
## Basic headless smoke check for HebiBuild. NOT a real test suite: it only confirms the project
## loads, the main scene runs a few frames, and nothing throws a script error.
## Run through tools\check.ps1 (it works on a scratch copy and a temp APPDATA), or:
##   godot --headless --path <project copy> --script res://tools/smoke_test.gd

var _frames := 0


func _initialize() -> void:
	print("SMOKE loading res://main.tscn ...")
	var main := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	print("SMOKE scene instantiated and added to the tree")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames >= 30:
		print("SMOKE ran %d frames with no uncaught script error - OK" % _frames)
		quit(0)
		return true
	return false