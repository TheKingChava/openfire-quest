## The original's explosions, splashes and smoke (Expl records, class 0x44DB18: `sub_418120`, `sub_4182D0`), for the
## Original graphics (`OriginalArt`). A record of `data/effects.json` is a small shape whose faces show their pictures one
## after another: its clock is 1 on the first tick and adds the record's rate each tick, the frame is the whole part, and
## a face fades out over its last frames. The effect's id picks among a record's variants. `Fx` plays these in place of
## its own flames and dust, of which the original has none.
class_name OriginalFx
extends Node3D

const PATH := "res://data/effects.json"
const PX := OriginalArt.PX
const TICK := 1.0 / 60.0
## The smoke at a launcher goes along with its vehicle until its clock says this.
const FOLLOW_CLOCK := 5.0
## The light a blast throws (op 6): cel 1778, over everything for a tick.
const FLASH_CEL := 1778

## Where a sinking vehicle was (`0x44D700`, `sub_403390`): a ring on the water, then bubbles in it too, for six seconds.
const SINK_TICKS := 360
const SINK_CEL := 1987
const SINK_BUBBLES := 1993
const SINK_BUBBLES_FROM := 15
const SINK_STEPS: Array[int] = [0, 0, 0, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 5, 5, 5]
const SINK_HALF := 16.0

## The smoke at the launcher, by the weapon's first letters: its record, and where it is, px in the vehicle's own frame:
## the pivot it tips about and its place from there (`dword_4460A0`; `dword_446A30`, `dword_446A58`; `unk_448BC0`). The
## ASV's goes from tube to tube, the helicopter's is at the side the missile left from.
const LAUNCHES := {
	"tankShell": ["fireTank", Vector3(0, -5.25, 7), Vector3(0, -6.75, 0)],
	"asvMissile": ["fireAsv", Vector3(1.5, 6, 12), Vector3(0, 1.5, -1)],
	"heliMissile": ["fireHelicopter", Vector3(9.35, -2.55, 0), Vector3.ZERO],
}

static var _records := {}

## Of its own, so that the look never touches the match's dice.
var _dice := RandomNumberGenerator.new()
var _playing: Array[Dictionary] = []
var _acc := 0.0
var _launches := 0
var _climb := 0.0


static func records() -> Dictionary:
	if _records.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			_records = d["effects"]
	return _records


## Plays a record at `at` (world space). `rate`: in place of the record's own.
func play(record: String, at: Vector3, rate := 0.0) -> Dictionary:
	var r: Dictionary = records().get(record, {})
	if r.is_empty():
		push_warning("no such effect: %s" % record)
		return {}
	var e := {"record": record, "id": _dice.randi() & 7, "tick": 0, "ticks": int(r["ticks"]), "rate": float(r["rate"])}
	if rate > 0.0:
		e["ticks"] = maxi(1, ceili((e["ticks"] * e["rate"]) / rate))
		e["rate"] = rate
	return _start(e, Transform3D(Basis.IDENTITY, at))


func _start(e: Dictionary, where: Transform3D) -> Dictionary:
	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.transform = where
	add_child(node)
	e["node"] = node
	_playing.append(e)
	_show(e)
	return e


## The smoke where `weapon` was fired from `v`; `from`: where the round started (world space).
func launch(weapon: String, v: Vehicle, from: Vector3) -> void:
	for key: String in LAUNCHES:
		if not weapon.begins_with(key):
			continue
		var l: Array = LAUNCHES[key]
		var pivot: Vector3 = l[1]
		if key == "asvMissile":
			pivot.x *= _launches % 3 - 1
		elif key == "heliMissile" and Vector3(cos(v.heading), 0, sin(v.heading)).dot(from - v.position) < 0.0:
			pivot.x = -pivot.x
		_launches += 1
		var e := play(l[0], v.position)
		e["vehicle"] = v
		e["pivot"] = pivot
		e["place"] = l[2]
		e["pitch"] = Projectiles.AA_PITCH if weapon.ends_with("AA") and key != "heliMissile" else 0.0
		_follow(e)
		return


func _follow(e: Dictionary) -> void:
	var v := e["vehicle"] as Vehicle
	var yaw := Basis(Vector3.UP, -v.heading - (v.turret_yaw if v.kind == "tank" else 0.0))
	var turn := yaw * Basis(Vector3.RIGHT, e["pitch"])
	var size := PX * Models.VEHICLE_SCALE
	(e["node"] as Node3D).transform = Transform3D(turn.scaled(Vector3.ONE * Models.VEHICLE_SCALE),
		v.position + yaw * _world(e["pivot"]) * size + turn * _world(e["place"]) * size)


static func _world(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, p.y)


## The submarine's missile at `at`, flying along `dir`: it smokes all the way while it has stopped tipping towards its
## target, else one tick in four (`sub_434200`).
func trail(at: Vector3, dir: Vector3) -> void:
	var climb := dir.normalized().y
	var steady := absf(climb - _climb) < 0.0005
	_climb = climb
	if steady or _dice.randi() % 4 == 1:
		play("smoke", at + Vector3(_dice.randi() % 4, 5, _dice.randi() % 4) * PX, (10922 + _dice.randi() % 5461) / 65536.0)


## The ring where a vehicle went under.
func sink(at: Vector3) -> void:
	_start({"record": "", "tick": 0, "ticks": SINK_TICKS, "rate": 1.0, "id": 0}, Transform3D(Basis.IDENTITY, Vector3(at.x, 0.0, at.z)))


func playing() -> int:
	return _playing.size()


func _process(dt: float) -> void:
	_acc = 0.0 if _playing.is_empty() else minf(_acc + dt, 0.25)
	while _acc >= TICK:
		_acc -= TICK
		tick()


## One 60 Hz tick of every effect.
func tick() -> void:
	for e in _playing:
		e["tick"] += 1
		if e["tick"] >= e["ticks"]:
			(e["node"] as Node).queue_free()
			continue
		if e.has("vehicle"):
			if is_instance_valid(e["vehicle"]) and 1.0 + e["rate"] * e["tick"] < FOLLOW_CLOCK:
				_follow(e)
			else:
				e.erase("vehicle")
		_show(e)
	_playing = _playing.filter(func(e: Dictionary) -> bool: return e["tick"] < e["ticks"])


func _show(e: Dictionary) -> void:
	var node := e["node"] as MeshInstance3D
	var tick: int = e["tick"]
	if e["record"] == "":
		node.mesh = _ring(SINK_STEPS[(tick & 0x1E) >> 1], tick >= SINK_BUBBLES_FROM)
		return
	node.mesh = picture(e["record"], e["id"], int(1.0 + e["rate"] * tick))
	var width := 0
	for f: Array in records()[e["record"]]["flash"][int(e["id"]) & 1]:
		if int(f[0]) == tick:
			width = int(f[1])
	var light := e.get("light") as MeshInstance3D
	if width > 0 and light == null:
		light = MeshInstance3D.new()
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(light)
		e["light"] = light
	if light:
		light.visible = width > 0
		if width > 0:
			light.mesh = _flash(width)


## A record's shape on frame `frame`, for an effect whose id is `id`.
static func picture(record: String, id: int, frame: int) -> Mesh:
	return OriginalArt.made("fx|%s|%d|%d" % [record, id, frame], func(b: OriginalArt.Builder) -> void:
		var r: Dictionary = records()[record]
		var lift := maxf(float(r["bias"]), 0.0) * PX + OriginalArt.LIFT
		var faces: Array = r["faces"]
		for f: int in drawn(faces, id):
			var fc: Array = faces[f]
			var first := int(fc[1])
			var last := int(fc[2])
			var fade := int(fc[3])
			if frame < first or frame > last:
				continue
			var strength := 1.0 if frame < fade else 1.0 - float(frame - fade + 1) / maxf(1.0, last - fade)
			if strength <= 0.0:
				continue
			var corners: Array[Vector3] = []
			for k in 4:
				var v: Array = r["verts"][int(fc[5 + k])]
				corners.append(Vector3(v[0], v[1], v[2]))
			b.face(corners, int(fc[0]) + frame - first, 0, lift + OriginalArt.LIFT_FACE * f, false, strength))


## Which of a record's faces an effect with id `id` shows (`sub_4182D0`): a face's flags make it the first of two, four or
## eight to choose from.
static func drawn(faces: Array, id: int) -> Array[int]:
	var out: Array[int] = []
	var i := 0
	while i < faces.size():
		match int(faces[i][4]) & 7:
			1:
				out.append(i + (id & 1))
				i += 1 + (id & 1)
			4:
				out.append(i + ((id >> 1) & 1))
				i += 1 + ((id >> 1) & 1)
			2:
				out.append(i + (id & 3))
				i += 4
			3:
				out.append(i + (id & 7))
				i += 8
			_:
				out.append(i)
				i += 1
	return out.filter(func(f: int) -> bool: return f < faces.size())


static func _ring(step: int, bubbles: bool) -> Mesh:
	return OriginalArt.made("sink|%d|%s" % [step, bubbles], func(b: OriginalArt.Builder) -> void:
		var rect := Rect2(-SINK_HALF, -SINK_HALF, SINK_HALF * 2, SINK_HALF * 2)
		b.flat(rect, SINK_CEL + step, 0, OriginalSprites.LIFT_FLAT)
		if bubbles:
			b.flat(rect, SINK_BUBBLES + step, 0, OriginalSprites.LIFT_FLAT + OriginalArt.LIFT_FACE))


static func _flash(width: int) -> Mesh:
	return OriginalArt.flash_mesh(FLASH_CEL, width)
