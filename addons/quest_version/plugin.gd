@tool
extends EditorPlugin

class VersionExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "QuestReleaseVersion"

	func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if not features.has("quest"):
			return
		var preset := get_export_preset()
		var metadata := {"version": str(preset.get("version/name")), "code": int(preset.get("version/code"))}
		add_file(QuestUpdater.METADATA, JSON.stringify(metadata).to_utf8_buffer(), false)


var _export := VersionExport.new()


func _enter_tree() -> void:
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
