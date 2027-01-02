extends "res://tests/test_base.gd"

var mains: Array = []
var sides: Array[Node] = []


func wait_for(done: Callable) -> bool:
	for i in 1800:
		if done.call():
			return true
		await process_frame
	return false


func _initialize() -> void:
	var saved_fog: Variant = Progress.setting("online_fog_of_war", true)
	Progress.set_setting("online_fog_of_war", false)
	await process_frame
	await run_match(2)
	await run_match(4)
	Progress.set_setting("online_fog_of_war", saved_fog)
	_finish()


func run_match(count: int) -> void:
	mains.clear()
	sides.clear()
	for i in count:
		var side := Node.new()
		side.name = "WarSide%d" % i
		root.add_child(side)
		set_multiplayer(SceneMultiplayer.new(), side.get_path())
		var main: Node = load("res://scripts/main.gd").new()
		side.add_child(main)
		main._args["no-radio"] = "true"
		mains.append(main)
		sides.append(side)
	var host: Node = mains[0]
	var guest: Node = mains[1]
	host._war_team = 1
	host._host(host._war_entry())
	for i in range(1, count):
		var joining: Node = mains[i]
		joining._join("127.0.0.1")
		_check(await wait_for(func() -> bool: return host._lobby.guests.size() == i and joining._lobby.war_mode),
			"Guest joins a private War lobby")
		joining._lobby.net_team.rpc_id(1, 1)
		_check(await wait_for(func() -> bool:
			return host._lobby.can_begin() and host._lobby.guests.values().all(func(member: Dictionary) -> bool:
				return member["team"] == 1)), "Humans may freely choose the same team")
	_check(host._game == null, "Host explicitly starts without requiring four humans")
	host._lobby._begin()
	_check(await wait_for(func() -> bool:
		return host._game != null and guest._game != null and host._game.net_ready), "Host and guest start the same War map")
	if host._game != null and guest._game != null:
		var hg: Game = host._game
		var gg: Game = guest._game
		_check(hg.seats.size() == 40 and gg.seats.size() == 40, "Both peers have the full20v20 roster")
		_check(hg.seats[0].team == 1 and hg.seats[1].team == 1 and gg.seats[1].local,
			"Human teams and local controller slot agree")
		_check(hg.war.rules.roster.filter(func(p: Dictionary) -> bool: return not p["bot"]).size() == count,
			"Humans replace bot slots")
		for i in count:
			var peer_game: Game = mains[i]._game
			_check(peer_game != null and peer_game.seats.size() == 40 and peer_game.seats[i].local
				and hg.seats[i].team == 1, "Every human peer receives its own slot on the chosen team")
		var seat := gg.seats[1]
		var selection := [-1]
		_check(await wait_for(func() -> bool:
			for i in WarRules.SPAWNS:
				if hg.war.available(hg.seats[1], i) and gg.war.available(seat, i):
					selection[0] = i
					return true
			return false), "A vacant spawn becomes available to the human")
		var chosen: int = selection[0]
		gg.pool_action(seat, "spawn", chosen)
		_check(await wait_for(func() -> bool: return chosen >= 0 and int(hg.war.picks[1]) == chosen), "Spawn selection is sent to the host")
		_check(await wait_for(func() -> bool: return hg.seats[1].pool_light >= MotorPool.LIT and seat.pool_light >= MotorPool.LIT),
			"Guest vehicle choices become ready with the authoritative pool")
		# Isolate input replication from unrelated bots driving across the chosen pad.
		for other in hg.seats:
			if other != hg.seats[1] and other.vehicle and Vector2(other.vehicle.x, other.vehicle.z).distance_to(hg.seats[1].pad) < 12.0:
				other.vehicle.x += 24.0
				other.vehicle.z += 24.0
		gg.pool_action(seat, "pick", Game.KINDS.find("tank"))
		var deployed := await wait_for(func() -> bool: return hg.seats[1].vehicle != null and gg.seats[1].vehicle != null)
		if not deployed:
			print("War guest deploy diagnostic: ", hg.seats[1].state, " ", hg.seats[1].pool_msg,
				" light=", hg.seats[1].pool_light, " selected=", hg.war.picks[1],
				" reserved=", hg.seats[1].fleet_reserved, " tanks=", hg.seats[1].lives["tank"])
		_check(deployed, "Guest deployment and authoritative vehicle replicate")
		_check(await wait_for(func() -> bool: return gg.war.rules.fleets == hg.war.rules.fleets),
			"Finite reserve replicates to the guest")
		hg.drop_player(1)
		_check(hg.seats[1].ai is WarAi and hg.war.rules.roster[1]["bot"], "A departing human is replaced by a bot")
	for main: Node in mains:
		if main._game:
			main._game.set_physics_process(false)
		main._close_peer()
		main._closing = false
		main.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for i in 20:
		await process_frame
	for side in sides:
		side.free()
	await process_frame
