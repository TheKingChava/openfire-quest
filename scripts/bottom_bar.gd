## The in-game console along the bottom of a player's view, laid out as the original's in our own steel: a rail across
## the top over low-poly camouflage side panels, and a raised centre console on a plinth, whose bay holds the vehicle's
## dashboard (`Dashboard`, a different one for each). Armour is the radar's damage dot. Everything is drawn here; no
## original art.
##
## It stays lit and in place between the match and the motor pool, as the original's does: only the view above it
## fades. In the pool the bay shows the pool's screen (`PoolScreen`); as the lift starts up with a vehicle its dashboard
## slides up over that, dark and empty, and once it is up on its pad the radar comes on and the gauges fill. Back in the
## pool the radar goes dark and the dashboard drops out of the way.
class_name BottomBar
extends Control

const METAL := Color(0.44, 0.47, 0.57)
const METAL_LIGHT := Color(0.66, 0.7, 0.8)
const METAL_DARK := Color(0.28, 0.3, 0.38)
const OUTLINE := Color(0.12, 0.13, 0.18)
const WELL := Color(0.07, 0.08, 0.12)
## Camouflage bands, dark to light: olive drab, olive, khaki, earth.
const CAMO := [Color(0.25, 0.29, 0.16), Color(0.36, 0.4, 0.21), Color(0.52, 0.45, 0.29), Color(0.42, 0.3, 0.19)]
## Design sizes at scale 1 (hotseat); solo draws everything 144 / 128 larger.
const DESIGN_H := 128.0
const RAIL := 18.0
const PLINTH := 7.0
const CONSOLE_TOP := 20.0
## The bay: at 1280 × 720 the dashboards' cells (`Dashboard.CELLS`) are 2 px each, 56 of them high and 176 wide.
const CONSOLE_H := 100.0
const CONSOLE_W := 314.0
const HOUSING_PAD := 24.0
## The dashboard's slide in the original's px (its bay is 55 high), a tick: up as a vehicle leaves (`sub_415360`), down as
## the pool takes over (`sub_415440`). Steady, both ways.
const SLIDE_PX := 55.0
const SLIDE_UP := 0.8
const SLIDE_DOWN := 1.1
## A gauge moves to its level at 0.6 px a tick (`sub_415550`, `sub_415720`; the jeep's grenades 0.6 of one,
## `sub_415F50`), along the original's bar, this many px long.
const GAUGE_RATE := 0.6
const GAUGE_PX := {
	"tank": {"fuel": 39.0, "ammo": 39.0}, "jeep": {"fuel": 35.0, "ammo": 16.0},
	"asv": {"fuel": 44.0, "ammo": 44.0, "ammo2": 44.0}, "helicopter": {"fuel": 24.0, "ammo": 48.0, "ammo2": 25.0},
}

var _plates := Dashboard.new()
var radar := _plates.radar
var _s := 1.0
var _console := Control.new()
var _camo: ArrayMesh
var _camo_size := Vector2.ZERO
## How far down the dashboard is (0 up, `SLIDE_PX` out of sight) and whether it is to be up.
var _down := SLIDE_PX
var _up := false
## The motor pool's screen, behind the dashboard.
var screen := PoolScreen.new()
## Whose dashboard it is, whether it is on (its vehicle up on the pad), and each gauge's level as shown and
## as it should be.
var _dash := ""
var _on := false
var _shown := {}
var _want := {}
## The helicopter's weapon not in use is dimmed: the gauge's key.
var _dimmed := ""
var _team := 0


func setup(world: MapWorld, compact: bool) -> void:
	_s = (128.0 if compact else 144.0) / DESIGN_H
	var s := _s
	custom_minimum_size = Vector2(0, DESIGN_H * s)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

	_console.anchor_left = 0.5
	_console.anchor_right = 0.5
	_console.offset_left = -CONSOLE_W * s * 0.5
	_console.offset_right = CONSOLE_W * s * 0.5
	_console.offset_top = CONSOLE_TOP * s
	_console.offset_bottom = (CONSOLE_TOP + CONSOLE_H) * s
	_console.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_console.clip_contents = true
	add_child(_console)
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_console.add_child(screen)
	_plates.set_anchors_preset(Control.PRESET_FULL_RECT)
	_console.add_child(_plates)
	radar.build(world)
	_switch_off()


## The dashboard's console on screen, for the headset's wrist view.
func console_rect() -> Rect2:
	return _console.get_global_rect()


## The dashboard for `kind`, its gauges empty and its radar dark until it is up (`update_vehicle`).
func _set_dash(kind: String, team: int) -> void:
	if _dash == kind and _team == team:
		return
	_dash = kind
	_team = team
	_plates.show_kind(kind, team)


## Dark and empty: the radar off, the gauges at nothing, the lamps out.
func _switch_off() -> void:
	_on = false
	radar.modulate.a = 0.0
	_plates.speed = 0.0
	_plates.flag = false
	_plates.floats = false
	for key in _plates.levels:
		_shown[key] = 0.0
		_want[key] = 0.0
	set_beacon("off")
	if _dash != "":
		_show_gauges()


func update_vehicle(v: Vehicle) -> void:
	_set_dash(v.kind, v.team)
	var up := v.rising <= 0.0
	if not up:
		if _on or _shown.is_empty():
			_switch_off()
		return
	if not _on:
		_on = true
		radar.modulate.a = 1.0
	if v.kind == "jeep":
		_plates.speed = clampf(v.horizontal_speed / maxf(v.move_speed * 1.2, 0.001), 0.0, 1.0)  # 1.2: the road's cap
		_plates.flag = v.carrying_flag or v.carrying_own_flag
		_plates.floats = v.tires_inflated
	_plates.missiles = v.heli_missiles
	_dimmed = ("ammo" if v.heli_missiles else "ammo2") if v.kind == "helicopter" else ""
	_want["fuel"] = v.fuel / maxf(v.max_fuel, 0.001)
	_want["ammo"] = v.ammo / maxf(float(v.stats["primaryAmmoMax"]), 1.0)
	var max2 := float(v.stats["secondaryAmmoMax"])
	_want["ammo2"] = v.ammo2 / max2 if max2 > 0.0 else 0.0
	# Damage dot (`bottomHudChrome.ts`): shown for 73 ticks after a hit, bigger the less armour is left.
	radar.damage_frame = -1
	if v.hit_age < Vehicle.DAMAGE_DOT_SEC:
		radar.damage_frame = damage_frame(v.health, v.max_health)
	radar.center = Vector2(v.x, v.z)


func _process(dt: float) -> void:
	_tick(dt * 60.0)


## `ticks` of the dashboard's slide and of the gauges moving to their levels.
func _tick(ticks: float) -> void:
	_down = move_toward(_down, 0.0 if _up else SLIDE_PX, (SLIDE_UP if _up else SLIDE_DOWN) * ticks)
	_plates.position.y = _down / SLIDE_PX * (_console.size.y + 2.0)
	_plates.visible = _down < SLIDE_PX
	screen.visible = _down > 0.0
	if _on:
		var px: Dictionary = GAUGE_PX[_dash]
		for key in _want:
			_shown[key] = move_toward(_shown.get(key, 0.0), _want[key], GAUGE_RATE * ticks / float(px.get(key, 44.0)))
		_show_gauges()
	if _plates.visible:
		_plates.refresh(ticks / 60.0)


func _show_gauges() -> void:
	for key in _shown:
		_plates.levels[key] = _shown[key]
		_plates.colors[key] = _fuel_color(_shown[key]) if key == "fuel" else _ammo_color(_shown[key], _dimmed == key)
	# The jeep's grenades go off the rack one by one.
	_plates.grenades = int(ceil(_shown["ammo"] * 16.0 - 0.001))


## Original fuel colours (`originalGauges.ts`): yellow ≥ 3/8, orange ≥ 1/4, deep orange ≥ 1/8, red ≥ 1/16, then a
## dark-red/red blink every 32 ticks.
static func _fuel_color(f: float) -> Color:
	if f >= 3.0 / 8.0:
		return Color("ffd600")
	if f >= 0.25:
		return Color("ff8c00")
	if f >= 0.125:
		return Color("ff4a00")
	if f >= 1.0 / 16.0:
		return Color("ff0000")
	@warning_ignore("integer_division")
	return Color("ff0000") if (Time.get_ticks_msec() / 533) % 2 == 0 else Color("840000")


## Ammo: yellow ≥ 1/4, deep orange ≥ 1/16, else red; the unselected helicopter weapon is dimmed.
static func _ammo_color(f: float, dimmed: bool) -> Color:
	var c := Color("ffd600") if f >= 0.25 else (Color("ff4a00") if f >= 1.0 / 16.0 else Color("ff0000"))
	if dimmed:
		c = Color("846b00") if f >= 0.25 else (Color("842900") if f >= 1.0 / 16.0 else Color("840000"))
	return c


func _draw() -> void:
	var s := _s
	var w := size.x
	var h := size.y
	var rail := RAIL * s
	if _camo == null or _camo_size != size:
		_camo = _camo_mesh(size, rail, s)
		_camo_size = size
	draw_mesh(_camo, null)
	# The rail casts a shadow onto the camouflage.
	draw_rect(Rect2(0, rail, w, 5 * s), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(0, rail + 5 * s, w, 3 * s), Color(0, 0, 0, 0.12))
	var con := Rect2(_console.position, _console.size)
	var hx0 := con.position.x - HOUSING_PAD * s
	var hx1 := con.end.x + HOUSING_PAD * s
	# Rail with a long recessed groove and a pair of bolts beside the housing on each side.
	bevel(self, Rect2(-2, 0, w + 4, rail), s, METAL, false)
	var groove_y := rail * 0.32
	var groove_h := rail * 0.36
	if hx0 - 52 * s > 28 * s:
		bevel(self, Rect2(12 * s, groove_y, hx0 - 64 * s, groove_h), s, WELL, true)
		bevel(self, Rect2(hx1 + 52 * s, groove_y, w - 64 * s - hx1, groove_h), s, WELL, true)
	for x in [hx0 - 38 * s, hx0 - 24 * s, hx1 + 24 * s, hx1 + 38 * s]:
		bolt(self, Vector2(x, rail * 0.5), 4.0 * s)
	# Housing: shadow on the camouflage, a raised body, a capped top with vents, pillar grooves and a plinth.
	draw_rect(Rect2(hx1, rail, 8 * s, h - rail), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(hx0 - 4 * s, rail, 4 * s, h - rail), Color(0, 0, 0, 0.12))
	bevel(self, Rect2(hx0, 0, hx1 - hx0, h + 2), s, METAL, false)
	var cap := Rect2(hx0 + 10 * s, 0, hx1 - hx0 - 20 * s, rail + 1 * s)
	bevel(self, cap, s, METAL.lightened(0.04), false)
	var vents := 4
	var vent_gap := 10.0 * s
	var vent_w := (cap.size.x - vent_gap * (vents + 1)) / vents
	for i in vents:
		bevel(self, Rect2(cap.position.x + vent_gap + i * (vent_w + vent_gap), groove_y, vent_w, groove_h), s, WELL, true)
	var groove_len := h - rail - PLINTH * s - 12 * s
	for x in [hx0 + 7 * s, hx1 - 10 * s]:
		draw_rect(Rect2(x, rail + 6 * s, 2 * s, groove_len), METAL_DARK)
		draw_rect(Rect2(x + 2 * s, rail + 6 * s, 1 * s, groove_len), METAL_LIGHT.darkened(0.1))
	var recess := con.grow(3 * s)
	bevel(self, recess, s, METAL_DARK.darkened(0.15), true)
	var plinth := Rect2(hx0 - 12 * s, h - PLINTH * s, hx1 - hx0 + 24 * s, PLINTH * s + 2)
	bevel(self, plinth, s, METAL.lightened(0.07), false)
	for x in [plinth.position.x + 7 * s, plinth.end.x - 7 * s]:
		bolt(self, Vector2(x, plinth.position.y + PLINTH * s * 0.5), 2.2 * s)


## Steel slab with bevelled edges: raised (lit top and left, shaded bottom and right) or sunk (the reverse), with a
## dark outline.
static func bevel(ci: CanvasItem, r: Rect2, s: float, fill: Color, sunk: bool) -> void:
	var e := maxf(1.0, round(2.0 * s))
	ci.draw_rect(r, OUTLINE)
	var inner := r.grow(-1)
	ci.draw_rect(inner, fill)
	var hi := Color(0.04, 0.05, 0.08) if sunk else METAL_LIGHT
	var lo := METAL_LIGHT.darkened(0.08) if sunk else METAL_DARK
	ci.draw_rect(Rect2(inner.position.x, inner.end.y - e, inner.size.x, e), lo)
	ci.draw_rect(Rect2(inner.end.x - e, inner.position.y, e, inner.size.y), lo)
	ci.draw_rect(Rect2(inner.position, Vector2(inner.size.x, e)), hi)
	ci.draw_rect(Rect2(inner.position, Vector2(e, inner.size.y)), hi)


## Slotted round-head bolt.
static func bolt(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, OUTLINE)
	ci.draw_circle(c, r * 0.8, METAL_DARK.lightened(0.1))
	ci.draw_circle(c - Vector2(r, r) * 0.15, r * 0.55, METAL_LIGHT)
	ci.draw_line(c + Vector2(-r, r) * 0.45, c + Vector2(r, -r) * 0.45, OUTLINE, maxf(1.0, r * 0.28))


## Low-poly camouflage for the side panels: a jittered triangle grid, each face coloured by a noise band with a
## little flat-shading variation, the same faceted look as the terrain.
static func _camo_mesh(sz: Vector2, top: float, s: float) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 1994
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.009 / s
	noise.fractal_octaves = 2
	var cell := 22.0 * s
	var cols := int(ceil(sz.x / cell)) + 1
	var rows := maxi(1, int(ceil((sz.y - top) / cell)))
	var dy := (sz.y - top) / rows
	var pts: Array[PackedVector2Array] = []
	for j in rows + 1:
		var line := PackedVector2Array()
		for i in cols + 1:
			var p := Vector2(i * cell, top + j * dy)
			if j > 0 and j < rows:
				p.y += (_hash(i, j, 1) - 0.5) * dy * 0.4
			if i > 0 and i < cols:
				p.x += (_hash(i, j, 2) - 0.5) * cell * 0.4
			line.append(p)
		pts.append(line)
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	for j in rows:
		for i in cols:
			var a := pts[j][i]
			var b := pts[j][i + 1]
			var c := pts[j + 1][i]
			var d := pts[j + 1][i + 1]
			var tris := [[a, b, d], [a, d, c]] if _hash(i, j, 3) < 0.5 else [[a, b, c], [b, d, c]]
			for k in 2:
				var t: Array = tris[k]
				var centre: Vector2 = (t[0] + t[1] + t[2]) / 3.0
				var n := noise.get_noise_2d(centre.x, centre.y)
				var band := 0 if n < -0.22 else (1 if n < 0.06 else (2 if n < 0.3 else 3))
				var col: Color = CAMO[band]
				col = col.lightened((_hash(i * 2 + k, j, 4) - 0.5) * 0.14).darkened(0.1)
				for p in t:
					verts.append(p)
					colors.append(col)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _hash(i: int, j: int, k: int) -> float:
	var x := (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
	x = (x ^ (x >> 13)) * 1274126177
	return float((x ^ (x >> 16)) & 0xffff) / 65535.0


## The motor pool takes over: the radar goes dark at once and the dashboard drops out of the way of its screen, its
## gauges as they were.
func retract() -> void:
	_up = false
	_on = false
	radar.modulate.a = 0.0
	set_beacon("off")


## `kind`'s dashboard slides up over the pool's screen, dark and empty, as the lift starts up with it (`sub_40BA70`).
func raise(kind: String, team: int) -> void:
	if _up:
		return
	_set_dash(kind, team)
	_switch_off()
	_up = true


## Whether the dashboard is up, or on its way.
func is_raised() -> bool:
	return _up


## Jeep dash beacon state: "off", "flag", "flag_locked" or "bunker". Out while the dashboard is (`_on`).
func set_beacon(state: String) -> void:
	_plates.beacon = state if _on else "off"


## Damage dot step 0–15 in the original's 16.16 maths (`sub_415910` / `sub_415A70`, web
## `bottomHudDamageFlashFrameIndex`): scale = trunc(16 / max hp · 65536), step = 15 − ((hp · scale) >> 32). The
## truncation matters on exact steps (a tank at half its hit points shows step 8, not 7). Hit points here are 16×
## the original's.
static func damage_frame(health: float, max_health: float) -> int:
	const SCALE := 16.0
	var max_fx := int(round(max_health / SCALE * 65536.0))
	if max_fx <= 0:
		return 15
	var step := int(float(0x100000) / max_fx * 65536.0)
	var hp_fx := int(round(maxf(0.0, health) / SCALE * 65536.0))
	var whole := int(floor(floor(float(hp_fx) * step / 65536.0) / 65536.0))
	return clampi(15 - whole, 0, 15)
