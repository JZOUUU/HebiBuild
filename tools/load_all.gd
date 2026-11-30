extends SceneTree
## Loads every script, scene and shader in the project and fails on any that does not load
## (parse errors, missing resources). Run through tools\check.ps1.
##   godot --headless --path <project copy> --script res://tools/load_all.gd

var bad := 0
var count := 0


func _scan(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with("."):
			continue
		_scan(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		var p := dir.path_join(f)
		if not p.get_extension() in ["gd", "tscn", "gdshader", "tres"]:
			continue
		count += 1
		var r := load(p)
		if r == null:
			bad += 1
			print("LOADALL FAIL ", p)
		elif r is GDScript and not (r as GDScript).can_instantiate() and not (r as GDScript).is_abstract() and (r as GDScript).get_instance_base_type() == &"":
			bad += 1
			print("LOADALL FAIL (not usable) ", p)


func _initialize() -> void:
	_scan("res://")
	print("LOADALL checked %d files, %d failed" % [count, bad])
	quit(1 if bad > 0 else 0)