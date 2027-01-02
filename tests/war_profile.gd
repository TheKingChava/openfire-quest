## Desktop simulation benchmark, not a Quest GPU or headset frame-rate measurement.
extends SceneTree


func _initialize() -> void:
	await process_frame
	var presets: Array = range(4)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		presets = [int(args[0])]
	for preset: int in presets:
		var generated := WarMapGenerator.generate(23, WarRules.TARGETS[preset])
		var config := generated.duplicate()
		config.erase("map")
		config["preset"] = preset
		config["teams"] = [0]
		var game := Game.new()
		root.add_child(game)
		game.set_physics_process(false)
		game.fog_of_war = false
		var start := Time.get_ticks_usec()
		if not game.start({"id": "war:profile", "name": "War profile", "rfm": generated["map"], "war": config}):
			quit(1)
			return
		var setup_ms := float(Time.get_ticks_usec() - start) / 1000.0
		for node in [game.projectiles, game.turrets, game.troops, game.hazards]:
			node.set_physics_process(false)
		game.fx.set_process(false)
		# Ceasefire keeps the complete roster alive while exercising movement, collisions and rounds.
		game.ceasefire_left = 10000.0
		game.projectiles.truce = true
		game.turrets.truce = true
		game.seats[0].ai = WarAi.new(game, game.seats[0])
		# Pre-place the full roster on clear ground to measure the required worst-case unit count,
		# independently of normal staggered spawns and combat casualties.
		var placed: Array[Vector2] = []
		for seat in game.seats:
			var candidates: Array[Vector2] = []
			var home: Vector2 = game.war.layout["home"][seat.team]
			var fp: Array = Vehicle.FOOTPRINT["tank"]
			for row in range(3, MapWorld.ROWS - 3, 3):
				for col in range(3, MapWorld.COLS - 3, 3):
					var at := game.world.cell_center(col, row)
					if at.distance_to(home) > 110.0 or game.world.surface(at.x, at.y) == "water" \
							or game.world.rect_blocked(at.x, at.y, 0.0, fp[0], fp[1], fp[2], "jeep", seat.team, false):
						continue
					var occupied := placed.any(func(p: Vector2) -> bool: return p.distance_to(at) < 10.0)
					for points: Array in game.war.layout["spawns"]:
						occupied = occupied or points.any(func(p: Vector2) -> bool: return p.distance_to(at) < 12.0)
					if not occupied:
						candidates.append(at)
			candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(home) < b.distance_squared_to(home))
			if candidates.is_empty():
				push_error("Cannot place the complete War profiling roster.")
				quit(1)
				return
			seat.pad = candidates[0]
			var kind: String = Game.KINDS[seat.slot % Game.KINDS.size()]
			seat.lives[kind] -= 1
			seat.fleet_reserved = true
			seat.vehicle = game._spawn_vehicle(seat, kind)
			seat.state = Game.State.DRIVING
			if kind == "helicopter":
				seat.vehicle.altitude = Vehicle.HELI_CRUISE_ALTITUDE
				seat.vehicle.landed = false
			placed.append(candidates[0])
		var samples: Array[float] = []
		var snapshot_samples: Array[float] = []
		var max_live := 0
		var packed_size := 0
		for frame in 1800:
			start = Time.get_ticks_usec()
			game._physics_process(1.0 / 60.0)
			game.projectiles._physics_process(1.0 / 60.0)
			game.turrets._physics_process(1.0 / 60.0)
			game.troops._physics_process(1.0 / 60.0)
			game.hazards._physics_process(1.0 / 60.0)
			game.fx._process(1.0 / 60.0)
			var elapsed := float(Time.get_ticks_usec() - start) / 1000.0
			var live := game.seats.filter(func(s: Game.Seat) -> bool: return s.vehicle != null and not s.vehicle.is_destroyed()).size()
			max_live = maxi(max_live, live)
			if frame >= 120 and live == WarRules.TARGETS[preset] * 2:
				samples.append(elapsed)
				if frame % Game.SNAPSHOT_EVERY == 0:
					start = Time.get_ticks_usec()
					var raw := var_to_bytes(game._snapshot())
					var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
					snapshot_samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
					packed_size = maxi(packed_size, packed.size())
			await process_frame
		samples.sort()
		snapshot_samples.sort()
		if samples.is_empty() or snapshot_samples.is_empty():
			push_error("The full War roster was not sustained long enough to measure.")
			quit(1)
			return
		print("WAR_PROFILE target=", WarRules.TARGETS[preset], " max_live=", max_live,
			" full_roster_samples=", samples.size(), " setup_ms=", snappedf(setup_ms, 0.01),
			" physics_p50_ms=", snappedf(samples[samples.size() / 2], 0.01),
			" physics_p95_ms=", snappedf(samples[floori(samples.size() * 0.95)], 0.01),
			" physics_max_ms=", snappedf(samples.back(), 0.01),
			" snapshot_p95_ms=", snappedf(snapshot_samples[floori(snapshot_samples.size() * 0.95)], 0.01),
			" compressed_snapshot_max_bytes=", packed_size)
		game.free()
		await process_frame
	quit(0)
