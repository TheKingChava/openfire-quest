## First-run ZIP import activates only complete maps, reuses good data, and preserves previous files on failure/cancel.
extends "res://tests/test_base.gd"

const Fixture := preload("res://tests/disc_fixture.gd")
var _dir := OS.get_user_data_dir().path_join("quest-setup-test")


func _initialize() -> void:
	OriginalImport._remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir)
	GamePaths.data_override = _dir
	GamePaths.dev_media = false
	GamePaths.refresh()
	var files := Fixture.files()
	for name: String in files:
		if name.ends_with(".RFM"):
			files[name] = RfmMap.blank().to_bytes()
	var zip := _dir.path_join("PC game.zip")
	_zip(zip, files)
	var setup := QuestSetup.new()
	var final := GamePaths.original_dir()
	_check(not QuestSetup.has_data(), "first launch needs a ZIP")
	var error := setup._work(zip, final)
	_check(error == "", "the same staging/import/activation path used on Android succeeds: " + error)
	_check(QuestSetup.ready(final) and QuestSetup.has_data(), "completed import is ready on the next launch")
	_check(FileAccess.file_exists(zip), "the selected ZIP is unchanged and still present")
	var before := FileAccess.get_sha256(final.path_join(OriginalImport.MANIFEST))
	_check(setup._work(_dir.path_join("missing.zip"), final) == "", "a good existing copy skips the picker/import")
	_check(FileAccess.get_sha256(final.path_join(OriginalImport.MANIFEST)) == before, "relaunch never replaces existing data")
	var invalid := _dir.path_join("invalid-original")
	DirAccess.make_dir_recursive_absolute(invalid)
	FileAccess.open(invalid.path_join("keep.txt"), FileAccess.WRITE).store_string("keep")
	_check(setup._work(_dir.path_join("missing.zip"), invalid) != "", "unreadable ZIP reports an error")
	_check(FileAccess.get_file_as_string(invalid.path_join("keep.txt")) == "keep", "failed import preserves previous files")
	setup._cancelled = true
	_check(setup._work(zip, invalid).contains("cancelled"), "cancelled import reports cancellation")
	_check(FileAccess.file_exists(invalid.path_join("keep.txt")) and not QuestSetup.ready(invalid), "cancel never activates partial data")
	setup._cancelled = false
	var bad_zip := _dir.path_join("bad maps.zip")
	files["WORLDS/1PLAYER/LEVEL1/RFMAP001.RFM"] = "not a map".to_utf8_buffer()
	_zip(bad_zip, files)
	_check(setup._work(bad_zip, invalid).contains("complete"), "malformed maps cannot acquire a ready marker")
	_check(FileAccess.get_file_as_string(invalid.path_join("keep.txt")) == "keep", "validation failure preserves previous data")
	_check(not DirAccess.dir_exists_absolute(invalid + ".setup") and not FileAccess.file_exists(invalid + ".setup.zip"), "failed staging and private ZIP copies are cleaned up")
	var real := OS.get_environment("RF_DISC")
	if real != "":
		var target := _dir.path_join("real-original")
		_check(setup._work(real, target) == "" and QuestSetup.ready(target), "the supplied PC ZIP imports through first-run setup")
		print("real Quest setup maps: ", OriginalImport.manifest(target).get("maps"))
	setup.free()
	GamePaths.data_override = ""
	GamePaths.dev_media = true
	GamePaths.refresh()
	OriginalImport._remove_tree(_dir)
	_finish()


func _zip(path: String, files: Dictionary) -> void:
	var zip := ZIPPacker.new()
	_check(zip.open(path) == OK, "fixture ZIP opens")
	for name: String in files:
		zip.start_file("Return Fire CD/" + name)
		zip.write_file(files[name])
		zip.close_file()
	zip.close()
