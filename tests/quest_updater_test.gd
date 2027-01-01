extends SceneTree

var _failed := false


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	_failed = _failed or not ok


func _initialize() -> void:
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
	got["digest"] = "sha256:" + "other".sha256_text()
	_check(QuestUpdater.verify(path, got) != "", "a download that differs from the release is refused")
	got["digest"] = ""
	_check(QuestUpdater.verify(path, got) != "", "a release without a checksum is refused")
	DirAccess.remove_absolute(path)
	quit(1 if _failed else 0)
