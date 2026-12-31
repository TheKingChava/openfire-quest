extends "res://tests/test_base.gd"


func _initialize() -> void:
	TileDb.ensure_loaded()
	OriginalArt.use(false)
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	arena.set_tile(30, 64, MapRules.TURRET[0])
	var controls := QuestTabletop.new()
	var game := Game.new()
	root.add_child(game)
	game.quest_controls = controls
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.VS_CPU)
	game.set_physics_process(false)
	game.hazards.set_physics_process(false)
	await process_frame

	var ai: AiPlayer = game.seats[1].ai
	var ai_pad: Vector2 = game.seats[1].pad
	var player_pad: Vector2 = game.seats[0].pad
	var original_enemy_flag: Dictionary = game.flags[0].duplicate()
	var turret := Vector2i(30, 64)
	var turret_pos := game.world.cell_center(turret.x, turret.y)
	_check(game._fog != null and game._fog.private_online, "Quest presentation has its own private player fog")
	_check(ai._knows_position(ai_pad) and not ai._knows_position(player_pad), "computer exploration starts only around its own pad")
	_check(not ai._enemy_turrets().has(turret), "unseen enemy turrets are not strategic targets")
	_check(ai.base_cost("ground", turret.x, turret.y) == 1.0, "unseen terrain uses unknown, traversable scouting cost")
	_check(ai._scout_target(ai_pad) != Vector2.INF, "unspotted enemy and flag territory produces a scout target")
	game.ceasefire_left = 60.0
	game.deploy(game.seats[1], "tank")
	game.seats[1].vehicle.rising = 0.0
	ai._new_vehicle(game.seats[1].vehicle)
	ai._start_truce_sync()
	while not ai._truce_recost.is_empty():
		ai._step_truce_sync()
	ai._decide()
	_check(ai._goal == AiPlayer.Goal.SCOUT and ai._goal_pos == ai._scout_target(ai._here()) and ai._path_goal == ai._goal_pos,
			"with no spotted player or known target the deployed bot actively paths to unexplored ground")

	var player := Vehicle.new()
	player.health = 100.0
	player.x = turret_pos.x
	player.z = turret_pos.y
	game.seats[0].vehicle = player
	game.seats[0].state = Game.State.DRIVING
	_check(ai._enemy() == null, "a player on never-explored ground is not tracked")

	ai._reveal_quest(turret_pos, FogOfWar.SIGHT_RADIUS)
	_check(ai._knows_position(turret_pos), "computer scouting accumulates explored ground")
	_check(ai._enemy_turrets().has(turret), "a turret becomes known when its ground is explored")
	_check(ai.base_cost("ground", turret.x, turret.y) != 1.0, "revealed terrain uses its actual path cost")
	_check(ai._enemy() == player, "a player remains known on persistently explored ground")

	var fresh := game.world.cell_center(48, 64)
	player.x = fresh.x
	player.z = fresh.y
	_check(ai._enemy() == null, "moving to never-explored ground loses the player's position")
	ai._reveal_quest(fresh, FogOfWar.SIGHT_RADIUS)
	_check(ai._enemy() == player, "revealing the new ground reacquires the player")
	var locked_house := Vector2i(70, 64)
	game.flags[0]["state"] = "locked"
	game.flags[0]["building"] = locked_house
	_check(ai._flag_state(0) == "unknown", "an unseen locked flag house is not disclosed to strategy")
	ai._reveal_quest(game.world.cell_center(locked_house.x, locked_house.y), FogOfWar.SIGHT_RADIUS)
	_check(ai._flag_state(0) == "locked", "the flag state becomes actionable after its house is explored")
	game.quest_controls = null
	_check(ai._enemy() == player, "non-Quest VS_CPU retains its existing omniscient opponent behavior")
	game.quest_controls = controls

	game.flags[0] = original_enemy_flag
	game.seats[0].vehicle = null
	game.seats[0].state = Game.State.POOL
	player.free()
	game.ceasefire_left = 0.0
	ai._start_truce_sync()
	while not ai._truce_recost.is_empty():
		ai._step_truce_sync()
	var known_raid := ai._best_raid("tank", ai._here())
	var remaining_scout := ai._scout_target(ai._here())
	ai._decide()
	_check(known_raid.x >= 0 and remaining_scout != Vector2.INF and ai._goal == AiPlayer.Goal.RAID,
			"known raid %s outranks frontier %s (goal %d)" % [known_raid, remaining_scout, ai._goal])
	var scout_start := Vector2(game.seats[1].vehicle.x, game.seats[1].vehicle.z)
	var explored_before := _explored_count(ai._quest_explored)
	game.set_physics_process(true)
	for i in 60 * 12:
		await physics_frame
	game.set_physics_process(false)
	var scout_end := Vector2(game.seats[1].vehicle.x, game.seats[1].vehicle.z)
	_check(scout_end.distance_to(scout_start) > 2.0 and _explored_count(ai._quest_explored) > explored_before,
			"live Quest match scouting moves the bot and persistently expands its independent explored area")
	game.queue_free()
	await process_frame
	controls.free()
	if OS.get_environment("QUEST_CPU_FULL_MATCHES") == "1":
		await _full_matches()
	_finish()


func _explored_count(explored: PackedByteArray) -> int:
	var count := 0
	for seen in explored:
		count += int(seen)
	return count


func _full_matches() -> void:
	GamePaths.data_override = OS.get_environment("RECOMPLAUNCHER_DATA")
	GamePaths.refresh()
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var ids := ["2player_l1_rfmap101", "2player_l2_rfmap107"]
	for index in ids.size():
		var entry: Dictionary = entries.filter(func(m: Dictionary) -> bool: return m["id"] == ids[index])[0]
		seed(73191 + index)
		var controls := QuestTabletop.new()
		var game := Game.new()
		game.names = ["Idle player", "Computer"]
		game.quest_controls = controls
		root.add_child(game)
		_check(game.start(entry, Game.Mode.VS_CPU), "%s shipped map loads for the Quest match" % ids[index])
		if game.world == null:
			game.queue_free()
			controls.free()
			continue
		var ai: Game.Seat = game.seats[1]
		var flag_houses: Array = game.world.flag_buildings[0]
		var first_seen := -1
		var first_pursued := -1
		var frames := 0
		for frame in 60 * 60 * 12:
			await physics_frame
			frames = frame + 1
			if first_seen < 0:
				for house: Vector2i in flag_houses:
					if ai.ai._knows_position(game.world.cell_center(house.x, house.y)):
						first_seen = frame
						break
			if first_pursued < 0 and ai.ai._goal == AiPlayer.Goal.RAID and flag_houses.has(ai.ai._raid):
				first_pursued = frame
			if game.result >= 0:
				break
			if frame > 0 and frame % (60 * 60) == 0:
				print("%s: %.0f min, goal %d, seen %d/%d flag houses, explored %.0f%%" % [
					ids[index], frame / 3600.0, ai.ai._goal, _known_houses(ai.ai, game, flag_houses),
					flag_houses.size(), 100.0 * _explored_count(ai.ai._quest_explored) / ai.ai._quest_explored.size()])
		var won := game.result == ai.team
		var minutes := float(frames) / 3600.0
		print("%s seed %d: %s in %.2f min; first flag-house sighting %.2f min; first flag-house raid %.2f min; explored %.0f%%" % [
			ids[index], 73191 + index, "WIN" if won else ("LOSS" if game.result >= 0 else "TIMEOUT"), minutes,
			float(first_seen) / 3600.0 if first_seen >= 0 else -1.0,
			float(first_pursued) / 3600.0 if first_pursued >= 0 else -1.0,
			100.0 * _explored_count(ai.ai._quest_explored) / ai.ai._quest_explored.size()])
		_check(first_seen >= 0, "%s computer discovers an enemy flag house" % ids[index])
		_check(first_pursued >= 0, "%s computer pursues a discovered flag house" % ids[index])
		_check(won, "%s computer wins against a player who stays in the pool (%.2f min)" % [ids[index], minutes])
		game.queue_free()
		await process_frame
		controls.free()


func _known_houses(ai: AiPlayer, game: Game, houses: Array) -> int:
	var known := 0
	for house: Vector2i in houses:
		if ai._knows_position(game.world.cell_center(house.x, house.y)):
			known += 1
	return known
