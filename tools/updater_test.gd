extends SceneTree
## Unit check for the updater's pure functions (fake data, no network).
##   godot --headless --path <project copy> --script res://tools/updater_test.gd
## Prints "UPDATER_TEST ok" and exits 0, or prints FAIL lines and exits 1.

var fails := 0


func _expect(name: String, cond: bool) -> void:
	if cond:
		print("  ok   ", name)
	else:
		fails += 1
		print("  FAIL ", name)


func _initialize() -> void:
	_expect("parse 1.2.3", Updater.parse_semver("1.2.3") == [1, 2, 3])
	_expect("parse v10.0.4", Updater.parse_semver("v10.0.4") == [10, 0, 4])
	_expect("parse junk", Updater.parse_semver("1.2").is_empty() and Updater.parse_semver("1.2.3-beta").is_empty())
	_expect("newer patch", Updater.is_newer("1.0.1", "1.0.0"))
	_expect("newer minor over patch", Updater.is_newer("1.1.0", "1.0.9"))
	_expect("numeric not text (1.10.0 > 1.9.0)", Updater.is_newer("1.10.0", "1.9.0"))
	_expect("equal is not newer", not Updater.is_newer("1.0.0", "v1.0.0"))
	_expect("older is not newer", not Updater.is_newer("0.9.9", "1.0.0"))
	_expect("garbage is not newer", not Updater.is_newer("nightly", "1.0.0"))
	_expect("VERSION file readable", not Updater.parse_semver(Updater.current_version()).is_empty())

	var h := "ab".repeat(32)
	_expect("checksum parse", Updater.parse_checksum(h.to_upper() + "  HebiBuild-v1.0.1.zip\n") == h)
	_expect("checksum parse none", Updater.parse_checksum("not a hash") == "")
	var tmp := OS.get_temp_dir().path_join("hebibuild_updater_test.bin")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string("hello")
	f.close()
	var good := FileAccess.get_sha256(tmp)
	_expect("sha matches", Updater.file_matches(tmp, good) and Updater.file_matches(tmp, good.to_upper()))
	_expect("sha mismatch refused", not Updater.file_matches(tmp, h))
	_expect("sha missing file refused", not Updater.file_matches(tmp + ".nope", good))
	DirAccess.remove_absolute(tmp)

	var rel := {"tag_name": "v1.2.0", "assets": [
		{"name": "HebiBuild-v1.2.0.zip", "browser_download_url": "https://example.com/a.zip"},
		{"name": "HebiBuild-v1.2.0.zip.sha256", "browser_download_url": "https://example.com/a.sha256"}]}
	var p := Updater.pick_release(rel)
	_expect("release picked", p.get("version") == "1.2.0" and p.get("zip_url") == "https://example.com/a.zip" and p.get("sum_url") == "https://example.com/a.sha256")
	var no_sum := {"tag_name": "v1.2.0", "assets": [rel["assets"][0]]}
	_expect("release without checksum is incomplete", Updater.pick_release(no_sum).get("incomplete", false))
	var http_url := {"tag_name": "v1.2.0", "assets": [
		{"name": "HebiBuild-v1.2.0.zip", "browser_download_url": "http://example.com/a.zip"},
		{"name": "HebiBuild-v1.2.0.zip.sha256", "browser_download_url": "https://example.com/a.sha256"}]}
	_expect("non-https url refused", Updater.pick_release(http_url).get("incomplete", false))
	_expect("bad tag / non-dict refused", Updater.pick_release({"tag_name": "nightly"}).is_empty() and Updater.pick_release(null).is_empty())
	_expect("REPO is set", Updater.REPO == "JZOUUU/HebiBuild")

	print("UPDATER_TEST ok" if fails == 0 else "UPDATER_TEST FAILED (%d)" % fails)
	quit(0 if fails == 0 else 1)