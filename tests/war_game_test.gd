extends "res://tests/test_base.gd"


func entry(preset: int, humans: Array) -> Dictionary:
	var generated := WarMapGenerator.generate(23, WarRules.TARGETS[preset])
	var config := generated.duplicate()
	config.erase("map")
	config["preset"] = preset
	config["teams"] = humans
	return {"id": "war:23:%d" % preset, "name": "War test", "rfm": generated["map"], "war": config}


func _initialize() -> void:
	await process_frame
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.fog_of_war = false
	_check(game.start(entry(0, [1])), "War starts with a freely chosen human team")
	_check(game.seats.size() == 40 and game.seats[0].team == 1 and game.seats[0].local,
		"20v20 includes the human on team B")
	_check(game.flags.size() == 6, "Three real flags on each side")
	_check(game.war.navigation.size() == 6, "Navigation is shared, not cloned per bot")
	_check(game.seats.filter(func(s: Game.Seat) -> bool: return s.ai != null).size() == 39, "Bots fill exact roster")
	var human := game.seats[0]
	for i in 30:
		await process_frame
	var picker: WarSpawnPicker = game.war.pickers[0]
	var pool_rect := human.view.pool.get_global_rect()
	_check(picker.buttons.all(func(button: Button) -> bool:
		return pool_rect.encloses(button.get_global_rect())) and picker.vehicle_buttons.values().all(func(button: Button) -> bool:
			return pool_rect.encloses(button.get_global_rect())), "Every War spawn and vehicle button fits inside the selection screen")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_temp_dir().path_join("openfire-war-selection.png"))
	game.deploy(human, "tank")
	_check(human.vehicle == null, "Cannot deploy before choosing a spawn")
	_check(game.war.select(human, 0), "Human selects available spawn")
	var initial: int = human.lives["tank"]
	game.deploy(human, "tank")
	_check(human.vehicle != null and int(human.lives["tank"]) == initial - 1, "Deployment consumes one shared reserve")
	var ally: Game.Seat = game.seats.filter(func(s: Game.Seat) -> bool: return s != human and s.team == human.team)[0]
	_check(not game.war.select(ally, 0), "Another combatant cannot use the occupied point")
	human.vehicle.x += 12.0
	game.war.tick()
	game._match_time = 4.999
	_check(not game.war.available(ally, 0), "Cooldown lasts five seconds after reservation")
	game._match_time = 5.0
	_check(game.war.available(ally, 0), "Vacant point is available at five seconds")
	human.vehicle.take_damage(9999.0, true)
	_check(int(human.lives["tank"]) == initial - 1, "Death does not double-charge the reserve")
	var snapshot := game._snapshot()
	var client := Game.new()
	root.add_child(client)
	client.set_physics_process(false)
	client.local_slot = 0
	client.fog_of_war = false
	_check(client.start(entry(0, [1]), Game.Mode.CLIENT), "Client builds the same roster")
	client.war.apply_snapshot(snapshot["war"])
	_check(client.war.rules.fleets == game.war.rules.fleets and client.war.picks == game.war.picks,
		"Host owns and replicates fleets and spawn choices")
	snapshot_chunks(client, snapshot)
	client.free()
	game.free()
	await process_frame
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.fog_of_war = false
	game.start(entry(0, [0]))
	human = game.seats[0]
	game.war.select(human, 0)
	game.deploy(human, "jeep")
	human.vehicle.carrying_flag = true
	human.vehicle.x = human.pad.x
	human.vehicle.z = human.pad.y
	game._check_bunker(human, 0.0)
	_check(game.result < 0, "A respawn point is not the home flag-return base")
	var home: Vector2 = game.war.layout["home"][0]
	human.vehicle.x = home.x
	human.vehicle.z = home.y
	game._check_bunker(human, 0.0)
	_check(game.result == 0, "Returning any enemy flag to the distinct home wins")
	game.free()
	await process_frame
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.fog_of_war = false
	game.start(entry(0, [0]))
	for cell: Vector2i in game.war.layout["objectives"][1]:
		game.world.set_stage(cell.x, cell.y, MapWorld.Stage.DESTROYED)
	_check(game.result == 0 and game._win_reason == "objectives", "Destroying all three enemy buildings wins")
	game.free()
	await process_frame
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.fog_of_war = false
	game.start(entry(0, [0]))
	for kind: String in Game.KINDS:
		game.war.rules.fleets[1][kind] = 0
	game.war.check_win()
	_check(game.result == 0 and game._win_reason == "vehicles", "Exhausting the enemy reserve and field wins")
	game.free()
	await process_frame
	friendly_fire()
	_finish()


func snapshot_chunks(client: Game, snapshot: Dictionary) -> void:
	var padding := PackedByteArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 6000:
		padding.append(rng.randi() % 256)
	snapshot["padding"] = padding
	snapshot["t"] = 2
	var parts := chunks(snapshot)
	client.net_snapshot(parts.back(), 0)
	_check(client._client_snapshot.is_empty(), "An incomplete War snapshot never replaces the complete state")
	for i in parts.size() - 1:
		client.net_snapshot(parts[i], 0)
	_check(int(client._client_snapshot["t"]) == 2 and client._snapshots == 1,
		"Out-of-order War chunks assemble into one complete snapshot")
	snapshot["t"] = 3
	var newer := chunks(snapshot)
	client.net_snapshot(newer[0], 0)
	client.net_snapshot(parts[0], 0)
	_check(int(client._client_snapshot["t"]) == 2, "An older or incomplete newer frame cannot replace the last complete frame")
	for i in range(1, newer.size()):
		client.net_snapshot(newer[i], 0)
	_check(int(client._client_snapshot["t"]) == 3 and client._snapshots == 2,
		"The next complete War snapshot advances the client")


func chunks(snapshot: Dictionary) -> Array[PackedByteArray]:
	var raw := var_to_bytes(snapshot)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var count := ceili(float(packed.size()) / Game.WAR_SNAPSHOT_CHUNK)
	var parts: Array[PackedByteArray] = []
	for i in count:
		parts.append(var_to_bytes({"f": snapshot["t"], "n": count, "i": i, "r": raw.size(),
			"p": packed.slice(i * Game.WAR_SNAPSHOT_CHUNK, (i + 1) * Game.WAR_SNAPSHOT_CHUNK)}))
	return parts


func friendly_fire() -> void:
	var world := MapWorld.new()
	world.load_rfm(RfmMap.blank())
	var fx := Fx.new()
	root.add_child(fx)
	var rounds := Projectiles.new()
	root.add_child(rounds)
	rounds.set_physics_process(false)
	rounds.setup(world, fx)
	rounds.friendly_fire = false
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle-stats.json"))["vehicles"]
	var ally := Vehicle.new()
	var enemy := Vehicle.new()
	root.add_child(ally)
	root.add_child(enemy)
	ally.setup("tank", 0, world, stats["tank"], Vector2.ZERO)
	enemy.setup("tank", 1, world, stats["tank"], Vector2(6, 0))
	rounds.vehicles = [ally, enemy]
	rounds.spawn({"weapon": "turretMissile", "origin": Vector3(-6, 0.5, 0), "dir": Vector2.RIGHT, "team": 0})
	for i in 80:
		if rounds._step(rounds._shots[0], 1.0 / 60.0):
			break
	_check(ally.health == ally.max_health and enemy.health < enemy.max_health,
		"War rounds pass through teammates and still hit enemies, including turret missiles")
	enemy.x = 0.5
	var before := enemy.health
	rounds._blasts.append({"pos": Vector2.ZERO, "ticks": 0, "acc": 0.0, "team": 0})
	rounds._tick_blasts(1.0 / 60.0)
	_check(ally.health == ally.max_health and enemy.health < before, "War mine blasts spare allies without sparing enemies")
	ally.free()
	enemy.free()
	rounds.free()
	fx.free()
