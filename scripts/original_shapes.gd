## The original's low-poly 3D shapes, read from the player's own RFIRE.BIN (never shipped with Open Fire), for the
## Original graphics (`OriginalArt`). The layout is the one the original draws from (`sub_410AB0` / `sub_410D50` / `sub_410DB0`):
##   building table at 0x44F850: 91 rows of 56 bytes, +4 the name, +8 the first part of the shape;
##   part (72 bytes): +0 draw fn, +4 next part, +18 a house's front (0 none seen, 1 west, 2 east, 3 south), +20/+24/+28 x/y/z offset, +32 depth bias, +40 position hook,
##     +44 vertex count, +48 vertex list, +52 face count, +56 face list (+60: 8 face orders for turning parts);
##   vertex (12 bytes): x, y, z in 16.16 fixed-point px (32 px a tile, x east, y south, z up);
##   face (32 bytes): cel (an ART.CAR index), flags, cull pair, then the 4 vertex indices.
## Returns shapes as {name: [part, …]}, each part {offset, depth_bias, verts, faces, jitter, draw_fn}, the same layout
## as the web remake's catalog (`original-shapes.json`).
class_name OriginalShapes
extends RefCounted

const BUILDING_TABLE := 0x44F850
const BUILDING_ROWS := 91
const ROW_SIZE := 56
## `sub_4029E0` (bush wrecks) draws 2 faces where the part stores 1.
const TWO_FACE_DRAW := 0x4029E0
## The vegetation position hook (`sub_402840`, `MapWorld.veg_offset`).
const JITTER_HOOK := 0x402840
## What the map loader makes of a map byte (`unk_450C70`): 240 rows of 4 bytes, the first the ground class it writes
## into the cell (255: none).
const TILE_TABLE := 0x450C70
const TILE_ROWS := 240
const NO_GROUND := 255
## Vehicle definitions (tank, jeep, ASV, helicopter): def words 82 (body chain), 83 (skimming copy), 85 (sinking),
## 88 / 89 (wrecks).
const VEHICLE_DEFS := 0x44DD28
const VEHICLE_KINDS := ["tank", "jeep", "asv", "helicopter"]
## The tower guns' head parts (drawn turned by the gun's yaw and pitch before the tower body).
const TURRET_HEADS := {"tower": 0x453E80, "largeTower": 0x453EE0}

## Parts drawn by code of their own, outside the tables: the tank's turret, the lone folded rotor blade, the
## helicopter's shadow and its rotor's (whole, one blade), what a wrecked bridge span leaves toward its neighbours, the
## drone and its shadow, and what flies off an ammo dump.
const TANK_TURRET := 0x446658
const ROTOR_BLADE := 0x448360
const HELI_SHADOW := 0x448B78
const ROTOR_SHADOW := 0x448A48
const ROTOR_BLADE_SHADOW := 0x448A00
const DRONE := 0x4532E0
const DRONE_SHADOW := 0x453390
const AMMO_DEBRIS := 0x445BF0
const BRIDGE_STUBS := {"H1": 0x445448, "H2": 0x445490, "H3": 0x445400, "V1": 0x445520, "V2": 0x445568, "V3": 0x4454D8}

## The addresses in this file, and the draw functions `OriginalArt` knows parts by, are those of the American build
## (11 May 1996). The European discs carry one four days older: the same tables and the same shapes to the last number,
## linked in another order. Where they are in that one, by the American address; what this class hands out always
## carries the American ones.
const EUROPEAN := {
	0x44F850: 0x451438, 0x450C70: 0x452858, 0x44DD28: 0x44AFC8,  # the tables
	0x4029E0: 0x41F3B0, 0x402840: 0x41F210, 0x402B80: 0x41F550,  # the draw functions and the hook
	0x437170: 0x4175A0, 0x4371E0: 0x417610, 0x437250: 0x417680, 0x4372C0: 0x4176F0,  # the gates' halves
	0x453E80: 0x441840, 0x453EE0: 0x4418A0,  # the towers' guns
	0x4532E0: 0x455680, 0x453390: 0x455730, 0x445BF0: 0x44A610,  # the drone, the ammo dump's pieces
	0x446658: 0x44CCB0, 0x448360: 0x44E9B8, 0x448B78: 0x44F1D0, 0x448A48: 0x44F0A0, 0x448A00: 0x44F058,
	0x445448: 0x449E68, 0x445490: 0x449EB0, 0x445400: 0x449E20, 0x445520: 0x449F40, 0x445568: 0x449F88, 0x4454D8: 0x449EF8,
}

var _bin := PackedByteArray()
var _sections: Array[Dictionary] = []
## {American address: where it is in this file} and the other way round; both empty for the American build.
var _moved := {}
var _american := {}


## Reads the PE section table of `bin` (the bytes of RFIRE.BIN) and finds out which build it is. False when it isn't a
## PE image.
func open(bin: PackedByteArray) -> bool:
	_bin = bin
	_sections.clear()
	_moved = {}
	_american = {}
	if _bin.size() < 0x40 or _bin[0] != 0x4D or _bin[1] != 0x5A:
		return false
	var pe := _bin.decode_u32(0x3C)
	if pe + 0x18 > _bin.size():
		return false
	var image_base := _bin.decode_u32(pe + 0x34)
	var count := _bin.decode_u16(pe + 6)
	var table := pe + 0x18 + _bin.decode_u16(pe + 0x14)
	for i in count:
		var s := table + i * 40
		_sections.append({"va": image_base + _bin.decode_u32(s + 12), "vsize": _bin.decode_u32(s + 8),
			"raw": _bin.decode_u32(s + 20), "raw_size": _bin.decode_u32(s + 16)})
	if not _names_buildings():
		_moved = EUROPEAN
		if _names_buildings():
			for va: int in EUROPEAN:
				_american[EUROPEAN[va]] = va
		else:
			_moved = {}
	return not _sections.is_empty()


## Whether the building table is where it's looked for.
func _names_buildings() -> bool:
	return _cstr(_u32(_at(BUILDING_TABLE) + 4)).begins_with("BNO_")


## Where this file has what the American build has at `va`.
func _at(va: int) -> int:
	return _moved.get(va, va)


## The American build's address for `va` of this file (0: one `EUROPEAN` doesn't list).
func _known(va: int) -> int:
	return va if _american.is_empty() else _american.get(va, 0)


## File offset of a virtual address, or -1 (outside the image, or in memory the file doesn't hold).
func _offset(va: int) -> int:
	for s in _sections:
		if va >= s["va"] and va < s["va"] + s["vsize"]:
			var d: int = va - s["va"]
			return s["raw"] + d if d < s["raw_size"] else -1
	return -1


func _u32(va: int) -> int:
	var o := _offset(va)
	return _bin.decode_u32(o) if o >= 0 and o + 4 <= _bin.size() else -1


func _i32(va: int) -> Variant:
	var o := _offset(va)
	return _bin.decode_s32(o) if o >= 0 and o + 4 <= _bin.size() else null


func _cstr(va: int) -> String:
	var o := _offset(va)
	if o < 0:
		return ""
	var e := o
	while e < _bin.size() and _bin[e] != 0:
		e += 1
	return _bin.slice(o, e).get_string_from_ascii()


static func _fx(v: int) -> float:
	return v / 65536.0


## Every named building shape, as {name: [part, …]}.
func buildings() -> Dictionary:
	var named := {}
	for t in BUILDING_ROWS:
		var row := _at(BUILDING_TABLE) + ROW_SIZE * t
		var name := _cstr(_u32(row + 4))
		var first := _u32(row + 8)
		if name == "" or first <= 0:
			continue
		var parts := shape(first)
		if not parts.is_empty() or not named.has(name):  # a second BNO_BRIGE_V row is an empty stub
			named[name] = parts
	return named


## The parts chained from `va` of this file (at most 32).
func shape(va: int) -> Array:
	var parts := []
	var p := va
	for n in 32:
		if p <= 0:
			break
		var part := _part(p)
		if not part.is_empty():
			parts.append(part)
		p = _u32(p + 4)
	return parts


## The part the American build has at `va`, or {} when there is no sane one.
func part_at(va: int) -> Dictionary:
	return _part(_at(va))


func _part(va: int) -> Dictionary:
	var v_count = _i32(va + 44)
	var f_count = _i32(va + 52)
	if v_count == null or f_count == null or v_count <= 0 or v_count > 256 or f_count < 0 or f_count > 256:
		return {}
	var v_ptr := _u32(va + 48)
	var f_ptr := _u32(va + 56)
	if _known(_u32(va)) == TWO_FACE_DRAW:
		f_count = 2
	if f_count == 0:
		# Turning parts (vehicles) carry 8 face orders instead, one per 45° of heading; the faces are all those named.
		var highest := -1
		for k in 8:
			var o := _offset(_u32(va + 60 + 4 * k))
			if o < 0:
				return {}
			var b := o
			while b < _bin.size() and _bin.decode_s8(b) >= 0 and b - o < 64:
				highest = maxi(highest, _bin.decode_s8(b))
				b += 1
		f_count = highest + 1
	var verts := PackedVector3Array()
	for i in v_count:
		var x = _i32(v_ptr + 12 * i)
		if x == null:
			return {}
		verts.append(Vector3(_fx(x), _fx(_i32(v_ptr + 12 * i + 4)), _fx(_i32(v_ptr + 12 * i + 8))))
	var faces := []
	for i in f_count:
		var f := []
		for k in 8:
			var v = _i32(f_ptr + 32 * i + 4 * k)
			if v == null:
				return {}
			f.append(v)
		var quad: Array = f.slice(4)
		for q in quad:
			if q < 0 or q >= v_count:
				return {}
		faces.append({"cel": f[0], "flags": f[1], "cull": [f[2], f[3]], "quad": quad})
	return {"va": _known(va), "offset": Vector3(_fx(_i32(va + 20)), _fx(_i32(va + 24)), _fx(_i32(va + 28))), "depth_bias": _fx(_i32(va + 32)),
		"draw_fn": _known(_u32(va)), "facing": (_u32(va + 16) >> 16) & 0xFF, "verts": verts, "faces": faces, "jitter": _known(_u32(va + 40)) == JITTER_HOOK}


## What a building stands on and leaves behind, by name: {ground, wreck, rubble}. `ground` is the class written over
## the cell's own (byte +16, NO_GROUND: the cell keeps its own), `wreck` the shape it turns into (byte +49, "" for
## none) and `rubble` the ground a wall leaves (byte +48, 0 for none).
func building_facts() -> Dictionary:
	var names := []
	for t in BUILDING_ROWS:
		names.append(_cstr(_u32(_at(BUILDING_TABLE) + ROW_SIZE * t + 4)))
	var out := {}
	for t in BUILDING_ROWS:
		var o := _offset(_at(BUILDING_TABLE) + ROW_SIZE * t)
		if o < 0 or names[t] == "" or out.has(names[t]):  # (the second BNO_BRIGE_V row is a stub)
			continue
		var next := _bin[o + 49]
		out[names[t]] = {"ground": _bin[o + 16], "wreck": names[next] if next > 0 and next < BUILDING_ROWS else "", "rubble": _bin[o + 48]}
	return out


## The ground class of every map byte (NO_GROUND: none of its own).
func tile_grounds() -> PackedByteArray:
	var out := PackedByteArray()
	var o := _offset(_at(TILE_TABLE))
	for t in TILE_ROWS:
		out.append(_bin[o + 4 * t] if o >= 0 else NO_GROUND)
	return out


## The vehicles' shapes, as {kind: {"def82": [part, …], …}}.
func vehicles() -> Dictionary:
	var out := {}
	for k in VEHICLE_KINDS.size():
		var def := _u32(_at(VEHICLE_DEFS) + 4 * k)
		var shapes := {}
		for i in [82, 83, 85, 88, 89]:
			var parts := shape(_u32(def + 4 * i))
			if not parts.is_empty():
				shapes["def%d" % i] = parts
		out[VEHICLE_KINDS[k]] = shapes
	return out


## The two tower guns' head parts.
func turret_heads() -> Dictionary:
	var out := {}
	for key in TURRET_HEADS:
		out[key] = part_at(TURRET_HEADS[key])
	return out


## `parts` in the web catalog's plain layout (arrays for vectors), for code written against `original-shapes.json`.
static func to_catalog(parts: Variant) -> Variant:
	if parts is Dictionary:
		if parts.is_empty():
			return {}
		var verts := []
		for v in (parts["verts"] as PackedVector3Array):
			verts.append([v.x, v.y, v.z])
		var off: Vector3 = parts["offset"]
		return {"offset": [off.x, off.y, off.z], "depthBias": parts["depth_bias"], "verts": verts, "faces": parts["faces"],
			"jitter": parts["jitter"]}
	var out := []
	for part in parts:
		out.append(to_catalog(part))
	return out
