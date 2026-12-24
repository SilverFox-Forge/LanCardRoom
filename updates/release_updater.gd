extends Node

signal changed(text: String, enabled: bool)

const BASE := "https://github.com/SilverFox-Forge/LanCardRoom/releases/download/"
const LATEST := "https://api.github.com/repos/SilverFox-Forge/LanCardRoom/releases/latest"
const FOLDER := "user://updates"
const WindowsUpdate = preload("res://updates/windows_update.gd")
const MAX_BYTES := 200 * 1024 * 1024
enum State { IDLE, CHECKING, AVAILABLE, DOWNLOADING, READY }

static var checked_this_run := false
var _state := State.IDLE
var _request := HTTPRequest.new()
var _asset: Dictionary = {}
var _file := ""
var _silent := false
var _percent := -1


func _ready() -> void:
	add_child(_request)
	_request.request_completed.connect(_completed)
	set_process(false)
	if not checked_this_run:
		checked_this_run = true
		check.call_deferred(true)


func press() -> void:
	match _state:
		State.IDLE:
			check()
		State.AVAILABLE:
			_download()
		State.READY:
			_open_download()


func check(silent := false) -> void:
	if _state != State.IDLE:
		return
	_silent = silent
	_state = State.CHECKING
	_request.download_file = ""
	_request.body_size_limit = 1024 * 1024
	_request.timeout = 12
	if not silent:
		changed.emit("Checking for updates…", false)
	if _request.request(LATEST, ["Accept: application/vnd.github+json", "User-Agent: LAN-Card-Room"]) != OK:
		_idle("Could not check for updates")


func _completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _state == State.CHECKING:
		if result == HTTPRequest.RESULT_SUCCESS and code == 404:
			_idle("No stable release")
			return
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			_idle("Could not check for updates")
			return
		var suffix := "Android.apk" if OS.get_name() == "Android" else "Windows-x64.zip"
		var installed := String(ProjectSettings.get_setting("application/config/version"))
		_asset = read_release(JSON.parse_string(body.get_string_from_utf8()), installed, suffix)
		if _asset.is_empty():
			_idle("No compatible update available")
		else:
			_state = State.AVAILABLE
			changed.emit("Update to v" + _asset.version, true)
	elif _state == State.DOWNLOADING:
		set_process(false)
		if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not _verified(_file):
			DirAccess.remove_absolute(_file)
			_retry("Download failed verification · Retry")
			return
		var final := _file.trim_suffix(".part")
		if DirAccess.rename_absolute(_file, final) != OK:
			_retry("Could not save update · Retry")
			return
		_file = final
		_state = State.READY
		_open_download()


static func read_release(payload: Variant, installed: String, suffix: String) -> Dictionary:
	if not payload is Dictionary or payload.get("draft", true) or payload.get("prerelease", true):
		return {}
	var tag := String(payload.get("tag_name", ""))
	var version := tag.to_lower().trim_prefix("v")
	var candidate := _parse_version(version)
	var current := _parse_version(installed)
	if candidate.is_empty() or current.is_empty() or not _is_newer(candidate, current):
		return {}
	var target := "LanCardRoom-%s-%s" % [version, suffix]
	var assets: Variant = payload.get("assets", [])
	if not assets is Array:
		return {}
	for item in assets:
		if not item is Dictionary or item.get("name") != target or item.get("state") != "uploaded":
			continue
		var expected_url := BASE + tag + "/" + target
		var digest := String(item.get("digest", ""))
		var bytes := int(item.get("size", 0))
		if item.get("browser_download_url") != expected_url or not digest.begins_with("sha256:") or bytes <= 0 or bytes > MAX_BYTES:
			continue
		var hash := digest.trim_prefix("sha256:").to_lower()
		if hash.length() == 64 and hash.is_valid_hex_number():
			return {"version": version, "name": target, "url": expected_url, "sha256": hash, "size": bytes}
	return {}


static func _parse_version(version: String) -> PackedInt32Array:
	var parts := version.split(".")
	if parts.size() != 3:
		return []
	var numbers := PackedInt32Array()
	for part in parts:
		if part.is_empty() or part.length() > 6:
			return []
		for digit in part:
			if digit < "0" or digit > "9":
				return []
		numbers.append(int(part))
	return numbers


static func _is_newer(candidate: PackedInt32Array, current: PackedInt32Array) -> bool:
	for index in range(3):
		if candidate[index] != current[index]:
			return candidate[index] > current[index]
	return false


func _download() -> void:
	if DirAccess.make_dir_recursive_absolute(FOLDER) != OK:
		_retry("Could not prepare download · Retry")
		return
	_file = FOLDER.path_join(_asset.name)
	if _verified(_file):
		_state = State.READY
		_open_download()
		return
	_file += ".part"
	_state = State.DOWNLOADING
	_percent = -1
	_request.download_file = _file
	_request.body_size_limit = _asset.size
	_request.timeout = 300
	if _request.request(_asset.url) != OK:
		_retry("Could not start download · Retry")
		return
	changed.emit("Downloading update…", false)
	set_process(true)


func _process(_delta: float) -> void:
	var percent := clampi(int(_request.get_downloaded_bytes() * 100.0 / _asset.size), 0, 100)
	if percent != _percent:
		_percent = percent
		changed.emit("Downloading update · %d%%" % percent, false)


func _verified(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != _asset.size:
		return false
	file.close()
	return FileAccess.get_sha256(path) == _asset.sha256


func _open_download() -> void:
	if not _verified(_file):
		_retry("Update failed verification · Retry")
		return
	if OS.get_name() == "Android":
		_open_android_installer()
	elif not OS.has_feature("editor") and WindowsUpdate.start(_file, _asset.sha256):
		get_tree().quit()
	elif OS.shell_open(ProjectSettings.globalize_path(_file)) == OK:
		changed.emit("Open ZIP · Extract over the old game", true)
	else:
		changed.emit("Could not open Windows ZIP · Retry", true)


func _open_android_installer() -> void:
	var runtime = Engine.get_singleton("AndroidRuntime")
	var java = Engine.get_singleton("JavaClassWrapper")
	if runtime == null or java == null:
		changed.emit("Android installer unavailable · Retry", true)
		return
	var activity = runtime.getActivity()
	var Intent = java.wrap("android.content.Intent")
	var Uri = java.wrap("android.net.Uri")
	var AndroidVersion = java.wrap("android.os.Build$VERSION")
	if AndroidVersion.SDK_INT >= 26 and not activity.getPackageManager().canRequestPackageInstalls():
		var settings = Intent.Intent("android.settings.MANAGE_UNKNOWN_APP_SOURCES")
		settings.setData(Uri.parse("package:" + String(activity.getPackageName())))
		activity.startActivity(settings)
		changed.emit("Allow installs, then tap Install update", true)
		return
	var File = java.wrap("java.io.File")
	var Provider = java.wrap("androidx.core.content.FileProvider")
	var file = File.File(ProjectSettings.globalize_path(_file))
	var uri = Provider.getUriForFile(activity, String(activity.getPackageName()) + ".fileprovider", file)
	if uri == null:
		changed.emit("Could not open the APK · Retry", true)
		return
	var intent = Intent.Intent(Intent.ACTION_VIEW)
	intent.setDataAndType(uri, "application/vnd.android.package-archive")
	intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
	activity.startActivity(intent)
	changed.emit("Install update", true)


func _idle(message: String) -> void:
	_state = State.IDLE
	changed.emit("Check for updates" if _silent else "%s · Check again" % message, true)


func _retry(message: String) -> void:
	_state = State.AVAILABLE
	changed.emit(message, true)
