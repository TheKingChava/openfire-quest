extends SceneTree


func _initialize() -> void:
	var file := FileAccess.open("res://assets/licenses/godot-notices.txt", FileAccess.WRITE)
	if file == null:
		push_error("Cannot write Godot license notices")
		quit(1)
		return
	file.store_string("Godot Engine\n\n%s\n\n" % Engine.get_license_text())
	for component in Engine.get_copyright_info():
		file.store_string("========================================\n%s\n\n" % component["name"])
		for part in component["parts"]:
			file.store_string("Files: %s\nCopyright: %s\nLicense: %s\n\n" %
				[", ".join(part["files"]), part["copyright"], part["license"]])
	var licenses := Engine.get_license_info()
	for name in licenses:
		file.store_string("========================================\n%s\n%s\n\n" % [name, licenses[name]])
	quit(0)
