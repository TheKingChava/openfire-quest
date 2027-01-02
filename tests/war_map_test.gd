## Godot --headless --path . -s tests/war_map_test.gd
extends "res://tests/test_base.gd"

const WarGenerator = preload("res://scripts/war_map_generator.gd")
const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


func _initialize() -> void:
	verbose = false
	_check(WarGenerator.generate(1, 21).is_empty(), "unsupported preset rejected")
	var elapsed := Time.get_ticks_msec()
	var layouts := {}
	for case in [[7, 20], [7, 35], [7, 40], [7, 50], [1, 20], [1, 35], [1, 40], [1, 50], [13, 20], [13, 35], [13, 40], [13, 50]]:
		var seed_value: int = case[0]
		var preset: int = case[1]
		var start := Time.get_ticks_msec()
		var layout: Dictionary = WarGenerator.generate(seed_value, preset)
		print("seed %d preset %d: %d ms" % [seed_value, preset, Time.get_ticks_msec() - start])
		_check(not layout.is_empty(), "seed %d preset %d generated" % [seed_value, preset])
		if layout.is_empty():
			continue
		if seed_value == 7:
			layouts[preset] = layout
		_check(layout.seed == seed_value and layout.team_size == preset and layout.scale == {20: "small", 35: "medium", 40: "large", 50: "war"}[preset], "preset %d metadata" % preset)
		var m: RfmMap = layout.map
		_check(m.tiles.size() == RfmMap.MAP_BYTES and m.multiplayer, "preset %d fixed RFM grid" % preset)
		var world := MapWorld.new()
		world.load_rfm(m)
		_check(world.flag_buildings[0].size() == 3 and world.flag_buildings[1].size() == 3, "preset %d exactly three real flag houses per side" % preset)
		var home0 := world.cell_at(layout.home[0].x, layout.home[0].y)
		var home1 := world.cell_at(layout.home[1].x, layout.home[1].y)
		_check(home0 + home1 == Vector2i(127, 127), "preset %d homes are symmetric" % preset)
		if preset == 50:
			_check(layout.home[0].distance_to(layout.home[1]) / MapWorld.TILE > 90.0, "war homes exceed classic maximum separation")
			_check(_dry_count(m) > 120 * 120, "war land exceeds classic's four-tile sea margin")
		var seen := _reachable(world, world.cell_at(layout.home[0].x, layout.home[0].y))
		if preset == 50:
			_check(seen.size() > 120 * 120, "war connected traversable area exceeds classic sea-margin bound")
			print("seed %d war connected ground: %d tiles" % [seed_value, seen.size()])
		var cells := {}
		for team in 2:
			_check(layout.spawns[team].size() == 10 and layout.objectives[team].size() == 3, "preset %d team %d exact layout counts" % [preset, team])
			for p: Vector2 in [layout.home[team]] + layout.spawns[team]:
				var c := world.cell_at(p.x, p.y)
				_check(seen.has(c) and not cells.has(c) and p == world.cell_center(c.x, c.y), "preset %d team %d clear distinct reachable deployment %s" % [preset, team, c])
				_check((c - (home0 if team == 0 else home1)).length_squared() < (c - (home1 if team == 0 else home0)).length_squared(), "preset %d team %d deployment on own side" % [preset, team])
				cells[c] = true
			for c: Vector2i in layout.objectives[team]:
				_check(c in world.flag_buildings[team] and DIRS.any(func(d: Vector2i) -> bool: return seen.has(c + d)) and not cells.has(c), "preset %d team %d reachable owned objective %s" % [preset, team, c])
				cells[c] = true
	if layouts.has(40) and layouts.has(50):
		var large: RfmMap = layouts[40].map
		var war: RfmMap = layouts[50].map
		_check(_dry_count(war) > _dry_count(large), "war has more actual dry land than generated large")
		print("seed 7 dry tiles: large %d, war %d" % [_dry_count(large), _dry_count(war)])
		_check(layouts[50].home[0].distance_to(layouts[50].home[1]) / MapWorld.TILE > 90.0, "war home separation exceeds classic large maximum")
	var repeat: Dictionary = WarGenerator.generate(7, 20)
	_check(layouts.has(20) and not repeat.is_empty() and repeat.map.tiles == layouts[20].map.tiles and repeat.home == layouts[20].home and repeat.spawns == layouts[20].spawns and repeat.objectives == layouts[20].objectives, "same seed and preset reproduce map and layout")
	print("total %d ms" % (Time.get_ticks_msec() - elapsed))
	_finish()


func _passable(w: MapWorld, c: Vector2i) -> bool:
	if not w.in_map(c.x, c.y):
		return false
	var id := w.rfm.tile(c.x, c.y)
	var t := TileDb.get_tile(id)
	if MapRules.is_bridge(id) or w.span[c.y * RfmMap.COLS + c.x] != MapWorld.Span.NONE:
		return true
	var water: Array = t.get("water", [])
	return t.get("terrain") == "sand" and (water.is_empty() or water.max() == 0) and t.get("item") in [null, "road"]


func _reachable(w: MapWorld, start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for d: Vector2i in DIRS:
			var n := c + d
			if not seen.has(n) and _passable(w, n):
				seen[n] = true
				queue.append(n)
	return seen


func _dry_count(m: RfmMap) -> int:
	var count := 0
	for id in m.tiles:
		var t := TileDb.get_tile(id)
		var water: Array = t.get("water", [])
		if t.get("terrain") == "sand" and (water.is_empty() or water.max() == 0):
			count += 1
	return count
