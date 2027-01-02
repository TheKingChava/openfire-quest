## Conceals unexplored ground and objects without drawing any cloud geometry.
class_name FogOfWar
extends Node3D

const MASK_SCALE := 4
const FEATHER := 1.0
const HOME_RADIUS := 8
const SIGHT_RADIUS := 8
const HELI_SIGHT_RADIUS := 11

## The match's fog while one is up (null otherwise).
static var current: FogOfWar

var explored := PackedByteArray()
## Bumped on every reveal, so maps know to redraw.
var version := 0
## One pixel per tile, opaque where unexplored.
var texture: ImageTexture
var mask_texture: ImageTexture
var private_online := false

var _image: Image
var _mask_image: Image
var _cells := Rect2i()
var _dirty := false
var _last := {}
var _geometry := {}
var _hidden := {}
var _lights := {}
var _hidden_lights := {}
var _terrain_changed := true
var _coverage := PackedInt32Array()
var _coverage_version := -1


## `area` is the part of the map (in tiles) that gets covered.
func setup(area: Rect2i) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cells = area
	explored.resize(MapWorld.COLS * MapWorld.ROWS)
	explored.fill(0)
	_coverage.resize((MapWorld.COLS + 1) * (MapWorld.ROWS + 1))
	_coverage.fill(0)
	_coverage_version = -1
	_image = Image.create(MapWorld.COLS, MapWorld.ROWS, false, Image.FORMAT_RGBA8)
	_image.fill(Color(0.62, 0.66, 0.7))
	texture = ImageTexture.create_from_image(_image)
	_mask_image = Image.create(MapWorld.COLS * MASK_SCALE, MapWorld.ROWS * MASK_SCALE, false, Image.FORMAT_RGBA8)
	_mask_image.fill(Color(1, 1, 1, 1))
	mask_texture = ImageTexture.create_from_image(_mask_image)
	RenderingServer.global_shader_parameter_set("exploration_mask", mask_texture)
	RenderingServer.global_shader_parameter_set("exploration_enabled", true)
	current = self
	if is_inside_tree() and get_parent() is Game:
		_track_tree(get_parent())
		get_tree().node_added.connect(_track_node)
		get_tree().node_removed.connect(_untrack_node)
		RenderingServer.frame_pre_draw.connect(_cull_geometry)


func _track_tree(node: Node) -> void:
	_track_node(node)
	for child in node.get_children():
		_track_tree(child)


func _track_node(node: Node) -> void:
	if (node is GeometryInstance3D or node is OmniLight3D) and get_parent().is_ancestor_of(node):
		var ancestor := node.get_parent()
		while ancestor != get_parent():
			if ancestor is Viewport or ancestor is CanvasLayer:
				return
			ancestor = ancestor.get_parent()
		if node is GeometryInstance3D:
			_geometry[node] = true
			if (get_parent() as Game).terrain.is_ancestor_of(node):
				_terrain_changed = true
		else:
			_lights[node] = true


func _untrack_node(node: Node) -> void:
	if _hidden.has(node):
		(node as GeometryInstance3D).layers = _hidden[node]
		_hidden.erase(node)
	_geometry.erase(node)
	if _hidden_lights.has(node):
		(node as OmniLight3D).light_cull_mask = _hidden_lights[node]
		_hidden_lights.erase(node)
	_lights.erase(node)


func _cull_geometry() -> void:
	var original := OriginalArt.in_use()
	if original and not private_online:
		_restore_geometry()
		return
	var game := get_parent() as Game
	var terrain := game.terrain
	if _terrain_changed:
		for item in terrain._props.values() + terrain._batches.values():
			if _hidden.has(item):
				item.layers = _hidden[item]
				_hidden.erase(item)
			_geometry.erase(item)
		_terrain_changed = false
	_update_coverage()
	var inverse := game.global_transform.affine_inverse()
	for item: GeometryInstance3D in _geometry.keys():
		if original and terrain.is_ancestor_of(item):
			if _hidden.has(item):
				item.layers = _hidden[item]
				_hidden.erase(item)
			continue
		if item.get_parent() == terrain and \
				(item.name.begins_with("Chunk_") or item.name in ["Water", "SeaFloor", "Kerbs"]):
			continue
		var bounds := (inverse * item.global_transform) * item.get_aabb()
		var col_start := floori((bounds.position.x + MapWorld.HALF) / MapWorld.TILE)
		var col_end := floori((bounds.end.x + MapWorld.HALF) / MapWorld.TILE)
		var row_start := floori((bounds.position.z + MapWorld.HALF) / MapWorld.TILE)
		var row_end := floori((bounds.end.z + MapWorld.HALF) / MapWorld.TILE)
		var hidden := private_online and (col_start < 0 or row_start < 0 or col_end >= MapWorld.COLS or row_end >= MapWorld.ROWS)
		hidden = hidden or _has_unexplored(maxi(0, col_start), maxi(0, row_start),
			mini(MapWorld.COLS, col_end + 1), mini(MapWorld.ROWS, row_end + 1))
		if hidden and not _hidden.has(item):
			_hidden[item] = item.layers
			item.layers = 0
		elif not hidden and _hidden.has(item):
			item.layers = _hidden[item]
			_hidden.erase(item)
	if private_online:
		for light: OmniLight3D in _lights:
			var at := inverse * light.global_position
			var hidden := not is_explored(Vector2(at.x, -at.z))
			if hidden and not _hidden_lights.has(light):
				_hidden_lights[light] = light.light_cull_mask
				light.light_cull_mask = 0
			elif not hidden and _hidden_lights.has(light):
				light.light_cull_mask = _hidden_lights[light]
				_hidden_lights.erase(light)

## Broad clutter bounds must not scan thousands of map cells on every rendered frame.
func _update_coverage() -> void:
	if _coverage_version == version:
		return
	var stride := MapWorld.COLS + 1
	for row in MapWorld.ROWS:
		var count := 0
		for col in MapWorld.COLS:
			count += explored[row * MapWorld.COLS + col]
			_coverage[(row + 1) * stride + col + 1] = _coverage[row * stride + col + 1] + count
	_coverage_version = version


func _has_unexplored(left: int, top: int, right: int, bottom: int) -> bool:
	if right <= left or bottom <= top:
		return false
	var stride := MapWorld.COLS + 1
	var count := _coverage[bottom * stride + right] - _coverage[top * stride + right] \
		- _coverage[bottom * stride + left] + _coverage[top * stride + left]
	return count < (right - left) * (bottom - top)


func _restore_geometry() -> void:
	for item: GeometryInstance3D in _hidden:
		if is_instance_valid(item):
			item.layers = _hidden[item]
	_hidden.clear()
	for light: OmniLight3D in _hidden_lights:
		if is_instance_valid(light):
			light.light_cull_mask = _hidden_lights[light]
	_hidden_lights.clear()


## Clears the fog within `radius` tiles of a game position.
func reveal(at: Vector2, radius: int, viewer: int = -1) -> void:
	var centre := Vector2i(floori((at.x + MapWorld.HALF) / MapWorld.TILE), floori((MapWorld.HALF - at.y) / MapWorld.TILE))
	var key := Vector2i(radius, viewer)
	if _last.get(key) == centre:
		return
	_last[key] = centre
	for row in range(maxi(0, centre.y - radius), mini(MapWorld.ROWS, centre.y + radius + 1)):
		for col in range(maxi(0, centre.x - radius), mini(MapWorld.COLS, centre.x + radius + 1)):
			var i := row * MapWorld.COLS + col
			if explored[i] == 1 or Vector2(col - centre.x, row - centre.y).length() > radius + 0.5:
				continue
			explored[i] = 1
			_image.set_pixel(col, row, Color(0, 0, 0, 0))
			_dirty = true
	var tile_at := Vector2((at.x + MapWorld.HALF) / MapWorld.TILE, (MapWorld.HALF - at.y) / MapWorld.TILE)
	var reach := radius + FEATHER
	for row in range(maxi(0, floori((tile_at.y - reach) * MASK_SCALE)), mini(_mask_image.get_height(), ceili((tile_at.y + reach) * MASK_SCALE))):
		for col in range(maxi(0, floori((tile_at.x - reach) * MASK_SCALE)), mini(_mask_image.get_width(), ceili((tile_at.x + reach) * MASK_SCALE))):
			var previous := _mask_image.get_pixel(col, row).a
			if previous == 0.0:
				continue
			var distance := Vector2((col + 0.5) / MASK_SCALE, (row + 0.5) / MASK_SCALE).distance_to(tile_at)
			var opacity := smoothstep(radius - FEATHER, radius + FEATHER, distance)
			if opacity >= previous:
				continue
			var colour := Color(1, 1, 1, opacity)
			if roundi(colour.a * 255.0) < roundi(previous * 255.0):
				_mask_image.set_pixel(col, row, colour)
				_dirty = true
	if _dirty:
		_dirty = false
		version += 1
		texture.update(_image)
		mask_texture.update(_mask_image)


## Keeps every friendly coloured object visible, with a one-tile border for its full model bounds.
func reveal_owned(world: MapWorld, team: int) -> void:
	var points := PackedVector2Array()
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			if world.cell_owner(col, row) == team:
				points.append(Vector2(col - 1, row - 1))
				points.append(Vector2(col + 2, row - 1))
				points.append(Vector2(col + 2, row + 2))
				points.append(Vector2(col - 1, row + 2))
	if points.is_empty():
		return
	var base := Geometry2D.convex_hull(points)
	var changed := false
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			var owner := world.cell_owner(col, row)
			if (owner >= 0 and owner != team) or not Geometry2D.is_point_in_polygon(Vector2(col + 0.5, row + 0.5), base):
				continue
			var i := row * MapWorld.COLS + col
			explored[i] = 1
			_image.set_pixel(col, row, Color(0, 0, 0, 0))
			_mask_image.fill_rect(Rect2i(col * MASK_SCALE, row * MASK_SCALE, MASK_SCALE, MASK_SCALE),
				Color(1, 1, 1, 0))
			changed = true
	if changed:
		version += 1
		texture.update(_image)
		mask_texture.update(_mask_image)


func is_explored(at: Vector2) -> bool:
	var col := floori((at.x + MapWorld.HALF) / MapWorld.TILE)
	var row := floori((MapWorld.HALF - at.y) / MapWorld.TILE)
	if col < 0 or row < 0 or col >= MapWorld.COLS or row >= MapWorld.ROWS:
		return not private_online
	return explored[row * MapWorld.COLS + col] == 1


func _exit_tree() -> void:
	_restore_geometry()
	if is_inside_tree():
		if RenderingServer.frame_pre_draw.is_connected(_cull_geometry):
			RenderingServer.frame_pre_draw.disconnect(_cull_geometry)
		if get_tree().node_added.is_connected(_track_node):
			get_tree().node_added.disconnect(_track_node)
		if get_tree().node_removed.is_connected(_untrack_node):
			get_tree().node_removed.disconnect(_untrack_node)
	if current == self:
		current = null
		RenderingServer.global_shader_parameter_set("exploration_enabled", false)
