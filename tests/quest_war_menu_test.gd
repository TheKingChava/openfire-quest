extends "res://tests/test_base.gd"

class MenuMain extends "res://scripts/main.gd":
	func _ready() -> void:
		add_child(_ui)
		add_child(_lobby)
		_ui_host = _ui


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	var main := MenuMain.new()
	var controls := QuestTabletop.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	controls._window = root
	main.set("_quest_tabletop", controls)
	main.add_child(controls)
	root.add_child(main)
	await process_frame
	await process_frame
	main.call("_show_title")
	await process_frame
	await process_frame
	var screen := main.get("_screen") as Control
	var war := _plate(screen, "WAR")
	_check(screen.has_meta("missions") and war != null, "Quest front mission screen exposes War directly")
	if war:
		_check(root.get_visible_rect().encloses(war.get_global_rect()),
			"War button fits inside the Quest menu")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_temp_dir().path_join("openfire-quest-war-menu.png"))
		war.pressed.emit()
		await process_frame
		await process_frame
		screen = main.get("_screen")
		_check(_plate(screen, "SOLO") != null and _plate(screen, "HOST ONLINE") != null
			and _plate(screen, "JOIN ONLINE") != null, "Quest War opens solo, host and join choices")
		_plate(screen, "BACK").pressed.emit()
		await process_frame
		await process_frame
		_check((main.get("_screen") as Control).has_meta("missions"),
			"War Back returns to the Quest mission screen")
	main.free()
	await process_frame
	_finish()


func _plate(node: Node, label: String) -> SteelPlate:
	if node is SteelPlate and node.label == label:
		return node
	for child in node.get_children():
		var found := _plate(child, label)
		if found:
			return found
	return null
