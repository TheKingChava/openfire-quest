extends "res://tests/test_base.gd"

var main: Node
var controls: QuestTabletop


func _initialize() -> void:
	GamePaths.data_override = OS.get_environment("OPENFIRE_TEST_MEDIA")
	if preload("res://tests/needs_original.gd").skip(self):
		return
	root.size = Vector2i(1280, 720)
	var saved_skill: Variant = Progress.setting("ai_difficulty", 1)
	var saved_graphics: Variant = Progress.setting(OriginalArt.SETTING, OriginalArt.OPEN_FIRE)
	var saved_ceasefire: Variant = Progress.setting("ceasefire_min", 0)
	Progress._data["settings"].erase("ceasefire_min")
	var saved_fog: Variant = Progress.setting("fog_of_war", false)
	Progress._data["settings"].erase("fog_of_war")
	var saved_resolution: Variant = Progress.setting("quest_render_scale", 1.0)
	var saved_local_colour: Variant = Progress.setting(TeamPalette.LOCAL_SETTING, 0)
	var saved_online_colours := TeamPalette.saved()
	Progress._data["settings"].erase(TeamPalette.LOCAL_SETTING)
	main = load("res://scripts/main.gd").new()
	controls = QuestTabletop.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	controls._window = root
	main.set("_quest_tabletop", controls)
	main.add_child(controls)
	root.add_child(main)
	await process_frame
	await process_frame
	root.size = Vector2i(1280, 720)
	await process_frame
	_check(main.call("_display_version") == ProjectSettings.get_setting("application/config/quest_version")
		and Updater.current_version() == ProjectSettings.get_setting("application/config/version"),
		"Quest displays its build version without changing the existing network compatibility version")
	main.call("_choose_map", Game.Mode.SOLO)
	await process_frame
	await process_frame
	_check(_ceasefire_chip(0) == null, "training has no computer ceasefire choices")
	_check_mode_layout("Mode: Training")
	_check(TeamPalette.local_colors() == [0, 1], "local matches default to brown against green")
	var green := _colour_chip(1)
	_check(green != null and green.disabled, "Training reserves green for enemies")
	await _click(_colour_chip(3))
	_check(TeamPalette.local_colors() == [3, 1] and TeamPalette.saved() == saved_online_colours,
		"Training colour choice is saved without changing online picks")
	var map_row := _find(main, func(n: Node) -> bool: return n is MenuParts.ListRow) as MenuParts.ListRow
	_check(map_row != null, "map choices exist")
	if map_row:
		map_row.button_down.emit()
		map_row.pressed.emit()
		map_row.button_down.emit()
		map_row.pressed.emit()
		_check(main.get("_game") == null, "double-clicking a map choice never starts the round")
	_check(_fog_chip(0) != null and _fog_chip(0).button_pressed, "fog of war is a match setting, off by default")
	await _click(_fog_chip(1))
	_check(bool(Progress.setting("fog_of_war", false)), "the fog of war choice is saved")
	main.call("_choose_map", Game.Mode.HOST)
	await process_frame
	await process_frame
	_check(_ceasefire_chip(0) == null, "online map selection has no computer ceasefire choices")
	_check(_fog_chip(0) != null, "online host can choose fog before the match")
	main.call("_choose_map", Game.Mode.SOLO)
	await process_frame
	await process_frame
	_check(_plate("SWITCH TO VS COMPUTER") != null and _plate("ONLINE") != null, "training retains online and offers the computer")
	var training_entry: Dictionary = main.get("_selected")
	_check(main.call("_start", training_entry, Game.Mode.SOLO), "Training starts with its selected fog setting")
	var training_game := main.get("_game") as Game
	_check(training_game != null and training_game.fog_of_war and training_game._fog != null,
		"Training creates fog when enabled at map selection")
	_check(TeamPalette.chosen() == [3, 1] and Models.team_color(0) == TeamPalette.PRESETS[3]["paint"]
		and TeamPalette.wall(0) == TeamPalette.PRESETS[3]["wall"] and TeamPalette.ui(0) == TeamPalette.PRESETS[3]["ui"],
		"Training applies the chosen blue to vehicle/base paint and radar/HUD, with green enemies")
	if training_game:
		training_game.queue_free()
		await process_frame
		main.set("_game", null)
	main.call("_choose_map", Game.Mode.HOTSEAT)
	await process_frame
	await process_frame
	_check(_fog_chip(0) != null, "Tournament can choose fog before the match")
	var tournament_entry: Dictionary = main.get("_selected")
	_check(main.call("_start", tournament_entry, Game.Mode.HOTSEAT), "Tournament starts with its selected fog setting")
	var tournament_game := main.get("_game") as Game
	_check(tournament_game != null and tournament_game.fog_of_war and tournament_game._fog != null,
		"Tournament uses fog when enabled at map selection")
	if tournament_game:
		tournament_game.queue_free()
		await process_frame
		main.set("_game", null)
	main.call("_choose_map", Game.Mode.SOLO)
	await process_frame
	await process_frame
	var updater := QuestUpdater.new()
	main.add_child(updater)
	main.set("_quest_update", updater)
	_check(_plate("UPDATE") == null, "no update plate without a newer release")
	updater.release = {"version": "9.9.9", "notes": PackedStringArray(["· a change"]), "url": "", "size": 0, "digest": ""}
	main.call("_on_update_checked", updater.release, "")
	await process_frame
	await process_frame
	await _click(_plate("UPDATE"))
	_check(_plate("DOWNLOAD AND INSTALL") != null, "a newer release offers download and install from the missions")
	updater.release = {}
	main.set("_quest_update", null)
	updater.queue_free()
	main.call("_choose_map", Game.Mode.SOLO)
	await process_frame
	await process_frame
	await _click(_plate("SWITCH TO VS COMPUTER"))
	_check_mode_layout("Mode: Vs computer")
	_check(_plate("SWITCH TO TRAINING") != null and _plate("ONLINE") != null, "computer screen retains training and online")
	_check(_colour_chip(1) != null and _colour_chip(1).disabled, "VS Computer reserves green for enemies")
	await _click(_colour_chip(5))
	_check(TeamPalette.local_colors() == [5, 1], "VS Computer can choose pink while enemies stay green")
	_check(_ceasefire_chip(0) != null and _ceasefire_chip(0).button_pressed,
		"ceasefire defaults to Off when no setting was saved")
	var selected: Dictionary = main.get("_selected")
	_check(selected.get("playerMode") == "2player",
		"computer screen selects a two-player map")
	for i in 3:
		var chip := _chip(i)
		_check(chip != null and chip.is_visible_in_tree() and not chip.disabled, "computer skill %d is accessible" % i)
		await _click(chip)
		_check(int(Progress.setting("ai_difficulty", -1)) == i, "computer skill %d is saved by the Quest pointer" % i)
	var minutes := [0, 1, 3, 5, 10]
	var options_scroll := _find(main, func(n: Node) -> bool:
		return n is ScrollContainer and n.name == "MatchOptionsScroll") as ScrollContainer
	_check(options_scroll != null and options_scroll.follow_focus, "match options are scrollable with focus following")
	for i in minutes.size():
		var chip := _ceasefire_chip(i)
		_check(chip != null and chip.is_visible_in_tree() and not chip.disabled,
			"ceasefire option %d is accessible" % minutes[i])
		if chip:
			var bounds := Rect2(Vector2.ZERO, Vector2(1280, 720))
			if options_scroll:
				options_scroll.ensure_control_visible(chip)
				await process_frame
				await process_frame
			_check(bounds.encloses(chip.get_global_rect()) and options_scroll.get_global_rect().encloses(chip.get_global_rect()),
				"scrolling reaches ceasefire option %d in the map panel" % minutes[i])
		await _click(chip)
		_check(int(Progress.setting("ceasefire_min", -1)) == minutes[i],
			"Quest pointer saves ceasefire %d minutes" % minutes[i])
	Progress._loaded = false
	Progress._data = {}
	_check(int(Progress.setting("ceasefire_min", -1)) == 10, "ceasefire choice survives a settings reload")
	await _click(_plate("SWITCH TO TRAINING"))
	_check(_plate("SWITCH TO VS COMPUTER") != null, "training returns to solo selection")
	_check_mode_layout("Mode: Training")
	await _click(_plate("SWITCH TO VS COMPUTER"))
	_check(_chip(2).button_pressed, "computer skill persists after leaving the screen")
	_check(_ceasefire_chip(4).button_pressed, "ceasefire choice persists after leaving the screen")

	for original in [false, true]:
		await _click(_ceasefire_chip(0 if original else 1))
		Progress.set_setting(OriginalArt.SETTING, OriginalArt.ORIGINAL if original else OriginalArt.OPEN_FIRE)
		await _click(_plate("START"))
		var game := main.get("_game") as Game
		_check(game != null and game.mode == Game.Mode.VS_CPU, "Quest starts a computer match")
		_check(TeamPalette.chosen() == [5, 1] and Models.team_color(0) == TeamPalette.PRESETS[5]["paint"]
			and TeamPalette.wall(0) == TeamPalette.PRESETS[5]["wall"] and TeamPalette.ui(0) == TeamPalette.PRESETS[5]["ui"],
			"VS Computer applies pink to vehicle/base paint and radar/HUD without changing green enemies")
		if game == null:
			break
		var expected_seconds := 0.0 if original else 60.0
		_check(game.ceasefire_sec == expected_seconds and
			(game.ceasefire_left == 0.0 if expected_seconds == 0.0 else game.ceasefire_left > expected_seconds - 2.0 and game.ceasefire_left <= expected_seconds),
			"selected ceasefire starts the match with %.0f seconds" % expected_seconds)
		_check(OriginalArt.in_use() == original, "selected graphics mode is active for this computer match")
		_check(game.ai_difficulty == 2 and game.seats.size() == 2 and game.seats[0].local
			and not game.seats[1].local and game.seats[1].ai != null and game.seats[1].view == null,
			"chosen skill creates one local view and a computer seat")
		_check(game._fog != null and game._fog.private_online, "computer match enables private exploration fog")
		var fog := game._fog
		var own: Vector2 = game.seats[0].pad
		var enemy: Vector2 = game.seats[1].pad
		_check(fog.is_explored(own) and not fog.is_explored(enemy), "only the local pad is initially revealed")
		for i in 900:
			await physics_frame
			if game.seats[1].vehicle != null:
				break
		var bot: Vehicle = game.seats[1].vehicle
		_check(bot != null, "computer actually deploys a vehicle")
		if bot:
			game._update_views()
			_check(not fog.is_explored(Vector2(bot.x, bot.z)), "computer vehicle does not reveal the player's map")
			var markers: Array = game.seats[0].view.minimap.markers
			_check(markers.all(func(marker: Dictionary) -> bool: return fog.is_explored(marker["pos"])),
				"minimap markers cannot reveal unexplored positions")
			_check(not Audio.allows_position(MapWorld.to_3d(bot.x, bot.z)),
				"computer sounds cannot reveal an unexplored position")
			fog._cull_geometry()
			var geometries := bot.find_children("*", "GeometryInstance3D", true, false)
			var hidden := not geometries.is_empty()
			for geometry: GeometryInstance3D in geometries:
				hidden = hidden and geometry.layers == 0
			_check(hidden, "unexplored computer vehicle is concealed in %s graphics" % ("Original" if original else "Open Fire"))
		game.set_physics_process(false)
		game.deploy(game.seats[0], "tank")
		_check(game.seats[1].ai._enemy() == null,
			"computer cannot locate the player on its unexplored ground")
		game.seats[1].ai._reveal_quest(game.seats[0].pad, FogOfWar.SIGHT_RADIUS)
		_check(game.seats[1].ai._enemy() == game.seats[0].vehicle,
			"computer locates the player after independently exploring its ground")
		controls._origin = XROrigin3D.new()
		controls.add_child(controls._origin)
		controls._camera = XRCamera3D.new()
		controls._origin.add_child(controls._camera)
		var explored := fog.explored.duplicate()
		controls.toggle_view()
		controls._update_view(0.0)
		_check(controls._chasing and game._fog == fog and fog.explored == explored,
			"chase view retains the computer match's explored map")
		controls.toggle_view()
		controls._update_view(0.0)
		_check(not controls._chasing and game._fog == fog and fog.explored == explored,
			"returning to tabletop retains the explored map")
		controls._origin.queue_free()
		controls._origin = null
		controls._camera = null
		game.queue_free()
		await process_frame
		main.set("_game", null)
		main.call("_choose_map", Game.Mode.VS_CPU)
		await process_frame
		await process_frame

	for i in [2, 3, 4]:
		await _click(_ceasefire_chip(i))
		await _click(_plate("START"))
		var game := main.get("_game") as Game
		var seconds: float = minutes[i] * 60.0
		_check(game != null and game.ceasefire_sec == seconds and game.ceasefire_left > seconds - 2.0
			and game.ceasefire_left <= seconds, "%d-minute choice starts a %.0f-second match" % [minutes[i], seconds])
		if game:
			game.queue_free()
		await process_frame
		main.set("_game", null)
		main.call("_choose_map", Game.Mode.VS_CPU)
		await process_frame
		await process_frame

	await _test_finished_match_returns()
	var maps: Array = main.get("_maps")
	main.set("_maps", maps.filter(func(m: Dictionary) -> bool: return m["playerMode"] != "2player"))
	main.set("_level", 1)
	main.call("_choose_map", Game.Mode.VS_CPU)
	await process_frame
	selected = main.get("_selected")
	_check(selected.get("playerMode") == "2player" and str(selected.get("id", "")).begins_with("random:"),
		"no two-player campaign entries falls back to a two-player random map")
	Progress.set_setting("ai_difficulty", saved_skill)
	Progress.set_setting(OriginalArt.SETTING, saved_graphics)
	main.call("_show_settings", "screen")
	await process_frame
	await process_frame
	_check(_find(main, func(n: Node) -> bool:
		return n is Chip and str(n.get_meta("focus_key", "")).begins_with("vsync:")) == null,
		"Quest settings do not offer VSync")
	_check(_find(main, func(n: Node) -> bool:
		return n is Chip and str(n.get_meta("focus_key", "")).begins_with("scale:")) == null,
		"Quest settings do not offer experimental resolution choices")
	_check(is_equal_approx(QuestTabletop.device_resolution_scale("Quest 3"), 1.1)
		and is_equal_approx(QuestTabletop.device_resolution_scale("Meta Quest 3S"), 1.1),
		"Quest 3 headsets use 110%")
	_check(is_equal_approx(QuestTabletop.device_resolution_scale("Quest 2"), 0.8)
		and is_equal_approx(QuestTabletop.device_resolution_scale("Quest_2"), 0.8),
		"Quest 2 model names use 80%")
	var fixed_resolution := controls.eye_resolution_multiplier(false)
	for factor in [0.5, 2.0, 1.75]:
		Progress.set_setting("quest_render_scale", factor)
		_check(is_equal_approx(controls.eye_resolution_multiplier(false), fixed_resolution)
			and is_equal_approx(controls.eye_resolution_multiplier(true), fixed_resolution),
			"both graphics modes ignore the saved experimental resolution")
	Progress._loaded = false
	Progress._data = {}
	_check(is_equal_approx(controls.eye_resolution_multiplier(false), fixed_resolution),
		"loading old settings cannot change fixed headset resolution")
	var desktop_settings := VBoxContainer.new()
	main.add_child(desktop_settings)
	main.set("_quest_tabletop", null)
	main.call("_build_display", desktop_settings)
	_check(_find(desktop_settings, func(n: Node) -> bool:
		return n is Chip and str(n.get_meta("focus_key", "")).begins_with("vsync:")) != null,
		"desktop settings retain the VSync option")
	_check(_find(desktop_settings, func(n: Node) -> bool:
		return n is Chip and str(n.get_meta("focus_key", "")).begins_with("scale:")) != null,
		"desktop settings retain their resolution options")
	main.set("_quest_tabletop", controls)
	desktop_settings.free()
	Progress.set_setting("quest_render_scale", saved_resolution)
	Progress.set_setting(TeamPalette.LOCAL_SETTING, saved_local_colour)
	Progress.set_setting("ceasefire_min", saved_ceasefire)
	Progress.set_setting("fog_of_war", saved_fog)
	main.queue_free()
	await process_frame
	_finish()


func _plate(text: String) -> SteelPlate:
	return _find(main, func(n: Node) -> bool: return n is SteelPlate and n.label == text) as SteelPlate


func _check_mode_layout(expected: String) -> void:
	var mode_label := _find(main, func(n: Node) -> bool: return n is Label and n.name == "MatchMode") as Label
	var all := _find(main, func(n: Node) -> bool: return n is Chip and n.get_meta("focus_key", "") == "all-levels") as Chip
	var tabs := _find(main, func(n: Node) -> bool: return n is ScrollContainer and n.name == "LevelTabs") as ScrollContainer
	var screen := Rect2(Vector2.ZERO, Vector2(1280, 720))
	_check(mode_label != null and mode_label.text == expected.to_upper() and screen.encloses(mode_label.get_global_rect()),
		"the current mode is explicitly visible: " + expected)
	_check(all != null and tabs != null and screen.encloses(all.get_global_rect())
		and not all.get_global_rect().intersects(tabs.get_global_rect()),
		"All Levels is fully on-screen and separate from the scrolling level tabs")
	var plates := (main.get("_screen") as Control).find_children("*", "SteelPlate", true, false)
	_check(plates.all(func(p: Node) -> bool: return screen.encloses((p as Control).get_global_rect())),
		"mode switching and other action buttons remain fully on-screen")
	for plate: SteelPlate in plates:
		if plate.label.begins_with("SWITCH TO"):
			var spacing := int(plate.font_px * (0.32 if plate.wide else 0.04))
			var font := Kit.plate_font(spacing)
			var text_size := font.get_string_size(plate.label, HORIZONTAL_ALIGNMENT_LEFT, -1, plate.font_px)
			_check(text_size.x - spacing <= plate.size.x - 20.0 and text_size.y <= plate.size.y - 20.0,
				"mode-switch lettering fits within its button: " + plate.label)


func _test_finished_match_returns() -> void:
	for i in 4:
		var mode := Game.Mode.SOLO if i % 2 == 0 else Game.Mode.VS_CPU
		main.call("_choose_map", mode)
		await process_frame
		await process_frame
		_check_mode_layout("Mode: Training" if mode == Game.Mode.SOLO else "Mode: Vs computer")
		var entry: Dictionary = main.get("_selected")
		if not main.call("_start", entry, mode):
			_check(false, "match starts for returned-menu sizing regression")
			return
		var game := main.get("_game") as Game
		game.autoplay = true
		game._win_reason = "fleet"
		game._win(0)
		var end := _find(game, func(n: Node) -> bool: return n is EndScreen) as EndScreen
		_check(end != null, "a completed match displays the result screen")
		if end == null:
			return
		var action := "MENU" if i % 2 == 0 else "CONTINUE"
		var buttons := end.bar.plates.filter(func(p: SteelPlate) -> bool: return p.label == action)
		_check(buttons.size() == 1, "result screen offers " + action)
		if buttons.size() != 1:
			return
		buttons[0].pressed.emit()
		await process_frame
		await process_frame
		await process_frame
		_check(main.get("_game") == null, "returning from the result screen releases the finished match")
		_check_mode_layout("Mode: Training" if action == "MENU" else "Mode: Vs computer")


func _chip(index: int) -> Chip:
	return _find(main, func(n: Node) -> bool: return n is Chip and n.get_meta("focus_key", "") == "quest-ai:%d" % index) as Chip


func _fog_chip(index: int) -> Chip:
	return _find(main, func(n: Node) -> bool: return n is Chip and n.get_meta("focus_key", "") == "quest-fog:%d" % index) as Chip


func _ceasefire_chip(index: int) -> Chip:
	return _find(main, func(n: Node) -> bool: return n is Chip and n.get_meta("focus_key", "") == "quest-ceasefire:%d" % index) as Chip


func _colour_chip(index: int) -> Chip:
	return _find(main, func(n: Node) -> bool: return n is Chip and n.get_meta("focus_key", "") == "colour:0:%d" % index) as Chip


func _find(node: Node, matches: Callable) -> Node:
	if node.is_queued_for_deletion():
		return null
	if matches.call(node):
		return node
	for child in node.get_children():
		var found := _find(child, matches)
		if found:
			return found
	return null


func _click(button: BaseButton) -> void:
	if button == null:
		_check(false, "button to click exists")
		return
	var ancestor := button.get_parent()
	while ancestor:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(button)
		ancestor = ancestor.get_parent()
	await process_frame
	await process_frame
	controls._pointed = button.get_global_rect().get_center()
	controls._click(MOUSE_BUTTON_LEFT, true)
	controls._click(MOUSE_BUTTON_LEFT, false)
	await process_frame
	await process_frame
