extends "res://tests/test_base.gd"


class ReferenceWorld extends MapWorld:
	func cell_blocks(col: int, row: int, kind: String, team: int, crushing: bool) -> bool:
		match solid_class(col, row):
			"struct", "palm":
				return true
			"gate":
				return cell_owner(col, row) != team
			"bush":
				return kind == "jeep" or not crushing
			"tent":
				return not crushing
			"rock":
				return kind == "jeep"
		return false


func _initialize() -> void:
	verbose = false
	await process_frame
	check_solids()
	await check_puffs()
	for preset in 4:
		var generated := WarMapGenerator.generate(23, WarRules.TARGETS[preset])
		var config := generated.duplicate()
		config.erase("map")
		config["preset"] = preset
		config["teams"] = [0]
		var game := Game.new()
		root.add_child(game)
		game.set_physics_process(false)
		game.fog_of_war = false
		game.start({"id": "war:physics", "rfm": generated["map"], "war": config})
		var queries := 0
		for depot: Dictionary in game.world.depots:
			var cell: Vector2i = depot["cell"]
			var center := game.world.cell_center(cell.x, cell.y)
			var forward := game.world.depot_entry(cell.x, cell.y)
			var side := Vector2(-forward.y, forward.x)
			for along in [0.64, 0.65, 0.65001, 2.0, 3.79999, 3.8, 3.81]:
				for across in [-1.90001, -1.9, -1.89999, 0.0, 1.89999, 1.9, 1.90001]:
					var at: Vector2 = center + forward * along + side * across
					_check(first_depot(game, game.world.depots, at) == first_depot(game, game.war.nearby_depots(at), at),
						"Spatial depot lookup preserves exact pad edges and original first-match order")
					queries += 1
		print("War depot preset ", preset, ": ", queries, " boundary queries")
		check_footprints(game)
		if preset == 0:
			check_refill(game)
		game.free()
		await process_frame
	_finish()


func first_depot(game: Game, candidates: Array, at: Vector2) -> Dictionary:
	for depot: Dictionary in candidates:
		var cell: Vector2i = depot["cell"]
		if game.world.cell_stage(cell.x, cell.y) != MapWorld.Stage.DESTROYED and game.on_depot_pad(at, cell):
			return depot
	return {}


func check_solids() -> void:
	var current := MapWorld.new()
	var reference := ReferenceWorld.new()
	current.load_rfm(RfmMap.blank())
	reference.load_rfm(RfmMap.blank())
	for id in 256:
		current.tiles[0] = id
		reference.tiles[0] = id
		for state in 3:
			current.stage[0] = state
			reference.stage[0] = state
			for kind: String in Game.KINDS:
				for team in range(-1, 4):
					for crushing in [false, true]:
						_check(current.cell_blocks(0, 0, kind, team, crushing) == reference.cell_blocks(0, 0, kind, team, crushing),
							"Numeric collision classes match the original rules")
	for at in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(128, 0), Vector2i(0, 128)]:
		_check(not current.cell_blocks(at.x, at.y, "tank", 0, true), "Out-of-map collision behavior is unchanged")
	print("War collision classes: 30,720 combinations")


func check_refill(game: Game) -> void:
	var depots: Array = game.world.depots.filter(func(d: Dictionary) -> bool: return d["kind"] == "fuelDepot")
	_check(not depots.is_empty(), "The fixture includes a fuel depot")
	if depots.is_empty():
		return
	var depot: Dictionary = depots[0]
	var cell: Vector2i = depot["cell"]
	var at := game.world.cell_center(cell.x, cell.y) + game.world.depot_entry(cell.x, cell.y) * 2.0
	var seat := game.seats[0]
	game.war.select(seat, 0)
	game.deploy(seat, "tank")
	var vehicle := seat.vehicle
	vehicle.x = at.x
	vehicle.z = at.y
	vehicle.fuel = vehicle.max_fuel * 0.5
	var before := vehicle.fuel
	game._check_depots(seat, 0.1)
	_check(vehicle.depot == depot and vehicle.fuel > before, "A live depot records and refills the vehicle")
	game.world.set_stage(cell.x, cell.y, MapWorld.Stage.DESTROYED)
	before = vehicle.fuel
	game._check_depots(seat, 0.1)
	_check(vehicle.fuel > before, "A recorded depot keeps refilling after destruction")


func check_puffs() -> void:
	var fx := Fx.new()
	root.add_child(fx)
	fx.puff(Vector3.ZERO, 0.5, Color.RED, 0.05)
	fx.puff(Vector3.ONE, 0.8, Color.BLUE, 0.05)
	var active: Array = fx.get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D)
	_check(active.size() == 2 and active[0].material_override != active[1].material_override,
		"Active puffs retain independent materials and exact counts")
	for i in 15:
		await process_frame
	_check(fx._puff_cache.size() == 2 and active.all(func(node: MeshInstance3D) -> bool: return not node.visible),
		"Puffs expire and become reusable without remaining visible")
	fx.puff(Vector3(3, 4, 5), 0.3, Color.GREEN, 0.2)
	var visible: Array = active.filter(func(node: MeshInstance3D) -> bool: return node.visible)
	_check(fx.get_child_count() == 2 and visible.size() == 1 and visible[0].position == Vector3(3, 4, 5)
		and visible[0].scale == Vector3.ONE * 0.3 and visible[0].material_override.albedo_color == Color.GREEN,
		"Reused puffs reset position, size and color without allocating another node")
	fx.free()
	await process_frame


func check_footprints(game: Game) -> void:
	var reference := ReferenceWorld.new()
	reference.load_rfm(game.rfm)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 4000:
		var x := rng.randf_range(-270.0, 270.0)
		var z := rng.randf_range(-270.0, 270.0)
		var heading := rng.randf_range(-PI, PI)
		var kind: String = Game.KINDS[i % Game.KINDS.size()]
		var footprint: Array = Vehicle.FOOTPRINT[kind]
		var team := i % 2
		var crushing := i % 3 == 0
		_check(game.world.rect_blocker(x, z, heading, footprint[0], footprint[1], footprint[2], kind, team, crushing)
			== reference.rect_blocker(x, z, heading, footprint[0], footprint[1], footprint[2], kind, team, crushing),
			"Cached terrain broad phase preserves exact blocker identity and priority")
	var changed := false
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			if reference.solid_class(col, row) == "":
				continue
			var at := reference.cell_center(col, row)
			for state in 3:
				game.world.set_stage(col, row, state)
				reference.set_stage(col, row, state)
				_check(game.world.rect_blocker(at.x, at.y, 0.3, 1.4, 1.4, 1.0, "tank", 1, true)
					== reference.rect_blocker(at.x, at.y, 0.3, 1.4, 1.4, 1.0, "tank", 1, true),
					"Terrain broad phase updates before stage-change observers and removes destroyed solids")
			changed = true
			break
		if changed:
			break
	print("War footprints: 4,000 randomized queries and stage changes")
