## Draws one of everything a match shows for the first time, out of sight behind the title screen: explosions, smoke,
## flames, debris, splashes, blood, scorch marks, every kind of round and its shadow, a mine, track marks, a wreck, a
## vehicle's hit flash and lift clip, and what the Original graphics are drawn with if they are picked. The first time a machine draws a kind of material (fresh install, new driver,
## cleared cache), Godot builds its shader pipelines in that frame: about 0.8 s, so the first explosion of a session
## froze the match. Here it happens behind the menus instead.
##
## A small viewport in the title's world (its sun, shadows and environment), multisampled like a match view
## (`PlayerView`), looking at a spot far outside the title camera's view; it runs for a few seconds, then frees itself.
## The motor pool and the vehicle-lost screen have worlds of their own and are not covered.
class_name ShaderWarmup
extends SubViewport

const SPOT := Vector3(3000, 0, 3000)
## Once a session is enough: the pipelines stay built (and Godot caches them on disk for the next start).
static var done := false
## Whether what the Original graphics are drawn with was among it: they were picked by then. Picked later, a match builds
## them (`Game._prepare_models`).
static var original_done := false
const SECONDS := 3.0

var _fx := Fx.new()
var _time := 0.0
var _started := false


func _init() -> void:
	size = Vector2i(320, 180)
	msaa_3d = Viewport.MSAA_2X  # as the match views, whose pipelines these are
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	audio_listener_enable_3d = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = SPOT + Vector3(0, 16, 12)
	cam.look_at(SPOT)
	cam.current = true
	_fx.name = "Fx"
	add_child(_fx)
	_fx.position = Vector3.ZERO
	stock(self, SPOT)


## One of each model and material a fight draws, as a match draws them, round `spot`.
static func stock(into: Node, spot: Vector3) -> void:
	Vehicle.prepare_materials()
	Projectiles.prepare_materials()
	var tank := Models.vehicle("tank", 0)
	_place(into, tank, spot + Vector3(-3, 0, 0))
	for mi in tank.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = Vehicle._flash_material()
	var lifted := Models.vehicle("jeep", 1)
	_place(into, lifted, spot + Vector3(3, 0, 0))
	for mi in lifted.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = Vehicle._lift_clip_kept
	var wreck := MeshInstance3D.new()
	wreck.mesh = Models.vehicle_wreck("tank", 0)
	wreck.material_override = Vehicle._wreck_material()
	_place(into, wreck, spot + Vector3(0, 0, 3))
	var x := -5.0
	for weapon in Projectiles.DEFS:
		var round := MeshInstance3D.new()
		round.mesh = Projectiles.projectile_mesh(weapon, 0)
		_place(into, round, spot + Vector3(x, 1.0, -3))
		var shadow := MeshInstance3D.new()
		shadow.mesh = Projectiles._shadow_mesh(weapon)
		_place(into, shadow, spot + Vector3(x, 0.02, -3))
		x += 1.0
	var mine := MeshInstance3D.new()
	mine.mesh = Projectiles.mine_mesh()
	_place(into, mine, spot + Vector3(0, 0, -5))
	var marks := TrackMarks.new()
	into.add_child(marks)
	marks.stamp(spot.x, -spot.z, 0.0, 0.6, 0.3, 1.0)
	if OriginalArt.prepare():
		original_done = true
		_place(into, OriginalVehicle.build("tank", 0), spot + Vector3(-6, 0, 0))  # its shadow too
		var light := MeshInstance3D.new()
		light.mesh = OriginalArt.pad_light()
		_place(into, light, spot + Vector3(6, 0, 0))
		var ground := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.material = OriginalGround.material()
		ground.mesh = plane
		_place(into, ground, spot + Vector3(6, 0, 3))
		var fire := OriginalFx.records()["deathTank"] as Dictionary
		var late := MeshInstance3D.new()  # a fireball that fades
		late.mesh = OriginalFx.picture("deathTank", 0, int(1.0 + float(fire["rate"]) * (int(fire["ticks"]) - 2)))
		_place(into, late, spot + Vector3(6, 0, -3))
		var flash := MeshInstance3D.new()
		flash.mesh = OriginalArt.flash_mesh(OriginalFx.FLASH_CEL, 32)
		_place(into, flash, spot + Vector3(-6, 0, -3))


## Every effect once, spread round `spot` (game helpers take Godot positions).
static func burst(fx: Fx, spot: Vector3) -> void:
	fx.explosion(spot + Vector3(-4, 0.5, 2))
	fx.big_explosion(spot + Vector3(4, 0.5, 2))
	fx.mine_blast(spot + Vector3(0, 0.2, 4))
	fx.muzzle_flash(spot + Vector3(-2, 1, -1))
	fx.backblast(spot + Vector3(2, 1, -1), Vector3(0, 0, 1))
	fx.puff(spot + Vector3(0, 1, 0), 1.0, Color(0.8, 0.75, 0.7, 0.7), 1.5)
	fx.splash(spot + Vector3(-5, 0, -4))
	fx.ripple(spot + Vector3(5, 0, -4), 1.0, 1.0)
	fx.scorch(spot + Vector3(-1, 0, 1), 1.5)
	fx.casing(spot + Vector3(1, 1, 1), Vector3.RIGHT)
	fx.dust(spot + Vector3(0, 0, -2))
	fx.blood(spot + Vector3(2, 0, 3))
	for shape in ["BNO_BLDG_N", "BNO_PALM_1S", "BNO_AMMO", "BNO_FUEL_N"]:
		fx.building_destruction(spot + Vector3(randf_range(-4, 4), 0, randf_range(-3, 3)), shape)
	fx.bridge_planks(spot + Vector3(0, 0.5, 5), false)


static func _place(into: Node, node: Node3D, at: Vector3) -> void:
	into.add_child(node)
	node.position = at


func _process(dt: float) -> void:
	if not _started:
		_started = true
		burst(_fx, SPOT)
	_fx.tick_debris()
	_time += dt
	if _time > SECONDS:
		queue_free()
