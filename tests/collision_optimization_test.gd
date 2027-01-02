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
							"Numeric collision classes preserve the original rules")
	var map := MapGenerator.generate(23, 4, {"size": MapGenerator.Size.MEDIUM})
	current.load_rfm(map)
	reference.load_rfm(map)
	reference._rect_solids.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var queries := []
	for i in 4000:
		var at := Vector2(rng.randf_range(-270, 270), rng.randf_range(-270, 270))
		var heading := rng.randf_range(-PI, PI)
		var kind: String = Game.KINDS[i % 4]
		var fp: Array = Vehicle.FOOTPRINT[kind]
		queries.append([at, heading, fp, kind, i % 4, i % 3 == 0])
		_check(current.rect_blocker(at.x, at.y, heading, fp[0], fp[1], fp[2], kind, i % 4, i % 3 == 0)
			== reference.rect_blocker(at.x, at.y, heading, fp[0], fp[1], fp[2], kind, i % 4, i % 3 == 0),
			"Broad phase preserves exact blocker identity and priority")
	for subject: MapWorld in [reference, current]:
		var start := Time.get_ticks_usec()
		for repeat_index in 20:
			for query: Array in queries:
				var at: Vector2 = query[0]
				var fp: Array = query[2]
				subject.rect_blocker(at.x, at.y, query[1], fp[0], fp[1], fp[2], query[3], query[4], query[5])
		print("COLLISION_TIMING ", "baseline" if subject == reference else "optimized", " queries=80000 ms=",
			float(Time.get_ticks_usec() - start) / 1000.0)
	for cell in [Vector2i(31, 30), Vector2i(32, 30), Vector2i(63, 31), Vector2i(64, 31)]:
		var index := current.idx(cell.x, cell.y)
		current.tiles[index] = MapGenerator.ROCK_IDS[0]
		reference.tiles[index] = MapGenerator.ROCK_IDS[0]
		current._forget_polygons()
		reference._forget_polygons()
		current.cache_rect_solids()
		var at := current.cell_center(cell.x, cell.y)
		for state in 3:
			current.set_stage(cell.x, cell.y, state)
			reference.set_stage(cell.x, cell.y, state)
			_check(current.rect_blocker(at.x, at.y, 0.3, 1.4, 1.4, 1, "jeep", 0, false)
				== reference.rect_blocker(at.x, at.y, 0.3, 1.4, 1.4, 1, "jeep", 0, false),
				"Stage changes update bit-word boundaries before collision observers")
	var fx := Fx.new()
	root.add_child(fx)
	fx.puff(Vector3.ZERO, 0.5, Color.RED, 0.05)
	fx.puff(Vector3.ONE, 0.8, Color.BLUE, 0.05)
	var active: Array = fx.get_children()
	_check(active.size() == 2 and active[0].material_override != active[1].material_override,
		"Concurrent puffs keep independent materials")
	for i in 15:
		await process_frame
	_check(fx._puff_cache.size() == 2 and active.all(func(n: MeshInstance3D) -> bool: return not n.visible),
		"Expired puffs become invisible and reusable")
	fx.puff(Vector3(3, 4, 5), 0.3, Color.GREEN, 0.2)
	var visible: Array = active.filter(func(n: MeshInstance3D) -> bool: return n.visible)
	_check(fx.get_child_count() == 2 and visible.size() == 1 and visible[0].position == Vector3(3, 4, 5)
		and visible[0].scale == Vector3.ONE * 0.3 and visible[0].material_override.albedo_color == Color.GREEN,
		"Reused puff resets position, size and colour without allocation")
	fx.free()
	print("Collision equivalence: 30,720 class cases, 4,000 footprints and stage/word boundaries")
	_finish()
