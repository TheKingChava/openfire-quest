extends "res://tests/test_base.gd"

var controls: QuestTabletop
var scratch := ""


func _initialize() -> void:
	GamePaths.data_override = OS.get_environment("OPENFIRE_TEST_MEDIA")
	if preload("res://tests/needs_original.gd").skip(self):
		return
	GamePaths.media()
	scratch = OS.get_cache_dir().path_join("openfire-cpu-progress-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(scratch)
	GamePaths.data_override = scratch
	Progress._loaded = false
	Progress._data = {}
	Progress.unlock_all = false
	controls = QuestTabletop.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(controls)
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var level_one := maps.filter(func(m: Dictionary) -> bool: return m["playerMode"] == "2player" and int(m["level"]) == 1)
	_check(level_one.size() == 2, "the versus campaign starts with two level-one maps")
	var first: Dictionary = level_one[0]
	var second: Dictionary = level_one[1]
	_check(not Progress.level_unlocked(maps, "2player", 2), "level two starts locked")

	await _flag_win(first, 1)
	_check(Progress.best(first["id"]) < 0.0, "computer flag victory does not credit the player")
	var fleet := await _game(first)
	for kind in Game.KINDS:
		fleet.seats[1].lives[kind] = 0
	fleet._enter_pool(fleet.seats[1], "")
	_check(fleet.result == 0 and fleet._win_reason == "vehicles" and Progress.best(first["id"]) < 0.0,
		"eliminating the computer fleet wins the match but does not mark the map complete")
	fleet.queue_free()
	await process_frame

	await _flag_win(first, 0)
	_check(is_equal_approx(Progress.best(first["id"]), 42.0), "local flag capture records the first map")
	_check(not Progress.level_unlocked(maps, "2player", 2), "one completed map leaves level two locked")
	await _check_menu(first, second, false)
	await _flag_win(second, 0)
	_check(is_equal_approx(Progress.best(second["id"]), 42.0), "local flag capture records the second map")
	Progress._loaded = false
	Progress._data = {}
	_check(Progress.best(first["id"]) == 42.0 and Progress.best(second["id"]) == 42.0,
		"both completions persist when progress is reloaded")
	_check(Progress.level_unlocked(maps, "2player", 2), "both completed maps unlock level two")
	await _check_menu(first, second, true)

	var unlisted := first.duplicate()
	unlisted["id"] = "custom:progress-test"
	await _flag_win(unlisted, 0)
	_check(Progress.best(unlisted["id"]) < 0.0, "custom maps still do not record campaign times")
	controls.queue_free()
	await process_frame
	for file in ["progress-script-runs.json", "progress-script-runs.json.bak", "progress-script-runs.json.tmp"]:
		var path := scratch.path_join(file)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(scratch)
	_finish()


func _game(entry: Dictionary) -> Game:
	var game := Game.new()
	game.quest_controls = controls
	root.add_child(game)
	_check(game.start(entry, Game.Mode.VS_CPU), "versus-computer map %s loads" % entry["id"])
	game.set_physics_process(false)
	game._match_time = 42.0
	return game


func _flag_win(entry: Dictionary, team: int) -> void:
	var game := await _game(entry)
	var seat := game.seats[team]
	game.deploy(seat, "jeep")
	seat.vehicle.carrying_flag = true
	seat.vehicle.x = seat.pad.x
	seat.vehicle.z = seat.pad.y
	game._check_bunker(seat, 0.0)
	_check(game.result == team and game._win_reason == "flag", "team %d wins by bringing the flag home" % team)
	game.queue_free()
	await process_frame


func _check_menu(first: Dictionary, second: Dictionary, both_done: bool) -> void:
	var main: Node = load("res://scripts/main.gd").new()
	root.add_child(main)
	await process_frame
	main.set("_quest_tabletop", controls)
	main.set("_level", 1)
	main.call("_choose_map", Game.Mode.VS_CPU)
	await process_frame
	await process_frame
	var first_row := _row(main, first["name"])
	var second_row := _row(main, second["name"])
	var level_two := _tagged(main, "level:2") as Chip
	_check(first_row != null and first_row._mark.text == "✓", "first map shows the completed mark")
	_check(second_row != null and (second_row._mark.text == "✓") == both_done, "second map mark matches its completion")
	_check(level_two != null and level_two.disabled != both_done, "level-two tab reflects campaign unlock")
	main.queue_free()
	await process_frame


func _row(node: Node, title: String) -> MenuParts.ListRow:
	if node.is_queued_for_deletion():
		return null
	if node is MenuParts.ListRow and node._name.text == title:
		return node
	for child in node.get_children():
		var found := _row(child, title)
		if found:
			return found
	return null


func _tagged(node: Node, key: String) -> Control:
	if node.is_queued_for_deletion():
		return null
	if node is Control and node.get_meta("focus_key", "") == key:
		return node
	for child in node.get_children():
		var found := _tagged(child, key)
		if found:
			return found
	return null
