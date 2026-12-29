## The motor pool in the Original graphics (`OriginalArt`): the 1996 game's own side cut of the bunker, put together from
## its pictures as `sub_40B670` (sky, clouds, earth) and `sub_40BED0` (the bays, the lift) do. `MotorPool` runs it: which
## bay is chosen, the launch, the fade.
##
## The original draws it in a pane 320×152 px for one player and 156×149 for each of two, and places everything from the
## pane's own size, so a wider one only shows more sky and earth. Here the pane keeps that height in any window. It is
## drawn a whole number of screen pixels to each of its own and then brought to size, so no pixel comes out wider than
## the next.
class_name OriginalPool
extends TextureRect

const PANE_HEIGHT_SOLO := 152
const PANE_HEIGHT_SPLIT := 149
## The narrowest pane the original draws it in.
const PANE_WIDTH := 156

## The cels of ART.CAR it is drawn from.
const CUT := 2075  # the shaft and its four bays, 132×123
const PLATFORM := 2076
const LAMPLIGHT := 2077
const RAM := 2079
const BAY_SHADE := 2078
const EARTH := 2080  # and the 3 after it, 32×32
const HATCH := 2084  # the striped hatch in the skyline, 64×32
const SKYLINE := 2085  # and the next
const CLOUDS := 2087  # and the 2 after it
const LAMPS := 2091  # the row under the chosen bay, 3 steps

## Down from the pane's top, px: the second row of the skyline, the clouds, the earth and the cut.
const SKYLINE_Y := 16
const CLOUDS_Y := 4
const EARTH_Y := 42
const CUT_Y := 22
## The seed of its dice (`dword_4499EC`), to which the player's number is added.
const SEED := 1753004

## `unk_449C80`: each kind's picture (brown, the green one next) and, from the cut's corner in px, where its bay has the
## vehicle, the lamps, the light and the shade behind it.
const BAYS := {
	"tank": {"cel": 2094, "vehicle": Vector2(85, 54), "lamps": Vector2(87, 73), "light": Vector2(85, 52), "shade": Vector2(87, 45)},
	"jeep": {"cel": 2096, "vehicle": Vector2(85, 92), "lamps": Vector2(87, 112), "light": Vector2(85, 90), "shade": Vector2(87, 83)},
	"asv": {"cel": 2098, "vehicle": Vector2(13, 92), "lamps": Vector2(12, 112), "light": Vector2(13, 90), "shade": Vector2(15, 83)},
	"helicopter": {"cel": 2100, "vehicle": Vector2(13, 54), "lamps": Vector2(12, 73), "light": Vector2(13, 52), "shade": Vector2(15, 45)},
}
## A vehicle stands this far into its bay, its picture (64×32) at half size.
const VEHICLE_INSET := Vector2(2, 3)
const VEHICLE_SIZE := Vector2(32, 16)
## The lamps' picture lies this far in, a hair narrower than it is; the bays right of the shaft have it the other way
## round. A step takes 16 ticks.
const LAMPS_INSET := Vector2(0.4, 1)
const LAMPS_WIDTH := 35 * 0.984375
const LAMPS_WIDTH_MIRRORED := 35 * 0.953125
const LAMPS_MIRRORED_X := 36.0
const LAMPS_TICKS := 16
## The lift's left edge.
const LIFT_X := 51.5

var _slot := 0
var _solo := true
var _viewport: SubViewport
var _behind: Control
var _light: Control
var _lift_box: Control
var _pictures := {}  # cel → Texture2D
## The pane in the original's px, and what of it never moves.
var _pane := Vector2i.ZERO
var _backdrop: ImageTexture

var _lives := {}
var _chosen := ""
var _lamp_step := 0
## Px down from the cut's top.
var _lift := MotorPool.REST_PX
## The vehicle that is leaving, "" for none, and how far it is from its place in the bay, px.
var _leaving := ""
var _moved := Vector2.ZERO
var _dice := 0


## Before it goes into the tree.
func setup(slot: int, team: int, solo: bool) -> void:
	_slot = slot
	_solo = solo
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for cel: int in [PLATFORM, RAM, BAY_SHADE, LAMPS, LAMPS + 1, LAMPS + 2]:
		_pictures[cel] = ImageTexture.create_from_image(OriginalArt.picture(cel))
	for kind: String in BAYS:
		_pictures[kind] = ImageTexture.create_from_image(OriginalArt.team_picture(BAYS[kind]["cel"], team))
	_pictures[LAMPLIGHT] = ImageTexture.create_from_image(OriginalArt.light_picture(LAMPLIGHT))
	_viewport = SubViewport.new()
	_viewport.disable_3d = true
	render(false)
	add_child(_viewport)
	_behind = _layer(_draw_behind)
	_light = _layer(_draw_light)
	_lift_box = _layer(_draw_lift)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add


## Whether it is drawn at all: only while it shows (`MotorPool`).
func render(on: bool) -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _layer(drawing: Callable) -> Control:
	var c := Control.new()
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	c.draw.connect(drawing)
	_viewport.add_child(c)
	return c


func _ready() -> void:
	texture = _viewport.get_texture()
	resized.connect(_fit)
	get_tree().root.size_changed.connect(_fit)
	_fit()


## The pane for this control's shape, and the whole number of screen pixels to each of its own: an even one, as the
## vehicles' pictures have two to each.
func _fit() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var pane := pane_for(size, _solo)
	if pane != _pane:
		_pane = pane
		_backdrop = ImageTexture.create_from_image(_build_backdrop())
	var window := size * get_tree().root.get_final_transform().get_scale() * get_global_transform_with_canvas().get_scale()
	var zoom := maxi(2 * ceili(window.y / pane.y / 2.0), 2)
	_viewport.size = pane * zoom
	_viewport.canvas_transform = Transform2D.IDENTITY.scaled(Vector2(zoom, zoom))
	_redraw()


## The pane, in the original's px, for a view of this shape: an even width, so that the cut stands on whole pixels.
static func pane_for(view: Vector2, solo: bool) -> Vector2i:
	var h := PANE_HEIGHT_SOLO if solo else PANE_HEIGHT_SPLIT
	var w := 2 * ceili(h * view.x / view.y / 2.0)
	return Vector2i(w, h) if w >= PANE_WIDTH else Vector2i(PANE_WIDTH, ceili(PANE_WIDTH * view.y / view.x))


func _redraw() -> void:
	for c: Control in [_behind, _light, _lift_box]:
		c.queue_redraw()


# ── state ─────────────────────────────────────────────────────────────────────


## Whose bays have a vehicle left (`lives`, by kind), the chosen kind, and the lamps' step at `time` (s).
func show_bays(lives: Dictionary, chosen: String, time: float) -> void:
	var step := int(time * 60.0 / LAMPS_TICKS) % 3
	if lives == _lives and chosen == _chosen and step == _lamp_step:
		return
	_lives = lives.duplicate()
	_chosen = chosen
	_lamp_step = step
	_redraw()


## The lift `lift` px down and `leaving` (a kind, "" for none) `moved` px from its place.
func pose(lift: float, leaving: String, moved: Vector2) -> void:
	if lift == _lift and leaving == _leaving and moved == _moved:
		return
	_lift = lift
	_leaving = leaving
	_moved = moved
	_redraw()


# ── the picture ───────────────────────────────────────────────────────────────


func _corner() -> Vector2:
	@warning_ignore("integer_division")
	return Vector2((_pane.x - 132) / 2, CUT_Y)


func _has_vehicle(kind: String) -> bool:
	return kind == _leaving or int(_lives.get(kind, 0)) > 0


## The chosen bay is lit only with a vehicle in it, as in Open Fire's; the original never lets another be chosen.
func _is_lit() -> bool:
	return BAYS.has(_chosen) and _has_vehicle(_chosen)


func _draw_behind() -> void:
	if _backdrop == null:
		return
	_behind.draw_texture(_backdrop, Vector2.ZERO)
	var corner := _corner()
	if _is_lit():
		_behind.draw_texture(_pictures[BAY_SHADE], corner + BAYS[_chosen]["shade"])
	for kind: String in BAYS:
		if _has_vehicle(kind):
			var at: Vector2 = corner + BAYS[kind]["vehicle"] + VEHICLE_INSET + (_moved if kind == _leaving else Vector2.ZERO)
			_behind.draw_texture_rect(_pictures[kind], Rect2(at, VEHICLE_SIZE), false)
	if _is_lit():
		var lamps: Vector2 = BAYS[_chosen]["lamps"]
		var rect := Rect2(corner + lamps + LAMPS_INSET, Vector2(LAMPS_WIDTH, 2))
		if lamps.x > LIFT_X:
			rect.position.x += LAMPS_MIRRORED_X - LAMPS_WIDTH_MIRRORED
			rect.size.x = -LAMPS_WIDTH_MIRRORED  # drawn the other way round, in the same place
		_behind.draw_texture_rect(_pictures[LAMPS + _lamp_step], rect, false)


func _draw_light() -> void:
	if _is_lit():
		_light.draw_texture(_pictures[LAMPLIGHT], _corner() + BAYS[_chosen]["light"])


## The ram, stretched from the platform to below the pane, and the platform.
func _draw_lift() -> void:
	var at := _corner() + Vector2(LIFT_X, _lift)
	_lift_box.draw_texture_rect(_pictures[RAM], Rect2(at, Vector2(32, _pane.y + 2 - at.y)), false)
	_lift_box.draw_texture(_pictures[PLATFORM], at)


## What stands still: the skyline to both sides of the hatch, the clouds, the earth in columns and the cut in it. The
## dice are the original's, so it is the same bunker.
func _build_backdrop() -> Image:
	var img := Image.create_empty(_pane.x, _pane.y, false, Image.FORMAT_RGBA8)
	var cels := {}
	for cel: int in [CUT] + range(EARTH, CLOUDS + 3):
		cels[cel] = OriginalArt.picture(cel)
	var put := func(cel: int, x: int, y: int) -> void:
		var from: Image = cels[cel]
		img.blend_rect(from, Rect2i(Vector2i.ZERO, from.get_size()), Vector2i(x, y))
	@warning_ignore("integer_division")
	var middle := _pane.x / 2 - 32
	_seed(_slot + SEED)
	put.call(HATCH, middle, 0)
	put.call(HATCH, middle, SKYLINE_Y)
	var x := middle
	while x >= 0:
		x -= 64
		put.call(SKYLINE + _roll(2), x, 0)
		put.call(SKYLINE + _roll(2), x, SKYLINE_Y)
	x = middle + 64
	while x < _pane.x:
		put.call(SKYLINE + _roll(2), x, 0)
		put.call(SKYLINE + _roll(2), x, SKYLINE_Y)
		x += 64
	for cloud_x in range(0, _pane.x, 64):
		put.call(CLOUDS + _roll(3), cloud_x, CLOUDS_Y)
	for column in range(0, _pane.x, 32):
		_seed(_slot + (column << 16) + SEED)
		for y in range(EARTH_Y, _pane.y, 32):
			put.call(EARTH + _roll(4), column, y)
	var corner := Vector2i(_corner())
	put.call(CUT, corner.x, corner.y)
	return img


## `sub_4387A0` and `sub_42DF00`: the C library's dice, 0 to `n` − 1.
func _seed(value: int) -> void:
	_dice = value & 0xFFFFFFFF


func _roll(n: int) -> int:
	_dice = (_dice * 214013 + 2531011) & 0xFFFFFFFF
	return (n * ((((_dice >> 16) & 0x7FFF) * 2) & 0xFFFF)) >> 16
