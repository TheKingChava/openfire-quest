## Idle-punishment drones (`Hazards`, original `sub_432ED0` / `sub_433400`): the barrel has to slew onto the target
## before a drone fires, so one hovering right over a tank can't hit it; the cap counts drones per target; a drone
## never spawns inside the other player's box. While drones fly their hum plays (`Game._hold_loops`), heard from the
## nearest, and stops when none is left.
##   Godot --headless --path . --fixed-fps 60 -s tests/drone_test.gd
extends "res://tests/test_base.gd"

func _drone_shots(game: Game) -> int:
	return game.projectiles._shots.filter(func(s) -> bool: return s["weapon"] == "droneShot").size()


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var game := Game.new()
	root.add_child(game)
	game.start(entries.filter(func(m) -> bool: return m["id"] == "2player_l1_rfmap101")[0], Game.Mode.HOTSEAT)
	game.troops.set_physics_process(false)
	var a := game.seats[0]
	var b := game.seats[1]
	for s in [a, b]:
		s.local = false
		game.deploy(s, "tank")
		s.vehicle.rising = 0.0
		s.state = Game.State.DRIVING
	await physics_frame
	var h := game.hazards
	h.set_physics_process(false)
	h.vehicles = [a.vehicle, b.vehicle]
	var t := a.vehicle

	# Hovering right over the tank: the barrel can't reach that far down, so no shot.
	h._spawn_drone(t)
	var d: Dictionary = h._drones[-1]
	d["pos"] = Vector2(t.x, t.z) + Vector2(0.0, 4.2)
	for i in 30:
		d["heading"] = atan2(t.x - d["pos"].x, t.z - d["pos"].y)
		h._try_fire(d, t, Vector2(t.x, t.z) - d["pos"], 1.0 / 60.0)
	_check(_drone_shots(game) == 0, "a drone just above its target holds fire (barrel out of reach)")

	# At 8 wu the tank is 35° down: past the barrel's 28° while the drone hovers level.
	d["pos"] = Vector2(t.x, t.z) + Vector2(0.0, 8.0)
	d["pitch"] = 0.0
	for i in 60:
		d["heading"] = atan2(t.x - d["pos"].x, t.z - d["pos"].y)
		h._try_fire(d, t, Vector2(t.x, t.z) - d["pos"], 1.0 / 60.0)
	_check(_drone_shots(game) == 0, "a level (hovering) drone can't hit a ground target 8 wu off")

	# Nose-down at full speed it reaches: the barrel slews over a few ticks, then it fires.
	d["pitch"] = Hazards.BODY_PITCH_MAX
	d["barrel_pitch"] = -Hazards.BARREL_PITCH_MAX
	d["cooldown"] = 0.0
	h._try_fire(d, t, Vector2(t.x, t.z) - d["pos"], 1.0 / 60.0)
	_check(_drone_shots(game) == 0, "the barrel must arrive before the first shot")
	for i in 60:
		d["heading"] = atan2(t.x - d["pos"].x, t.z - d["pos"].y)
		h._try_fire(d, t, Vector2(t.x, t.z) - d["pos"], 1.0 / 60.0)
	_check(_drone_shots(game) > 0, "then it fires")

	# Cap 1: tank A already has its drone; B idling still gets one of its own.
	h.cap = 1
	b.vehicle.x = t.x + 200.0
	b.vehicle.z = t.z
	var before: int = h._drones.size()
	h._idle[t] = {"tile": game.world.cell_at(t.x, t.z), "sec": 10.0}
	h._idle[b.vehicle] = {"tile": game.world.cell_at(b.vehicle.x, b.vehicle.z), "sec": 10.0}
	h._spawn_idle_drones(0.0)
	_check(h._drones.size() == before + 1 and h._drones[-1]["target"] == b.vehicle, "the cap counts drones per target")

	# Spawn points stay out of the other player's box.
	b.vehicle.x = t.x + 40.0
	var ok := true
	for i in 200:
		var n: int = h._drones.size()
		h._spawn_drone(t)
		if h._drones.size() > n and Hazards._in_spawn_box(h._drones[-1]["pos"], b.vehicle):
			ok = false
	_check(ok, "no drone spawns inside the other player's box")

	# The hum, with the players made to play (a headless run is silent): one loop while any drone flies.
	if FileAccess.file_exists(GamePaths.sound_dir().path_join("wav/DRONE.wav")) and Progress.setting("sound", true):
		game.audio._audible = true
		game._update_ears()
		game._hold_loops(true)
		game.audio._process(1.0 / 60.0)
		var hum: SoundMix.Voice = game.audio._held.get("drones")
		_check(hum != null and hum.channel >= 0 and hum.gain_left > 0 and game.audio._playing.has(hum),
			"the drones hum, heard from the nearest (gain %d)" % (hum.gain_left if hum else -1))
		_check(game.audio.is_holding("engine:0") and game.audio.is_holding("engine:1"), "both tanks' treads run")
		for drone in h._drones:
			(drone["node"] as Node).queue_free()
		h._drones.clear()
		game._hold_loops(true)
		game.audio._process(1.0 / 60.0)
		_check(not game.audio.is_holding("drones") and hum != null and hum.ended, "with no drone left the hum stops")
		game.audio._audible = false  # nothing starts again while the game runs on below
		game._hold_loops(false)
		game.audio._process(1.0 / 60.0)
		await Audio.let_go(self)
	else:
		print("(no sound files here, or sound is off: the hum wasn't checked)")

	_test_submarine(game)
	game.queue_free()
	await process_frame
	Audio._streams.clear()  # the shared cache would outlive the engine's check for leaks
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)


func _test_submarine(game: Game) -> void:
	var map := RfmMap.new()
	map.tiles.resize(MapWorld.COLS * MapWorld.ROWS)
	map.tiles.fill(MapGenerator.DEEP_ID)
	for row in range(24, 96):
		for col in range(24, 96):
			map.tiles[row * MapWorld.COLS + col] = 0
	for row in range(60, 68):
		for col in range(60, 68):
			map.tiles[row * MapWorld.COLS + col] = MapGenerator.DEEP_ID
	for row in range(64):
		map.tiles[row * MapWorld.COLS + 64] = 20
	var world := MapWorld.new()
	world.load_rfm(map)
	var h := game.hazards
	h.world = world
	h._build_deep_sea()
	var sea := world.cell_center(8, 40)
	var land := world.cell_center(30, 30)
	var shallow := world.cell_center(64, 10)
	var lake := world.cell_center(62, 62)
	var heli := Vehicle.new()
	heli.set_physics_process(false)
	heli.kind = "helicopter"
	heli.health = 100.0
	heli.altitude = 5.0
	heli.x = sea.x
	heli.z = sea.y
	h.vehicles = [heli]
	_check(not h._out_of_bounds(heli) and world.water_level(sea.x, sea.y) == 2 and h._over_deep_sea(heli),
		"surrounding deep sea qualifies inside the map boundary")
	h._update_submarine(9.0)
	_check(h._sub.is_empty(), "a helicopter has ten seconds to leave surrounding deep sea")
	heli.x = land.x
	heli.z = land.y
	h._update_submarine(0.0)
	_check(h._heli_sea[heli] == 0.0, "flying over land resets the continuous sea timer")
	heli.x = sea.x
	heli.z = sea.y
	h._update_submarine(9.0)
	heli.x = shallow.x
	heli.z = shallow.y
	h._update_submarine(0.0)
	_check(world.water_level(shallow.x, shallow.y) == 1 and h._heli_sea[heli] == 0.0,
		"actual shallow water resets the timer, even in surrounding sea")
	heli.x = lake.x
	heli.z = lake.y
	h._update_submarine(20.0)
	_check(world.water_level(lake.x, lake.y) == 2 and h._sub.is_empty() and h._heli_sea[heli] == 0.0,
		"an inland deep lake joined to the sea only by a shallow river never triggers the submarine")
	heli.x = sea.x
	heli.z = sea.y
	h._update_submarine(9.0)
	heli.health = 0.0
	h._update_submarine(0.0)
	_check(not h._heli_sea.has(heli), "death clears the helicopter's sea timer")
	heli.free()
	heli = Vehicle.new()
	heli.set_physics_process(false)
	heli.kind = "helicopter"
	heli.health = 100.0
	heli.altitude = 5.0
	heli.x = sea.x
	heli.z = sea.y
	h.vehicles = [heli]
	h._update_submarine(10.0)
	_check(h._sub.is_empty() and h._heli_sea.size() == 1, "a replacement vehicle starts a fresh timer; exactly ten seconds does not trigger")
	h._update_submarine(0.01)
	_check(not h._sub.is_empty() and h._sub["target"] == heli, "more than ten continuous seconds summons the submarine")
	var guest := Hazards.new()
	root.add_child(guest)
	guest.set_physics_process(false)
	guest.remote = true
	guest.apply_state(h.export_state())
	_check(not guest._sub.is_empty() and guest._sub["pos"] == h._sub["pos"], "the surfaced submarine replicates to a guest")
	h._update_submarine(Hazards.SUB_SURFACE_TIME + Hazards.SUB_FIRE_DELAY + 0.01)
	_check(not h._sub["missile"].is_empty(), "the existing submarine launches its homing missile after surfacing")
	guest.apply_state(h.export_state())
	_check(guest._sub.has("mnode"), "the submarine missile replicates to a guest")
	h._sub["missile"]["pos"] = Vector3(heli.x, heli.altitude + 0.6, heli.z)
	h._tick_missile(0.0)
	_check(heli.is_destroyed(), "the submarine missile shoots down the helicopter")
	h._update_submarine(0.0)
	h._update_submarine(Hazards.SUB_SURFACE_TIME + 0.01)
	heli.free()
	var tank := Vehicle.new()
	tank.set_physics_process(false)
	tank.kind = "tank"
	tank.health = 100.0
	tank.x = MapWorld.HALF + 1.0
	h.vehicles = [tank]
	h._update_submarine(Hazards.SUB_DWELL - 0.01)
	_check(h._sub.is_empty(), "other vehicles retain their four-second boundary grace period")
	h._update_submarine(0.01)
	_check(not h._sub.is_empty() and h._sub["target"] == tank, "other vehicles still summon the submarine beyond the map boundary")
	var other := Vehicle.new()
	other.set_physics_process(false)
	other.kind = "asv"
	other.health = 100.0
	other.x = MapWorld.HALF + 1.0
	h.vehicles.append(other)
	h._edge[other] = 2.0
	h._update_submarine(1.0)
	_check(h._edge[other] == 2.0, "other vehicles retain their paused boundary timers while the submarine is occupied")
	guest.apply_state({"s": []})
	guest.vehicles = [tank]
	guest._update_submarine(20.0)
	_check(guest._sub.is_empty() and guest._edge.is_empty(), "a remote guest never runs submarine timers or spawns its own attacker")
	guest.free()
	other.free()
	tank.free()
	h.vehicles.clear()
