## A drone in the Original graphics (`OriginalSprites.drone`): its body leans as it flies, the gun under it tips on its
## own, the rotor turns, and its shadow lies on the ground. Stands in for `Models.drone`.
class_name OriginalDrone
extends Node3D

## `sub_432B40`: 4 of 64 directions a tick.
const ROTOR_TURN := TAU / 16.0

var _parts := {}
var _shadow := MeshInstance3D.new()


static func build(team: int) -> OriginalDrone:
	var d := OriginalDrone.new()
	d.name = "Drone"
	for part: String in ["Body", "Gun", "Rotor"]:
		var mi := MeshInstance3D.new()
		mi.name = part
		mi.mesh = OriginalSprites.drone(part, maxi(team, 0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.add_child(mi)
		d._parts[part] = mi
	d._shadow.name = "Shadow"
	d._shadow.mesh = OriginalSprites.drone_shadow()
	d._shadow.top_level = true
	d._shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.add_child(d._shadow)
	return d


## Puts it at `at` (world space); `pitch` and `gun` tip its nose and its gun down.
func place(at: Vector3, heading: float, pitch: float, gun: float) -> void:
	transform = Transform3D(Basis.from_euler(Vector3(-pitch, -heading, 0)), at)
	(_parts["Gun"] as Node3D).rotation.x = -gun
	(_parts["Rotor"] as Node3D).rotation.y = -ROTOR_TURN * (Engine.get_physics_frames() % 16)
	OriginalSprites.place_shadow(_shadow, get_parent_node_3d(),
		Transform3D(Basis(Vector3.UP, -heading), OriginalSprites.shadow_spot(at, at.y)))
