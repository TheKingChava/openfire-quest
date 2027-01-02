## Three and four player matches: the generated maps, and the real menu's host and guests in this one process, over
## ENet: the lobby's colour picks (a taken one greyed and refused), the match with every player in their own seat and
## colour, a guest leaving without ending it, and the first enemy flag brought home winning it.
##   Godot --headless --path . --fixed-fps 60 -s tests/multi_match_test.gd
extends "res://tests/test_base.gd"

var _mains: Array = []
var _sides: Array[Node] = []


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


func _initialize() -> void:
	seed(1996)
	var saved_fog: Variant = Progress.setting("online_fog_of_war", true)
	var saved_players: Variant = Progress.setting("random_players", 2)
	var saved_teams: Variant = Progress.setting("online_2v2", false)
	Progress.set_setting("online_2v2", false)
	Progress.set_setting("online_fog_of_war", false)
	await process_frame
	_maps()
	await _match(4)
	Progress.set_setting("online_fog_of_war", true)
	await _match(3)
	await _match(4, true)
	await _match(4, true, true)
	Progress.set_setting("online_fog_of_war", saved_fog)
	Progress.set_setting("random_players", saved_players)
	Progress.set_setting("online_2v2", saved_teams)
	_finish()


func _maps() -> void:
	for players in [3, 4]:
		var bad := []
		for s in range(1, 9):
			var made := MapGenerator.make(s, 2, {"players": players})
			if made == null or made.map.sides() != players:
				bad.append(s)
				continue
			var back := RfmMap.parse(made.map.to_bytes())
			if back == null or back.sides() != players or back.owners != made.map.owners:
				bad.append(s)
		_check(bad.is_empty(), "%d sides: seeds 1 to 8 make maps that keep their owners through a file (bad: %s)" % [players, bad])
	_check(MapGenerator.options_from(MapGenerator.option_words({"players": 4})).get("players") == 4,
		"a map's id keeps how many it is for")
	_check(MapGenerator.make(5, 2, {"players": 2}).map.to_bytes() == MapGenerator.make(5, 2, {}).map.to_bytes(),
		"two players get the same map as ever")
	for seed_value in range(1, 9):
		var shared := MapGenerator.make(seed_value, 2, {"players": 4, "teams": true})
		var world := MapWorld.new()
		world.load_rfm(shared.map)
		_check(world.bunkers.size() == 2 and world.bunkers.all(func(b: Array) -> bool: return b.size() == 2),
			"2v2 seed %d generates two adjacent lifts in each shared home base" % seed_value)
	var options := MapGenerator.options_from(MapGenerator.option_words({"players": 4, "teams": true}))
	_check(options.get("players") == 4 and options.get("teams") == true, "2v2 survives map-option serialization")
	for players in [3, 4]:
		var maps := {}
		for shape in MapGenerator.Shape.values():
			var made := MapGenerator.make(7, 2, {"players": players, "shape": shape, "size": MapGenerator.Size.MEDIUM})
			_check(made != null and made.shape == shape and made.map.sides() == players,
				"%d-player generator produces a playable %s when selected" % [players, MapGenerator.SHAPE_NAMES[shape]])
			if made:
				maps[OnlineMatch.sha256(made.map.to_bytes())] = true
		_check(maps.size() == 4, "%d-player shape choices produce different battlefields" % players)
	_test_owned_fog()


func _test_owned_fog() -> void:
	var made := MapGenerator.make(7, 2, {"players": 4})
	var world := MapWorld.new()
	world.load_rfm(made.map)
	var home := world.cell_center(world.bunkers[0][0].x, world.bunkers[0][0].y)
	var radius := FogOfWar.HOME_RADIUS * MapWorld.TILE
	var own_far := Vector2i(-1, -1)
	var enemy_far := Vector2i(-1, -1)
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			var owner := world.cell_owner(col, row)
			if owner == 0 and home.distance_to(world.cell_center(col, row)) > radius:
				own_far = Vector2i(col, row)
			elif owner == 1 and home.distance_to(world.cell_center(col, row)) > radius:
				enemy_far = Vector2i(col, row)
	var fog := FogOfWar.new()
	fog.setup(Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS))
	fog.reveal(home, FogOfWar.HOME_RADIUS)
	fog.reveal_owned(world, 0)
	var own_at := world.cell_center(own_far.x, own_far.y)
	var enemy_at := world.cell_center(enemy_far.x, enemy_far.y)
	_check(own_far.x >= 0 and fog.is_explored(own_at) and enemy_far.x >= 0 and not fog.is_explored(enemy_at),
		"fog reveals friendly coloured structures beyond the base radius, but not enemy structures")
	fog.free()
	var field := RfmMap.blank()
	field.set_tile(20, 20, 180)
	field.set_tile(40, 20, 180)
	field.set_tile(40, 40, 180)
	field.set_tile(20, 40, 180)
	field.set_tile(30, 30, 220)
	world.load_rfm(field)
	fog = FogOfWar.new()
	fog.setup(Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS))
	fog.reveal_owned(world, 0)
	_check(fog.is_explored(world.cell_center(30, 25)) and fog.is_explored(world.cell_center(25, 35))
		and not fog.is_explored(world.cell_center(30, 30)) and not fog.is_explored(world.cell_center(60, 60)),
		"friendly base terrain is continuous between structures without revealing enemy structures or outside terrain")
	fog.free()


func _wait(done: Callable) -> bool:
	for i in 900:
		if done.call():
			return true
		await process_frame
	return false


func _match(count: int, teams: bool = false, adjacent: bool = false) -> void:
	var wanted_fog := bool(Progress.setting("online_fog_of_war", true))
	var made := MapGenerator.make(7, 2, {"players": count})
	var entry := {"id": "random:7:%dp" % count, "name": "Random map 7", "playerMode": "2player", "level": -1,
		"path": "", "rfm": made.map}
	for i in count:
		var node := Node.new()
		node.name = "Side%d" % i
		root.add_child(node)
		_sides.append(node)
		set_multiplayer(SceneMultiplayer.new(), node.get_path())
		var main: Node = load("res://scripts/main.gd").new()
		node.add_child(main)
		main._args["no-radio"] = "true"
		_mains.append(main)
	var host: Node = _mains[0]
	var mine: int = TeamPalette.saved()[0]
	var free: Array = range(TeamPalette.PRESETS.size()).filter(func(i: int) -> bool: return i != mine)
	host._show_online()
	var size_choice := _find(host, func(n: Node) -> bool:
		return n is Chip and n.get_meta("focus_key", "") == "host-players:%d" % (count - 2)) as Chip
	_check(size_choice != null, "%d-player size is visible on Host a game" % count)
	if size_choice:
		size_choice.pressed.emit()
	if teams:
		var team_choice := _find(host, func(n: Node) -> bool:
			return n is Chip and n.get_meta("focus_key", "") == "host-teams:1") as Chip
		_check(team_choice != null, "four-player setup offers 2v2 after choosing lobby size")
		team_choice.pressed.emit()
	var host_plate := _find(host, func(n: Node) -> bool: return n is SteelPlate and n.label == "HOST GAME") as SteelPlate
	host_plate.pressed.emit()
	var choose := _find(host, func(n: Node) -> bool: return n is SteelPlate and n.label == "CHOOSE MAP") as SteelPlate
	choose.pressed.emit()
	_check(host._level == host.RANDOM_LEVEL and OnlineLobby.sides_of(host._selected) == count
		and _find(host, func(n: Node) -> bool: return n is Chip and n.get_meta("focus_key", "") == "level:1") == null,
		"%d-player host has dedicated generated-map choices, not campaign maps" % count)
	var fog_choice := _find(host, func(n: Node) -> bool:
		return n is Chip and n.get_meta("focus_key", "") == "quest-fog:%d" % int(wanted_fog)) as Chip
	_check(fog_choice != null and fog_choice.button_pressed,
		"%d-player host controls the selected online fog setting" % count)
	var begin := _find(host, func(n: Node) -> bool: return n is SteelPlate and n.label == "HOST GAME") as SteelPlate
	var shape_choice := _find(host, func(n: Node) -> bool:
		return n is Chip and n.get_meta("focus_key", "") == "shape:4") as Chip
	_check(shape_choice != null and not shape_choice.disabled, "%d-player host can choose an atoll shape" % count)
	if shape_choice:
		shape_choice.pressed.emit()
		_check((host._selected["rfm"] as RfmMap).sides() == (2 if teams else count) and str(host._selected["id"]).contains("atoll"),
			"%d-player host regenerates its map using the selected shape" % count)
	begin = _find(host, func(n: Node) -> bool: return n is SteelPlate and n.label == "HOST GAME") as SteelPlate
	begin.pressed.emit()
	if teams:
		host._lobby.pick_team(1, 0)
	# One at a time, so the seats go in order.
	var in_order := true
	for i in range(1, count):
		var guest: Node = _mains[i]
		if i < count - 1:
			guest._args["color"] = str(free[i - 1])
		else:
			guest._args["color"] = str(free[0])  # somebody's already
		guest._join("127.0.0.1")
		in_order = await _wait(func() -> bool: return host._lobby.guests.size() == i) and in_order
		if teams:
			if i < count - 1:
				var chosen_team := (0 if i == 1 else 1) if adjacent else i % 2
				guest._lobby.net_team.rpc_id(1, chosen_team)
				in_order = await _wait(func() -> bool:
					return host._lobby.guests.values().filter(func(g: Dictionary) -> bool: return g.get("team", -1) >= 0).size() == i) and in_order
				if chosen_team == 1:
					guest._lobby.net_pick.rpc_id(1, free[0], Progress.player_name(0))
				in_order = await _wait(func() -> bool:
					return host._lobby.guests.values().filter(func(g: Dictionary) -> bool: return g["color"] >= 0).size() == i) and in_order
			continue
		if i < count - 1:
			in_order = await _wait(func() -> bool:
				return host._lobby.guests.values().filter(func(g: Dictionary) -> bool: return g["color"] >= 0).size() == i) and in_order
	_check(in_order and host._game == null, "%d players: they join the lobby, and it waits for the last colour" % count)
	var last: Node = _mains[count - 1]
	_check(_find(last, func(n: Node) -> bool:
		return n is Chip and str(n.get_meta("focus_key", "")).begins_with("quest-fog:")) == null,
		"joining players do not choose their own online fog setting")
	var chip_name := "Colour%d" % free[0]
	var shown := await _wait(func() -> bool:
		return last._screen != null and last._screen.find_child(chip_name, true, false) != null)
	if teams:
		var enemy: Node = _mains[2 if adjacent else 1]
		var enemy_takes_host := await _wait(func() -> bool:
			var taken: Chip = enemy._screen.find_child("Colour%d" % mine, true, false)
			var own: Chip = enemy._screen.find_child("Colour%d" % free[0], true, false)
			return taken != null and taken.disabled and own != null and not own.disabled)
		_check(enemy_takes_host, "2v2 greys the opposing team's colour but enables the shared own colour")
		enemy._lobby.net_pick.rpc_id(1, mine, "Other team")
		for i in 20:
			await process_frame
		_check(host._lobby.team_colours == [mine, free[0]], "opposing team cannot take an occupied team colour")
		var mate: Node = _mains[1 if adjacent else 2]
		mate._lobby.net_pick.rpc_id(1, free[1], "Teammate")
		var changed := await _wait(func() -> bool:
			return host._lobby._players().filter(func(p: Dictionary) -> bool:
				return p["team"] == 0 and p["color"] == free[1]).size() == 2)
		_check(changed, "a teammate changes the colour for both team members")
		host._lobby.pick(1, mine, Progress.player_name(0))
		_check(host._game == null, "2v2 waits for every player's team selection")
		last._lobby.net_team.rpc_id(1, 0)
		for i in 20:
			await process_frame
		_check(host._game == null, "a third player cannot join a full team")
		var full_team := _find(last, func(n: Node) -> bool:
			return n is Chip and n.get_meta("focus_key", "") == "lobby-team:0") as Chip
		_check(full_team != null and full_team.disabled, "the full team choice is greyed out")
		last._lobby.net_team.rpc_id(1, 1)
	else:
		var taken: Chip = last._screen.find_child(chip_name, true, false) if shown else null
		var open: Chip = last._screen.find_child("Colour%d" % free[count - 2], true, false) if shown else null
		_check(taken != null and taken.disabled and open != null and not open.disabled,
			"%d players: a colour somebody has is greyed out, a free one isn't" % count)
		last._lobby.net_pick.rpc_id(1, mine, "Late")
		for i in 20:
			await process_frame
		_check(host._game == null, "%d players: the host's colour can't be picked again" % count)
		last._lobby.net_pick.rpc_id(1, free[count - 2], "Late")
	var started := await _wait(func() -> bool:
		return host._game != null and host._game.net_ready and _mains.all(func(m: Node) -> bool: return m._game != null))
	_check(started, "%d players: the match starts once everyone has a colour" % count)
	if not started:
		await _close()
		return
	var seated := true
	for i in count:
		var game: Game = _mains[i]._game
		seated = seated and game.seats.size() == count and game.names.size() == count and game.fog_of_war == wanted_fog
		if i > 0:
			seated = seated and game.local_slot == i and game.seats[i].local
	_check(seated, "%d players: every computer has every seat, its own as the local one, and the host's fog setting" % count)
	var game: Game = host._game
	game.turrets._turrets.clear()
	game.hazards.set_physics_process(false)
	game.troops.set_physics_process(false)
	if teams:
		var chosen := [0, 0, 1, 1] if adjacent else [0, 1, 0, 1]
		_check(_mains.all(func(m: Node) -> bool: return m._game.player_teams == chosen),
			"host and all joining players agree on chosen teams")
		var mate := 1 if adjacent else 2
		var enemy := 2 if adjacent else 1
		_check(game.seats[0].pad != game.seats[mate].pad and game.seats[enemy].pad != game.seats[3].pad
			and is_equal_approx(game.seats[0].pad.distance_to(game.seats[mate].pad), MapWorld.TILE * 4)
			and is_equal_approx(game.seats[enemy].pad.distance_to(game.seats[3].pad), MapWorld.TILE * 4)
			and game.seats.all(func(s: Game.Seat) -> bool: return s.has_pad),
			"each pair has distinct adjacent deployment lifts in its shared base")
		_check(game.flags.filter(func(f: Dictionary) -> bool: return f["state"] != "none").size() == 2
			and game.seats.map(func(s: Game.Seat) -> int: return s.team) == [0, 1, 2, 3]
			and TeamPalette.chosen() == chosen.map(func(t: int) -> int: return mine if t == 0 else free[0]),
			"2v2 has two flags and two shared colours while retaining distinct player IDs")
		await _team_fog_and_lift(game)

	var flyer: Game.Seat = game.seats[0]
	game.deploy(flyer, "helicopter")
	var airborne := await _wait(func() -> bool: return flyer.vehicle != null)
	if airborne:
		flyer.state = Game.State.DRIVING
		flyer.vehicle.set_physics_process(false)
		flyer.vehicle.rising = 0.0
		flyer.vehicle.x = MapWorld.HALF - 4.0
		flyer.vehicle.z = 0.0
		flyer.vehicle.altitude = 5.0
		game.hazards.vehicles = [flyer.vehicle]
		game.hazards._update_submarine(10.01)
	var surfaced := await _wait(func() -> bool:
		return _mains.all(func(m: Node) -> bool: return not m._game.hazards._sub.is_empty()))
	_check(airborne and surfaced and not game.hazards.remote
		and range(1, count).all(func(i: int) -> bool: return _mains[i]._game.hazards.remote),
		"%d players: the host's deep-sea helicopter submarine appears on every guest" % count)
	if surfaced:
		game.hazards._update_submarine(Hazards.SUB_SURFACE_TIME + Hazards.SUB_FIRE_DELAY + 0.01)
		var missile := await _wait(func() -> bool:
			return range(1, count).all(func(i: int) -> bool: return _mains[i]._game.hazards._sub.has("mnode")))
		_check(missile, "%d players: the host's submarine missile appears on every guest" % count)

	var gone: Node = _mains[1]
	gone._close_peer()
	var out := await _wait(func() -> bool: return game.seats[1].out)
	_check(out and game.result < 0, "%d players: one leaving is out and the others play on" % count)

	var winner: Game.Seat = game.seats[2]
	game.deploy(winner, "jeep")
	var up := await _wait(func() -> bool: return winner.vehicle != null)
	if up:
		if teams:
			var enemy := game._enemy_flag(winner)
			enemy["state"] = "ground"
			enemy["building"] = Vector2i(-1, -1)
			enemy["pos"] = winner.pad + Vector2(8, 8)
			winner.vehicle.x = enemy["pos"].x
			winner.vehicle.z = enemy["pos"].y
			game._update_flags()
			_check(winner.vehicle.carrying_flag and enemy["carrier"] == winner.slot,
				"a teammate collects the enemy's shared flag")
			winner.vehicle.x = winner.pad.x
			winner.vehicle.z = winner.pad.y
			game._check_bunker(winner, 0.0)
		else:
			winner.vehicle.carrying_flag = true
			game._return_to_pool(winner)
	var told := await _wait(func() -> bool:
		return range(2, count).all(func(i: int) -> bool: return _mains[i]._game.result == game.flag_team(winner.team)))
	_check(up and game.result == game.flag_team(winner.team) and told, "%d players: the first enemy flag home wins, on every screen" % count)
	await _close()


func _team_fog_and_lift(game: Game) -> void:
	for main: Node in _mains:
		main._game.set_physics_process(false)
		main._game._add_fog()
	var ally: Game.Seat = game.seats[1] if game.same_team(0, 1) else game.seats[2]
	var stock := ally.lives.duplicate()
	game.deploy(ally, "jeep")
	var other: Game.Seat = game.seats[0]
	_check(ally.lives == other.lives and ally.lives["jeep"] == stock["jeep"] - 1,
		"teammate deployment deducts one vehicle from the shared fleet")
	game._begin_launch(other, "jeep")
	_check(other.state == Game.State.LAUNCHING,
		"adjacent lifts allow both teammates to launch concurrently")
	_check(other.lives["jeep"] == stock["jeep"] - 2,
		"concurrent launches each reserve one vehicle from the same shared stock")
	var at := Vector2.INF
	for row in range(10, 118):
		for col in range(10, 118):
			var spot := game.world.cell_center(col, row)
			if game.world.surface(spot.x, spot.y) != "water" and _mains.all(func(m: Node) -> bool: return not m._game._fog.is_explored(spot)):
				at = spot
				break
		if at != Vector2.INF:
			break
	_check(at != Vector2.INF, "shared-vision test uses previously unexplored land")
	ally.vehicle.rising = 0.0
	ally.vehicle.leaving = 0
	ally.vehicle.set_physics_process(false)
	ally.vehicle.x = at.x
	ally.vehicle.z = at.y
	var own: Dictionary = game.flags[0]
	own["state"] = "ground"
	own["building"] = Vector2i(-1, -1)
	own["pos"] = at
	game._update_flags()
	_check(ally.vehicle.carrying_own_flag and not ally.vehicle.carrying_flag,
		"a teammate recognizes the shared friendly flag rather than treating it as an enemy")
	game._release_flag(ally)
	_check(own["state"] == "hidden", "losing a teammate's own flag returns it to the team's flag buildings")
	var health := ally.vehicle.health
	game.projectiles.vehicles = [ally.vehicle]
	game.projectiles.spawn({"weapon": "tankShell", "origin": Vector3(at.x, 0.5, at.y - 1.0), "dir": Vector2(0, 1), "team": 0, "damage": 1.0})
	game.projectiles._physics_process(1.0 / 60.0)
	_check(ally.vehicle.health < health, "friendly fire allows a teammate's shell to damage another teammate")
	game._update_views()
	var snap := game._snapshot()
	for i in range(1, 4):
		var guest: Game = _mains[i]._game
		guest._client_snapshot = snap
		guest._snapshots += 1
		guest._client_frame(1.0 / 60.0)
		_check(guest.seats[0].lives == other.lives and guest.seats[ally.team].lives == ally.lives,
			"peer %d receives the authoritative shared team stock" % i)
	_check(range(4).all(func(i: int) -> bool: return _mains[i]._game._fog.is_explored(at) == game.same_team(i, 0)),
		"a teammate's authoritative movement reveals shared fog only to their team")
	_check(other.state == Game.State.LAUNCHING, "the other teammate retains its own concurrent lift reservation")
	other.lives[other.launch_kind] += 1
	other.fleet_reserved = false
	game._enter_pool(other, "")
	game._enter_pool(ally, "")
	_check(other.lives == stock and ally.lives == stock, "surviving return restores the shared fleet exactly once: %s / %s" % [other.lives, stock])
	await process_frame
	game._update_views()
	_check(game._fog.is_explored(at), "shared exploration remains after the teammate leaves the area")
	for main: Node in _mains:
		main._game.set_physics_process(true)


func _close() -> void:
	_mains[0]._leave_match(true)
	var closed := await _wait(func() -> bool:
		return _mains.all(func(main: Node) -> bool: return main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer))
	_check(closed, "all transports close before their RPC roots are removed")
	for main: Node in _mains:
		main._leave_match(true)
	for node in _sides:
		node.queue_free()
	_sides.clear()
	_mains.clear()
	for i in 10:
		await process_frame
