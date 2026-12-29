## The Original graphics (`OriginalArt`): files that aren't the original's are turned down and leave the option off; every
## address read in the program is known for the European build too. With the original's files, in a match on a map of
## our own: every building, plant, wall, gate, bridge, turret, vehicle and wreck has a mesh in every state, in every
## team colour; the ground shows a picture under every cell; the ground, the vehicles and the pad's hatch are the
## original's and nothing of Open Fire's sky or trails is there; a hit turns the vehicle yellow for its 10 ticks; the
## hatch is a hole only while the lift works; the match goes tick for tick as in Open Fire's look; and back in that,
## everything is Open Fire's again.
## Soldiers, rounds, mines, flags, drones, the submarine and every effect have a picture whenever they show one, and as
## many faces fly off a building as its record throws; a fight with all of it leaves nothing of Open Fire's there, and
## plays the same for a guest from what the host sends.
##   Godot --headless --path . --fixed-fps 60 -s tests/original_art_test.gd
extends "res://tests/test_base.gd"

const DT := 1.0 / 60.0


func _initialize() -> void:
	verbose = false
	await process_frame
	_check(not OriginalArt.fits(PackedByteArray(), PackedByteArray()), "no files: turned down")
	var junk := "CCBA".to_ascii_buffer()
	junk.resize(400000)
	_check(not OriginalArt.fits(junk, junk), "files that aren't the original's: turned down")
	_addresses()
	if not OriginalArt.available():
		print("SKIP: the rest needs the original's art (an imported copy or media/art)")
		_finish()
		return
	TileDb.ensure_loaded()
	var plain := await _match(false)
	OriginalArt.forced = OriginalArt.ORIGINAL
	_check(OriginalArt.use(OriginalArt.wanted()) and OriginalArt.in_use(), "picked, and in use")
	_shapes()
	_vehicles()
	_sprites()
	_effects()
	_debris()
	await _fight()
	var original := await _match(true)
	_check(plain == original, "the match goes tick for tick as in Open Fire's look")
	OriginalArt.forced = OriginalArt.OPEN_FIRE
	_check(not OriginalArt.use(OriginalArt.wanted()), "and off again")
	var v := Models.vehicle("tank", 0)
	_check(not v is OriginalVehicle, "with Open Fire's own models back")
	v.free()
	_finish()


## The European discs' build has everything somewhere else: each address the code knows needs its European one.
func _addresses() -> void:
	var used: Array = [OriginalShapes.BUILDING_TABLE, OriginalShapes.TILE_TABLE, OriginalShapes.VEHICLE_DEFS, OriginalShapes.TWO_FACE_DRAW,
		OriginalShapes.JITTER_HOOK, OriginalShapes.TANK_TURRET, OriginalShapes.ROTOR_BLADE, OriginalShapes.HELI_SHADOW, OriginalShapes.ROTOR_SHADOW,
		OriginalShapes.ROTOR_BLADE_SHADOW, OriginalShapes.DRONE, OriginalShapes.DRONE_SHADOW, OriginalShapes.AMMO_DEBRIS, OriginalArt.HOUSE_DRAW, OriginalArt.LEAVES_DRAW]
	used += OriginalShapes.TURRET_HEADS.values() + OriginalShapes.BRIDGE_STUBS.values() + OriginalArt.GATE_HALVES.keys()
	for va: int in used:
		_check(OriginalShapes.EUROPEAN.has(va), "0x%X: where the European build has it" % va)
	var there := {}
	for va: int in OriginalShapes.EUROPEAN.values():
		there[va] = true
	_check(there.size() == OriginalShapes.EUROPEAN.size(), "no two at one European address")


func _drawn(mesh: Mesh) -> bool:
	return mesh != null and mesh.get_surface_count() > 0


## Every tile on a map of its own, in its three stages.
func _shapes() -> void:
	var map := RfmMap.blank()
	for t in TileDb.tiles:
		var id := int(t["id"])
		map.set_tile(4 + (id % 16) * 4, 4 + (id / 16) * 4, id)
	var w := MapWorld.new()
	w.load_rfm(map)
	for t in TileDb.tiles:
		var id := int(t["id"])
		var at := Vector2i(4 + (id % 16) * 4, 4 + (id / 16) * 4)
		for stage in 3:
			if stage > 0:
				if t.get("shape") == null:
					break
				w.set_stage(at.x, at.y, stage)
			_check(OriginalArt.ground_class(w, at.x, at.y) in range(OriginalArt.GROUND_CLASSES), "tile %d, stage %d: ground" % [id, stage])
			# (a gate and a bridge are drawn apart, a wall in ruins is all ground)
			if t.get("shape") == null or t.get("item") == "gate" or str(t["shape"]).begins_with("BNO_BRIGE") or (t.get("item") == "wall" and stage == 2):
				continue
			_check(_drawn(OriginalArt.prop(w, at.x, at.y)), "%s (tile %d), stage %d: a mesh" % [t["shape"], id, stage])
	for team in 2:
		_check(_drawn(OriginalArt.turret_head(team)), "team %d: a turret's head" % team)
		for shape in ["BNO_GATE_H", "BNO_GATE_V"]:
			for px in 16:
				_check(_drawn(OriginalArt.gate(shape, team, px)), "%s, team %d, open %d px" % [shape, team, px])
		for side in [-1.0, 1.0]:
			_check(_drawn(OriginalArt.pad_door(team, side)), "team %d: the hatch's halves" % team)
		_check(_drawn(OriginalArt.pad_deck(team)), "team %d: the lift's deck" % team)
	for ew in [true, false]:
		_check(_drawn(OriginalArt.bridge_deck(ew)), "a bridge's deck")
		_check(_drawn(OriginalArt.bridge_stub(ew, true, true)) and _drawn(OriginalArt.bridge_stub(ew, true, false)) and _drawn(OriginalArt.bridge_stub(ew, false, true)), "a broken bridge's stubs")
	_check(_drawn(OriginalArt.pad_lip()) and _drawn(OriginalArt.pad_light()), "the hatch's edge and light")


func _vehicles() -> void:
	var before := TeamPalette.chosen()
	for choice in [[0, 1], [2, 3], [4, 5], [6, 7]]:
		TeamPalette.use(choice)
		Models.forget_meshes()
		for kind: String in Game.KINDS:
			for team in 2:
				var v := Models.vehicle(kind, team)
				_check(v is OriginalVehicle, "%s: the original's" % kind)
				for part in ["Hull", "Shadow"]:
					_check(_drawn((v.get_node(part) as MeshInstance3D).mesh), "%s, colours %s: %s" % [kind, choice, part])
				_check(_drawn(Models.vehicle_wreck(kind, team)), "%s, colours %s: a wreck" % [kind, choice])
				v.free()
	TeamPalette.use(before)
	Models.forget_meshes()


## Everything that is little more than a picture, in the original's colours and in others.
func _sprites() -> void:
	var before := TeamPalette.chosen()
	for choice in [[0, 1], [1, 0], [2, 3]]:
		TeamPalette.use(choice)
		Models.forget_meshes()
		for team in 2:
			var who := "colours %s, team %d" % [choice, team]
			for frame in 10:
				for turn in 8:
					_check(_drawn(OriginalSprites.soldier(team, turn * TAU / 8.0, frame)), "%s: a soldier facing %d/8, picture %d" % [who, turn, frame])
			for frame in range(10, 21):
				_check(_drawn(OriginalSprites.swimmer(team, frame)), "%s: a swimmer, picture %d" % [who, frame])
			for kind in OriginalSprites.BODY_KINDS:
				_check(_drawn(OriginalSprites.body(team, kind)), "%s: a dead man, %d" % [who, kind])
			for frame in OriginalSprites.FLAG_FRAMES:
				for carried in [false, true]:
					_check(_drawn(OriginalSprites.flag(team, frame, carried)), "%s: its flag, picture %d, carried %s" % [who, frame, carried])
			for part in ["Body", "Gun", "Rotor"]:
				_check(_drawn(OriginalSprites.drone(part, team)), "%s: a drone's %s" % [who, part])
			for weapon: String in Projectiles.DEFS.keys() + ["submarineMissile"]:
				var kind := OriginalSprites.round_kind(weapon)
				for frame in OriginalSprites.round_frames(kind):
					_check(_drawn(OriginalSprites.round_mesh(kind, team, frame)), "%s: a %s, picture %d" % [who, weapon, frame])
				_check(_drawn(OriginalSprites.round_shadow(kind)), "%s: its shadow" % weapon)
	TeamPalette.use(before)
	Models.forget_meshes()
	for state in 3:
		_check(_drawn(OriginalSprites.mine(state)), "a mine, %d" % state)
	for frame in OriginalSprites.SUBMARINE_FRAMES:
		_check(_drawn(OriginalSprites.submarine(frame)), "the submarine, picture %d" % frame)
	_check(_drawn(OriginalSprites.drone_shadow()), "a drone's shadow")
	# A flag flies round pictures 4 to 9, and at rest runs on to hang.
	var frame := 0.0
	var seen := {}
	for i in 600:
		frame = OriginalSprites.flag_step(frame, true)
		if i > 60:
			seen[int(frame)] = true
	_check(seen.size() == 6 and seen.has(4) and seen.has(9), "a flying flag's pictures (%s)" % [seen.keys()])
	for i in 60:
		frame = OriginalSprites.flag_step(frame, false)
	_check(frame == 0.0, "at rest it hangs")


## Every record there is, whichever of its variants is drawn, shows something from its first tick on, but for the one of a
## plant run over, which only throws its pieces; and every one the game asks for is there.
func _effects() -> void:
	var records := OriginalFx.records()
	_check(records.size() > 25, "%d records" % records.size())
	for name: String in records:
		var r: Dictionary = records[name]
		for id in 8:
			var shown := []
			for tick in int(r["ticks"]):
				if _drawn(OriginalFx.picture(name, id, int(1.0 + float(r["rate"]) * tick))):
					shown.append(tick)
			_check(shown.is_empty() if name == "b44d9d0" else ((shown.size() > 10 or shown.size() == int(r["ticks"])) and shown == range(shown.size())), "%s, variant %d: shown on ticks %s" % [name, id, shown])
	for l: Array in OriginalFx.LAUNCHES.values():
		_check(records.has(l[0]), "%s is there" % l[0])
	for b: Dictionary in Fx.destruction()["buildings"].values():
		_check(records.has(b["effect"]) and (b.get("crush") == null or records.has(b["crush"])), "a building's %s is there" % b["effect"])


## What flies off a building: a face for each piece its record throws (data/destruction.json).
func _debris() -> void:
	for shape: String in Fx.destruction()["buildings"]:
		var b: Dictionary = Fx.destruction()["buildings"][shape]
		if b["debrisRow"] == null:
			continue
		var faces := OriginalArt.pieces(shape, 0)
		_check(faces.map(func(f: Dictionary) -> int: return f["class"]) == b["pieces"].map(func(p: Array) -> int: return int(p[0])), "%s: %d faces for %d pieces" % [shape, faces.size(), b["pieces"].size()])
	for what in ["helicopter", "drone"]:
		_check(OriginalArt.pieces(what, 1).size() > 3, "a %s flies apart" % what)


## A fight with everything in it, and a guest's shots, soldiers, hazards and effects beside it.
func _fight() -> void:
	var game := _arena()
	var fx := game.fx
	var there := Fx.new()
	game.add_child(there)
	there.surface_at = fx.surface_at
	var sent: Array[String] = []
	var got: Array[String] = []
	fx.played.connect(func(kind: String, at: Vector3, s: float) -> void:
		sent.append(kind)
		there.play(kind, at, s))
	there.played.connect(func(kind: String, _at: Vector3, _s: float) -> void: got.append(kind))
	var projectiles := Projectiles.new()
	var troops := Troops.new()
	var hazards := Hazards.new()
	for n: Node3D in [projectiles, troops, hazards]:
		n.set("remote", true)
		game.add_child(n)
	projectiles.setup(game.world, there)
	troops.setup(game.world, projectiles)
	hazards.setup(game.world, projectiles, there, game.turrets, 0)
	game.hazards.set_physics_process(true)
	var v := game.seats[0].vehicle
	var here := Vector2(v.x, v.z)
	for i in 5:
		game.troops._spawn(here + Vector2(8 + i, 6), i % 2, i * 1.1)
	game.hazards._spawn_drone(v)
	game.hazards._sub = {"pos": here + Vector2(-14, 10), "t": 0.0, "phase": "surfacing", "target": v, "node": game.hazards._submarine_node(), "missile": {}, "heading": 0.0}
	game.hazards.add_child(game.hazards._sub["node"])
	game.projectiles._add_mine(here + Vector2(3, -12), 1, Projectiles.MINE_ARM_SEC)
	var weapons: Array = Projectiles.DEFS.keys()
	var flew := {}
	var surfaced := false
	var missile := false
	for i in 420:
		if i % 20 == 0:
			var weapon: String = weapons[int(i / 20) % weapons.size()]
			var turn := i * 0.3
			game.projectiles.spawn({"weapon": weapon, "origin": Vector3(v.x, 1.0, v.z), "dir": Vector2(sin(turn), cos(turn)), "team": 0, "shooter": v})
		if i == 200:
			fx.break_up(MapWorld.to_3d(v.x + 5, v.z), "helicopter", 1, 0.7)
			fx.sink(MapWorld.to_3d(v.x - 5, v.z))
			game.hazards._strike_drone(Vector3(game.hazards._drones[0]["pos"].x, Hazards.DRONE_ALTITUDE, game.hazards._drones[0]["pos"].y), 2.0, 100.0)
			game.troops._kill(game.troops._troops[0])
		await physics_frame
		projectiles.apply_state(game.projectiles.export_state(), DT)
		troops.apply_state(game.troops.export_state())
		hazards.apply_state(game.hazards.export_state())
		for pair in [[game.projectiles._shots.map(func(s: Dictionary) -> Node: return s["node"]), "a shot"], [projectiles._remote_nodes.values(), "a guest's shot"]]:
			for node: Node in pair[0]:
				_check(node is OriginalRound and _drawn((node as OriginalRound).mesh), "%s is the original's" % pair[1])
				flew[pair[1]] = true
		for list: Array in [game.hazards._drones, hazards._drones]:
			for d: Dictionary in list:
				_check(d["node"] is OriginalDrone, "a drone is the original's")
		surfaced = surfaced or (not hazards._sub.is_empty() and _drawn((hazards._sub["node"] as MeshInstance3D).mesh))
		missile = missile or (hazards._sub.has("mnode") and hazards._sub["mnode"] is OriginalRound)
		if i == 210:
			_check(game.troops._bodies.size() == 1 and troops._bodies.size() == 1, "a dead man lies there, for the guest too")
		if i == 100:
			for t in game.troops._troops + troops._troops:
				_check(_drawn((t["node"] as MeshInstance3D).mesh), "a soldier is the original's")
			_check(troops._troops.size() == game.troops._troops.size() and troops._troops.size() > 0, "the guest has the soldiers too")
			_check(game.projectiles._mines.size() == 1 and _drawn((game.projectiles._mines[0]["node"] as MeshInstance3D).mesh) and _drawn((projectiles._mines[0]["node"] as MeshInstance3D).mesh), "a mine, and the guest's")
	_check(flew.size() == 2, "shots flew, the guest's too")
	_check(surfaced and missile, "the submarine came up and fired, for the guest too")
	_check(sent.size() > 15 and sent == got, "all of the host's %d effects play the same for a guest (%d)" % [sent.size(), got.size()])
	var names := sent.map(func(k: String) -> String: return k.split(":")[0])
	for kind in ["explosion", "breakup", "sink", "muzzle"]:
		_check(kind in names, "a %s among them" % kind)
	for i in 400:
		await physics_frame
	_check(fx.debris_count() == 0 and there.debris_count() == 0, "the pieces are gone after a while (%d, %d)" % [fx.debris_count(), there.debris_count()])
	game.queue_free()
	await process_frame


## A match on a map of our own, with a tank driven the same way whatever the look. Returns where it was every tick.
func _match(original: bool) -> Array:
	var game := _arena()
	var seat: Game.Seat = game.seats[0]
	var v := seat.vehicle
	var pad := game.world.cell_at(seat.pad.x, seat.pad.y)
	if original:
		_check(game.terrain._ground != null and game.get_node_or_null("Sky") == null, "the original's ground, and no clouds over it")
		_check(v._original != null and v._recoil == 0.0, "the vehicle is the original's")
		_check(TerrainView.water_y() == 0.0, "the sea is as flat as the land")
		_check(game.terrain._ground.shown(pad.x, pad.y) != OriginalArt.PIT, "the hatch is shut")
		game.terrain.set_pad_lift(seat.pad, 6.0, 2.0)
		_check(game.terrain._ground.shown(pad.x, pad.y) == OriginalArt.PIT, "a hole while the lift works")
		game.terrain.set_pad_lift(seat.pad, 0.0, -1.0)
		_check(game.terrain._ground.shown(pad.x, pad.y) != OriginalArt.PIT, "and shut again")
	else:
		_check(game.terrain._ground == null and v._original == null, "Open Fire's own look: none of the original's")
	v.set_physics_process(false)
	seat.state = Game.State.DRIVING
	v.rising = 0.0
	v.x = seat.pad.x + 6.0
	v.z = seat.pad.y
	v.heading = 1.2
	var track := []
	for i in 240:
		v.tick(DT, {"throttle": 1.0, "steer": 0.4 if i % 80 < 30 else -0.2, "turret": 0.5, "primary": i % 50 == 10})
		track.append([v.x, v.z, v.heading, v.turret_yaw, v.health])
	_check(Vector2(track[0][0], track[0][1]).distance_to(Vector2(track[-1][0], track[-1][1])) > 4.0, "the tank drove off (%s → %s)" % [track[0], track[-1]])
	if original:
		var hull := v._original.get_node("Hull") as MeshInstance3D
		v.tick(DT, {})
		var usual := hull.mesh
		v.take_damage(100.0)
		v.tick(DT, {})
		_check(hull.mesh != usual, "a hit turns it yellow")
		for i in 12:
			v.tick(DT, {})
		_check(hull.mesh == usual, "for 10 ticks")
	game.queue_free()
	await process_frame
	return track


## A match on a map of our own, a tank just deployed.
func _arena() -> Game:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var tree := -1
	for t in TileDb.tiles:
		if t.get("shape") == "BNO_PALM_1S" and tree < 0:
			tree = int(t["id"])
	for row in range(56, 72):
		for col in range(26, 44, 3):
			arena.set_tile(col, row, tree)
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	game.deploy(game.seats[0], "tank")
	return game
