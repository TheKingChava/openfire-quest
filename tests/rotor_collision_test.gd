## Godot --headless --path . -s tests/rotor_collision_test.gd
extends "res://tests/test_base.gd"


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var world := MapWorld.new()
	world.load_rfm(arena)
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle-stats.json"))["vehicles"]["helicopter"]
	for original in [false, true]:
		_check(OriginalArt.use(original) == original, "selected graphics available")
		var a := Vehicle.new()
		var b := Vehicle.new()
		root.add_child(a)
		root.add_child(b)
		a.setup("helicopter", 0, world, stats, Vector2.ZERO)
		b.setup("helicopter", 0, world, stats, Vector2.ZERO)
		for v in [a, b]:
			v.altitude = Vehicle.HELI_CRUISE_ALTITUDE
			v._rotor_speed = 4.0
			v.heading = 0.0
		var label := "Original" if original else "Open Fire"
		var s := a.rotor_collision_state()
		print(label, " rotor radius=", s["radius"], " low=", s["low"] - a.altitude, " high=", s["high"] - a.altitude)
		var radius := 4.55603 if original else 4.22764
		var low := 1.625 if original else 2.353
		var high := 1.625 if original else 2.5025
		_check(absf(s["radius"] - radius) < 0.001 and absf(s["low"] - a.altitude - low) < 0.001 and absf(s["high"] - a.altitude - high) < 0.001,
			label + ": actual scaled spinning blade radius and height")
		_test_visual_tilt(a, b, original, s)
		b.x = 2.0 * s["radius"] - 0.05
		var b0 := b.rotor_collision_state()
		_check(Vehicle.rotor_sweep_intersects(s, s, b0, b0), label + ": overlapping blades outside fuselages")
		b.x += 0.1
		b0 = b.rotor_collision_state()
		_check(not Vehicle.rotor_sweep_intersects(s, s, b0, b0), label + ": discs separated")
		b.x = 0.0
		b.altitude += 1.0
		b0 = b.rotor_collision_state()
		_check(not Vehicle.rotor_sweep_intersects(s, s, b0, b0), label + ": altitude separates discs")
		b.altitude = a.altitude
		b.x = -20.0
		b0 = b.rotor_collision_state()
		b.x = 20.0
		var b1 := b.rotor_collision_state()
		_check(Vehicle.rotor_sweep_intersects(s, s, b0, b1), label + ": fast crossing")
		b.altitude += 1.0
		b1 = b.rotor_collision_state()
		_check(not Vehicle.rotor_sweep_intersects(s, s, b0, b1), label + ": horizontal and vertical overlap must coincide")
		b.altitude = a.altitude
		for property in ["rising", "lowering", "rotor_unfold"]:
			b.set(property, 0.5)
			_check(b.rotor_collision_state().is_empty(), label + ": exempt " + property)
			b.set(property, 1.0 if property == "rotor_unfold" else 0.0)
		b.begin_landing(Vector2.ZERO)
		_check(b.rotor_collision_state().is_empty(), label + ": exempt landing")
		b._landing.clear()
		b.x = 1.0
		var destroyed := [0, 0]
		a.destroyed.connect(func(_v: Vehicle) -> void: destroyed[0] += 1)
		b.destroyed.connect(func(_v: Vehicle) -> void: destroyed[1] += 1)
		var previous := {a: a.rotor_collision_state(), b: {}}
		Vehicle.collide_rotors(previous, [a, b])
		Vehicle.collide_rotors(previous, [a, b])
		_check(destroyed == [1, 1] and a.is_destroyed() and b.is_destroyed(), label + ": friendly pair destroyed once as launch ends")
		var before := a.altitude
		a.tick(1.0 / 60.0, {})
		_check(a.altitude < before, label + ": destroyed helicopter falls via wreck tick")
		a.free()
		b.free()
	OriginalArt.use(false)
	_test_oriented_narrow_phase()
	await _game_authority(arena)
	_finish()


func _disc_state(pos: Vector3, normal: Vector3, radius: float, half_thickness := 0.0) -> Dictionary:
	var vertical := radius * Vector2(normal.x, normal.z).length() + half_thickness * absf(normal.y)
	var horizontal := radius + half_thickness * Vector2(normal.x, normal.z).length()
	return {"pos": pos, "normal": normal, "center": Vector2(pos.x, -pos.z),
		"low": pos.y - vertical, "high": pos.y + vertical, "radius": horizontal,
		"disc_radius": radius, "half_thickness": half_thickness}


func _test_oriented_narrow_phase() -> void:
	var a := _disc_state(Vector3.ZERO, Vector3.UP, 1.0)
	var n := Vector3(1.0, 1.0, 0.0).normalized()
	var separated := _disc_state(Vector3(1.8, 0.5, 0.0), n, 1.0)
	_check(separated["low"] < a["high"] and (separated["center"] as Vector2).length() < 2.0 \
		and not Vehicle.rotor_sweep_intersects(a, a, separated, separated),
		"overlapping broad envelopes do not collide when tilted discs miss")
	var touching := _disc_state(Vector3(0.5, 0.5, 0.0), n, 1.0)
	_check(Vehicle.rotor_sweep_intersects(a, a, touching, touching), "touching tilted discs collide")
	var thin := _disc_state(Vector3(1.0, 0.5, 0.0), n, 1.0)
	var thick := _disc_state(Vector3(1.0, 0.5, 0.0), n, 1.0, 0.4)
	_check(not Vehicle.rotor_sweep_intersects(a, a, thin, thin) and Vehicle.rotor_sweep_intersects(a, a, thick, thick),
		"oriented disc thickness participates in contact")
	var thick_a := _disc_state(Vector3.ZERO, Vector3.UP, 1.0, 0.03)
	var thick_miss := _disc_state(Vector3(1.8, 0.5, 0.0), n, 1.0, 0.03)
	var thick_touch := _disc_state(Vector3(0.5, 0.5, 0.0), n, 1.0, 0.03)
	_check(not Vehicle.rotor_sweep_intersects(thick_a, thick_a, thick_miss, thick_miss) \
		and Vehicle.rotor_sweep_intersects(thick_a, thick_a, thick_touch, thick_touch),
		"two thick inclined discs distinguish envelope misses from contact")
	var start := _disc_state(Vector3(-100.0, 0.5, 0.0), n, 1.0)
	var end := _disc_state(Vector3(100.0, 0.5, 0.0), n, 1.0)
	_check(Vehicle.rotor_sweep_intersects(a, a, start, end), "nonparallel discs sweep across at high speed")
	start = _disc_state(Vector3(-100.0, 0.5, 1.99), n, 1.0)
	end = _disc_state(Vector3(100.0, 0.5, 1.99), n, 1.0)
	_check(not Vehicle.rotor_sweep_intersects(a, a, start, end), "fast swept envelope near-miss does not collide")
	start = _disc_state(Vector3(-100.0, 0.5, 0.0), n, 1.0, 0.03)
	end = _disc_state(Vector3(100.0, 0.5, 0.0), n, 1.0, 0.03)
	_check(Vehicle.rotor_sweep_intersects(thick_a, thick_a, start, end), "thick tilted discs catch fast crossing")
	var level := _disc_state(Vector3(0.0, 0.5, 0.0), Vector3.UP, 1.0)
	var banks := _disc_state(Vector3(0.0, 0.5, 0.0), n, 1.0)
	_check(not Vehicle.rotor_sweep_intersects(a, a, level, level) \
		and Vehicle.rotor_sweep_intersects(a, a, level, banks), "changing bank reaches a touching orientation")
	var almost_parallel := _disc_state(Vector3(0.0, 0.0004, 0.0), Vector3(0.001, 1.0, 0.0).normalized(), 1.0)
	_check(Vehicle.rotor_sweep_intersects(a, a, almost_parallel, almost_parallel), "slightly tilted thin discs are not treated as parallel")
	var almost_parallel_thick := _disc_state(Vector3(0.0, 0.02, 0.0), Vector3(0.001, 1.0, 0.0).normalized(), 1.0, 0.04)
	_check(Vehicle.rotor_sweep_intersects(a, a, almost_parallel_thick, almost_parallel_thick), "slightly tilted thick discs intersect")
	var rng := RandomNumberGenerator.new()
	rng.seed = 190
	var mismatches := 0
	var gjk_mismatches := 0
	for i in 200:
		var normal := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		if Vector3.UP.cross(normal).length_squared() < 0.001:
			continue
		var pos := Vector3(rng.randf_range(-2.2, 2.2), rng.randf_range(-1.5, 1.5), rng.randf_range(-2.2, 2.2))
		var other := _disc_state(pos, normal, 1.0)
		if Vehicle.rotor_sweep_intersects(a, a, other, other) != _thin_discs_reference(pos, normal):
			mismatches += 1
		if Vehicle._rotor_cylinders_sweep(-pos, Vector3.ZERO, Vector3.UP, normal, 1.0, 1.0, 0.000001, 0.000001) != _thin_discs_reference(pos, normal):
			gjk_mismatches += 1
	_check(mismatches == 0, "oriented thin discs match plane-intersection reference (%d mismatches)" % mismatches)
	_check(gjk_mismatches == 0, "thin-limit cylinder sweep matches plane-intersection reference (%d mismatches)" % gjk_mismatches)


## Independent plane-intersection-line reference for stationary unit discs.
func _thin_discs_reference(pos: Vector3, normal: Vector3) -> bool:
	var axis := Vector3.UP.cross(normal)
	var line := (normal.dot(pos) * axis.cross(Vector3.UP)) / axis.length_squared()
	axis = axis.normalized()
	var along_a := -line.dot(axis)
	var offset_a := line + axis * along_a
	var along_b := (pos - line).dot(axis)
	var offset_b := line + axis * along_b - pos
	if offset_a.length_squared() > 1.0 or offset_b.length_squared() > 1.0:
		return false
	var reach_a := sqrt(maxf(0.0, 1.0 - offset_a.length_squared()))
	var reach_b := sqrt(maxf(0.0, 1.0 - offset_b.length_squared()))
	return absf(along_a - along_b) <= reach_a + reach_b


func _test_visual_tilt(a: Vehicle, b: Vehicle, original: bool, level: Dictionary) -> void:
	a.heading = 0.73
	a._heli_vel = Vector2(sin(a.heading), cos(a.heading)) * 7.0
	a._heli_yaw_rate = 1.0
	a._sync_visual()
	var tilted := a.rotor_collision_state()
	var label := "Original" if original else "Open Fire"
	var scale_factor := a._model.scale.x
	var local_center := Vector3(a._rotor_offset.x, (a._rotor_low + a._rotor_high) * 0.5, -a._rotor_offset.y) / scale_factor
	var rendered_center: Vector3 = a.transform * (a._model.transform * local_center)
	_check(Vector2(rendered_center.x, -rendered_center.z).distance_to(tilted["center"]) < 0.0001 \
		and absf(rendered_center.y - (tilted["low"] + tilted["high"]) * 0.5) < 0.0001,
		label + ": collision center follows rendered hub")
	if original:
		_check(absf(tilted["high"] - level["high"]) < 0.0001, label + ": model remains level")
	else:
		var encloses := true
		for angle in [0.0, PI / 4.0, PI / 2.0]:
			a._rotor_angle = angle
			a._sync_visual()
			for i in 2:
				var blade := a._rotor.get_node("Blade%d" % i) as MeshInstance3D
				var vertices: PackedVector3Array = blade.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for vertex in vertices:
					var p: Vector3 = a.transform * (a._model.transform * (a._rotor.transform * (blade.transform * vertex)))
					encloses = encloses and p.y >= tilted["low"] - 0.0001 and p.y <= tilted["high"] + 0.0001 \
						and Vector2(p.x, -p.z).distance_to(tilted["center"]) <= tilted["radius"] + 0.0001
		_check(encloses and tilted["high"] - tilted["low"] > 1.0, "bank and pitch envelope encloses rendered spinning blades")
		b.altitude = a.altitude + 1.0
		b.x = -20.0
		var start := b.rotor_collision_state()
		b.x = 20.0
		var end := b.rotor_collision_state()
		_check(Vehicle.rotor_sweep_intersects(tilted, tilted, start, end), "banked discs catch fast crossing at different heights")
		b.altitude = a.altitude + 6.0
		start = b.rotor_collision_state()
		b.x = -20.0
		end = b.rotor_collision_state()
		_check(not Vehicle.rotor_sweep_intersects(tilted, tilted, start, end), "banked discs still respect altitude separation")
	a._heli_vel = Vector2.ZERO
	a._heli_yaw_rate = 0.0
	a._rotor_angle = 0.0
	a.heading = 0.0
	a._sync_visual()
	b.x = 0.0
	b.altitude = a.altitude


func _game_authority(arena: RfmMap) -> void:
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.start({"id": "custom:rotor", "name": "Rotor", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	for seat in game.seats:
		game.deploy(seat, "helicopter")
		var v: Vehicle = seat.vehicle
		v.rising = 0.0
		v.altitude = Vehicle.HELI_CRUISE_ALTITUDE
		v._rotor_speed = 4.0
		v.rotor_unfold = 1.0
		v.x = 100.0
		v.z = 100.0
		v.team = 0
		if seat.view:
			seat.view.free()
			seat.view = null
	game.mode = Game.Mode.CLIENT
	game.result = 0
	game._physics_process(1.0 / 60.0)
	_check(not game.seats[0].vehicle.is_destroyed() and not game.seats[1].vehicle.is_destroyed(), "client does not resolve overlapping rotors")
	game.mode = Game.Mode.HOST
	game.result = -1
	var effects: Array[String] = []
	game.fx.played.connect(func(kind: String, _at: Vector3, _scale: float) -> void: effects.append(kind))
	game._physics_process(1.0 / 60.0)
	var snapshot := game._snapshot()
	_check(effects.count("big:deathTank") == 2, "both play missile destruction explosion")
	for seat in game.seats:
		_check(seat.state == Game.State.DEAD and seat.vehicle.is_destroyed() and seat.lost == 1, "host collision runs normal destruction")
		_check(snapshot["seats"][seat.slot]["st"] == Game.State.DEAD and snapshot["seats"][seat.slot]["v"]["h"] == 0.0, "host snapshot includes destruction")
		for i in 180:
			seat.vehicle.tick(1.0 / 60.0, {})
	_check(effects.filter(func(kind: String) -> bool: return kind.begins_with("breakup:helicopter:")).size() == 2,
		"both falling wrecks play the missile ground breakup")
	game.queue_free()
	await process_frame
