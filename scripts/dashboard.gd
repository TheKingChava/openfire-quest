## A vehicle's dashboard in the console (`BottomBar`): each of the four laid out as the original's own console picture for
## it (cels 1943–1946), drawn here in our own steel. The tank has its radar behind a hinged door and two gauges in a
## stepped plate; the jeep a round dial, a lamp for its beacon and its grenades standing on a wooden rack; the ASV three
## gauges beside its radar; the helicopter a round scope between four little instruments, with the weapon in use lit up.
## No original art.
##
## Everything is placed in the original's px ("cells", 144 × 56). A wider console gives the extra ones to the gauges, the
## radar and the rack (`STRETCH`) and moves the rest apart. What stays put is drawn here, once; what moves with the
## vehicle on `_live`, when it changes (`refresh`); the radar lies between, and the helicopter's round frame over it.
class_name Dashboard
extends Control

const CELLS := Vector2(144, 56)
const STEEL := Color("6b7088")
const PLATE := Color("7d8299")
const PLATE_UP := Color("8f94a9")
const LIGHT := Color("b9bdca")
const SHADE := Color("474b66")
const DEEP := Color("2c2f49")
const GLASS := Color("191b33")
const TRACK := Color("102121")
const WOOD := Color("7a5a2c")
const YELLOW := Color("ffdc1e")
const RED := Color("e01818")
## Which stretches of the original's width take up a wider console's extra cells: [from, to, share].
const STRETCH := {
	"tank": [[20.0, 50.0, 0.3], [90.0, 115.0, 0.7]],
	"jeep": [[88.0, 129.0, 1.0]],
	"asv": [[31.0, 62.0, 0.65], [90.0, 127.0, 0.35]],
	"helicopter": [[10.0, 33.0, 0.5], [111.0, 134.0, 0.5]],
}
## The gauges' tracks (`GAUGE_PX` long) and the radar's glass, in cells.
const GAUGES := {
	"tank": {"fuel": Rect2(89, 12, 39, 4), "ammo": Rect2(77, 31, 39, 4)},
	"jeep": {"fuel": Rect2(15, 10, 36, 3)},
	"asv": {"ammo": Rect2(29, 11, 45, 3), "fuel": Rect2(19, 26, 45, 3), "ammo2": Rect2(29, 41, 45, 3)},
	"helicopter": {"fuel": Rect2(9, 25, 25, 3), "ammo": Rect2(55, 45, 49, 3), "ammo2": Rect2(110, 25, 25, 3)},
}
const DIAL := Vector2(34, 33.5)
const DIAL_R := 18.0
const RADAR := {"tank": Rect2(19, 11, 32, 32), "asv": Rect2(89, 9, 39, 34), "helicopter": Rect2(56, 5, 32, 32)}

var kind := "tank"
var team := 0
## Each gauge's level (0–1) and colour.
var levels := {"fuel": 0.0, "ammo": 0.0, "ammo2": 0.0}
var colors := {"fuel": YELLOW, "ammo": YELLOW, "ammo2": YELLOW}
## The helicopter's weapon in use.
var missiles := false
## The jeep's: grenades left, speed as a share of its top speed (the needle eases after it), beacon ("off", "flag",
## "flag_locked" or "bunker"), and the lamps for a flag aboard and for its floats.
var grenades := 0
var speed := 0.0
var beacon := "off"
var flag := false
var floats := false
var radar := Minimap.new()
var _live := Control.new()
var _front := Control.new()
var _needle := 0.0
## What was drawn last (`refresh`).
var _still := []
var _moving := []
var _pointed := Minimap.NO_ONE


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar.radar_style = true
	for c: Control in [_live, radar, _front]:
		add_child(c)
	for c: Control in [_live, _front]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_live.draw.connect(_draw_live)
	_front.draw.connect(_draw_front)
	resized.connect(_place)


func show_kind(p_kind: String, p_team: int) -> void:
	kind = p_kind
	team = p_team
	_place()


## Draws again what has changed since the last time.
func refresh(dt: float) -> void:
	_needle = lerpf(_needle, speed, minf(1.0, dt * 8.0))
	var still := [grenades, missiles]
	if still != _still:
		_still = still
		queue_redraw()
	var moving := [flag, floats, beacon, snappedf(_needle, 0.004), beacon == "flag_locked" and _blink()]
	for key in GAUGES[kind]:
		moving.append_array([_fill(key), colors[key]])
	if moving != _moving:
		_moving = moving
		_live.queue_redraw()
	if radar.pointer != _pointed:
		_pointed = radar.pointer
		_front.queue_redraw()


func _blink() -> bool:
	return fmod(Time.get_ticks_msec() / 1000.0, 0.25) < 0.125


func _k() -> float:
	return size.y / CELLS.y


## How many cells wider than the original's this console is.
func _extra() -> float:
	return maxf(0.0, size.x / _k() - CELLS.x)


func _x(x: float) -> float:
	var out := x
	for part: Array in STRETCH[kind]:
		out += _extra() * part[2] * clampf((x - part[0]) / (part[1] - part[0]), 0.0, 1.0)
	return out


## A rectangle of the original's, where it is here.
func _r(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(_x(x), y, _x(x + w) - _x(x), h)


func _wide(r: Rect2) -> Rect2:
	return _r(r.position.x, r.position.y, r.size.x, r.size.y)


func _place() -> void:
	# The jeep never sees the map: the original's console has the dial there, and its beacon for a radar (`sub_416100`).
	radar.visible = RADAR.has(kind)
	if radar.visible:
		radar.cells = RADAR[kind].size.y
		radar.scope = kind == "helicopter"
		var r := _wide(RADAR[kind])
		radar.position = r.position * _k()
		radar.size = r.size * _k()
	queue_redraw()
	_live.queue_redraw()
	_front.queue_redraw()


func _disc(c: Vector2, r: float, col: Color, ci: CanvasItem = self) -> void:
	ci.draw_circle(c, r, col, true, -1.0, true)


# ── steel ─────────────────────────────────────────────────────────────────────


func _up(r: Rect2, fill := PLATE, e := 1.0, ci: CanvasItem = self) -> void:
	ci.draw_rect(Rect2(r.position + Vector2(e, e), r.size), Color(DEEP, 0.55))
	ci.draw_rect(r, fill)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, e)), LIGHT)
	ci.draw_rect(Rect2(r.position, Vector2(e, r.size.y)), LIGHT.darkened(0.08))
	ci.draw_rect(Rect2(r.position.x, r.end.y - e, r.size.x, e), SHADE)
	ci.draw_rect(Rect2(r.end.x - e, r.position.y, e, r.size.y), SHADE)
	ci.draw_rect(Rect2(r.position, Vector2(e, e)), Color.WHITE)


func _down(r: Rect2, fill := GLASS, e := 1.0, ci: CanvasItem = self) -> void:
	ci.draw_rect(r.grow(e), SHADE)
	ci.draw_rect(Rect2(r.position.x - e, r.end.y, r.size.x + 2 * e, e), LIGHT)
	ci.draw_rect(Rect2(r.end.x, r.position.y - e, e, r.size.y + 2 * e), LIGHT.darkened(0.08))
	ci.draw_rect(r, fill)


func _screw(x: float, y: float, r := 1.0, ci: CanvasItem = self) -> void:
	_disc(Vector2(x + r * 0.35, y + r * 0.35), r * 1.15, DEEP, ci)
	_disc(Vector2(x, y), r, PLATE_UP, ci)
	_disc(Vector2(x - r * 0.25, y - r * 0.25), r * 0.5, LIGHT, ci)


func _tracks() -> void:
	for key in GAUGES[kind]:
		_down(_wide(GAUGES[kind][key]), TRACK, 0.8)


## A gauge's fill in whole px of the screen, by the original's rule (`originalGauges.ts`: `floor(ratio · w + 0.9)`).
func _fill(key: String) -> float:
	return floorf(clampf(levels[key], 0.0, 1.0) * _wide(GAUGES[kind][key]).size.x * _k() + 0.9)


# ── signs ─────────────────────────────────────────────────────────────────────


## A yellow jerrycan with its red cap, about 10 × 10 cells from (x, y).
func _jerrycan(x: float, y: float, body := YELLOW) -> void:
	var at := Vector2(x, y)
	draw_rect(Rect2(at + Vector2(-0.8, -0.8), Vector2(11.6, 11.8)), DEEP)
	var can := PackedVector2Array([Vector2(0, 2), Vector2(2.4, 2), Vector2(3.4, 1), Vector2(4.2, 0.2), Vector2(9.2, 0.2), Vector2(10, 1), Vector2(10, 10), Vector2(0, 10)])
	for i in can.size():
		can[i] += at
	draw_colored_polygon(can, body)
	draw_rect(Rect2(at + Vector2(5, 1.2), Vector2(3.8, 0.9)), DEEP)
	draw_rect(Rect2(at + Vector2(0, 0.6), Vector2(2.4, 1.4)), RED)
	for d in [1.0, -1.0]:
		draw_line(at + Vector2(5 - 3 * d, 3.6), at + Vector2(5 + 3 * d, 8.8), body.darkened(0.55), 0.9, true)
	draw_rect(Rect2(at + Vector2(0, 9.2), Vector2(10, 0.8)), body.darkened(0.2))


## Two rounds side by side: red nose, yellow and red bands, dark base (or grey, when the weapon isn't the one picked).
func _rounds(x: float, y: float, lit := true) -> void:
	for i in 2:
		var at := Vector2(x + i * 6.0, y)
		draw_rect(Rect2(at + Vector2(-0.8, -0.6), Vector2(4.6, 11.4)), DEEP if lit else SHADE)
		var nose := PackedVector2Array([at + Vector2(0, 2.6), at + Vector2(0.6, 0.8), at + Vector2(1.5, 0), at + Vector2(2.4, 0.8), at + Vector2(3, 2.6)])
		draw_colored_polygon(nose, RED if lit else DEEP)
		draw_rect(Rect2(at + Vector2(0, 2.6), Vector2(3, 7.4)), YELLOW if lit else DEEP)
		if lit:
			draw_rect(Rect2(at + Vector2(0, 5), Vector2(3, 0.9)), RED)
			draw_rect(Rect2(at + Vector2(0, 8.6), Vector2(3, 1.4)), Color("b9940c"))
			draw_rect(Rect2(at + Vector2(0.4, 2.6), Vector2(0.6, 6)), Color(1, 1, 1, 0.45))


func _mine(x: float, y: float) -> void:
	var c := Vector2(x, y)
	_disc(c, 5.0, DEEP)
	_disc(c, 4.3, YELLOW)
	for a in 4:
		var d := Vector2.from_angle(a * PI / 2)
		draw_line(c + d * 1.6, c + d * 4.3, RED, 1.2, true)
	_disc(c, 1.9, RED)
	_disc(c, 1.0, DEEP)


func _missile(x: float, y: float, lit: bool) -> void:
	var at := Vector2(x, y)
	var body := YELLOW if lit else DEEP
	var red := RED if lit else DEEP
	draw_colored_polygon(_moved([Vector2(-1.7, 3), Vector2(0, 0), Vector2(1.7, 3)], at), red)
	draw_rect(Rect2(at + Vector2(-1.7, 3), Vector2(3.4, 7)), body)
	for side in [-1.0, 1.0]:
		draw_colored_polygon(_moved([Vector2(1.7 * side, 3), Vector2(3.4 * side, 5), Vector2(1.7 * side, 5)], at), red)
		draw_colored_polygon(_moved([Vector2(1.7 * side, 7), Vector2(3.8 * side, 10), Vector2(1.7 * side, 10)], at), red)
	if lit:
		draw_rect(Rect2(at + Vector2(-1.1, 3), Vector2(0.7, 7)), Color(1, 1, 1, 0.45))
		draw_rect(Rect2(at + Vector2(-0.9, 10), Vector2(1.8, 0.9)), Color("ff8c00"))


static func _moved(pts: Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(p + by)
	return out


# ── the four ──────────────────────────────────────────────────────────────────


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_k(), _k()))
	var w := size.x / _k()
	_up(Rect2(0, 0, w, CELLS.y), STEEL, 1.0)
	match kind:
		"tank":
			_tank()
		"jeep":
			_jeep()
		"asv":
			_asv()
		"helicopter":
			_heli()
	_tracks()
	draw_set_transform(Vector2.ZERO)


## What moves: the gauges, and the jeep's lamps and dial.
func _draw_live() -> void:
	var k := _k()
	for key in GAUGES[kind]:
		var r := _wide(GAUGES[kind][key])
		var w := _fill(key)
		if w <= 0.0:
			continue
		var c: Color = colors[key]
		var at := r.position * k
		var h := r.size.y * k
		_live.draw_rect(Rect2(at, Vector2(w, h)), c)
		_live.draw_rect(Rect2(at, Vector2(w, maxf(1.0, h * 0.28))), c.lightened(0.35))
		_live.draw_rect(Rect2(at.x, at.y + h - maxf(1.0, k * 0.5), w, maxf(1.0, k * 0.5)), c.darkened(0.25))
	if kind == "jeep":
		_live.draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
		_lamp(Vector2(76.5, 13.5))
		_box_lamp(_box_at(0), flag, Color("4dff59"))
		_box_lamp(_box_at(1), floats, Color("ffcc33"))
		_dial_needle()


func _tank() -> void:
	# The radar's door, on two hinges.
	_up(_r(9, 5, 55, 47), PLATE_UP.darkened(0.06))
	for y in [10.0, 34.0]:
		_up(Rect2(3.5, y, 9, 10), PLATE, 0.8)
		draw_rect(Rect2(5, y + 4.5, 4, 1.2), DEEP)
		_screw(13, y + 1.6, 1.7)
		_screw(13, y + 8, 1.7)
	_down(_wide(RADAR["tank"]), GLASS, 1.6)
	_down(_r(18, 47, 34, 1), PLATE.darkened(0.1), 0.6)
	for y in [9.0, 21.0, 36.0, 47.5]:
		_screw(_x(57), y, 0.9)
	draw_rect(Rect2(_x(56), 24.5, 2, 8), DEEP)
	_up(Rect2(_x(54), 27, 6, 2.6), LIGHT.darkened(0.08), 0.7)
	# The gauges' plate: fuel on top with its can on the left, the rounds' step on the right.
	_up(_r(67, 5, 72, 38), PLATE)
	_up(_r(71, 8, 62, 11), PLATE_UP.darkened(0.08), 0.8)
	_up(_r(71, 8, 16, 16), PLATE_UP.darkened(0.08), 0.8)
	draw_rect(_r(86, 8.8, 2, 9.4), PLATE_UP.darkened(0.08))
	_down(_r(92, 22, 21, 1), PLATE.darkened(0.1), 0.6)
	_up(_r(72, 27, 61, 11), PLATE_UP.darkened(0.08), 0.8)
	_up(_r(117, 22, 16, 16), PLATE_UP.darkened(0.08), 0.8)
	draw_rect(_r(116, 28, 2, 9), PLATE_UP.darkened(0.08))
	_jerrycan(_x(74), 11.4)
	_rounds(_x(120.6), 25.4)
	# Two switches and a strip of three dark windows.
	for x: float in [70.0, 124.0]:
		_up(Rect2(_x(x) - 1.5, 45.5, 3, 6), PLATE, 0.7)
		_up(Rect2(_x(x) + 1, 45, 14, 7.5), PLATE, 0.8)
		_down(Rect2(_x(x) + 4.5, 48, 7, 1), PLATE.darkened(0.15), 0.5)
	var strip := Rect2(_x(88), 45, _x(119) - _x(88), 7.5)
	_up(strip, PLATE, 0.8)
	for i in 3:
		_down(Rect2(strip.position.x + strip.size.x * (0.2 + 0.3 * i) - 2, 47.4, 4, 2.4), GLASS, 0.6)


func _jeep() -> void:
	var w := size.x / _k()
	var dash := PackedVector2Array([Vector2(2, 19), Vector2(9, 4), Vector2(w - 9, 4), Vector2(w - 2, 19), Vector2(w - 2, 51), Vector2(2, 51)])
	draw_colored_polygon(_moved(Array(dash), Vector2(1, 1)), DEEP)
	draw_colored_polygon(dash, PLATE_UP)
	draw_polyline(PackedVector2Array([dash[5], dash[0], dash[1], dash[2]]), LIGHT, 1.0, true)
	draw_polyline(PackedVector2Array([dash[2], dash[3], dash[4], dash[5]]), SHADE, 1.0, true)
	# Grab handles.
	for x: float in [7.5, w - 7.5]:
		draw_rect(Rect2(x - 0.4, 21, 3, 26), Color(DEEP, 0.5))
		_up(Rect2(x - 2.5, 19, 5, 4), PLATE_UP, 0.7)
		_up(Rect2(x - 2.5, 44, 5, 4), PLATE_UP, 0.7)
		_up(Rect2(x - 1.3, 21, 2.6, 25), LIGHT.darkened(0.05), 0.7)
	# Fuel, its can on the right.
	_up(_r(11, 7, 45, 8.5), PLATE, 0.8)
	_up(_r(52, 7, 15, 14.5), PLATE, 0.8)
	draw_rect(_r(51, 8, 2, 6.6), PLATE)
	_jerrycan(54.5, 9.6)
	# The glove box, with the lamps for the flag and the floats.
	var box := _r(86, 7, 46, 11)
	for x: float in [box.position.x + 6, box.end.x - 12]:
		_up(Rect2(x, 17, 6, 3.5), PLATE, 0.6)
	_up(box, PLATE_UP.lightened(0.05), 0.9)
	_engrave(_box_at(0) + Vector2(3.2, 2.1), "FLAG")
	_engrave(_box_at(1) + Vector2(3.2, 2.1), "FLOATS")
	_dial(DIAL, DIAL_R)
	_rack()


## Where the glove box's lamps are: the flag's and the floats'.
func _box_at(i: int) -> Vector2:
	var box := _r(86, 7, 46, 11)
	return Vector2(box.position.x + (5.0 if i == 0 else box.size.x * 0.5), 12.5)


## The jeep's beacon (`sub_416100`: a 16 px cel at 69, 6 on the original's console).
func _lamp(c: Vector2) -> void:
	var col := Color("3b3f58")
	match beacon:
		"flag":
			col = Color(0.25, 1.0, 0.35)
		"flag_locked":
			col = Color(0.6, 1.0, 0.6) if _blink() else Color(0.25, 1.0, 0.35)
		"bunker":
			col = Color(1.0, 0.25, 0.2)
	_disc(c + Vector2(0.8, 0.8), 5.6, SHADE, _live)
	_disc(c, 5.4, PLATE, _live)
	_disc(c, 4.2, DEEP, _live)
	_disc(c, 3.4, col, _live)
	_disc(c - Vector2(1.1, 1.1), 1.0, Color(1, 1, 1, 0.45), _live)


func _box_lamp(c: Vector2, lit: bool, col: Color) -> void:
	_disc(c, 1.9, DEEP, _live)
	_disc(c, 1.4, col if lit else col.darkened(0.72), _live)


## `text` sunk into the steel, its baseline from `at`.
func _engrave(at: Vector2, text: String) -> void:
	var k := _k()
	var font := UiTheme.heading_font()
	var px := int(round(5.6 * k))
	draw_set_transform(Vector2.ZERO)
	draw_string(font, at * k + Vector2(0, maxf(1.0, 0.5 * k)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, LIGHT)
	draw_string(font, at * k, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, DEEP)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))


## The jeep's round dial: a white face with a dotted scale, a blue arc and two windows. In the original it is all one
## picture; here its red needle shows the speed (`_dial_needle`).
func _dial(c: Vector2, r: float) -> void:
	var blue := Color("3a8ee0")
	_disc(c + Vector2(1, 1), r, SHADE)
	_disc(c, r, PLATE)
	_disc(c, r * 0.93, LIGHT)
	_disc(c + Vector2(0.5, 0.5), r * 0.86, SHADE)
	var f := r * 0.76
	_disc(c, f, Color("c9f4ff"))
	_disc(c + Vector2(1, 1), f * 0.9, Color("ffffff"))
	for i in 9:
		_disc(c + Vector2.from_angle(deg_to_rad(-160.0 + i * 17.5)) * f * 0.78, 0.55, blue)
	draw_arc(c + Vector2(0, f * 0.12), f * 0.42, PI, TAU, 20, blue, 1.1, true)
	draw_line(c + Vector2(-f * 0.85, f * 0.12), c + Vector2(f * 0.85, f * 0.12), blue, 0.8, true)
	for side in [-1.0, 1.0]:
		var win := Rect2(c + Vector2(side * f * 0.38 - 3.2, f * 0.3), Vector2(6.4, 4.4))
		draw_rect(win, blue)
		draw_rect(win.grow(-0.9), Color.WHITE)
		draw_rect(Rect2(win.position + Vector2(2.2 if side < 0 else 3.4, 0.9), Vector2(0.9, 2.6)), RED)


## Along the dotted scale, from rest on the left to the jeep's top speed on the right.
func _dial_needle() -> void:
	var f := DIAL_R * 0.76
	var hub := DIAL + Vector2(0, f * 0.1)
	_live.draw_line(hub, hub + Vector2.from_angle(deg_to_rad(-160.0 + 140.0 * clampf(_needle, 0.0, 1.0))) * f * 0.68, RED, 1.6, true)
	_disc(hub, 1.5, RED, _live)


## Two planks on uprights, the grenades standing on them, eight a plank.
func _rack() -> void:
	var a := _x(55)
	var b := _x(132)
	for x: float in [a + 1.5, b - 5.5]:
		draw_rect(Rect2(x, 23, 4, 31), WOOD.darkened(0.25))
		draw_rect(Rect2(x, 23, 1, 31), WOOD.lightened(0.12))
	for row in 2:
		var y := 30.0 + 18.0 * row
		var plank := Rect2(a, y, b - a, 6.0)
		draw_rect(Rect2(plank.position + Vector2(1, 1.4), plank.size), Color(DEEP, 0.6))
		draw_rect(plank, WOOD)
		draw_rect(Rect2(plank.position, Vector2(plank.size.x, 1)), WOOD.lightened(0.3))
		draw_rect(Rect2(plank.position + Vector2(0, 5.2), Vector2(plank.size.x, 0.8)), WOOD.darkened(0.45))
		for g in 3:
			draw_line(plank.position + Vector2(4 + g * 23, 2.2 + g), plank.position + Vector2(18 + g * 25, 2.4 + g), WOOD.darkened(0.2), 0.5, true)
		for x: float in [a + 3.5, b - 3.5]:
			_screw(x, y + 3, 0.8)
		var step := (b - a - 6.0) / 8.0
		for i in 8:
			if row * 8 + i < grenades:
				_grenade(a + 3.0 + step * (i + 0.5), y)


func _grenade(x: float, foot: float) -> void:
	var body := Color("6e5230") if team == 0 else Color("5f6b2c")
	var c := Vector2(x, foot - 3.1)
	_disc(c, 3.4, body.darkened(0.5))
	_disc(c, 2.9, body)
	draw_line(c + Vector2(-2.6, 0.2), c + Vector2(2.6, 0.2), body.darkened(0.4), 0.6, true)
	draw_line(c + Vector2(0, -2.5), c + Vector2(0, 2.7), body.darkened(0.4), 0.6, true)
	_disc(c - Vector2(1, 1), 0.8, body.lightened(0.35))
	draw_rect(Rect2(c + Vector2(-1.3, -4.9), Vector2(2.6, 2)), LIGHT)
	draw_line(c + Vector2(1, -4.4), c + Vector2(3.2, -1.6), LIGHT.darkened(0.25), 0.8, true)


func _asv() -> void:
	for y in [3.0, 20.0, 37.0]:
		_up(Rect2(4, y, 7, 2.4), PLATE_UP, 0.6)
		_up(Rect2(4, y + 3.4, 7, 11.5), PLATE_UP, 0.8)
	for x: float in [_x(40), _x(53)]:
		for y in [4.5, 18.5, 33.5, 48.0]:
			_screw(x, y, 0.8)
	# Missiles, fuel, mines: the middle one the other way round.
	var fill := PLATE_UP.darkened(0.08)
	for row: Array in [[14.0, 29.0, 5.0], [14.0, 29.0, 35.0]]:
		_up(_r(27, row[2] + 3.0, 52, 9), fill, 0.8)
		_up(_r(14, row[2], 15, 15), fill, 0.8)
		draw_rect(_r(28, row[2] + 4.0, 2, 7), fill)
		for y in [1.8, 5.4]:
			_screw(_x(77), row[2] + 3.6 + y, 0.6)
	_up(_r(14, 23, 52, 9), fill, 0.8)
	_up(_r(64, 20, 15, 15), fill, 0.8)
	draw_rect(_r(63, 24, 2, 7), fill)
	for y in [1.8, 5.4]:
		_screw(16.4, 23.6 + y, 0.6)
	_rounds(17.6, 7.6)
	_jerrycan(_x(66.5), 22.4)
	_mine(21.5, 42.5)
	# The radar's plate, latched on the right.
	var plate := _r(81, 4, 55, 47)
	for y in [10.0, 24.5, 39.0]:
		_up(Rect2(plate.end.x - 1, y, 4.5, 8), PLATE, 0.7)
		draw_rect(Rect2(plate.end.x, y + 2.6, 3, 0.6), DEEP)
		draw_rect(Rect2(plate.end.x, y + 5, 3, 0.6), DEEP)
	_up(plate, PLATE_UP.darkened(0.03))
	_down(_wide(RADAR["asv"]), GLASS, 1.6)
	for x: float in [plate.position.x + 3.6, plate.end.x - 4]:
		for y in [12.0, 15.0, 25.0, 28.0, 38.0, 41.0]:
			_screw(x, y, 0.8)


func _heli() -> void:
	var w := size.x / _k()
	var mid := w * 0.5
	# Four little instruments in the corners, a button under each.
	for i in 4:
		var x: float = [5.0, 18.0, w - 27.0, w - 14.0][i]
		draw_rect(Rect2(x, 2.6, 9, 1), PLATE_UP)
		_down(Rect2(x, 6, 9, 9), Color("eafcff"), 1.2)
		_instrument(i, Vector2(x + 4.5, 10.5))
		_up(Rect2(x, 36.4, 9, 1.6), PLATE_UP, 0.5)
		_up(Rect2(x - 1, 39, 11, 11), LIGHT.darkened(0.12), 1.0)
		_down(Rect2(x + 3, 43, 3, 3), DEEP, 0.9)
	# The braces from the scope's shoulders down to the gauges.
	var brace := PackedVector2Array([Vector2(mid - 25, 1), Vector2(mid + 25, 1), Vector2(mid + 45, 20), Vector2(mid - 45, 20)])
	draw_colored_polygon(brace, PLATE)
	draw_line(brace[0], brace[3], LIGHT, 1.2, true)
	draw_line(brace[1], brace[2], DEEP, 1.6, true)
	for i in 4:
		for side in [-1.0, 1.0]:
			_screw(mid + side * (24.0 + 5.0 * i), 4.0 + 4.6 * i, 0.9)
	# Fuel to the left, missiles to the right, shells below.
	var fill := PLATE_UP.darkened(0.08)
	_up(Rect2(2, 19, mid - 52 + 18, 14), fill, 0.9)
	_up(Rect2(mid + 34, 19, w - 2 - mid - 34, 14), fill, 0.9)
	_up(Rect2(mid - 36, 38, 72, 16), fill, 0.9)
	_up(Rect2(mid - 36, 20, 16, 17), PLATE, 0.9)
	_up(Rect2(mid + 21, 20, 15, 17), PLATE_UP if missiles else PLATE, 0.9)
	_up(Rect2(mid - 35, 39.5, 15, 13.5), PLATE if missiles else PLATE_UP, 0.8)
	_jerrycan(mid - 33, 23.4, Color("ffb81e"))
	_missile(mid + 28.5, 23, missiles)
	_rounds(mid - 32.2, 41.2, not missiles)
	_up(Rect2(mid - 20, 1, 40, 39), LIGHT.darkened(0.12), 1.0)


func _instrument(i: int, c: Vector2) -> void:
	match i:
		0:
			draw_arc(c + Vector2(-0.5, 2), 3.8, PI * 1.05, TAU * 0.96, 12, Color("3a8ee0"), 0.9, true)
			draw_line(c + Vector2(-0.5, 2.6), c + Vector2(3.2, -2.4), Color("e8801c"), 0.9, true)
		1:
			draw_line(c + Vector2(0, -3.6), c + Vector2(0, 3.6), Color("2e8a22"), 1.1, true)
			draw_line(c + Vector2(-3.8, 1.2), c + Vector2(3.8, 1.2), Color("e8a01c"), 0.9, true)
		2:
			draw_line(c + Vector2(0, -3.4), c + Vector2(0, 3.4), Color("3a8ee0"), 1.0, true)
			draw_line(c + Vector2(-3.4, 0), c + Vector2(3.4, 0), Color("3a8ee0"), 1.0, true)
		3:
			draw_line(c + Vector2(-2.8, -2.8), c + Vector2(1.6, 1.8), RED, 1.1, true)
			_disc(c + Vector2(1.8, 2.2), 1.4, Color("e8801c"))


## Over the helicopter's radar: a steel frame round a circle, with blue marks every 45°. They are its pointer's arrows
## too, and light up yellow (`Minimap.pointer`).
func _draw_front() -> void:
	if kind != "helicopter":
		return
	var k := _k()
	_front.draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var c := Vector2(size.x / k * 0.5, 21)
	var half := 17.0
	var r := 15.2
	for q in 4:
		# A quarter of the square outside the circle.
		var from := q * PI / 2 - PI / 4
		var pts := PackedVector2Array()
		for i in 13:
			pts.append(c + Vector2.from_angle(from + PI / 2 * i / 12.0) * r)
		pts.append(c + Vector2.from_angle(from + PI / 2) * half * sqrt(2.0))
		pts.append(c + Vector2.from_angle(from) * half * sqrt(2.0))
		_front.draw_colored_polygon(pts, STEEL)
	_front.draw_arc(c, r, 0, TAU, 48, DEEP, 0.9, true)
	_front.draw_rect(Rect2(c - Vector2(half, half), Vector2(half, half) * 2), DEEP, false, 0.8)
	for i in 8:
		var d := Vector2.from_angle(i * PI / 4)
		var out := 18.2 if i % 2 == 0 else 20.5
		var lit := radar.pointer == Minimap.IN_RANGE or (radar.pointer != Minimap.NO_ONE and i == (radar.pointer + 6) % 8)
		_front.draw_line(c + d * (r - 1.0), c + d * out, Minimap.ARROW if lit else Color("1c36c8"), 1.7)
		if not lit:
			_front.draw_line(c + d * (r - 1.0), c + d * out, Color("5b7dff"), 0.6)
