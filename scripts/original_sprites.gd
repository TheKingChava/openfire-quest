## What the original draws as little more than a picture, for the Original graphics (`OriginalArt`): soldiers, rounds,
## mines, the flag, drones and the submarine. Each is a picture or a few on their own small shape, laid out in px (x
## east, y south, z up) as RFIRE.BIN has them (the address in each comment). A soldier, a mine and a flag on the ground
## are never turned: the picture shows which way they face. How much nearer the camera one counts (`OriginalArt`'s lift)
## is the shape's own depth bias; one that lies flat only needs to lie over the ground.
class_name OriginalSprites
extends RefCounted

const PX := OriginalArt.PX
const LIFT := OriginalArt.LIFT
## A ground picture under everything else that stands there.
const LIFT_FLAT := 0.03

## A soldier (`0x449180`, `sub_4041E0`): the first of his ten pictures by the eighth of a turn he faces, from north on
## clockwise; the last three are the ones of the other side, mirrored. Green ones follow the brown. His shadow is the
## same picture on its side.
const SOLDIER_CELS: Array[int] = [655, 675, 695, 715, 735, 715, 695, 675]
const SOLDIER_GREEN := 10
const SOLDIER_MIRRORED := 5
const SOLDIER: Array[Vector3] = [Vector3(-4, -1.5, 4.5), Vector3(4, -1.5, 4.5), Vector3(4, 1.5, 0), Vector3(-4, 1.5, 0)]
const SOLDIER_SHADOW: Array[Vector3] = [Vector3(0, -2.5, 0), Vector3(8, -2.5, 0), Vector3(4, 1.5, 0), Vector3(-4, 1.5, 0)]
const SOLDIER_BIAS := 8.0
## In the water (`0x449218`), turned to where he swims.
const SWIMMER: Array[Vector3] = [Vector3(-4, 12, 0.5), Vector3(-4, -4, 0.5), Vector3(4, -4, 0.5), Vector3(4, 12, 0.5)]
const SWIMMER_CEL := 756
const SWIMMER_GREEN := 25
## Dead on the ground (`0x4492B0`): three pictures of each side.
const BODY_CEL := 806
const BODY_KINDS := 3

## The rounds: a shell (`0x444F80`: the tank's, the helicopter's and the drone's), a grenade (`0x445080`), and the
## missiles (`0x444BA0` the helicopter's and the turrets', `0x444D10` the ASV's, `0x444E80` the submarine's), which have
## two sides that meet along the top and a flame. All fly towards −y. A picture lasts ROUND_FRAME ticks.
const ROUND_FRAME := 6
const SHELL_CEL := 1075
const SHELL_SHADOW := 1076
const SHELL_HALF := 2.0
const GRENADE_CEL := 1779
const GRENADE_FRAMES := 12
const GRENADE_GREEN := 12
const GRENADE_HALF := 2.8
const FLAME_CEL := 1077
const FLAME_FRAMES := 4
## side, shadow, half the width, height.
const MISSILES := {"heli": [1069, 1071, 1.25, 2.0], "asv": [1066, 1068, 1.25, 2.0], "submarine": [1072, 1074, 2.0, 4.0]}

## A mine (`0x444990`): lying dark as it arms, its lamp lit, and armed.
enum Mine { ARMING, LIT, ARMED }
const MINE_CELS: Array[int] = [1081, 1083, 1082]
const MINE_HALF := 6.0

## A flag on the ground (`0x4480E8`: its foot and its cloth) and on a jeep (`0x447FB8`: its top and its cloth, along
## which it streams south), thirteen pictures each, and the green ones after the brown.
const FLAG_FRAMES := 13
const FLAG_FOOT := 1881
const FLAG_CEL := 1829
const FLAG_TOP := 1855
const FLAG_CARRIED := 1803
const FLAG_BIAS := 8.0
const FLAG_CARRIED_BIAS := 12.5
## A flying flag goes round pictures 4 to 9; a jeep standing still lets it run on through the last to 0, where it hangs.
## A picture lasts six ticks (10922 / 65536).
const FLAG_STEP := 10922.0 / 65536.0
const FLAG_ROUND := Vector2(4, 10)

## The submarine (`0x449430`): 25 pictures, the first 20 of it coming up. Its shape leans towards the camera, which sees
## it as this rectangle of the sea.
const SUBMARINE_CEL := 630
const SUBMARINE_UP := 20
const SUBMARINE_FRAMES := 25
const SUBMARINE_RECT := Rect2(-64, -48, 128, 96)

const DRONE_BIAS := 12.0
## The drone's gun is its first three faces, which tip up and down on their own; its rotor the last two.
const DRONE_GUN: Array[int] = [0, 1, 2]
const DRONE_ROTOR: Array[int] = [13, 14]


static func soldier(team: int, heading: float, frame: int) -> Mesh:
	var facing := ((Troops._units(heading) + 0x40000) & 0x380000) >> 19
	return OriginalArt.made("soldier|%d|%d|%d" % [team, facing, frame], func(b: OriginalArt.Builder) -> void:
		var look := OriginalArt.team_look(team)
		var cel := SOLDIER_CELS[facing] + SOLDIER_GREEN * look.x + frame
		var mirrored := facing >= SOLDIER_MIRRORED
		b.face(_mirrored(SOLDIER_SHADOW) if mirrored else SOLDIER_SHADOW, cel, 0, OriginalArt.LIFT_SHADOW, true)
		b.face(_mirrored(SOLDIER) if mirrored else SOLDIER, cel, look.y, SOLDIER_BIAS * PX, false))


static func _mirrored(c: Array[Vector3]) -> Array[Vector3]:
	return [c[1], c[0], c[3], c[2]]


## `frame`: 10–20, his swimming ones.
static func swimmer(team: int, frame: int) -> Mesh:
	return OriginalArt.made("swimmer|%d|%d" % [team, frame], func(b: OriginalArt.Builder) -> void:
		var look := OriginalArt.team_look(team)
		b.face(SWIMMER, SWIMMER_CEL + SWIMMER_GREEN * look.x + frame, look.y, LIFT, false))


static func body(team: int, kind: int) -> Mesh:
	return OriginalArt.made("body|%d|%d" % [team, kind], func(b: OriginalArt.Builder) -> void:
		var look := OriginalArt.team_look(team)
		b.flat(Rect2(-4, -4, 8, 8), BODY_CEL + look.x + 2 * kind, look.y, LIFT_FLAT))


## Which of the shapes above a weapon's round is.
static func round_kind(weapon: String) -> String:
	if weapon == "grenade":
		return "grenade"
	if not weapon.contains("issile"):
		return "shell"
	return "submarine" if weapon == "submarineMissile" else ("asv" if weapon.begins_with("asv") else "heli")


static func round_frames(kind: String) -> int:
	return GRENADE_FRAMES if kind == "grenade" else (1 if kind == "shell" else FLAME_FRAMES)


static func round_mesh(kind: String, team: int, frame: int) -> Mesh:
	if kind != "grenade":
		team = 0
	return OriginalArt.made("round|%s|%d|%d" % [kind, team, frame], func(b: OriginalArt.Builder) -> void:
		if kind == "shell":
			b.face(_shell(SHELL_HALF), SHELL_CEL, 0, LIFT, false)
		elif kind == "grenade":
			var look := OriginalArt.team_look(team)
			b.face(_shell(GRENADE_HALF), GRENADE_CEL + GRENADE_GREEN * look.x + frame, look.y, LIFT, false)
		else:
			var m: Array = MISSILES[kind]
			var w: float = m[2]
			for side: float in [-w, w]:
				b.face([Vector3(side, 6, 0), Vector3(side, -2, 0), Vector3(0, -2, 0), Vector3(0, 6, m[3])], m[0], 0, LIFT, false)
			b.face([Vector3(-w, 6, 0), Vector3(w, 6, 0), Vector3(w, 14, 0), Vector3(-w, 14, 0)], FLAME_CEL + frame, 0, LIFT, false))


## A shell's or a grenade's square: left of the line it flies along, as the original has it.
static func _shell(half: float) -> Array[Vector3]:
	return [Vector3(-half, -half, 0), Vector3(0, -half, 0), Vector3(0, half, 0), Vector3(-half, half, 0)]


static func round_shadow(kind: String) -> Mesh:
	return OriginalArt.made("round_shadow|" + kind, func(b: OriginalArt.Builder) -> void:
		var missile: Array = MISSILES.get(kind, [0, SHELL_SHADOW, SHELL_HALF, 0.0])
		var w: float = missile[2]
		var right := w if MISSILES.has(kind) else 0.0
		var tail := 6.0 if MISSILES.has(kind) else SHELL_HALF
		b.face([Vector3(right, -2, 0), Vector3(right, tail, 0), Vector3(-w, tail, 0), Vector3(-w, -2, 0)], missile[1], 0, OriginalArt.LIFT_SHADOW, true))


## Where the shadow of something `height` up at `at` falls (`sub_402710`: 85/256 of it east, half of it north).
static func shadow_spot(at: Vector3, height: float) -> Vector3:
	return Vector3(at.x + height * 85.0 / 256.0, 0.0, at.z - height * 0.5)


## Top-level shadows don't inherit their parent's tabletop transform.
static func place_shadow(shadow: Node3D, space: Node3D, local: Transform3D) -> void:
	shadow.transform = (space.global_transform if space != null and space.is_inside_tree() else Transform3D.IDENTITY) * local


static func mine(state: Mine) -> Mesh:
	return OriginalArt.made("mine|%d" % state, func(b: OriginalArt.Builder) -> void:
		b.flat(Rect2(-MINE_HALF, -MINE_HALF, MINE_HALF * 2, MINE_HALF * 2), MINE_CELS[state], 0, LIFT_FLAT))


## A flag's picture after another tick (`sub_4195A0`): from `frame`, `flying` or not.
static func flag_step(frame: float, flying: bool) -> float:
	var span := FLAG_ROUND.y - FLAG_ROUND.x
	if not flying:
		frame = frame + FLAG_STEP if frame > 0.0 else 0.0
		return 0.0 if frame >= FLAG_FRAMES else frame
	if frame >= FLAG_ROUND.y:  # it had begun to come to rest: back the way it came
		frame -= FLAG_STEP
		return frame
	frame += FLAG_STEP
	return frame - span if frame >= FLAG_ROUND.y else frame


static func flag(team: int, frame: int, carried: bool) -> Mesh:
	return OriginalArt.made("flag|%d|%d|%s" % [team, frame, carried], func(b: OriginalArt.Builder) -> void:
		var look := OriginalArt.team_look(team)
		var on := frame + FLAG_FRAMES * look.x
		if carried:
			b.face([Vector3(-2.25, 0, 10.5), Vector3(-2.25, 11.25, 10.5), Vector3(2.25, 11.25, 10.5), Vector3(2.25, 0, 10.5)], FLAG_TOP + on, look.y, FLAG_CARRIED_BIAS * PX, false)
			b.face([Vector3(0, 0, 12.5), Vector3(0, 11.25, 12.5), Vector3(0, 11.25, 4.5), Vector3(0, 0, 4.5)], FLAG_CARRIED + on, look.y, FLAG_CARRIED_BIAS * PX, false)
		else:
			b.flat(Rect2(-1.5, -1, 6.5, 4), FLAG_FOOT, 0, FLAG_BIAS * PX)
			b.face([Vector3(-3, -2, 16), Vector3(17, -2, 16), Vector3(17, 2, 0), Vector3(-3, 2, 0)], FLAG_CEL + on, look.y, FLAG_BIAS * PX + LIFT, false))


## `frame`: 0 under water, to `SUBMARINE_UP` up; the rest as it lies there.
static func submarine(frame: int) -> Mesh:
	return OriginalArt.made("submarine|%d" % frame, func(b: OriginalArt.Builder) -> void:
		b.flat(SUBMARINE_RECT, SUBMARINE_CEL + frame, 0, LIFT_FLAT))


## A part of the drone (`0x4532E0`, `sub_432B40`): "Body", "Gun" or "Rotor".
static func drone(part: String, team: int) -> Mesh:
	return OriginalArt.made("drone|%s|%d" % [part, team], func(b: OriginalArt.Builder) -> void:
		var shape := OriginalArt.shape_at(OriginalShapes.DRONE)
		var only: Array = {"Gun": DRONE_GUN, "Rotor": DRONE_ROTOR}.get(part, [])
		if only.is_empty():
			only = range((shape["faces"] as Array).size()).filter(func(f: int) -> bool: return not f in DRONE_GUN and not f in DRONE_ROTOR)
		OriginalArt.add_part(b, shape, team, 0, {"only": only, "lift": DRONE_BIAS * PX}))


static func drone_shadow() -> Mesh:
	return OriginalArt.made("drone_shadow", func(b: OriginalArt.Builder) -> void:
		OriginalArt.add_part(b, OriginalArt.shape_at(OriginalShapes.DRONE_SHADOW), 0, 0))
