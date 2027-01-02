## Shared navigation, staggered planning; normal Vehicle controls and weapon rules.
class_name WarAi
extends AiPlayer

var _war_think := 0.0
var _war_repath := 0.0
var _war_route: Array[Vector2] = []
var _war_goal := Vector2.INF
var _war_aim := Vector2.INF
var _war_last := Vector2.INF
var _war_stuck := 0.0
var _war_reverse := 0.0
var _war_supply := false


func _init(p_game: Game, p_seat: Game.Seat) -> void:
	super(p_game, p_seat, 1)
	_war_think = float(seat.slot % 15) / 60.0
	_war_repath = float(seat.slot % 72) / 60.0


func prepare() -> void:
	pass


func _on_cell_changed(_col: int, _row: int) -> void:
	pass


func pool_pick(_dt: float) -> int:
	if seat.pool_light < MotorPool.LIT:
		return -1
	for offset in WarRules.SPAWNS:
		var point := (seat.slot + offset) % WarRules.SPAWNS
		if not game.war.available(seat, point):
			continue
		for kind_offset in Game.KINDS.size():
			var kind: String = Game.KINDS[(seat.slot + seat.deploys + kind_offset) % Game.KINDS.size()]
			if int(seat.lives.get(kind, 0)) > 0:
				game.war.select(seat, point)
				return Game.KINDS.find(kind)
	return -1


func drive(dt: float) -> Dictionary:
	_vehicle = seat.vehicle
	if _vehicle == null or _vehicle.is_destroyed():
		return {}
	var here := Vector2(_vehicle.x, _vehicle.z)
	_war_think -= dt
	_war_repath -= dt
	if _war_think <= 0.0:
		_war_think += THINK_EVERY
		choose_goal(here)
	if _vehicle.kind != "helicopter" and _war_repath <= 0.0 and _war_goal != Vector2.INF:
		_war_repath += REPATH_EVERY
		_war_route = game.war.route(seat, here, _war_goal)
	while _war_route.size() > 1 and here.distance_to(_war_route[0]) < 2.0:
		_war_route.pop_front()
	var to := _war_goal if _vehicle.kind == "helicopter" or _war_route.is_empty() else _war_route[0]
	var input := {"throttle": 0.0, "steer": 0.0, "turret": _turret_input()}
	if to != Vector2.INF:
		var delta := to - here
		var error := angle_difference(_vehicle.heading, atan2(delta.x, delta.y))
		input["steer"] = clampf(error * 2.5, -1.0, 1.0)
		var fighting := _vehicle.kind != "jeep" and _war_aim != Vector2.INF \
			and here.distance_to(_war_aim) < (15.0 if _vehicle.kind == "helicopter" else 19.0)
		if fighting and _vehicle.kind in ["asv", "helicopter"]:
			var aim := _war_aim - here
			input["steer"] = clampf(angle_difference(_vehicle.heading, atan2(aim.x, aim.y)) * 3.0, -1.0, 1.0)
		input["throttle"] = 0.0 if fighting or delta.length() < 1.0 else (1.0 if absf(error) < 0.7 else 0.35)
		if _vehicle.carrying_flag:
			input["throttle"] = 1.0 if absf(error) < 0.7 else 0.35
		if _war_last != Vector2.INF and here.distance_to(_war_last) < 0.015 and float(input["throttle"]) > 0.0 \
				and _vehicle.rising <= 0.0 and _vehicle.leaving <= 0:
			_war_stuck += dt
		else:
			_war_stuck = 0.0
		if _war_stuck > 2.0:
			_war_reverse = 0.8
			_war_stuck = 0.0
			_war_repath = 0.0
		if _war_reverse > 0.0:
			_war_reverse -= dt
			input["throttle"] = -0.7
			input["steer"] = -float(input["steer"])
	_war_last = here
	_pulse = not _pulse
	if _war_supply and here.distance_to(seat.pad) < 2.0:
		input["primary"] = _pulse
		if _vehicle.kind == "helicopter":
			input["throttle"] = 0.0
	else:
		_weapons(input, dt)
	last_input = input
	return input


func choose_goal(here: Vector2) -> void:
	_target = null
	_war_aim = Vector2.INF
	var distance := 30.0
	for other in game.seats:
		var vehicle := other.vehicle
		if other.team == seat.team or vehicle == null or vehicle.is_destroyed():
			continue
		var at := Vector2(vehicle.x, vehicle.z)
		var reach := here.distance_to(at)
		if reach < distance:
			var line := game.world.round_hits(Vector3(here.x, _vehicle.altitude + 0.8, here.y),
				Vector3(at.x, vehicle.altitude + 0.8, at.y))
			if line.is_empty():
				distance = reach
				_target = vehicle
				_war_aim = at
	if _vehicle.carrying_flag:
		_war_supply = false
		_war_goal = game.war.layout["home"][seat.team]
		return
	_war_supply = _vehicle.fuel < _vehicle.max_fuel * 0.2 or (_vehicle.ammo <= 0.0 and _vehicle.ammo2 <= 0.0) \
		or _vehicle.health < _vehicle.max_health * 0.25
	if _war_supply:
		_war_goal = seat.pad
		_war_aim = Vector2.INF
		_target = null
		return
	var objectives := []
	for flag in game.flags:
		if flag["owner"] == seat.team or flag["state"] == "none":
			continue
		if _vehicle.kind == "jeep" and flag["state"] == "ground":
			_war_goal = flag["pos"]
			return
		var cell: Vector2i = flag["building"]
		if game.world.cell_stage(cell.x, cell.y) != MapWorld.Stage.DESTROYED:
			objectives.append(flag)
	if not objectives.is_empty():
		var flag: Dictionary = objectives[seat.slot % objectives.size()]
		_war_goal = flag["pos"]
		if _war_aim == Vector2.INF:
			_war_aim = flag["pos"]
			_shoot_cell = flag["building"]
	elif _target:
		_war_goal = _war_aim
	else:
		_war_goal = game.war.layout["home"][1 - seat.team]
	if _target and distance < 20.0 and _vehicle.kind != "jeep":
		_war_goal = _war_aim


func _aim_point() -> Vector2:
	return _war_aim
