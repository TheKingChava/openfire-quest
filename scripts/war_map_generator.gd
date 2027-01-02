## War layouts use the classic two-sided generator, but own their objectives and
## deployment metadata. Positions are world x/z; objective positions are RFM cells.
class_name WarMapGenerator
extends RefCounted

const PRESETS := {20: "small", 35: "medium", 40: "large", 50: "war"}
const SIZES := {20: MapGenerator.Size.SMALL, 35: MapGenerator.Size.MEDIUM,
	40: MapGenerator.Size.LARGE, 50: MapGenerator.Size.LARGE}
const DIRS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


## Returns {map, home, spawns, objectives, scale, seed, team_size}, or {} on failure.
## home is two Vector2s, spawns two arrays of ten Vector2s, and objectives two
## arrays of three Vector2i cells. Seed is the requested seed, not a retry seed.
static func generate(seed_value: int, team_size: int) -> Dictionary:
	if not PRESETS.has(team_size):
		return {}
	for attempt in 8:
		var g := MapGenerator.make(seed_value + attempt * 1000003, 2, {"size": SIZES[team_size]})
		if g == null:
			continue
		var map := g.map
		_remove_flags(map)
		_open_gates(map)
		var anchors: Array[Vector2i] = [g._bunkers[0], g._bunkers[1]]
		if team_size == 50:
			_expand_land(map)
			anchors = [Vector2i(8, 8), Vector2i(119, 119)]
			for c in anchors:
				_clear_square(map, c, 5)
		var world := MapWorld.new()
		world.load_rfm(map)
		var component := _largest_component(map, world)
		if component.is_empty():
			continue
		var used: Array[Vector2i] = []
		var homes: Array = []
		var spawns: Array = [[], []]
		var objective_cells: Array = [[], []]
		var candidates := _clear_candidates(map, world, component)
		var candidate_set := {}
		for c in candidates:
			candidate_set[c] = true
		var home := _take_pair(map, candidates, candidate_set, used, anchors, 3, false)
		if home.x < 0:
			continue
		var other_home := _mirror(home)
		homes = [world.cell_center(home.x, home.y), world.cell_center(other_home.x, other_home.y)]
		used.append_array([home, other_home])
		var home_anchors: Array[Vector2i] = [home, other_home]
		for i in 10:
			var c := _take_pair(map, candidates, candidate_set, used, home_anchors, 2, false)
			if c.x < 0:
				break
			var other := _mirror(c)
			used.append_array([c, other])
			spawns[0].append(world.cell_center(c.x, c.y))
			spawns[1].append(world.cell_center(other.x, other.y))
		for i in 3:
			var c := _take_pair(map, candidates, candidate_set, used, home_anchors, 2, true)
			if c.x < 0:
				break
			var other := _mirror(c)
			used.append_array([c, other])
			objective_cells[0].append(c)
			objective_cells[1].append(other)
		if spawns[0].size() != 10 or spawns[1].size() != 10 or objective_cells[0].size() != 3 or objective_cells[1].size() != 3:
			continue
		for team in 2:
			for c: Vector2i in objective_cells[team]:
				map.set_tile(c.x, c.y, MapBase.FLAG_HOUSE + team * MapGenerator.TEAM_STEP)
		# Removing open cells can alter reachability; validate the finished geometry.
		world.load_rfm(map)
		var reachable := _flood(map, world, world.cell_at(homes[0].x, homes[0].y))
		if not _layout_reachable(world, reachable, homes, spawns, objective_cells):
			continue
		# Classic's four-tile sea margin bounds its dry grid to 120² cells;
		# do not return a War map unless its connected ground beats that bound.
		if team_size == 50 and (reachable.size() <= 120 * 120 or homes[0].distance_to(homes[1]) <= 90.0 * MapWorld.TILE):
			continue
		map.map_name = "War %d" % seed_value
		return {"map": map, "home": homes, "spawns": spawns, "objectives": objective_cells,
			"scale": PRESETS[team_size], "seed": seed_value, "team_size": team_size}
	return {}


static func _remove_flags(map: RfmMap) -> void:
	TileDb.ensure_loaded()
	for i in map.tiles.size():
		if TileDb.get_tile(map.tiles[i]).get("item") == "flagBuilding":
			map.tiles[i] = 0


## Hostile gates block a team's vehicles, so War opens both sides' gates.
static func _open_gates(map: RfmMap) -> void:
	for i in map.tiles.size():
		var id := map.tiles[i]
		if MapRules.is_gate(id):
			var shape := str(TileDb.get_tile(id).get("shape", ""))
			map.tiles[i] = MapGenerator.ROAD_NS if shape.ends_with("_H") else MapGenerator.ROAD_EW


## RFM and MapWorld are fixed at 128². War uses the whole grid as dry land,
## including classic's sea margin, instead of claiming a larger file format.
## Clear scattered vegetation too, leaving enough connected ground for War.
static func _expand_land(map: RfmMap) -> void:
	for i in map.tiles.size():
		var id := map.tiles[i]
		var t := TileDb.get_tile(id)
		var water: Array = t.get("water", [])
		if t.get("terrain") != "sand" or (not water.is_empty() and water.max() > 0) or MapRules.is_bridge(id) or (id >= 120 and id <= 150):
			map.tiles[i] = 0


static func _clear_square(map: RfmMap, centre: Vector2i, radius: int) -> void:
	for y in range(centre.y - radius, centre.y + radius + 1):
		for x in range(centre.x - radius, centre.x + radius + 1):
			map.set_tile(x, y, 0)


static func _walkable(map: RfmMap, world: MapWorld, c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= RfmMap.COLS or c.y >= RfmMap.ROWS:
		return false
	var id := map.tile(c.x, c.y)
	var t := TileDb.get_tile(id)
	if MapRules.is_bridge(id) or world.span[c.y * RfmMap.COLS + c.x] != MapWorld.Span.NONE:
		return true
	var water: Array = t.get("water", [])
	return t.get("terrain") == "sand" and (water.is_empty() or water.max() == 0) and t.get("item") in [null, "road"]


static func _flood(map: RfmMap, world: MapWorld, start: Vector2i) -> Dictionary:
	if not _walkable(map, world, start):
		return {}
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for d in DIRS:
			var n := c + d
			if not seen.has(n) and _walkable(map, world, n):
				seen[n] = true
				queue.append(n)
	return seen


static func _largest_component(map: RfmMap, world: MapWorld) -> Dictionary:
	var seen := {}
	var best := {}
	for y in RfmMap.ROWS:
		for x in RfmMap.COLS:
			var c := Vector2i(x, y)
			if seen.has(c) or not _walkable(map, world, c):
				continue
			var component := _flood(map, world, c)
			seen.merge(component)
			if component.size() > best.size():
				best = component
	return best


## A full 3x3 dry open patch gives vehicles clearance and leaves a bypass
## around an objective building placed in its centre.
static func _clear_candidates(map: RfmMap, world: MapWorld, component: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for c: Vector2i in component:
		var clear := true
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n := c + Vector2i(dx, dy)
				if not component.has(n) or not _walkable(map, world, n) or MapRules.is_bridge(map.tile(n.x, n.y)) or world.span[n.y * RfmMap.COLS + n.x] != MapWorld.Span.NONE:
					clear = false
		if clear:
			result.append(c)
	return result


static func _mirror(c: Vector2i) -> Vector2i:
	return Vector2i(RfmMap.COLS - 1 - c.x, RfmMap.ROWS - 1 - c.y)


static func _take_pair(map: RfmMap, candidates: Array[Vector2i], candidate_set: Dictionary, used: Array[Vector2i], anchors: Array[Vector2i], spacing: int, building: bool) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_distance := 1 << 30
	for c in candidates:
		var mirror := _mirror(c)
		var distance := (c - anchors[0]).length_squared()
		if not candidate_set.has(mirror) or distance >= (c - anchors[1]).length_squared() or (c - mirror).length_squared() < spacing * spacing:
			continue
		if building and (MapRules.is_road(map.tile(c.x, c.y)) or MapRules.is_road(map.tile(mirror.x, mirror.y))):
			continue
		if distance >= best_distance:
			continue
		var clear := true
		for other in used:
			if (c - other).length_squared() < spacing * spacing or (mirror - other).length_squared() < spacing * spacing:
				clear = false
				break
		if clear:
			best = c
			best_distance = distance
	return best


static func _layout_reachable(world: MapWorld, seen: Dictionary, homes: Array, spawns: Array, objectives: Array) -> bool:
	for team in 2:
		for p: Vector2 in [homes[team]] + spawns[team]:
			if not seen.has(world.cell_at(p.x, p.y)):
				return false
		for c: Vector2i in objectives[team]:
			if not DIRS.any(func(d: Vector2i) -> bool: return seen.has(c + d)):
				return false
	return true
