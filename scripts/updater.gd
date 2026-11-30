class_name Updater
extends Node
## HebiBuild's self-update. Releases are published on GitHub (REPO, the ONLY place it is set) as
##   HebiBuild-vX.Y.Z.zip   (just HebiBuild.exe at the zip root)
##   HebiBuild-vX.Y.Z.zip.sha256
## On launch check(false) asks GitHub in the background and stays silent on ANY problem (offline,
## no release yet, odd data). Nothing is downloaded or installed until the user clicks the
## Help menu entry ("Update to vX.Y.Z"). Install = download both files over HTTPS, compare the
## zip's SHA-256 with the published one (mismatch = refuse and delete), refuse while there is
## unsaved work, then a small PowerShell helper (written by this script, never downloaded) swaps
## HebiBuild.exe after the app exits: it keeps a backup in _backup\vOLD and rolls back on failure.
## Scenes and settings (user:// or the portable data\ folder) and the assets folders are never touched.

## "Check for updates" / "Update to vX.Y.Z" / ... for the menu entry.
signal label_changed(text: String)
## A sentence for the user (only emitted for things they asked for).
signal message(text: String)

## GitHub "owner/repo" that publishes the releases.
const REPO := "JZOUUU/HebiBuild"
const APP := "HebiBuild"
const API := "https://api.github.com/repos/%s/releases/latest"

## Returns "" when it is fine to update now, else the reason (shown to the user).
var busy_check := Callable()
## Called to leave the app (saves first).
var quit_cb := Callable()

var _http: HTTPRequest   # release check
var _dl: HTTPRequest     # checksum + package download
var _latest := {}        # {version, zip_url, sum_url} of the newer release, when there is one
var _checking := false
var _manual := false
var _busy := false       # downloading / installing
var _step := ""
var _want_sum := ""

## Swaps the exe after the app quits; backs up the old one and rolls back on failure.
## Only the exe is touched. -Exe is the running exe, -Zip the verified download.
const HELPER := """param([string]$Zip,[string]$Exe,[int]$AppPid,[string]$Version,[string]$Old)
$ErrorActionPreference = 'Stop'
$sh = New-Object -ComObject WScript.Shell
$name = Split-Path -Leaf $Exe
$dir = Split-Path -Parent $Exe
$stage = Join-Path ([IO.Path]::GetTempPath()) ('hebibuild_update_' + [guid]::NewGuid().ToString('N'))
$backup = Join-Path $dir ('_backup/v' + $Old)
$installing = $false
try {
  try { Wait-Process -Id $AppPid -Timeout 30 -ErrorAction SilentlyContinue } catch {}
  Expand-Archive -LiteralPath $Zip -DestinationPath $stage -Force
  $new = Join-Path $stage 'HebiBuild.exe'
  if (-not (Test-Path -LiteralPath $new)) { throw 'The update package is missing HebiBuild.exe' }
  New-Item -ItemType Directory -Force -Path $backup | Out-Null
  Copy-Item -LiteralPath $Exe -Destination (Join-Path $backup $name) -Force
  $installing = $true
  $done = $false
  for ($i = 0; $i -lt 20 -and -not $done; $i++) {
    try { Copy-Item -LiteralPath $new -Destination $Exe -Force; $done = $true } catch { Start-Sleep -Milliseconds 500 }
  }
  if (-not $done) { throw 'Could not replace HebiBuild.exe (is it still running?)' }
  $r = $sh.Popup("HebiBuild was updated to v$Version. The old version is kept in _backup/v$Old.`n`nStart HebiBuild now?", 0, 'HebiBuild update', 36)
  if ($r -eq 6) { Start-Process -FilePath $Exe -WorkingDirectory $dir }
} catch {
  $msg = $_.Exception.Message
  if ($installing) {
    $b = Join-Path $backup $name
    if (Test-Path -LiteralPath $b) { try { Copy-Item -LiteralPath $b -Destination $Exe -Force } catch {} }
    $msg += "`nYour previous version was restored."
  } else { $msg += "`nNothing was changed." }
  $sh.Popup("HebiBuild update failed.`n$msg", 0, 'HebiBuild update', 16) | Out-Null
} finally {
  Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $Zip -Force -ErrorAction SilentlyContinue
}
"""


# --- pure helpers (unit-checked by tools/updater_test.gd) -----------------------------------

static func current_version() -> String:
	var f := FileAccess.open("res://VERSION", FileAccess.READ)
	return f.get_as_text().strip_edges().trim_prefix("v") if f != null else "0.0.0"


## "1.2.3" or "v1.2.3" -> [1, 2, 3]; [] if it isn't plain semver.
static func parse_semver(v: String) -> Array:
	var m := RegEx.create_from_string("^v?(\\d+)\\.(\\d+)\\.(\\d+)$").search(v.strip_edges())
	if m == null:
		return []
	return [m.get_string(1).to_int(), m.get_string(2).to_int(), m.get_string(3).to_int()]


static func is_newer(latest: String, current: String) -> bool:
	var a := parse_semver(latest)
	var b := parse_semver(current)
	if a.is_empty() or b.is_empty():
		return false
	for i in 3:
		if a[i] != b[i]:
			return a[i] > b[i]
	return false


## First 64-hex-digit word of a .sha256 file ("<hash>  <name>"), lower-case; "" if there is none.
static func parse_checksum(text: String) -> String:
	var m := RegEx.create_from_string("(?i)\\b[0-9a-f]{64}\\b").search(text)
	return m.get_string().to_lower() if m != null else ""


## True when the file's SHA-256 equals `want` (a lower/upper-case hex string).
static func file_matches(path: String, want: String) -> bool:
	if want.length() != 64 or not FileAccess.file_exists(path):
		return false
	return FileAccess.get_sha256(path).to_lower() == want.to_lower()


## Picks the zip + checksum urls out of a GitHub "latest release" JSON. {} when the release is
## not usable (bad tag, files missing, not https). Keys: version, zip_url, sum_url.
static func pick_release(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var tag := str(data.get("tag_name", ""))
	if parse_semver(tag).is_empty():
		return {}
	var ver := tag.trim_prefix("v")
	var zip_name := "%s-v%s.zip" % [APP, ver]
	var zip_url := ""
	var sum_url := ""
	for a: Variant in data.get("assets", []):
		if not a is Dictionary:
			continue
		var url := str(a.get("browser_download_url", ""))
		if not url.begins_with("https://"):
			continue
		if a.get("name", "") == zip_name:
			zip_url = url
		elif a.get("name", "") == zip_name + ".sha256":
			sum_url = url
	if zip_url == "" or sum_url == "":
		return {"version": ver, "incomplete": true}
	return {"version": ver, "zip_url": zip_url, "sum_url": sum_url}


# --- check ---------------------------------------------------------------------------------

## Menu entry clicked: install when an update is waiting, otherwise look for one.
func on_menu_pressed() -> void:
	if _busy:
		return
	if not _latest.is_empty():
		_begin_install()
	else:
		check(true)


## Asks GitHub for the latest release. Asynchronous; at launch (manual == false) every failure is silent.
func check(manual: bool) -> void:
	if _checking or _busy:
		return
	_checking = true
	_manual = manual
	if manual:
		label_changed.emit("Checking...")
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 10.0
		add_child(_http)
		_http.request_completed.connect(_on_check_done)
	var err := _http.request(API % REPO,
		PackedStringArray(["User-Agent: HebiBuild-Updater", "Accept: application/vnd.github+json"]))
	if err != OK:
		_check_done("Couldn't check for updates.")


func _on_check_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_check_done("No release published yet." if code == 404 else "Couldn't check for updates (offline?).")
		return
	var rel := pick_release(JSON.parse_string(body.get_string_from_utf8()))
	if rel.is_empty():
		_check_done("Couldn't read the update info.")
		return
	if not is_newer(rel["version"], current_version()):
		_check_done("You're up to date (v%s)." % current_version())
		return
	if rel.get("incomplete", false):
		_check_done("Release v%s has no verified package yet." % rel["version"])
		return
	_latest = rel
	_checking = false
	label_changed.emit("Update to v" + rel["version"])
	if _manual:
		message.emit("Version %s is available (you have %s). Choose Help > Update to install it." % [rel["version"], current_version()])


func _check_done(msg: String) -> void:
	_checking = false
	label_changed.emit("Check for updates")
	if _manual:
		message.emit(msg)


# --- install -------------------------------------------------------------------------------

func _update_dir() -> String:
	return OS.get_user_data_dir().path_join("update")


## The user clicked "Update to vX": checks, downloads and verifies, then hands over to the helper script.
func _begin_install() -> void:
	if OS.get_name() != "Windows" or not OS.has_feature("template"):
		message.emit("Updating works from the installed HebiBuild.exe, not from the editor.")
		return
	if busy_check.is_valid():
		var why: String = busy_check.call()
		if why != "":
			message.emit(why)
			return
	_busy = true
	label_changed.emit("Updating...")
	DirAccess.make_dir_recursive_absolute(_update_dir())
	if _dl == null:
		_dl = HTTPRequest.new()
		_dl.use_threads = true
		_dl.body_size_limit = 1_500_000_000
		_dl.timeout = 0.0
		_dl.request_completed.connect(_on_download_done)
		add_child(_dl)
	_step = "sum"
	message.emit("Downloading update...")
	_fetch(_latest["sum_url"], "")


func _fetch(url: String, file: String) -> void:
	_dl.download_file = file
	if _dl.request(url) != OK:
		_install_failed("Couldn't start the download.")


func _on_download_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_install_failed("Download failed. Nothing was changed.")
		return
	var zip := _update_dir().path_join("update.zip")
	if _step == "sum":
		_want_sum = parse_checksum(body.get_string_from_utf8())
		if _want_sum == "":
			_install_failed("Checksum file unreadable. Nothing was changed.")
			return
		_step = "zip"
		_fetch(_latest["zip_url"], zip)
		return
	if not file_matches(zip, _want_sum):
		DirAccess.remove_absolute(zip)
		_install_failed("The download failed its SHA-256 check, so it was NOT installed.")
		return
	_apply(zip)


func _apply(zip: String) -> void:
	# Re-check right before leaving: the user may have kept working while the download ran.
	if busy_check.is_valid():
		var why: String = busy_check.call()
		if why != "":
			DirAccess.remove_absolute(zip)
			_install_failed(why)
			return
	var script := _update_dir().path_join("apply_update.ps1")
	var f := FileAccess.open(script, FileAccess.WRITE)
	if f == null:
		_install_failed("Couldn't prepare the installer. Nothing was changed.")
		return
	f.store_string(HELPER)
	f.close()
	var pid := OS.create_process("powershell.exe", PackedStringArray([
		"-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", script,
		"-Zip", zip, "-Exe", OS.get_executable_path().replace("/", "\\"), "-AppPid", str(OS.get_process_id()),
		"-Version", _latest["version"], "-Old", current_version()]))
	if pid <= 0:
		_install_failed("Couldn't start the installer. Nothing was changed.")
		return
	message.emit("Installing - HebiBuild closes now and asks before it starts again.")
	await get_tree().create_timer(0.6).timeout
	if quit_cb.is_valid():
		quit_cb.call()
	else:
		get_tree().quit()


func _install_failed(msg: String) -> void:
	_busy = false
	_step = ""
	label_changed.emit("Update to v" + str(_latest.get("version", "")))
	message.emit(msg)
