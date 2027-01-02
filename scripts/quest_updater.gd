## The headset's own update: looks for a newer Quest release, downloads its APK into the app's files, checks it against
## the SHA-256 GitHub keeps for it, and opens Android's installer, where the player confirms. Installing over the app
## (same package and signing key) keeps everything saved. The PC launcher's `Updater` handles the desktop builds.
class_name QuestUpdater
extends Node

## `release` is newer than this copy: {version, notes, url, size, digest}; {} when there's nothing newer.
signal checked(release: Dictionary, error: String)
## The download finished: "" when the installer was opened, else why not.
signal finished(error: String)

const LATEST := "https://api.github.com/repos/TheKingChava/openfire-quest/releases/latest"
const TAG := "quest-v"
const ASSET := "OpenFire-Quest-MR.apk"
const FILE := "user://update/OpenFire-Quest-MR.apk"
const METADATA := "res://quest_version.json"

var release := {}
var _check: HTTPRequest
var _download: HTTPRequest


static func current_version(metadata_path: String = METADATA) -> String:
	if FileAccess.file_exists(metadata_path):
		var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(metadata_path))
		if metadata is Dictionary and metadata.get("version") is String and not metadata["version"].is_empty():
			return metadata["version"]
		push_error("The Quest release version metadata is invalid.")
		return "unknown"
	if not OS.has_feature("template"):
		var presets := ConfigFile.new()
		if presets.load("res://export_presets.cfg") == OK:
			for section in presets.get_sections():
				if presets.get_value(section, "name", "") == "Meta Quest":
					return str(presets.get_value(section + ".options", "version/name", "unknown"))
	push_error("This Quest build has no release version metadata.")
	return "unknown"


## The Quest APK in GitHub's latest-release JSON when it's newer than `current`, else {}.
static func parse_release(json: Variant, current: String) -> Dictionary:
	if not json is Dictionary or json.get("draft", false) or json.get("prerelease", false):
		return {}
	var tag := str(json.get("tag_name", ""))
	var version := tag.trim_prefix(TAG)
	if not tag.begins_with(TAG) or not Updater.newer(version, current):
		return {}
	for a in json.get("assets", []):
		if a is Dictionary and str(a.get("name", "")) == ASSET:
			return {"version": version, "notes": Updater.notes_lines(str(json.get("body", ""))),
				"url": str(a.get("browser_download_url", "")), "size": int(a.get("size", 0)),
				"digest": str(a.get("digest", "") if a.get("digest") != null else "")}
	return {}


## "" when the file at `path` is the release's APK, else why not.
static func verify(path: String, wanted: Dictionary) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or (int(wanted["size"]) > 0 and f.get_length() != int(wanted["size"])):
		return "The download was cut short. Try again."
	var digest := str(wanted["digest"])
	if not digest.begins_with("sha256:") or FileAccess.get_sha256(path) != digest.trim_prefix("sha256:").to_lower():
		return "The download didn't match the release, so it wasn't installed."
	return ""


func check() -> void:
	if _check:
		return
	if current_version() == "unknown":
		checked.emit({}, "This build has no Quest version information. Install a verified Quest release.")
		return
	_check = HTTPRequest.new()
	_check.timeout = 15.0
	add_child(_check)
	_check.request_completed.connect(_on_checked)
	if _check.request(LATEST, PackedStringArray(Updater.HEADERS)) != OK:
		_on_checked(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


func _on_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_check.queue_free()
	_check = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		checked.emit({}, "Couldn't reach GitHub. Check the headset's internet connection.")
		return
	release = parse_release(JSON.parse_string(body.get_string_from_utf8()), current_version())
	checked.emit(release, "")


func busy() -> bool:
	return _download != null


## How much of the download has arrived, 0..1.
func share() -> float:
	if _download == null or release.is_empty() or int(release["size"]) <= 0:
		return 0.0
	return clampf(float(_download.get_downloaded_bytes()) / int(release["size"]), 0.0, 1.0)


func download() -> void:
	if _download or release.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(FILE.get_base_dir())
	if verify(FILE, release) == "":
		finished.emit(install())  # already here from before: straight to the installer
		return
	_download = HTTPRequest.new()
	_download.download_file = FILE
	_download.use_threads = true
	add_child(_download)
	_download.request_completed.connect(_on_downloaded)
	if _download.request(str(release["url"]), PackedStringArray(["User-Agent: OpenFire-updater"])) != OK:
		_on_downloaded(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_download.queue_free()
	_download = null
	var why := "The download failed. Check the connection and try again."
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		why = verify(FILE, release)
		if why == "":
			why = install()
	if why != "":
		DirAccess.remove_absolute(FILE)
	finished.emit(why)


## Android's installer, given the APK through the app's FileProvider; the player confirms there.
func install() -> String:
	if OS.shell_open(ProjectSettings.globalize_path(FILE)) != OK:
		return "Android wouldn't open its installer. Install the new version with SideQuest instead."
	return ""
