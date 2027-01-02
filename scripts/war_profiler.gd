## Controlled full-roster simulation benchmark, not rendering or total headset frame time.
extends RefCounted


class ProfileGame extends Game:
	var costs := {}

	func _update_views() -> void:
		var start := Time.get_ticks_usec()
		super._update_views()
		costs["views"] = costs.get("views", 0) + Time.get_ticks_usec() - start

	func _update_flags() -> void:
		var start := Time.get_ticks_usec()
		super._update_flags()
		costs["flags"] = costs.get("flags", 0) + Time.get_ticks_usec() - start

	func _check_depots(seat: Seat, dt: float) -> void:
		var start := Time.get_ticks_usec()
		super._check_depots(seat, dt)
		costs["depots"] = costs.get("depots", 0) + Time.get_ticks_usec() - start

	func _tick_trails(dt: float) -> void:
		var start := Time.get_ticks_usec()
		super._tick_trails(dt)
		costs["trails"] = costs.get("trails", 0) + Time.get_ticks_usec() - start

	func _update_gates() -> void:
		var start := Time.get_ticks_usec()
		super._update_gates()
		costs["gates"] = costs.get("gates", 0) + Time.get_ticks_usec() - start

	func _hold_loops(on: bool) -> void:
		var start := Time.get_ticks_usec()
		super._hold_loops(on)
		costs["audio"] = costs.get("audio", 0) + Time.get_ticks_usec() - start


class ProfileRuntime extends WarRuntime:
	var costs := {}

	func route(seat: Game.Seat, from: Vector2, to: Vector2) -> Array[Vector2]:
		var start := Time.get_ticks_usec()
		var result := super.route(seat, from, to)
		costs["routes"] = costs.get("routes", 0) + Time.get_ticks_usec() - start
		return result

	func nearby_body(x: float, z: float, radius: float) -> Array:
		var start := Time.get_ticks_usec()
		var result := super.nearby_body(x, z, radius)
		costs["body_queries"] = costs.get("body_queries", 0) + Time.get_ticks_usec() - start
		return result

	func nearby_round(from: Vector3, to: Vector3) -> Array:
		var start := Time.get_ticks_usec()
		var result := super.nearby_round(from, to)
		costs["round_queries"] = costs.get("round_queries", 0) + Time.get_ticks_usec() - start
		return result


class ProfileAi extends WarAi:
	var costs := {}

	func drive(dt: float) -> Dictionary:
		var start := Time.get_ticks_usec()
		var result := super.drive(dt)
		costs["ai"] = costs.get("ai", 0) + Time.get_ticks_usec() - start
		return result


func run(tree: SceneTree) -> int:
	await tree.process_frame
	var presets: Array = range(4)
	var args := OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.is_valid_int():
			presets = [int(arg)]
	var detailed := "--detail" in args
	for preset: int in presets:
		seed(23)
		var generated := WarMapGenerator.generate(23, WarRules.TARGETS[preset])
		var config := generated.duplicate()
		config.erase("map")
		config["preset"] = preset
		config["teams"] = [0]
		var game: Game = ProfileGame.new() if detailed else Game.new()
		tree.root.add_child(game)
		game.set_physics_process(false)
		game.fog_of_war = false
		var start := Time.get_ticks_usec()
		if not game.start({"id": "war:profile", "name": "War profile", "rfm": generated["map"], "war": config}):
			return 1
		var setup_ms := float(Time.get_ticks_usec() - start) / 1000.0
		for node in [game.projectiles, game.turrets, game.troops, game.hazards]:
			node.set_physics_process(false)
		game.fx.set_process(false)
		# Ceasefire keeps the complete roster alive while exercising movement, collisions and rounds.
		game.ceasefire_left = 10000.0
		game.projectiles.truce = true
		game.turrets.truce = true
		game.seats[0].ai = WarAi.new(game, game.seats[0])
		var costs := {}
		if detailed:
			var timed: ProfileGame = game
			timed.costs = costs
			var runtime := ProfileRuntime.new()
			runtime.game = game
			runtime.rules = game.war.rules
			runtime.layout = game.war.layout
			runtime.picks = game.war.picks
			runtime.navigation = game.war.navigation
			runtime.pickers = game.war.pickers
			var depots: Variant = game.war.get("depot_space")
			if depots is Dictionary:
				runtime.set("depot_space", depots)
			runtime.costs = costs
			game.war = runtime
			game.projectiles.nearby_vehicles = runtime.nearby_round
			for seat in game.seats:
				var ai := ProfileAi.new(game, seat)
				ai.costs = costs
				seat.ai = ai
		seed(23)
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
				return 1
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
		var detail_samples := {}
		var trace := HashingContext.new()
		trace.start(HashingContext.HASH_SHA256)
		for frame in 1800:
			costs.clear()
			start = Time.get_ticks_usec()
			game._physics_process(1.0 / 60.0)
			var stamp := Time.get_ticks_usec()
			if detailed:
				costs["game"] = stamp - start
			game.projectiles._physics_process(1.0 / 60.0)
			if detailed:
				costs["rounds"] = Time.get_ticks_usec() - stamp
			stamp = Time.get_ticks_usec()
			game.turrets._physics_process(1.0 / 60.0)
			if detailed:
				costs["turrets"] = Time.get_ticks_usec() - stamp
			stamp = Time.get_ticks_usec()
			game.troops._physics_process(1.0 / 60.0)
			if detailed:
				costs["troops"] = Time.get_ticks_usec() - stamp
			stamp = Time.get_ticks_usec()
			game.hazards._physics_process(1.0 / 60.0)
			if detailed:
				costs["hazards"] = Time.get_ticks_usec() - stamp
			stamp = Time.get_ticks_usec()
			game.fx._process(1.0 / 60.0)
			if detailed:
				costs["fx"] = Time.get_ticks_usec() - stamp
			var elapsed := float(Time.get_ticks_usec() - start) / 1000.0
			if frame % 60 == 0:
				trace.update(var_to_bytes(game._snapshot()))
			var live := game.seats.filter(func(s: Game.Seat) -> bool: return s.vehicle != null and not s.vehicle.is_destroyed()).size()
			max_live = maxi(max_live, live)
			if frame >= 120 and live == WarRules.TARGETS[preset] * 2:
				samples.append(elapsed)
				for key: String in costs:
					if not detail_samples.has(key):
						detail_samples[key] = []
					detail_samples[key].append(float(costs[key]) / 1000.0)
				if frame % Game.SNAPSHOT_EVERY == 0:
					start = Time.get_ticks_usec()
					var raw := var_to_bytes(game._snapshot())
					var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
					snapshot_samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
					packed_size = maxi(packed_size, packed.size())
			await tree.process_frame
		samples.sort()
		snapshot_samples.sort()
		if samples.is_empty() or snapshot_samples.is_empty():
			push_error("The full War roster was not sustained long enough to measure.")
			return 1
		print("WAR_PROFILE target=", WarRules.TARGETS[preset], " max_live=", max_live,
			" full_roster_samples=", samples.size(), " setup_ms=", snappedf(setup_ms, 0.01),
			" physics_p50_ms=", snappedf(samples[samples.size() / 2], 0.01),
			" physics_p95_ms=", snappedf(samples[floori(samples.size() * 0.95)], 0.01),
			" physics_max_ms=", snappedf(samples.back(), 0.01),
			" snapshot_p95_ms=", snappedf(snapshot_samples[floori(snapshot_samples.size() * 0.95)], 0.01),
			" compressed_snapshot_max_bytes=", packed_size,
			" state_trace_sha256=", trace.finish().hex_encode())
		for key: String in detail_samples:
			var values: Array = detail_samples[key]
			values.sort()
			print("WAR_COST target=", WarRules.TARGETS[preset], " part=", key,
				" p50_ms=", snappedf(values[values.size() / 2], 0.01),
				" p95_ms=", snappedf(values[floori(values.size() * 0.95)], 0.01))
		game.free()
		await tree.process_frame
	return 0
