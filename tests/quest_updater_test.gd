extends SceneTree

var _failed := false


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	_failed = _failed or not ok


func _initialize() -> void:
	_test_build_version()
	var digest := "sha256:" + "hello".sha256_text()
	var release := {"tag_name": "quest-v0.3.0", "body": "- thing", "assets": [
		{"name": "OpenFire-Quest-APK.zip", "browser_download_url": "https://x/zip", "size": 1},
		{"name": "OpenFire-Quest-MR.apk", "browser_download_url": "https://x/apk", "size": 5, "digest": digest}]}
	var got := QuestUpdater.parse_release(release, "0.2.1")
	_check(got.get("version") == "0.3.0" and got.get("url") == "https://x/apk", "a newer Quest release offers its APK")
	_check(QuestUpdater.parse_release(release, "0.3.0").is_empty(), "the same version is not offered")
	release["tag_name"] = "v9.0.0"
	_check(QuestUpdater.parse_release(release, "0.2.1").is_empty(), "a desktop release is never offered")
	var path := "user://quest_updater_test.apk"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("hello")
	f.close()
	_check(QuestUpdater.verify(path, got) == "", "a matching download passes")
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("older")
	f.close()
	_check(QuestUpdater.verify(path, got) != "", "a same-size cached old APK cannot reach the installer")
	got["digest"] = "sha256:" + "other".sha256_text()
	_check(QuestUpdater.verify(path, got) != "", "a download that differs from the release is refused")
	got["digest"] = ""
	_check(QuestUpdater.verify(path, got) != "", "a release without a checksum is refused")
	DirAccess.remove_absolute(path)
	quit(1 if _failed else 0)


func _test_build_version() -> void:
	var presets := ConfigFile.new()
	_check(presets.load("res://export_presets.cfg") == OK, "the release preset can be read")
	var version := ""
	for section in presets.get_sections():
		if presets.get_value(section, "name", "") == "Meta Quest":
			version = str(presets.get_value(section + ".options", "version/name"))
	_check(not version.is_empty(), "the Quest preset supplies the release version")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--release-metadata="):
			_check(QuestUpdater.current_version(arg.trim_prefix("--release-metadata=")) == version,
				"the actual exported APK's version is read correctly by the updater")
	var old: Variant = ProjectSettings.get_setting("application/config/quest_version")
	ProjectSettings.set_setting("application/config/quest_version", "0.3.0")
	_check(QuestUpdater.current_version() == version, "source runs ignore the stale project version and use the Quest preset")
	var metadata_path := "user://quest_updater_version_test.json"
	var f := FileAccess.open(metadata_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": "9.8.7", "code": 987}))
	f.close()
	_check(QuestUpdater.current_version(metadata_path) == "9.8.7", "exported version metadata overrides stale project and source versions")
	DirAccess.remove_absolute(metadata_path)
	var release := {"tag_name": QuestUpdater.TAG + version, "assets": [{"name": QuestUpdater.ASSET}]}
	_check(QuestUpdater.parse_release(release, QuestUpdater.current_version()).is_empty(),
		"the installed release is not offered again when legacy project metadata says 0.3.0")
	_check(not QuestUpdater.parse_release(release, "0.3.1").is_empty(), "0.3.1 still receives the correction update")
	var main := load("res://scripts/main.gd").new() as Node
	var controls := QuestTabletop.new()
	main.set("_quest_tabletop", controls)
	_check(main.call("_display_version") == QuestUpdater.current_version(),
		"the Quest version label and updater use the same release version")
	main.get("_ui").free()
	main.get("_lobby").free()
	main.free()
	controls.free()
	ProjectSettings.set_setting("application/config/quest_version", old)
