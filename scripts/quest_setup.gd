## First-run, on-device import of the player's PC ZIP. Only a validated staging copy is activated.
class_name QuestSetup
extends CanvasLayer

signal completed

var _thread: Thread
var _importer: OriginalImport
var _cancelled := false
var _status: Label
var _bar: ProgressBar
var _select: Button
var _cancel: Button
var _mutex := Mutex.new()


static func ready(dir: String) -> bool:
	if not FileAccess.file_exists(dir.path_join(".ready")) or not FileAccess.file_exists(dir.path_join(OriginalImport.MANIFEST)):
		return false
	var manifest := OriginalImport.manifest(dir)
	var maps := int(manifest.get("maps", 0))
	return int(manifest.get("format", 0)) >= OriginalImport.PLAYABLE_FORMAT and maps > 0 \
		and _valid_maps(dir.path_join("maps")) == maps


static func _valid_maps(dir: String) -> int:
	var folder := DirAccess.open(dir)
	if folder == null:
		return -1
	var count := 0
	for file in folder.get_files():
		if not file.to_lower().ends_with(".rfm"):
			continue
		var bytes := FileAccess.get_file_as_bytes(dir.path_join(file))
		var marker := RfmMap.find_csa(bytes, RfmMap.END_MARKER)
		if marker < 0 or bytes.size() < marker + RfmMap.END_MARKER.size() + RfmMap.MAP_BYTES:
			return -1
		count += 1
	for sub in folder.get_directories():
		var found := _valid_maps(dir.path_join(sub))
		if found < 0:
			return -1
		count += found
	return count


static func has_data() -> bool:
	return ready(GamePaths.original_dir()) or ready(OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS, false).path_join("openfire-original"))


func _ready() -> void:
	print("Quest first-run setup; native file picker: ", DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE))
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.07, 0.09, 1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.position = Vector2(-420, -220)
	box.custom_minimum_size = Vector2(840, 440)
	box.add_theme_constant_override("separation", 22)
	bg.add_child(box)
	box.add_child(Kit.heading("Choose your PC game ZIP", 32))
	box.add_child(Kit.text("Copy your Return Fire PC ZIP to the headset's Download folder, then select it below.\nIt is imported locally once. Your ZIP stays unchanged; no game files are included in this APK.", 22))
	_status = Kit.text("A compatible PC copy is required. 3DO game data is not supported.", 20)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_bar = ProgressBar.new()
	box.add_child(_bar)
	_select = Button.new()
	_select.text = "Select ZIP"
	_select.custom_minimum_size.y = 64
	_select.add_theme_font_size_override("font_size", 26)
	_select.pressed.connect(_choose)
	box.add_child(_select)
	_cancel = Button.new()
	_cancel.text = "Cancel import"
	_cancel.custom_minimum_size.y = 56
	_cancel.visible = false
	_cancel.pressed.connect(_stop_import)
	box.add_child(_cancel)
	_select.grab_focus()


func _choose() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		_status.text = "The Android system file picker is unavailable on this runtime. Please use a Quest build with Godot 4.8 native file-dialog support."
		push_error(_status.text)
		return
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.use_native_dialog = true
	dialog.filters = PackedStringArray(["*.zip ; PC game ZIP"])
	dialog.title = "Select Return Fire PC ZIP"
	dialog.file_selected.connect(func(path: String) -> void:
		dialog.queue_free()
		import_zip(path))
	dialog.canceled.connect(func() -> void:
		_status.text = "Selection cancelled. Select your PC ZIP when ready."
		dialog.queue_free())
	add_child(dialog)
	print("Quest setup opening Android file picker")
	dialog.popup_centered_ratio(0.9)


func import_zip(path: String) -> void:
	if _thread != null:
		return
	_cancelled = false
	_importer = null
	_select.disabled = true
	_cancel.visible = true
	_status.text = "Opening ZIP..."
	_bar.value = 0.0
	_thread = Thread.new()
	var error := _thread.start(_work.bind(path, GamePaths.original_dir()))
	if error != OK:
		_thread = null
		_show_error("Could not start import (error %d)." % error)


func _stop_import() -> void:
	_mutex.lock()
	_cancelled = true
	if _importer != null:
		_importer.cancelled = true
	_mutex.unlock()
	_status.text = "Stopping import..."


func _is_cancelled() -> bool:
	_mutex.lock()
	var stopped := _cancelled
	_mutex.unlock()
	return stopped


## Streams the Android content URI into an app-private ZIP; the archive reader never needs broad storage access.
func _work(path: String, final_dir: String) -> String:
	if ready(final_dir):
		return ""
	if DirAccess.make_dir_recursive_absolute(final_dir.get_base_dir()) != OK:
		return "Cannot create the game data folder. Check free headset storage."
	var archive := final_dir + ".setup.zip"
	var staging := final_dir + ".setup"
	OriginalImport._remove_tree(staging)
	var source := FileAccess.open(path, FileAccess.READ)
	if source == null:
		return "Cannot open the selected ZIP. Choose a local file in Download."
	var copy := FileAccess.open(archive, FileAccess.WRITE)
	if copy == null:
		return "Cannot create a local ZIP copy. Check free headset storage."
	while source.get_position() < source.get_length():
		if _is_cancelled():
			copy.close()
			DirAccess.remove_absolute(archive)
			return "Import cancelled. No game data changed."
		var bytes := source.get_buffer(mini(1024 * 1024, source.get_length() - source.get_position()))
		if bytes.is_empty():
			copy.close()
			DirAccess.remove_absolute(archive)
			return "The selected ZIP could not be read completely."
		copy.store_buffer(bytes)
		if copy.get_error() != OK:
			copy.close()
			DirAccess.remove_absolute(archive)
			return "Not enough storage to copy the ZIP."
	copy.close()
	var reader := DiscReader.open(archive)
	if reader == null:
		DirAccess.remove_absolute(archive)
		return DiscReader.last_error
	var importer := OriginalImport.new(reader, path)
	importer.target_dir = staging
	_mutex.lock()
	_importer = importer
	importer.cancelled = _cancelled
	_mutex.unlock()
	var ok := importer.run()
	reader.close()
	DirAccess.remove_absolute(archive)
	if not ok or _is_cancelled():
		OriginalImport._remove_tree(staging)
		return importer.error if importer.error != "" else "Import cancelled. No game data changed."
	var marker := FileAccess.open(staging.path_join(".ready"), FileAccess.WRITE)
	if marker == null:
		OriginalImport._remove_tree(staging)
		return "Cannot finish the import marker. Check free headset storage."
	marker.store_string("ready")
	marker.close()
	if not ready(staging):
		OriginalImport._remove_tree(staging)
		return "The ZIP did not produce a complete, playable PC copy."
	if _is_cancelled():
		OriginalImport._remove_tree(staging)
		return "Import cancelled. No game data changed."
	# Never replace a good copy that appeared while this import was running.
	if ready(final_dir):
		OriginalImport._remove_tree(staging)
		return ""
	var old := final_dir + ".setup-previous"
	if DirAccess.dir_exists_absolute(old):
		OriginalImport._remove_tree(staging)
		return "A previous setup backup needs recovery before importing again: " + old
	if DirAccess.dir_exists_absolute(final_dir) and DirAccess.rename_absolute(final_dir, old) != OK:
		OriginalImport._remove_tree(staging)
		return "Cannot preserve existing game data. Nothing was replaced."
	if DirAccess.rename_absolute(staging, final_dir) != OK:
		if DirAccess.dir_exists_absolute(old) and DirAccess.rename_absolute(old, final_dir) != OK:
			return "Import activation failed. Previous data is safe in " + old
		return "Import activation failed. Previous data was restored."
	OriginalImport._remove_tree(old)
	return ""


func _show_error(message: String) -> void:
	_status.text = message
	_select.disabled = false
	_cancel.visible = false
	if not message.begins_with("Import cancelled"):
		push_error(message)


func _process(_delta: float) -> void:
	if _thread == null:
		return
	_mutex.lock()
	var importer := _importer
	_mutex.unlock()
	if importer != null:
		var progress := importer.progress()
		_bar.value = float(progress[0]) * 100.0
		_status.text = "Importing %s - %d%%" % [progress[1], _bar.value]
	if _thread.is_alive():
		return
	var error: String = _thread.wait_to_finish()
	_thread = null
	if error != "":
		_show_error(error)
		return
	GamePaths.refresh()
	print("Quest setup complete: ", OriginalImport.manifest().get("maps", 0), " maps")
	completed.emit()


func _exit_tree() -> void:
	if _thread != null:
		_stop_import()
		_thread.wait_to_finish()
