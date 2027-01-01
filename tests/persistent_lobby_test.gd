extends "res://tests/test_base.gd"

var mains: Array[Node] = []
var roots: Array[Node] = []


func _initialize() -> void:
	await process_frame
	var saved := {}
	for key in ["random_players", "online_2v2", "online_fog_of_war", "ceasefire_min"]:
		saved[key] = Progress.setting(key, false if key == "online_2v2" else (true if key == "online_fog_of_war" else (0 if key == "ceasefire_min" else 2)))
	for count in [2, 3, 4]:
		await _rounds(count, false)
	await _rounds(4, true)
	for key: String in saved:
		Progress.set_setting(key, saved[key])
	_finish()


func _wait(done: Callable) -> bool:
	for i in 900:
		if done.call():
			return true
		await process_frame
	return false


func _plate(main: Node, label: String) -> SteelPlate:
	for node in main._screen.find_children("*", "SteelPlate", true, false):
		if node.label == label.to_upper() and not node.is_queued_for_deletion():
			return node
	return null


func _rounds(count: int, teams: bool) -> void:
	Progress.set_setting("random_players", count)
	Progress.set_setting("online_2v2", teams)
	Progress.set_setting("online_fog_of_war", true)
	Progress.set_setting("ceasefire_min", 0)
	for i in count:
		var branch := Node.new()
		branch.name = "PersistentSide%d" % i
		root.add_child(branch)
		roots.append(branch)
		set_multiplayer(SceneMultiplayer.new(), branch.get_path())
		var main: Node = load("res://scripts/main.gd").new()
		main._args["no-radio"] = "true"
		branch.add_child(main)
		mains.append(main)
	var host := mains[0]
	var made := MapGenerator.make(19, 2, {"players": count, "teams": teams})
	var entry := {"id": "random:19", "name": "First round", "playerMode": "2player", "level": -1,
		"path": "", "rfm": made.map, "players": count, "team_mode": teams}
	host._host(entry)
	if teams:
		host._lobby.pick_team(1, 0)
	var mine: int = TeamPalette.saved()[0]
	var colours: Array = range(TeamPalette.PRESETS.size()).filter(func(i: int) -> bool: return i != mine)
	for i in range(1, count):
		mains[i]._args["color"] = str(colours[i - 1])
		mains[i]._join("127.0.0.1")
		if count > 2:
			await _wait(func() -> bool: return host._lobby.guests.size() == i)
		if teams:
			mains[i]._lobby.net_team.rpc_id(1, i % 2)
			if i < count - 1:
				await _wait(func() -> bool:
					return host._lobby.guests.values().filter(func(g: Dictionary) -> bool: return g["team"] >= 0).size() == i)
				if i % 2 == 1:
					mains[i]._lobby.net_pick.rpc_id(1, colours[0], "Player %d" % i)
				await _wait(func() -> bool:
					return host._lobby.guests.values().all(func(g: Dictionary) -> bool: return g["color"] >= 0))
	var started := await _wait(func() -> bool:
		return mains.all(func(m: Node) -> bool: return m._game != null) and host._game.net_ready)
	_check(started, "%d players / teams %s: initial round starts" % [count, teams])
	if not started:
		await _close()
		return
	var picks: Array = host._lobby.match_info["colors"].duplicate()
	var members: Array = host._game.player_teams.duplicate()
	var peer_ids := mains.map(func(m: Node) -> int: return m.multiplayer.get_unique_id())
	for round_number in range(1, 4):
		var game: Game = host._game
		_check(game.online_round == round_number and game.result < 0 and game.seats.all(
			func(s: Game.Seat) -> bool: return s.vehicle == null and s.lost == 0),
			"round %d starts with fresh vehicles, counters and result" % round_number)
		game.seats[0].lost = 7
		game.deploy(game.seats[0], "tank")
		if game._fog:
			game._fog.reveal(Vector2.ZERO, 5)
		var old := game._snapshot()
		game._win(0)
		_check(await _wait(func() -> bool: return mains.all(func(m: Node) -> bool: return m._game.result >= 0)),
			"round %d result reaches every peer" % round_number)
		if round_number == 3:
			mains[1]._game.continue_requested.emit()
			await _wait(func() -> bool: return mains[1]._game == null)
			var departed: int = mains[1].multiplayer.get_unique_id()
			mains[1]._close_peer()
			_check(await _wait(func() -> bool:
				return not host._lobby.guests.has(departed) and not host._lobby.returned.has(departed)),
				"departure clears readiness while the host still views results")
			mains[1]._args["color"] = str(picks[1])
			mains[1]._join("127.0.0.1")
			var rejoined := await _wait(func() -> bool:
				return host._lobby.guests.size() == count - 1 and mains[1]._lobby.between_rounds)
			_check(rejoined, "a replacement joins the retained lobby without receiving the old match")
			if teams and rejoined:
				mains[1]._lobby.net_team.rpc_id(1, 1)
			_check(await _wait(func() -> bool:
				return host._lobby.roster.map(func(p: Dictionary) -> int: return p["color"]) == picks),
				"the replacement's colour and team choices are acknowledged")
			peer_ids[1] = mains[1].multiplayer.get_unique_id()
		host._game.continue_requested.emit()
		_check(await _wait(func() -> bool: return host._game == null), "host returns without closing connections")
		for i in range(1, count):
			if mains[i]._game != null:
				if round_number == 2 and i == count - 1:
					mains[i]._game.hall_of_fame_requested.emit()
				else:
					mains[i]._game.continue_requested.emit()
		var returned := await _wait(func() -> bool:
			return mains.all(func(m: Node) -> bool: return m._game == null and m._lobby.between_rounds))
		_check(returned, "all players return to the same lobby")
		if not returned:
			break
		if round_number == 2:
			var last := mains[count - 1]
			await _wait(func() -> bool: return last._screen.has_meta("online_hof"))
			_check(last._screen.has_meta("online_hof"), "Hall of Fame remains accessible without disconnecting")
			(last._screen.get_meta("back") as Callable).call()
		_check(mains.all(func(m: Node) -> bool:
			return m._retired_game == null or (m._retired_game.get_child_count() == 0
				and m._retired_game.seats.is_empty() and m._retired_game.flags.is_empty())),
			"ended match scenes and state are torn down without disconnecting their RPC receiver")
		_check(mains.map(func(m: Node) -> int: return m.multiplayer.get_unique_id()) == peer_ids
			and host.multiplayer.get_peers().size() == count - 1
			and host._lobby.roster.map(func(p: Dictionary) -> int: return p["color"]) == picks,
			"connections, player identities and colours survive the round")
		_check(not host._lobby.can_begin() and host._lobby.player_ready.is_empty(), "the next round cannot start with stale readiness")
		if round_number == 3:
			break
		host._random_seed = 30 + round_number
		host._level = host.RANDOM_LEVEL
		host._choose_map(Game.Mode.HOST)
		var use_map := _plate(host, "Use map")
		_check(use_map != null, "host can choose a next map without leaving the lobby")
		if use_map:
			use_map.pressed.emit()
		_check(await _wait(func() -> bool: return mains.all(func(m: Node) -> bool: return m._lobby.setup.get("selected", false))),
			"next-map selection is synchronized")
		var stale: int = host._lobby.revision
		Progress.set_setting("online_fog_of_war", round_number % 2 == 0)
		Progress.set_setting("ceasefire_min", 1 if round_number == 1 else 0)
		host._lobby.invalidate()
		host._lobby._send()
		mains[1]._lobby.net_ready.rpc_id(1, true, stale, round_number)
		for i in 20:
			await process_frame
		_check(host._lobby.player_ready.is_empty(), "old setup readiness is rejected")
		for main: Node in mains:
			var button := _plate(main, "Ready")
			_check(button != null, "each player has a Ready control")
			if button:
				button.pressed.emit()
		_check(await _wait(func() -> bool: return host._lobby.can_begin()), "everyone readies for the selected setup")
		_check(host._game == null, "readiness never auto-starts a rematch")
		var start := _plate(host, "Start")
		_check(start != null and not start.disabled, "only the host has an enabled Start control")
		start.pressed.emit()
		_check(await _wait(func() -> bool:
			return mains.all(func(m: Node) -> bool: return m._game != null) and host._game.net_ready),
			"host starts the next round on the existing connections")
		_check(mains.all(func(m: Node) -> bool:
			return m._game.fog_of_war == (round_number % 2 == 0) and m._game.player_teams == members),
			"new fog choice and retained teams reach every fresh match")
		_check(mains.all(func(m: Node) -> bool:
			return (m._game.ceasefire_left > 0) == (round_number == 1)), "new ceasefire countdown reaches every match")
		var guest: Game = mains[1]._game
		var received := guest._snapshots
		var bytes := var_to_bytes(old)
		guest.net_snapshot(bytes.compress(FileAccess.COMPRESSION_ZSTD), bytes.size(), round_number)
		guest.net_round_end(0, "flag", round_number)
		_check(guest.result < 0 and guest._snapshots == received, "stale snapshots and wins cannot enter the next round")
		var stage := guest.world.cell_stage(20, 20)
		guest.net_cell(20, 20, 1, false, round_number)
		_check(guest.world.cell_stage(20, 20) == stage, "stale terrain updates cannot enter the next round")
	mains[1]._close_peer()
	_check(await _wait(func() -> bool: return host._lobby.guests.size() == count - 2),
		"one player can leave while the others retain their lobby")
	if count > 2:
		_check(mains[2].multiplayer.multiplayer_peer is not OfflineMultiplayerPeer,
			"another guest stays connected after an individual departure")
	var leave := _plate(host, "Leave lobby")
	_check(leave != null, "host has an explicit Leave lobby control")
	if leave:
		leave.pressed.emit()
	_check(await _wait(func() -> bool: return mains.all(func(m: Node) -> bool:
		return m.multiplayer.multiplayer_peer is OfflineMultiplayerPeer)), "host departure closes the lobby for all peers")
	await _close()


func _close() -> void:
	for main: Node in mains:
		main._leave_match(true)
	for branch: Node in roots:
		branch.queue_free()
	mains.clear()
	roots.clear()
	for i in 10:
		await process_frame
