## Random maps for three or four sides (`MapGenerator.make` with the "players" option): the main bases round a circle
## about the middle of the map, each side getting the same bases at the same places turned round by its share of the
## circle. The plans themselves stand upright as on any map. Land joins every bunker to the middle and to its
## neighbours, with a road round the ring.
##
## Every piece is laid with team 0's tile; whose it is goes in the map's `owners` (`RfmMap`).
class_name MapGeneratorMulti
extends MapGenerator

## Distance of the bunkers from the middle, in tiles, per size (lowest, highest).
const RADIUS := [[24.0, 27.0], [29.0, 34.0], [35.0, 39.0]]

var sides := 3
var _owners := PackedByteArray()
var _angle := 0.0  # the direction of side 0's bunker
var _radius := 0.0
var _groups: Array = []  # the bases of one kind, one per side


static func make_sides(seed_value: int, a_sides: int, options: Dictionary) -> MapGenerator:
	for attempt in 40:
		var g := MapGeneratorMulti.new()
		g.sides = a_sides
		g._solo = true  # nothing is mirrored: every side's piece is put down by itself
		g.want_size = clampi(int(options.get("size", -1)), -1, Size.LARGE)
		g.want_shape = clampi(int(options.get("shape", -1)), -1, Shape.ATOLL)
		g.defences = clampi(int(options.get("defences", Defences.NORMAL)), Defences.LIGHT, Defences.HEAVY)
		g.fleet = clampi(int(options.get("fleet", Fleet.STANDARD)), Fleet.SMALL, Fleet.LARGE)
		g.helicopters = bool(options.get("helicopters", true))
		g.map = g._build(seed_value * 41 + attempt)
		if g.map != null:
			g.map.map_name = "Random %d" % seed_value
			g.attempts = attempt + 1
			return g
	return null


func describe() -> String:
	return "%s %s, %d sides, %d bases" % [SIZE_NAMES[size], SHAPE_NAMES[shape], sides, bases]


func _build(s: int) -> RfmMap:
	_rng.seed = s
	_tiles.resize(COLS * ROWS)
	_reserved.resize(COLS * ROWS)
	_zoned.resize(COLS * ROWS)
	_deck.resize(COLS * ROWS)
	_owners.resize(COLS * ROWS)
	_owners.fill(RfmMap.NO_OWNER)
	var roll := _rng.randf()
	size = Size.SMALL if roll < 0.3 else (Size.MEDIUM if roll < 0.7 else Size.LARGE)
	if want_size >= 0:
		size = want_size as Size
	shape = (want_shape if want_shape >= 0 else _rng.randi_range(Shape.ISLAND, Shape.ATOLL)) as Shape
	if not fits(size, shape):
		size = Size.MEDIUM
	_angle = _rng.randf() * TAU
	_radius = _rng.randf_range(RADIUS[size][0], RADIUS[size][1])
	if not _place_bases():
		rejected = "no room for the bases"
		return null
	_shape_land()
	_pick_ground_tiles()
	for b in _bases:
		_claim(b)
	if not _build_bases():
		rejected = "a base in the water"
		return null
	_survey()
	if not _lay_roads():
		rejected = "no way round"
		return null
	_fix_road_tiles()
	for group in _groups:
		var state := _rng.state  # the same walls for every side
		for b in group:
			_rng.state = state
			if b.walled:
				_wall_in(b)
	_place_field_turrets()
	_scatter_props()
	var reach := _reachable_from(_bunkers[0])
	for i in range(1, sides):
		var c := _bunkers[i]
		var at := c.y * COLS + c.x
		var steps := maxi(reach[at], maxi(maxi(reach[at - 1], reach[at + 1]), maxi(reach[at - COLS], reach[at + COLS])))
		if steps < WALK_MIN:
			rejected = "a bunker out of reach"
			return null
	if not _flags_reachable(reach):
		rejected = "a flag house out of reach"
		return null
	bases = _bases.size()
	var m := RfmMap.blank()
	m.multiplayer = true
	m.author = "Generator"
	m.difficulty = 3
	m.jeep_lives = FLEETS[fleet][0]
	m.tank_lives = FLEETS[fleet][1]
	m.helicopter_lives = FLEETS[fleet][2] if helicopters else 0
	m.asv_lives = FLEETS[fleet][3]
	m.drones = 0
	m.tiles = _tiles
	m.owners = _owners
	return m


func _centre() -> Vector2:
	return Vector2(COLS, ROWS) * 0.5


## The point `r` tiles from the middle, `turn` radians on from side `i`'s bunker.
func _polar(i: int, r: float, turn: float = 0.0) -> Vector2:
	var a := _angle + TAU * i / sides + turn
	return _centre() + Vector2(cos(a), sin(a)) * r


## The home, a second flag house and a depot for each side (barracks too on the bigger maps), each kind drawn from the
## same random numbers for every side. False when a side can't have its home or its fort.
func _place_bases() -> bool:
	var turrets: float = DEFENCES_FACTOR[defences]
	var kinds := [MapBase.Kind.HOME, MapBase.Kind.FORT, MapBase.Kind.DEPOT]
	if size != Size.SMALL:
		kinds.append(MapBase.Kind.BARRACKS)
	_bunkers.clear()
	for kind in kinds:
		var wanted: bool = kind == MapBase.Kind.HOME or kind == MapBase.Kind.FORT
		var placed := false
		for attempt in (20 if kind == MapBase.Kind.HOME else 6):
			var state := _rng.randi()
			var group: Array[MapBase] = []
			for i in sides:
				var rng := RandomNumberGenerator.new()
				rng.seed = state
				var b := MapBase.draw(rng, kind, size, turrets, true, true, false)
				b.half = i
				b.team = i
				group.append(b)
			if kind == MapBase.Kind.HOME:
				for i in sides:
					var spot := Vector2i(_polar(i, _radius).floor())
					group[i].at = spot - (group[i].bunker if group[i].bunker.x >= 0 else group[i].size / 2)
				placed = _room(group)
			else:
				for at_try in 60:
					var r := _radius * _rng.randf_range(0.8 if shape in [Shape.ATOLL, Shape.BEND] else 0.35, 1.25)
					var turn := _rng.randf_range(-PI, PI) / sides
					for i in sides:
						group[i].at = Vector2i(_polar(i, r, turn).floor()) - group[i].size / 2
					if _room(group):
						placed = true
						break
			if placed:
				_bases.append_array(group)
				_groups.append(group)
				if kind == MapBase.Kind.HOME:
					for i in sides:
						_bunkers.append(group[i].at + group[i].bunker)
				break
		if wanted and not placed:
			return false
	return true


## Whether all of a group fit: off the map's edge and clear of each other and of the bases there already.
func _room(group: Array[MapBase]) -> bool:
	var zones: Array[Rect2i] = []
	for b in _bases:
		zones.append(b.zone())
	for b in group:
		var z := b.zone()
		if z.position.x < OFF_EDGE or z.position.y < OFF_EDGE or z.end.x > COLS - OFF_EDGE or z.end.y > ROWS - OFF_EDGE:
			return false
		for o in zones:
			if z.grow(1).intersects(o):
				return false
		zones.append(z)
	return true


## Land in the middle, out to every bunker, round the ring and to every base, shaped by noise that repeats with each
## side's share of the circle.
func _shape_land() -> void:
	var middle := _centre()
	_stretches = []
	var spoke := _rng.randf_range(9.0, 13.0)
	var ring := _rng.randf_range(5.0, 7.0)
	match shape:
		Shape.ISLAND:
			_stretches.append([middle, middle, _rng.randf_range(11.0, 15.0)])
			for i in sides:
				_stretches.append([middle, Vector2(_bunkers[i]), spoke])
				_stretches.append([Vector2(_bunkers[i]), Vector2(_bunkers[(i + 1) % sides]), ring])
		Shape.ISTHMUS:
			var neck := _rng.randf_range(3.5, 5.5)
			_stretches.append([middle, middle, 9.0])
			for i in sides:
				var home := Vector2(_bunkers[i])
				_stretches.append([home, home, spoke])
				_stretches.append([middle, home, neck])
		Shape.BEND:
			_stretches.append([middle, middle, 9.0])
			var swing := _radius * _rng.randf_range(0.3, 0.45)
			for i in sides:
				var home := Vector2(_bunkers[i])
				var tangent := (home - middle).normalized().orthogonal()
				var previous := middle
				for step in range(1, 13):
					var t := step / 12.0
					var point := middle.lerp(home, t) + tangent * swing * _arch(t)
					_stretches.append([previous, point, 7.0])
					previous = point
		Shape.ATOLL:
			for step in 36:
				var a := middle + Vector2.from_angle(_angle + TAU * step / 36.0) * _radius
				var b := middle + Vector2.from_angle(_angle + TAU * (step + 1) / 36.0) * _radius
				_stretches.append([a, b, ring])
	for group in _groups:
		var reach := _rng.randf_range(4.0, 7.0)
		for i in sides:
			var b: MapBase = group[i]
			var c := Vector2(b.centre())
			_stretches.append([c, c, _length(b.size.x, b.size.y) * 0.5 + reach])
			_stretches.append([c, Vector2(_bunkers[i]), ring])
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / (_rng.randf_range(22.0, 34.0) * SUB)
	noise.fractal_octaves = 3
	var islands := _rng.randf_range(ISLANDS[size][0], ISLANDS[size][1])
	var turns: Array[Vector2] = []
	for k in sides:
		turns.append(Vector2.from_angle(TAU * k / sides))
	var hs := COLS + 1
	var ridge := _lay_ridge()
	var hn := COLS * 2 + 1
	var h := PackedFloat32Array()
	h.resize(hn * hn)
	var firm := _firm_ground(hn)
	for i in hn * hn:
		@warning_ignore("integer_division")
		var y := i / hn
		var x := i % hn
		var px := x * 0.5
		var py := y * 0.5
		var n := 0.0
		for turn in turns:
			var p := (Vector2(px, py) - middle).rotated(turn.angle()) + middle
			n += noise.get_noise_2d(p.x * SUB, p.y * SUB)
		n /= sqrt(float(sides))  # (an average alone would flatten the noise)
		var r0 := (y >> 1) * hs + (x >> 1)
		var r := ridge[r0]
		if x & 1 and y & 1:
			r = (r + ridge[r0 + 1] + ridge[r0 + hs] + ridge[r0 + hs + 1]) * 0.25
		elif x & 1:
			r = (r + ridge[r0 + 1]) * 0.5
		elif y & 1:
			r = (r + ridge[r0 + hs]) * 0.5
		var v := maxf(r + n * 1.2, n * 1.6 - 0.8 + islands)
		var edge := minf(minf(px, py), minf(COLS - px, ROWS - py))
		v = minf(v, (edge - 9.0) / 8.0 + n * 0.8)
		h[i] = minf(maxf(v, firm[i]), (edge - 4.0) / 4.0)
	_blocks_from_heights(h, hn)
	_drown_specks()


## A road round the ring of homes, and one from each side's other bases to its home. False when the ring doesn't close
## or a flag house gets none.
func _lay_roads() -> bool:
	for i in sides:
		if not _join(_bases[(i + 1) % sides], _bases[i]):
			return false
	for g in range(1, _groups.size()):
		for i in sides:
			var b: MapBase = _groups[g][i]
			if not _join(b, _groups[0][i]) and b.flags > 0:
				return false
	return true


## Puts a piece down with team 0's tile and notes whose it is.
func _set_piece(c: Vector2i, id: int, team: int) -> void:
	_put(c, id)
	if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS and (id >= 160 or id == MapBase.BUNKER):
		_owners[c.y * COLS + c.x] = team


## Turrets out in the field, each with its like for every other side at the same place turned round.
func _place_field_turrets() -> void:
	var want := _defended(_draw(FIELD_TURRETS[size]))
	var middle := _centre()
	var placed: Array[Vector2i] = []
	var count := 0
	for attempt in 400:
		if count >= want:
			break
		var first := _polar(0, _radius * _rng.randf_range(0.3, 1.1), _rng.randf_range(-PI, PI) / sides)
		var big := _rng.randf() < 0.3
		var cells: Array[Vector2i] = []
		for k in sides:
			var c := Vector2i(((first - middle).rotated(TAU * k / sides) + middle).floor())
			if c.x < 2 or c.y < 2 or c.x >= COLS - 2 or c.y >= ROWS - 2 or not _free(c) \
					or not _far_from(c, placed + cells, 7.0) or not _far_from(c, _bunkers, 9.0):
				break
			cells.append(c)
		if cells.size() < sides:
			continue
		for k in sides:
			_set_piece(cells[k], BIG_TURRET if big else TURRET, k)
			placed.append(cells[k])
		count += 1
