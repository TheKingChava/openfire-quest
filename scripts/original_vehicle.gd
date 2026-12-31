## A vehicle in the Original graphics (`OriginalArt`): the original's shape with its parts on nodes of their own, so they
## can move. It stands in for the model `Models.vehicle` makes, and what `Vehicle` moves on either has the same names
## here: "Turret" and in it "Barrel" (the tank), "Launcher" (the ASV), "Rotor" with "Blade0" and "Blade1" (the
## helicopter). The rest, which the original draws by swapping pictures, `sync` does every tick: the yellow hull of a hit,
## the jeep's wheels and floats, the wakes, the rotor, and the shadow, which lies on the ground to the same side however
## the vehicle turns.
class_name OriginalVehicle
extends Node3D

## `sub_403870`: the floating jeep's wake has 18 pictures for the 13 frames of the others.
const FLOAT_WAKE_FRAMES := 18

var kind: String
var team: int
var _hull := MeshInstance3D.new()
var _shadow := MeshInstance3D.new()
var _shadow_blades: Array[MeshInstance3D] = []
var _wake := MeshInstance3D.new()
var _turret: MeshInstance3D
var _barrel: MeshInstance3D
var _wheels: MeshInstance3D
var _float: MeshInstance3D
var _blades: Array[MeshInstance3D] = []
var _spin: MeshInstance3D  # the turning rotor


## Standing still, as in the motor pool. `Vehicle` calls `sync` on its own.
static func build(p_kind: String, p_team: int) -> OriginalVehicle:
	var v := OriginalVehicle.new()
	v.kind = p_kind
	v.team = p_team
	v.name = p_kind.capitalize()
	v.scale = Vector3.ONE * Models.VEHICLE_SCALE
	v._build()
	return v


func _build() -> void:
	_put(self, _shadow, "Shadow", OriginalArt.vehicle_shadow(kind))
	_shadow.position = OriginalArt.shadow_offset(kind)
	_put(self, _wake, "Wake", null)
	_wake.visible = false
	_put(self, _hull, "Hull", OriginalArt.hull(kind, team))
	match kind:
		"tank":
			_turret = _put(self, MeshInstance3D.new(), "Turret", OriginalArt.tank_turret(team))
			_barrel = _put(_mount(_turret, OriginalArt.BARREL_PIVOT), MeshInstance3D.new(), "Barrel", OriginalArt.tank_barrel(team))
		"asv":
			_put(_mount(self, OriginalArt.POD_PIVOT), MeshInstance3D.new(), "Launcher", OriginalArt.asv_pod())
		"jeep":
			_wheels = _put(self, MeshInstance3D.new(), "WheelFaces", OriginalArt.jeep_wheels(0, 0))
			_float = _put(self, MeshInstance3D.new(), "FloatFace", OriginalArt.jeep_float())
			_float.visible = false
		"helicopter":
			var rotor := Node3D.new()
			rotor.name = "Rotor"
			add_child(rotor)
			for i in 2:
				_blades.append(_put(rotor, MeshInstance3D.new(), "Blade%d" % i, OriginalArt.rotor_blade()))
				_shadow_blades.append(_put(_shadow, MeshInstance3D.new(), "ShadowBlade%d" % i, OriginalArt.rotor_shadow()))
			_spin = _put(rotor, MeshInstance3D.new(), "Spin", OriginalArt.rotor(0))
			_spin.visible = false


static func _put(parent: Node3D, node: MeshInstance3D, p_name: String, p_mesh: Mesh) -> MeshInstance3D:
	node.name = p_name
	node.mesh = p_mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # it has the original's
	parent.add_child(node)
	return node


## A node at a pivot (px, z up) for a part that tips about it.
static func _mount(parent: Node3D, pivot: Vector3) -> Node3D:
	var m := Node3D.new()
	m.name = "Mount"
	m.position = Vector3(pivot.x, pivot.z, pivot.y) * OriginalArt.PX
	parent.add_child(m)
	return m


## Shows the vehicle as it is this tick (`Vehicle._sync_visual`, once it has placed the model).
func sync(v: Vehicle) -> void:
	var gone := v.is_destroyed()
	var hit := v.hit_age < Vehicle.HIT_FLASH_SEC and not gone
	var fold := roundi((1.0 - v.rotor_unfold) * OriginalArt.TAIL_FOLD) if kind == "helicopter" else 0
	_hull.mesh = OriginalArt.hull(kind, team, hit, fold)
	if _turret:
		_turret.mesh = OriginalArt.tank_turret(team, hit)
		_barrel.mesh = OriginalArt.tank_barrel(team, hit)
	if _wheels:
		var step := clampi(int(v.tire_inflation * 8.0), 0, 8)
		_wheels.mesh = OriginalArt.jeep_wheels(floori(v.x * MapWorld.PX_PER_WORLD) & 3, step)
		_float.visible = step > 3
		_float.scale = Vector3.ONE * maxf(0.25, v.tire_inflation)
	if _spin:
		var speed := v.rotor_speed()
		_spin.visible = speed > 0.0 and not gone
		_spin.mesh = OriginalArt.rotor(clampi(int(speed) - 1, 0, 2))
		for b in _blades:
			b.visible = speed <= 0.0 and not gone
	_sync_wake(v)
	_sync_shadow(v, fold)


func _sync_wake(v: Vehicle) -> void:
	_wake.visible = v.skimming and not v.is_destroyed()
	if not _wake.visible:
		return
	var frame := v.skim_frame()
	var floating := kind == "jeep" and v.tire_inflation > 0.0
	if floating:
		if frame >= 8.0:
			frame = 10.0 + (frame - 8.0) * 1.6
		elif frame > 4.0:
			frame = 4.0 + (frame - 4.0) * 1.5
	_wake.scale = Vector3.ONE * (maxf(0.25, v.tire_inflation) if floating else 1.0)
	_wake.mesh = OriginalArt.wake(kind, clampi(int(frame), 0, FLOAT_WAKE_FRAMES - 1 if floating else 12), floating)


func _sync_shadow(v: Vehicle, fold: int) -> void:
	_shadow.top_level = true  # it doesn't tip or climb with the vehicle, and lies to the same side whichever way that turns
	_shadow.visible = not v.on_lift() and not v.drowned
	_shadow.mesh = OriginalArt.vehicle_shadow(kind, fold)
	var aside := OriginalArt.shadow_offset(kind) * Models.VEHICLE_SCALE
	OriginalSprites.place_shadow(_shadow, v.get_parent_node_3d(),
		Transform3D(Basis(Vector3.UP, v.rotation.y).scaled(Vector3.ONE * Models.VEHICLE_SCALE), Vector3(v.position.x + aside.x, 0.0, v.position.z + aside.z)))
	for i in _shadow_blades.size():
		_shadow_blades[i].visible = not v.is_destroyed()
		_shadow_blades[i].rotation.y = v.rotor_angle() - PI * i * v.rotor_unfold
