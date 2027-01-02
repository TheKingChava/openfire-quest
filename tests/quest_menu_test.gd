extends "res://tests/test_base.gd"

class MenuMain extends "res://scripts/main.gd":
	func _ready() -> void:
		add_child(_ui)
		add_child(_lobby)
		_ui_host = _ui


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	var main := MenuMain.new()
	root.add_child(main)
	await process_frame
	main._show_new_game()
	await process_frame
	_check(plate(main._screen, "TRAINING") != null and plate(main._screen, "TOURNAMENT") != null
		and plate(main._screen, "ONLINE") != null and plate(main._screen, "WAR") == null,
		"Desktop New game keeps normal modes without War")
	var controls := QuestTabletop.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	controls._window = root
	main._quest_tabletop = controls
	main.add_child(controls)
	main._show_title()
	await process_frame
	await process_frame
	_check(main._screen.has_meta("missions") and plate(main._screen, "ONLINE") != null
		and plate(main._screen, "START") != null and plate(main._screen, "WAR") == null,
		"Quest mission screen keeps normal start/online controls without War")
	_check(QuestUpdater.current_version() == "0.3.6" and OnlineMatch.QUEST_PROTOCOL == 6,
		"Quest build version advances independently of compatible normal multiplayer")
	main.free()
	await process_frame
	_finish()


func plate(node: Node, label: String) -> SteelPlate:
	if node is SteelPlate and node.label == label:
		return node
	for child in node.get_children():
		var found := plate(child, label)
		if found:
			return found
	return null
