## The land and the sea in the Original graphics (`OriginalArt`): one flat plane on which every map cell shows the
## 32 × 32 picture of its ground class, the sea included, and deep water goes on past the edge of the map
## (`shaders/original_ground.gdshader`).
class_name OriginalGround
extends MeshInstance3D

const SIZE := 3000.0

var _world: MapWorld
var _cells: Image  # a class per cell
var _texture: ImageTexture
var _changed := false
var _pits := {}  # cells whose hatch is open: they show the hole


## The ground's material, without a map's cells yet.
static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/original_ground.gdshader")
	mat.set_shader_parameter("palette", OriginalArt.palette_texture())
	mat.set_shader_parameter("pictures", OriginalArt.ground_pictures())
	mat.set_shader_parameter("averages", OriginalArt.ground_averages())
	mat.set_shader_parameter("map_half", MapWorld.HALF)
	mat.set_shader_parameter("tile", MapWorld.TILE)
	mat.set_shader_parameter("outside", OriginalArt.DEEP_WATER)
	return mat


## `cut` is the tabletop's sea (world x, z), empty on a screen.
func build(world: MapWorld, cut := Rect2()) -> void:
	_world = world
	name = "OriginalGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	var mat := material()
	if cut.has_area():
		mat.set_shader_parameter("area", Vector4(cut.position.x, cut.position.y, cut.end.x, cut.end.y))
		mat.set_shader_parameter("solid_sea", true)
	plane.material = mat
	mesh = plane
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cells = Image.create_empty(MapWorld.COLS, MapWorld.ROWS, false, Image.FORMAT_R8)
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			_write(col, row)
	_texture = ImageTexture.create_from_image(_cells)
	mat.set_shader_parameter("cells", _texture)
	_changed = false


## The class a cell shows now.
func shown(col: int, row: int) -> int:
	return _cells.get_pixel(col, row).r8


## Looks at a cell again: what stands on it changed.
func refresh(col: int, row: int) -> void:
	_write(col, row)


## Opens or shuts the hole of a bunker's pad.
func set_pit(col: int, row: int, open: bool) -> void:
	if open == _pits.has(Vector2i(col, row)):
		return
	if open:
		_pits[Vector2i(col, row)] = true
	else:
		_pits.erase(Vector2i(col, row))
	_write(col, row)


func _write(col: int, row: int) -> void:
	var kind := OriginalArt.PIT if _pits.has(Vector2i(col, row)) else OriginalArt.ground_class(_world, col, row)
	_cells.set_pixel(col, row, Color8(kind, 0, 0))
	_changed = true


func _process(_dt: float) -> void:
	show_changes()  # once a frame, however many cells a blast changed


## Draws the cells that have changed.
func show_changes() -> void:
	if _changed:
		_changed = false
		_texture.update(_cells)
