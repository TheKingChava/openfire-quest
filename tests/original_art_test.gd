## The Original graphics (`OriginalArt`): files that aren't the original's are turned down and leave the option off; every
## address read in the program is known for the European build too. With the original's files, in a match on a map of
## our own: every building, plant, wall, gate, bridge, turret, vehicle and wreck has a mesh in every state, in every
## team colour; the ground shows a picture under every cell; the ground, the vehicles and the pad's hatch are the
## original's and nothing of Open Fire's sky or trails is there; a hit turns the vehicle yellow for its 10 ticks; the
## hatch is a hole only while the lift works; the match goes tick for tick as in Open Fire's look; and back in that,
## everything is Open Fire's again.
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
		OriginalShapes.ROTOR_BLADE_SHADOW, OriginalArt.HOUSE_DRAW, OriginalArt.LEAVES_DRAW]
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


## A match on a map of our own, with a tank driven the same way whatever the look. Returns where it was every tick.
func _match(original: bool) -> Array:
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
	var seat: Game.Seat = game.seats[0]
	game.deploy(seat, "tank")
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
