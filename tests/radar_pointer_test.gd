## The radar's pointer to the other player (`Minimap.pointer`), by the original's code and tables (`sub_41A3F0`): each
## vehicle's range to the pixel, the eight arrows' directions, a look every 61 ticks. In a two-player match both radars
## get the crosshair when the two are in range, each by its own vehicle's range; out of range the arrow points the right
## way; it goes when the other's vehicle is lost; a drone beside a vehicle brings up nothing, and the jeep has none.
##   Godot --headless --path . --fixed-fps 60 -s tests/radar_pointer_test.gd
extends "res://tests/test_base.gd"

const PX := 1.0 / 8.0  # an original px in world units


func _initialize() -> void:
	_ranges()
	_looks()
	await _match()
	_finish()


func _ranges() -> void:
	for kind: String in ["tank", "asv", "helicopter"]:
		var at := Vector2(12, -30)
		var near: Vector2 = {"tank": Vector2(432, 432), "asv": Vector2(528, 464), "helicopter": Vector2(256, 256)}[kind]
		var inside := 0
		var outside := 0
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				inside += int(Minimap.point(kind, at, at + near * Vector2(x, y) * PX) == Minimap.IN_RANGE)
				outside += int(Minimap.point(kind, at, at + (near + Vector2(1, 0)) * Vector2(x, y) * PX) != Minimap.IN_RANGE)
				outside += int(Minimap.point(kind, at, at + (near + Vector2(0, 1)) * Vector2(x, y) * PX) != Minimap.IN_RANGE)
		_check(inside == 4 and outside == 8, "%s: in range up to %d × %d px, and no further" % [kind, near.x, near.y])
		var ways := []
		for i in 8:
			var turn := i / 8.0 * TAU  # from north, clockwise; north is up the y axis
			for off: float in [-0.06, 0.0, 0.06]:
				ways.append(Minimap.point(kind, at, at + Vector2(sin(turn + off * TAU), cos(turn + off * TAU)) * 300.0))
		_check(ways == range(24).map(func(i: int) -> int: return floori(i / 3.0)), "%s: each arrow has an eighth of the circle (%s)" % [kind, ways])
		_check(Minimap.point(kind, at, Vector2.INF) == Minimap.NO_ONE, "%s: nobody out, nothing shown" % kind)
	_check(Minimap.point("jeep", Vector2.ZERO, Vector2.ONE) == Minimap.NO_ONE, "the jeep has no radar")


func _looks() -> void:
	var radar := Minimap.new()
	radar.aim("tank", Vector2.ZERO, Vector2(0, 200))
	_check(radar.pointer == 0, "the first look is at once")
	var ticks := 0
	while radar.pointer != Minimap.IN_RANGE and ticks < 200:
		radar.aim("tank", Vector2.ZERO, Vector2.ONE)
		ticks += 1
	_check(ticks == 61, "the next one 61 ticks on (%d)" % ticks)
	radar.stop_aiming()
	_check(radar.pointer == Minimap.NO_ONE, "nothing while no vehicle is out")
	radar.free()


func _match() -> void:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	game.input_source = func(_seat: Game.Seat) -> Dictionary: return {}
	var a: Game.Seat = game.seats[0]
	var b: Game.Seat = game.seats[1]
	await _deploy(game, a, "tank", Vector2(0, 0))
	game.hazards._spawn_drone(a.vehicle)
	game.hazards._drones[0]["pos"] = Vector2(3, 3)
	await _ticks(130)
	_check(game.hazards._drones.size() == 1 and a.view.minimap.pointer == Minimap.NO_ONE, "a drone close by, the other player in the bunker: nothing")
	(game.hazards._drones[0]["node"] as Node3D).free()
	game.hazards._drones.clear()

	await _deploy(game, b, "helicopter", Vector2(40, 0))  # 320 px east: in the tank's range, not in the helicopter's
	await _ticks(130)
	_check(a.view.minimap.pointer == Minimap.IN_RANGE, "the tank has the helicopter in its range: the crosshair")
	_check(b.view.minimap.pointer == 6, "the helicopter, with its shorter range, an arrow west (%d)" % b.view.minimap.pointer)
	_check(not a.view.minimap.scope and b.view.minimap.scope, "the helicopter's is the round scope's")
	_put(b, Vector2(20, 0))
	await _ticks(130)
	_check(a.view.minimap.pointer == Minimap.IN_RANGE and b.view.minimap.pointer == Minimap.IN_RANGE, "nearer: a crosshair for both")
	_put(b, Vector2(-100, 100))
	await _ticks(130)
	_check(a.view.minimap.pointer == 7 and b.view.minimap.pointer == 3, "far apart: north-west and south-east (%d, %d)" % [a.view.minimap.pointer, b.view.minimap.pointer])

	b.vehicle.take_damage(9999.0, true)
	await _ticks(70)
	_check(a.view.minimap.pointer == Minimap.NO_ONE and b.view.minimap.pointer == Minimap.NO_ONE, "the helicopter lost: nothing on either")
	game.queue_free()
	await process_frame


func _deploy(game: Game, seat: Game.Seat, kind: String, at: Vector2) -> void:
	game.deploy(seat, kind)
	seat.vehicle.rising = 0.0
	_put(seat, at)
	await _ticks(2)


func _put(seat: Game.Seat, at: Vector2) -> void:
	seat.vehicle.x = at.x
	seat.vehicle.z = at.y


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
