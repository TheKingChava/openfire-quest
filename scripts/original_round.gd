## A round in the Original graphics (`OriginalSprites`): a shell, a grenade or a missile with its flame, and its shadow on
## the ground. A shell and a grenade are flat pictures, tipped up towards the camera however they fly; a grenade spins.
class_name OriginalRound
extends MeshInstance3D

## `dword_44A174`: how far the flat ones are tipped, and a grenade's turn in a tick (`sub_434AA0`).
const TIP := PI / 4.0
const SPIN := 34952.0 / 0x400000 * TAU

var _kind: String
var _team: int
var _shadow := MeshInstance3D.new()
var _born := Engine.get_physics_frames()


static func build(weapon: String, team: int) -> OriginalRound:
	var r := OriginalRound.new()
	r._kind = OriginalSprites.round_kind(weapon)
	r._team = maxi(team, 0)
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r._shadow.name = "Shadow"
	r._shadow.mesh = OriginalSprites.round_shadow(r._kind)
	r._shadow.top_level = true
	r._shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(r._shadow)
	return r


## Puts it at `at`, flying along `dir` (world space).
func place(at: Vector3, dir: Vector3) -> void:
	var age := Engine.get_physics_frames() - _born
	mesh = OriginalSprites.round_mesh(_kind, _team, int(age / OriginalSprites.ROUND_FRAME) % OriginalSprites.round_frames(_kind))
	var turn := Basis.IDENTITY
	if dir.length() > 0.01:
		turn = Basis.looking_at(dir, Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.FORWARD)
	var yaw := Basis(Vector3.UP, atan2(-dir.x, -dir.z))
	if _kind == "grenade":
		turn = Basis(Vector3.UP, -SPIN * age)
	if _kind == "grenade" or _kind == "shell":
		turn = Basis(Vector3.RIGHT, TIP) * turn
	transform = Transform3D(turn, at)
	OriginalSprites.place_shadow(_shadow, get_parent_node_3d(),
		Transform3D(yaw, OriginalSprites.shadow_spot(at, maxf(at.y, 0.0))))
