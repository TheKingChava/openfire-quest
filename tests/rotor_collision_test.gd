## Godot --headless --path . -s tests/rotor_collision_test.gd
extends "res://tests/test_base.gd"


func _initialize() -> void:
	await process_frame
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	OriginalArt.use(false)
	await _exercise(arena, false)
	if OriginalArt.use(true):
		await _exercise(arena, true)
	else:
		print("SKIP Original graphics: imported artwork unavailable")
	OriginalArt.use(false)
	_finish()


func _exercise(arena: RfmMap, original: bool) -> void:
	var label := "Original" if original else "Open Fire"
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.start({"id": "custom:rotor", "name": "Rotor", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	for seat in game.seats:
		game.deploy(seat, "helicopter")
		var v: Vehicle = seat.vehicle
		v.rising = 0.0
		v.altitude = Vehicle.HELI_CRUISE_ALTITUDE
		v._rotor_speed = 4.0
		v.rotor_unfold = 1.0
		v.x = 100.0
		v.z = 100.0
		if seat.view:
			seat.view.free()
			seat.view = null
	for same_team in [true, false]:
		game.seats[0].vehicle.team = 0
		game.seats[1].vehicle.team = 0 if same_team else 1
		game.mode = Game.Mode.CLIENT
		game.online_suspended = true
		game._physics_process(1.0 / 60.0)
		_check(not game.seats[0].vehicle.is_destroyed() and not game.seats[1].vehicle.is_destroyed(),
			label + ": client overlapping helicopters survive")
		game.mode = Game.Mode.HOST
		game.online_suspended = false
		game._physics_process(1.0 / 60.0)
		_check(not game.seats[0].vehicle.is_destroyed() and not game.seats[1].vehicle.is_destroyed(),
			label + (": friendly" if same_team else ": enemy") + " overlapping helicopters survive on host")
		var snapshot := game._snapshot()
		_check(snapshot["seats"][0]["v"]["h"] > 0.0 and snapshot["seats"][1]["v"]["h"] > 0.0,
			label + ": host snapshot retains both helicopters")
	var victim: Vehicle = game.seats[0].vehicle
	game.seats[1].vehicle.x = 150.0
	var effects: Array[String] = []
	game.fx.played.connect(func(kind: String, _at: Vector3, _scale: float) -> void: effects.append(kind))
	var h := game.hazards
	var missile := h._missile_node()
	h.add_child(missile)
	h.vehicles = [victim]
	h._sub = {"target": victim, "missile": {"pos": Vector3(victim.x, victim.altitude + 0.6, victim.z),
		"yaw": 0.0, "pitch": 0.0, "life": 10.0, "node": missile, "trail": 1.0}}
	h._tick_missile(0.0)
	_check(victim.is_destroyed() and game.seats[0].state == Game.State.DEAD, label + ": submarine missile still destroys helicopter")
	_check(effects.count("big:deathTank") == 1, label + ": submarine hit plays helicopter explosion")
	var before := victim.altitude
	victim.tick(1.0 / 60.0, {})
	_check(victim.altitude < before, label + ": submarine-hit wreck falls")
	for i in 180:
		victim.tick(1.0 / 60.0, {})
	_check(effects.filter(func(kind: String) -> bool: return kind.begins_with("breakup:helicopter:")).size() == 1,
		label + ": submarine-hit wreck breaks up on the ground")
	h._sub.clear()
	game.queue_free()
	await process_frame
