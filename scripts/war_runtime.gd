## War uses normal vehicles and host simulation, with team IDs independent of seat IDs.
class_name WarRuntime
extends RefCounted

var game: Game
var rules := WarRules.new()
var layout := {}
var picks := {}
var navigation := {}
var pickers := {}
const SPATIAL_CELL := 16.0
var space := {}
var space_cells := {}
var space_order := {}
var max_radius := 0.0
var depot_space := {}


func configure(p_game: Game, config: Dictionary) -> bool:
	game = p_game
	if not config.get("teams") is Array or not config.get("preset") is int \
			or not rules.configure(config["preset"], config["teams"], int(config.get("seed", 0))):
		push_error("Invalid War match configuration.")
		return false
	for key in ["home", "spawns", "objectives"]:
		if not config.get(key) is Array or config[key].size() != 2:
			push_error("War requires two complete team layouts.")
			return false
	for team in 2:
		if not config["home"][team] is Vector2 or not config["spawns"][team] is Array \
				or config["spawns"][team].size() != WarRules.SPAWNS or not config["objectives"][team] is Array \
				or config["objectives"][team].size() != WarRules.OBJECTIVES:
			push_error("Invalid War home, spawn or objective count.")
			return false
		for at: Variant in config["spawns"][team]:
			if not at is Vector2 or not at.is_finite():
				push_error("Invalid War spawn position.")
				return false
		for cell: Variant in config["objectives"][team]:
			if not cell is Vector2i or cell.x < 0 or cell.y < 0 or cell.x >= MapWorld.COLS or cell.y >= MapWorld.ROWS:
				push_error("Invalid War objective position.")
				return false
	layout = config
	return true


func setup() -> void:
	game.world.cache_rect_solids()
	for depot: Dictionary in game.world.depots:
		var cell: Vector2i = depot["cell"]
		var center := game.world.cell_center(cell.x, cell.y)
		var radius := 2.0 + Game.DEPOT_REACH + 1.9
		var lo := Vector2i(floori((center.x - radius) / SPATIAL_CELL), floori((center.y - radius) / SPATIAL_CELL))
		var hi := Vector2i(floori((center.x + radius) / SPATIAL_CELL), floori((center.y + radius) / SPATIAL_CELL))
		for row in range(lo.y, hi.y + 1):
			for col in range(lo.x, hi.x + 1):
				var bucket := Vector2i(col, row)
				if not depot_space.has(bucket):
					depot_space[bucket] = []
				(depot_space[bucket] as Array).append(depot)
	for i in rules.roster.size():
		var member := rules.roster[i]
		var seat := Game.Seat.new()
		seat.slot = i
		seat.team = member["team"]
		seat.name = str(game.names[i]) if not member["bot"] and i < game.names.size() \
			else "%s bot %d" % [title(seat.team), i + 1]
		seat.lives = rules.fleets[seat.team]
		seat.start_lives = rules.initial_fleets[seat.team]
		seat.has_pad = true
		seat.pad = layout["home"][seat.team]
		seat.local = not member["bot"] and (i == game.local_slot if game.mode == Game.Mode.CLIENT else i == 0)
		seat.bindings = Bindings.for_slot(0, true)
		game.seats.append(seat)
		picks[i] = -1
	for team in 2:
		for cell: Vector2i in layout["objectives"][team]:
			var flag := {"owner": team, "building": cell, "state": "hidden",
				"pos": game.world.cell_center(cell.x, cell.y), "carrier": -1,
				"node": game._make_flag(team), "frame": 0.0, "relocations": -1,
				"seen": {}, "water_sec": 0.0, "last_dry": Vector2.INF}
			(flag["node"] as Node3D).visible = false
			game.add_child(flag["node"])
			game.flags.append(flag)
	if game.mode != Game.Mode.CLIENT:
		build_navigation()
		for seat in game.seats:
			if rules.roster[seat.slot]["bot"]:
				seat.ai = WarAi.new(game, seat)


static func title(team: int) -> String:
	return "Team A" if team == 0 else "Team B"


func add_picker(seat: Game.Seat) -> void:
	var picker := WarSpawnPicker.new()
	seat.view.pool.add_child(picker)
	picker.setup(game, seat)
	pickers[seat.slot] = picker


func clear_at(seat: Game.Seat, point: int) -> bool:
	var at: Vector2 = layout["spawns"][seat.team][point]
	for other in game.seats:
		if other == seat:
			continue
		if other.pad == at and other.state in [Game.State.LAUNCHING, Game.State.LOWERING]:
			return false
		if other.vehicle and not other.vehicle.drowned \
				and Vector2(other.vehicle.x, other.vehicle.z).distance_to(at) \
				< (Game.PAD_ARM_DIST if other.pad == at else other.vehicle.radius + 1.2):
			return false
	for wreck: Vehicle in game.wrecks:
		if not wreck.drowned and Vector2(wreck.x, wreck.z).distance_to(at) < wreck.radius + 1.2:
			return false
	return true


func available(seat: Game.Seat, point: int) -> bool:
	return point >= 0 and point < WarRules.SPAWNS \
		and rules.available(seat.team, point, seat.slot, game._match_time) and clear_at(seat, point)


func select(seat: Game.Seat, point: int) -> bool:
	if not available(seat, point):
		seat.pool_msg = "That spawn is occupied or cooling down."
		return false
	rules.release(seat.slot)
	rules.points[seat.team][point]["unit"] = seat.slot
	picks[seat.slot] = point
	seat.pad = layout["spawns"][seat.team][point]
	seat.pool_msg = "Spawn %d selected. Choose your vehicle." % (point + 1)
	return true


func reserve(seat: Game.Seat, kind: String) -> bool:
	var point: int = picks[seat.slot]
	if not available(seat, point) or not rules.reserve(seat.team, point, seat.slot, kind, game._match_time):
		seat.pool_msg = "Choose an available spawn and a vehicle still in your team pool."
		return false
	seat.fleet_reserved = true
	seat.pad = layout["spawns"][seat.team][point]
	return true


func tick() -> void:
	for team_points: Array in rules.points:
		for point: Dictionary in team_points:
			var unit: int = point["unit"]
			if unit < 0:
				continue
			var seat := game.seats[unit]
			if seat.state == Game.State.POOL and not rules.roster[unit]["bot"] and not seat.suspended:
				continue
			if seat.state in [Game.State.LAUNCHING, Game.State.LOWERING]:
				continue
			if seat.vehicle and not seat.vehicle.drowned \
					and Vector2(seat.vehicle.x, seat.vehicle.z).distance_to(seat.pad) < seat.vehicle.radius + Game.PAD_ARM_DIST:
				continue
			point["unit"] = -1
	for picker: WarSpawnPicker in pickers.values():
		if picker.is_visible_in_tree():
			picker.refresh()


func nearby_depots(at: Vector2) -> Array:
	return depot_space.get(Vector2i(floori(at.x / SPATIAL_CELL), floori(at.y / SPATIAL_CELL)), [])


func cell_changed(cell: Vector2i) -> void:
	for i in game.flags.size():
		var flag := game.flags[i]
		if flag["building"] != cell:
			continue
		if game.world.cell_stage(cell.x, cell.y) == MapWorld.Stage.DESTROYED:
			if flag["state"] == "hidden":
				flag["state"] = "ground"
				game._flag_look(flag["owner"], flag["pos"])
			break
	for team in 2:
		rules.destroyed[team] = 0
		for objective: Vector2i in layout["objectives"][team]:
			if game.world.cell_stage(objective.x, objective.y) == MapWorld.Stage.DESTROYED:
				rules.destroyed[team] += 1
	for key: String in navigation:
		update_navigation_cell(navigation[key], key, cell)
	check_win()


func update_flags() -> void:
	game._drift_flags(game.get_physics_process_delta_time())
	for seat in game.seats:
		var vehicle := seat.vehicle
		if vehicle == null or seat.state != Game.State.DRIVING or vehicle.is_destroyed():
			continue
		var input: Dictionary = seat.ai.last_input if seat.ai else game._seat_input(seat)
		var down: bool = input.get("tertiary", false)
		if down and not seat.drop_held and vehicle.carrying_flag:
			release_flag(seat)
			seat.drop_cooldown = 1.0
		seat.drop_held = down
		seat.drop_cooldown = maxf(0.0, seat.drop_cooldown - game.get_physics_process_delta_time())
		if vehicle.kind != "jeep" or vehicle.carrying_flag or seat.drop_cooldown > 0.0:
			continue
		for flag in game.flags:
			if flag["owner"] == seat.team or flag["state"] != "ground" or game.in_ceasefire():
				continue
			if Vector2(vehicle.x, vehicle.z).distance_to(flag["pos"]) < Game.FLAG_PICKUP_DIST + vehicle.radius:
				flag["state"] = "carried"
				flag["carrier"] = seat.slot
				vehicle.carrying_flag = true
				game._sfx_all("DING", vehicle.sound_at())
				break
	game._place_flag_nodes()
	check_win()


func release_flag(seat: Game.Seat) -> void:
	for flag in game.flags:
		if flag["state"] == "carried" and flag["carrier"] == seat.slot:
			flag["carrier"] = -1
			flag["state"] = "ground"
			flag["pos"] = Vector2(seat.vehicle.x, seat.vehicle.z)
	seat.vehicle.carrying_flag = false
	seat.vehicle.carrying_own_flag = false


func rehide(index: int) -> void:
	var flag := game.flags[index]
	var cell: Vector2i = flag["building"]
	flag["pos"] = game.world.cell_center(cell.x, cell.y)
	flag["state"] = "ground" if game.world.cell_stage(cell.x, cell.y) == MapWorld.Stage.DESTROYED else "hidden"
	flag["carrier"] = -1


func check_home(seat: Game.Seat) -> bool:
	var vehicle := seat.vehicle
	var home: Vector2 = layout["home"][seat.team]
	if vehicle.kind == "jeep" and vehicle.carrying_flag \
			and absf(vehicle.x - home.x) + vehicle.radius <= Game.BUNKER_ACTIVATION_HALF \
			and absf(vehicle.z - home.y) + vehicle.radius <= Game.BUNKER_ACTIVATION_HALF:
		game._win_reason = "flag"
		game._win(seat.team)
		return true
	return false


func check_win() -> void:
	var live := [0, 0]
	for seat in game.seats:
		if seat.fleet_reserved or (seat.vehicle and not seat.vehicle.is_destroyed()):
			live[seat.team] += 1
	var winner := rules.winner(live)
	if winner >= 0:
		game._win_reason = "objectives" if rules.destroyed[1 - winner] == WarRules.OBJECTIVES else "vehicles"
		game._win(winner)


func snapshot() -> Dictionary:
	return {"fleet": rules.fleets, "points": rules.points, "destroyed": rules.destroyed, "picks": picks}


func apply_snapshot(data: Dictionary) -> void:
	for team in 2:
		rules.fleets[team].clear()
		rules.fleets[team].merge(data["fleet"][team])
	rules.points = data["points"]
	rules.destroyed = data["destroyed"]
	picks = data["picks"]
	for seat in game.seats:
		seat.lives = rules.fleets[seat.team]
		var point: int = picks[seat.slot]
		if point >= 0:
			seat.pad = layout["spawns"][seat.team][point]
	for picker: WarSpawnPicker in pickers.values():
		if picker.is_visible_in_tree():
			picker.refresh()


func build_navigation() -> void:
	for team in 2:
		for kind in ["jeep", "tank", "asv"]:
			var key := "%d:%s" % [team, kind]
			var grid := AStarGrid2D.new()
			grid.region = Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS)
			grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
			grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
			grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
			grid.update()
			for row in MapWorld.ROWS:
				for col in MapWorld.COLS:
					update_navigation_cell(grid, key, Vector2i(col, row))
			navigation[key] = grid


func update_navigation_cell(grid: AStarGrid2D, key: String, cell: Vector2i) -> void:
	var parts := key.split(":")
	var at := game.world.cell_center(cell.x, cell.y)
	var blocked := game.world.cell_blocks(cell.x, cell.y, parts[1], int(parts[0]), true) \
		or (parts[1] != "asv" and game.world.surface(at.x, at.y) == "water")
	grid.set_point_solid(cell, blocked)


func route(seat: Game.Seat, from: Vector2, to: Vector2) -> Array[Vector2]:
	var grid: AStarGrid2D = navigation["%d:%s" % [seat.team, seat.vehicle.kind]]
	var start := game.world.cell_at(from.x, from.y)
	var end := game.world.cell_at(to.x, to.y)
	if not grid.region.has_point(start) or not grid.region.has_point(end):
		return []
	if grid.is_point_solid(end):
		var nearest := Vector2i(-1, -1)
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var candidate := end + Vector2i(dx, dy)
				if grid.region.has_point(candidate) and not grid.is_point_solid(candidate) \
						and (nearest.x < 0 or candidate.distance_squared_to(end) < nearest.distance_squared_to(end)):
					nearest = candidate
		if nearest.x < 0:
			return []
		end = nearest
	var result: Array[Vector2] = []
	for cell: Vector2i in grid.get_id_path(start, end, true):
		result.append(game.world.cell_center(cell.x, cell.y))
	return result


func rebuild_space(vehicles: Array) -> void:
	space.clear()
	space_cells.clear()
	space_order.clear()
	max_radius = 0.0
	for i in vehicles.size():
		var vehicle := vehicles[i] as Vehicle
		if vehicle:
			track(vehicle, i)


func track(vehicle: Vehicle, order: int = -1) -> void:
	if vehicle.drowned:
		return
	var cell := Vector2i(floori(vehicle.x / SPATIAL_CELL), floori(vehicle.z / SPATIAL_CELL))
	if space_cells.has(vehicle):
		var old: Vector2i = space_cells[vehicle]
		if old == cell:
			return
		(space[old] as Array).erase(vehicle)
	space_cells[vehicle] = cell
	if order >= 0:
		space_order[vehicle] = order
	if not space.has(cell):
		space[cell] = []
	(space[cell] as Array).append(vehicle)
	max_radius = maxf(max_radius, vehicle.radius)


func nearby(from: Vector2, to: Vector2, margin: float) -> Array:
	var bounds := Rect2(from, Vector2.ZERO).expand(to).grow(margin + 0.001)
	var lo := Vector2i(floori(bounds.position.x / SPATIAL_CELL), floori(bounds.position.y / SPATIAL_CELL))
	var hi := Vector2i(floori(bounds.end.x / SPATIAL_CELL), floori(bounds.end.y / SPATIAL_CELL))
	var found := []
	for row in range(lo.y, hi.y + 1):
		for col in range(lo.x, hi.x + 1):
			found.append_array(space.get(Vector2i(col, row), []))
	found.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return int(space_order[a]) < int(space_order[b]))
	return found


func nearby_body(x: float, z: float, radius: float) -> Array:
	return nearby(Vector2(x, z), Vector2(x, z), radius + max_radius)


func nearby_round(from: Vector3, to: Vector3) -> Array:
	return nearby(Vector2(from.x, from.z), Vector2(to.x, to.z), 35.0 / MapWorld.PX_PER_WORLD)
