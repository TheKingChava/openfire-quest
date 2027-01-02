extends "res://tests/test_base.gd"

const Tabletop := preload("res://scripts/quest_tabletop.gd")
const ActionMap: OpenXRActionMap = preload("res://data/quest_action_map.tres")

class UnknownTrackingInterface extends XRInterfaceExtension:
	func _get_name() -> StringName:
		return &"QuestTrackingTest"

	func _is_initialized() -> bool:
		return true

	func _get_tracking_status() -> XRInterface.TrackingStatus:
		return XRInterface.XR_UNKNOWN_TRACKING

class PauseInput extends Node:
	var game: Game

	func _input(event: InputEvent) -> void:
		if event is InputEventKey or event is InputEventJoypadButton:
			game._unhandled_input(event)
			get_viewport().set_input_as_handled()


class ResolutionProbe extends QuestTabletop:
	var original := false

	func set_eye_resolution(use_original: bool) -> void:
		original = use_original


class PointerProbe extends QuestTabletop:
	var clicks: Array[Vector2i] = []

	func _click(button: MouseButton, pressed: bool) -> void:
		clicks.append(Vector2i(button, int(pressed)))


func _initialize() -> void:
	var action_set := ActionMap.get_action_set(0)
	_check(ActionMap.get_action_set_count() == 1, "one Quest action set loads")
	_check(ActionMap.get_interaction_profile_count() == 1, "Touch controller profile loads")
	_check(action_set.actions.size() == 10, "Quest controls, view switch and tracked controller poses are configured")
	_check(ActionMap.get_interaction_profile(0).interaction_profile_path == "/interaction_profiles/oculus/touch_controller", "Touch controller bindings use the OpenXR profile")

	var tabletop := Tabletop.new()
	_check(is_equal_approx(tabletop._zoom, Tabletop.START_ZOOM),
		"the tabletop starts halfway between its minimum and maximum zoom")
	tabletop._zoom = 1.0
	var game := Node3D.new()
	tabletop.place_game(game)
	tabletop.frame_map(AABB(Vector3(-20, 0, 40), Vector3(200, 0, 100)))
	var centre := Vector3(80, 0, 90)
	_check(is_equal_approx(tabletop.table_scale() * 200.0, Tabletop.TABLE_SIZE), "the islands' longest side fits the table")
	_check((game.transform * centre).is_equal_approx(Tabletop.TABLE_POSITION), "the islands are centred on the table")
	var hand := Vector3(1, 2, 3)
	tabletop.move_table(PackedVector3Array([hand]))
	tabletop.move_table(PackedVector3Array([hand + Vector3(1, 2, -3)]))
	var moved := Tabletop.TABLE_POSITION + Vector3(1, 2, -3)
	_check((game.transform * centre).is_equal_approx(moved), "one grip moves the tabletop in all three dimensions without a jump")
	var a := Vector3(-0.2, 1, 0)
	var b := Vector3(0.2, 1, 0)
	var before := tabletop.table_scale()
	tabletop.move_table(PackedVector3Array([a, b]))
	_check((game.transform * centre).is_equal_approx(moved), "adding the second grip does not jump")
	tabletop.move_table(PackedVector3Array([a * Vector3(2, 1, 1), b * Vector3(2, 1, 1)]))
	_check(is_equal_approx(tabletop.table_scale(), before * 2.0), "spreading both grips enlarges the tabletop")
	_check((game.transform * centre).is_equal_approx(Vector3(0, 1, 0) + (moved - Vector3(0, 1, 0)) * 2.0), "resizing is about the point between the hands")
	tabletop.move_table(PackedVector3Array())
	var pivot := Vector3(0, 1, 0)
	var scale_now := tabletop.table_scale()
	var offset: Vector3 = game.transform * centre - pivot
	var east := game.transform.basis * Vector3.RIGHT
	tabletop.move_table(PackedVector3Array([a, b]))
	tabletop.move_table(PackedVector3Array([Vector3(0, 1, 0.2), Vector3(0, 1, -0.2)]))
	_check((game.transform.basis * Vector3.RIGHT).is_equal_approx(east.rotated(Vector3.UP, PI / 2)), "twisting both grips rotates the tabletop")
	_check((game.transform * centre).is_equal_approx(pivot + offset.rotated(Vector3.UP, PI / 2)), "rotation is about the point between the hands")
	_check(is_equal_approx(tabletop.table_scale(), scale_now), "rotating does not resize")
	tabletop.move_table(PackedVector3Array())
	tabletop.move_table(PackedVector3Array([a, b]))
	tabletop.move_table(PackedVector3Array([a * 100.0, b * 100.0]))
	_check(is_equal_approx(tabletop.table_scale(), before * Tabletop.MAX_ZOOM), "resizing is limited")
	tabletop.move_table(PackedVector3Array())
	tabletop._zoom = 1.0

	tabletop._panel = tabletop._make_panel(root)
	var head := Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0.3)).looking_at(Vector3(-0.15, 1.1, 0))
	tabletop._game = null
	tabletop.position_panel(head)
	var floating := tabletop._panel.transform
	tabletop.position_panel(Transform3D(Basis.IDENTITY, head.origin + Vector3.RIGHT))
	_check(tabletop._panel.transform.is_equal_approx(floating), "startup panel floats in the room instead of following the wrist or head")
	_check((tabletop._panel.mesh as QuadMesh).size.x >= 1.2, "startup panel is readable at a metre-wide size")
	var aim := Transform3D(Basis.IDENTITY, head.origin).looking_at(tabletop._panel.position)
	_check((tabletop.panel_point(aim) as Vector2).is_equal_approx(Vector2(0.5, 0.5)), "the pointer finds the middle of the screen")
	_check(tabletop.panel_point(Transform3D(Basis.IDENTITY, head.origin).looking_at(head.origin + Vector3.BACK)) == null, "pointing away misses it")
	tabletop._panel.visible = false
	_check(tabletop.panel_point(aim) == null, "a hidden screen takes no pointer")
	tabletop._panel.visible = true
	tabletop._camera = XRCamera3D.new()
	tabletop._camera.transform = head
	tabletop._map_half = Vector3.ONE
	tabletop._map_extent = 1.0
	tabletop.place_game(game)
	tabletop.frame_map(AABB(Vector3(-20, 0, 40), Vector3(200, 0, 100)))
	tabletop.spawn_from_head(head)
	tabletop.position_panel(head)
	var docked := tabletop._panel.transform
	_check(tabletop._dock_edge.x == 0.0 and absf(tabletop._dock_edge.z) == 50.0, "live camera/panel placement uses the new map's long edge, not stale startup bounds")
	for side: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var viewer := game.transform * centre + side * 2.0 + Vector3.UP
		tabletop.position_panel(Transform3D(Basis.IDENTITY, viewer))
		_check(tabletop._panel.transform.is_equal_approx(docked), "head movement cannot change menu position or orientation")
	var dock_local := game.transform.affine_inverse() * docked
	var table_change := Transform3D(Basis(Vector3.UP, 0.8), Vector3(0.5, 0.3, -0.2))
	game.transform = table_change * game.transform
	tabletop.position_panel(head)
	_check(tabletop._panel.transform.is_equal_approx(table_change * docked), "moving and rotating the map carries its fixed menu dock")
	_check((game.transform.affine_inverse() * tabletop._panel.transform).is_equal_approx(dock_local), "menu retains its map-local placement")
	var width := (tabletop._panel.mesh as QuadMesh).size.x
	_check(is_equal_approx(tabletop._panel.basis.x.length() * width, 200.0 * game.basis.x.length()), "menu spans the full map edge")
	var local_bottom := dock_local * Vector3(0, -(tabletop._panel.mesh as QuadMesh).size.y * 0.5, 0)
	_check(local_bottom.is_equal_approx(centre + tabletop._dock_edge), "menu bottom meets the map edge without a gap")
	var panel_scale := tabletop._panel.basis.x.length()
	tabletop.move_table(PackedVector3Array([a, b]))
	tabletop.move_table(PackedVector3Array([a * Vector3(0.5, 1, 1), b * Vector3(0.5, 1, 1)]))
	tabletop.position_panel(head)
	_check(is_equal_approx(tabletop._panel.basis.x.length(), panel_scale * 0.5), "resizing the map resizes the attached menu by the same factor")
	tabletop.move_table(PackedVector3Array())
	tabletop.move_table(PackedVector3Array([a, b]))
	var before_rotation := tabletop._panel.transform
	tabletop.move_table(PackedVector3Array([Vector3(0, 1, 0.2), Vector3(0, 1, -0.2)]))
	tabletop.position_panel(head)
	_check(tabletop._panel.transform.is_equal_approx(before_rotation),
		"manual map rotation leaves the menu in its existing position and orientation")
	tabletop.move_table(PackedVector3Array())
	tabletop.move_table(PackedVector3Array([a]))
	var before_drag := tabletop._panel.transform
	var drag := Vector3(0.2, 0.1, -0.3)
	tabletop.move_table(PackedVector3Array([a + drag]))
	tabletop.position_panel(head)
	_check(tabletop._panel.position.is_equal_approx(before_drag.origin + drag)
		and tabletop._panel.basis.is_equal_approx(before_drag.basis),
		"dragging after a manual rotation still translates the menu without changing its orientation")
	tabletop.move_table(PackedVector3Array())
	tabletop._panel.free()
	tabletop._panel = null
	tabletop._camera.free()
	tabletop._camera = null

	var next_game := Node3D.new()
	tabletop.place_game(next_game)
	_check(tabletop._needs_spawn and is_equal_approx(next_game.basis.x.length(), game.basis.x.length()),
		"the next match retains size but requests fresh tracked placement")
	game.free()
	next_game.free()
	tabletop.free()
	var warm_controls := Tabletop.new()
	root.add_child(warm_controls)
	warm_controls._camera = XRCamera3D.new()
	warm_controls.add_child(warm_controls._camera)
	warm_controls.warm_up()
	await process_frame
	var warmups := warm_controls.get_children().filter(func(n: Node) -> bool: return n is ShaderWarmup)
	_check(warmups.size() == 1 and (warmups[0] as SubViewport).own_world_3d
		and (warmups[0] as SubViewport).render_target_update_mode == SubViewport.UPDATE_ALWAYS
		and warm_controls._camera.get_child_count() == 0,
		"shader warm-up renders offscreen in its own world without objects attached to the headset camera")
	warm_controls.free()
	for yaw: float in [0.0, PI / 2, PI, -PI / 2]:
		var spawn_controls := Tabletop.new()
		var spawn_game := Node3D.new()
		spawn_controls.place_game(spawn_game)
		spawn_controls.frame_map(AABB(Vector3(-100, 0, -50), Vector3(200, 0, 100)))
		var tracked := Transform3D(Basis(Vector3.UP, yaw), Vector3(2.0, 1.6, -3.0))
		spawn_controls.spawn_from_head(tracked)
		var at := spawn_game.transform * spawn_controls._map_center
		_check(((at - tracked.origin) * Vector3(1, 0, 1)).normalized().is_equal_approx(-tracked.basis.z),
			"map spawns ahead of tracked head at yaw %.1f" % yaw)
		_check(is_equal_approx(at.y, tracked.origin.y - 0.65), "table height uses the current tracked head")
		spawn_controls._request_spawn()
		tracked.origin += Vector3(1, 0, 1)
		tracked.basis = Basis(Vector3.UP, yaw + PI)
		spawn_controls.spawn_from_head(tracked)
		at = spawn_game.transform * spawn_controls._map_center
		_check(((at - tracked.origin) * Vector3(1, 0, 1)).normalized().is_equal_approx(-tracked.basis.z),
			"recenter uses the new tracked pose, not the old origin")
		spawn_controls.free()
		spawn_game.free()

	var fog := FogOfWar.new()
	fog.setup(Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS))
	var home := Vector2(-100, 60)
	var far := Vector2(100, -60)
	_check(not fog.is_explored(home) and not fog.is_explored(far), "the map starts hidden")
	fog.reveal(home, FogOfWar.HOME_RADIUS)
	_check(fog.is_explored(home) and not fog.is_explored(far), "only the surroundings are revealed")
	var tile_at := Vector2((home.x + MapWorld.HALF) / MapWorld.TILE, (MapWorld.HALF - home.y) / MapWorld.TILE)
	var cloud := fog._mask_image
	var pixel := Vector2i(tile_at * FogOfWar.MASK_SCALE)
	_check(cloud.get_pixelv(pixel).a == 0.0, "explored centre is fully clear")
	var boundary := pixel + Vector2i(FogOfWar.HOME_RADIUS * FogOfWar.MASK_SCALE, 0)
	var alpha := cloud.get_pixelv(boundary).a
	_check(alpha > 0.1 and alpha < 0.9, "cloud boundary is smoothly feathered, not tile blocks")
	_check(cloud.get_pixelv(boundary + Vector2i(8, 0)).a == 1.0, "unexplored cloud core remains opaque")
	_check(fog.get_child_count() == 0, "exploration concealment draws no clouds")
	fog.reveal(far, FogOfWar.SIGHT_RADIUS)
	_check(fog.is_explored(home) and fog.is_explored(far), "explored ground stays clear")
	fog.reveal(home, FogOfWar.SIGHT_RADIUS)
	_check(fog.is_explored(home + Vector2(7 * MapWorld.TILE, 0)) and not fog.is_explored(home + Vector2(10 * MapWorld.TILE, 0)),
		"ground vehicle uses the restored eight-tile reveal radius")
	fog.reveal(far, FogOfWar.HELI_SIGHT_RADIUS)
	_check(fog.is_explored(far + Vector2(10 * MapWorld.TILE, 0)) and not fog.is_explored(far + Vector2(13 * MapWorld.TILE, 0)),
		"helicopter uses the restored eleven-tile reveal radius")
	_check(fog.is_explored(home) and fog.is_explored(far), "restored exploration circles preserve accumulated explored areas")
	fog.free()

	var docs := OS.get_user_data_dir().path_join("quest-transfer-test")
	var original := docs.path_join("openfire-original")
	DirAccess.make_dir_recursive_absolute(original)
	FileAccess.open(original.path_join(".ready"), FileAccess.WRITE).store_string("")
	_check(GamePaths.quest_external_media(docs) == "", "a ready marker without an import manifest is ignored")
	DirAccess.remove_absolute(original.path_join(".ready"))
	FileAccess.open(original.path_join(OriginalImport.MANIFEST), FileAccess.WRITE).store_string("{}")
	_check(GamePaths.quest_external_media(docs) == "", "unfinished USB transfer is ignored")
	FileAccess.open(original.path_join(".ready"), FileAccess.WRITE).store_string("")
	_check(GamePaths.quest_external_media(docs) == original, "finished USB transfer is available")
	_check(GamePaths.quest_media(docs, original) == original, "the completed app-private copy is available")
	_check(GamePaths.quest_media("", original) == original, "private-storage transfer works without external Documents access")
	DirAccess.remove_absolute(original.path_join(".ready"))
	DirAccess.remove_absolute(original.path_join(OriginalImport.MANIFEST))
	DirAccess.remove_absolute(original)
	DirAccess.remove_absolute(docs)

	var driving: Dictionary = Tabletop.vehicle_input(Vector2(-0.6, 0.3), 0.7, 0.1, true, false)
	_check(is_equal_approx(driving["turret"], -0.6) and driving["strafe"] == 0.0, "right stick turns ground-vehicle turret")
	_check(driving["primary"] and not driving["secondary"] and driving["tertiary"], "triggers and third action map")

	var flying: Dictionary = Tabletop.vehicle_input(Vector2(0.5, -0.5), 0.19, 0.21, false, true)
	_check(flying["turret"] == 0.0 and is_equal_approx(flying["strafe"], 0.5), "right stick strafes helicopter")
	_check(not flying["primary"] and flying["secondary"], "weapon trigger threshold")
	_test_driving()
	_test_tracked_spawn_path()
	await _test_controller_path()
	await _test_original_shadow_path()
	await _test_chase_lock()
	_test_resolution_selection()
	_finish()

func _test_chase_lock() -> void:
	var setting: Variant = Progress.setting(Tabletop.FOLLOW_SETTING, false)
	var controls := Tabletop.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(controls)
	var headset := SubViewport.new()
	controls.add_child(headset)
	var origin := XROrigin3D.new()
	headset.add_child(origin)
	var camera := XRCamera3D.new()
	origin.add_child(camera)
	camera.current = false
	controls._origin = origin
	controls._camera = camera
	var head := XRPositionalTracker.new()
	head.type = XRServer.TRACKER_CAMERA
	head.name = "head"
	XRServer.add_tracker(head)
	var neutral := Transform3D(Basis(Vector3.UP, 0.8), Vector3(2, 1.6, -3))
	head.set_pose("default", neutral, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	var game := Game.new()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(game)
	var seat := Game.Seat.new()
	seat.local = true
	seat.has_pad = false
	seat.state = Game.State.DRIVING
	var vehicle := Vehicle.new()
	vehicle.health = 100.0
	seat.vehicle = vehicle
	game.add_child(vehicle)
	game.seats = [seat]
	controls.place_game(game)
	controls.frame_map(AABB(Vector3(-256, 0, -256), Vector3(512, 0, 512)))
	controls._yaw = 0.7
	controls._chase_requested = true
	controls._update_view(1.0 / 72.0)
	for follow in [false, true]:
		Progress.set_setting(Tabletop.FOLLOW_SETTING, follow)
		for kind in ["jeep", "tank", "asv", "helicopter"]:
			vehicle.kind = kind
			var locked := true
			for direction in [-1.0, 1.0]:
				for turn in [-1.0, 1.0]:
					for frame in 90:
						var heading: float = turn * float(frame) * 0.04
						vehicle.position = MapWorld.to_3d(direction * float(frame) * 0.15, direction * 10.0,
							Vehicle.HELI_CRUISE_ALTITUDE if kind == "helicopter" else 0.0)
						vehicle.x = vehicle.position.x
						vehicle.z = -vehicle.position.z
						vehicle.rotation = Vector3(0, -heading, 0)
						vehicle.heading = heading
						controls._update_view(1.0 / 72.0)
						controls._update_follow(1.0 / 72.0)
						var forward := (game.basis * MapWorld.to_3d(sin(heading), cos(heading))).normalized()
						var target := game.transform * vehicle.position
						var eye := origin.transform * neutral.origin
						var offset := eye - target
						var facing := (origin.basis * -neutral.basis.z * Vector3(1, 0, 1)).normalized()
						locked = locked and absf(offset.dot(forward) + 2.5) < 0.01 \
							and absf(offset.dot(forward.cross(Vector3.UP))) < 0.01 \
							and absf(offset.y - 1.2) < 0.01 and facing.dot(forward) > 0.999
			_check(locked, "%s chase stays behind through forward/reverse and left/right turns, tabletop follow %s" % [kind, follow])
	var before := origin.transform
	var lean := neutral
	lean.origin += Vector3(0.2, 0.1, -0.1)
	lean.basis = Basis(Vector3.UP, 1.2)
	head.set_pose("default", lean, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	controls._update_view(1.0 / 72.0)
	_check(origin.transform.is_equal_approx(before), "locked chase still leaves natural tracked head lean and rotation independent")
	head.set_pose("default", neutral, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	for follow in [false, true]:
		Progress.set_setting(Tabletop.FOLLOW_SETTING, follow)
		for kind in ["jeep", "tank", "asv", "helicopter"]:
			vehicle.kind = kind
			var coherent := true
			for cycle in 3:
				vehicle.position += Vector3(20, 0, -10)
				vehicle.x = vehicle.position.x
				vehicle.z = -vehicle.position.z
				controls._chase_requested = true
				controls._update_view(1.0 / 72.0)
				var zoom := controls._zoom
				var yaw := controls._yaw
				controls.toggle_view()
				controls._update_view(1.0 / 72.0)
				controls._update_follow(1.0 / 72.0)
				var at := vehicle.position
				at.y = 0.0
				coherent = coherent and not controls._chasing and (game.transform * at).distance_to(controls._table_position) < 0.01 \
					and is_equal_approx(controls._zoom, zoom) and is_equal_approx(controls._yaw, yaw) \
					and controls._table_position.distance_to(neutral.origin) < 1.2
			_check(coherent, "%s repeated chase/tabletop switches stay near vehicle and preserve scale/rotation, follow %s" % [kind, follow])
	_test_respawn_flow(controls, game, vehicle, seat)
	_test_respawn_heading(controls, game, vehicle, seat, head, neutral)
	await _test_interpolated_chase(controls, game, vehicle)
	XRServer.remove_tracker(head)
	game.hazards._engine.free()
	for node: Node in [game.terrain, game.fx, game.projectiles, game.turrets, game.troops, game.hazards,
			game.audio, game._ui, game.track_marks]:
		node.free()
	game.free()
	controls.free()
	Progress.set_setting(Tabletop.FOLLOW_SETTING, setting)
	await process_frame

func _test_interpolated_chase(controls: Tabletop, game: Game, vehicle: Vehicle) -> void:
	vehicle.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	controls._chase_requested = true
	controls._update_view(0.0)
	for follow in [false, true]:
		Progress.set_setting(Tabletop.FOLLOW_SETTING, follow)
		for kind in ["jeep", "tank", "asv", "helicopter"]:
			vehicle.kind = kind
			var locked := true
			for frame in 32:
				await physics_frame
				vehicle.position = MapWorld.to_3d(float(frame) * 0.15, 10.0 if frame < 16 else -10.0,
					Vehicle.HELI_CRUISE_ALTITUDE if kind == "helicopter" else 0.0)
				vehicle.rotation = Vector3(0, float(frame) * (0.08 if frame < 16 else -0.08), 0)
				vehicle.heading = -vehicle.rotation.y
				await process_frame
				controls._update_view(1.0 / 72.0)
				var drawn := vehicle.get_global_transform_interpolated()
				var forward := (-drawn.basis.z * Vector3(1, 0, 1)).normalized()
				var eye := controls._origin.transform * controls._chase_head_origin
				var offset := eye - drawn.origin
				locked = locked and absf(offset.dot(forward) + 2.5) < 0.01 \
					and absf(offset.dot(forward.cross(Vector3.UP))) < 0.01 and absf(offset.y - 1.2) < 0.01
			_check(locked, "%s chase stays behind the rendered interpolated vehicle through physics turns, follow %s" % [kind, follow])

func _test_respawn_flow(controls: Tabletop, game: Game, vehicle: Vehicle, seat: Game.Seat) -> void:
	var remote := Game.Seat.new()
	remote.local = false
	remote.pad = Vector2(-180, -120)
	game.seats = [remote, seat]
	seat.has_pad = true
	seat.pad = Vector2(180, 120)
	var spawn := MapWorld.to_3d(seat.pad.x, seat.pad.y)
	for follow in [false, true]:
		Progress.set_setting(Tabletop.FOLLOW_SETTING, follow)
		for kind in ["jeep", "tank", "asv", "helicopter"]:
			vehicle.kind = kind
			for chase in [false, true]:
				vehicle.health = 100.0
				vehicle.position = MapWorld.to_3d(-180, -80)
				vehicle.x = -180
				vehicle.z = -80
				seat.state = Game.State.DRIVING
				controls._chase_requested = chase
				controls._update_view(1.0 / 72.0)
				controls._follow_at = vehicle.position
				var death := vehicle.position
				vehicle.health = 0.0
				seat.state = Game.State.DEAD
				controls._update_view(1.0 / 72.0)
				var centred := not controls._chasing and controls._follow_at.distance_to(death) < 0.01
				controls._update_follow(1.0 / 72.0)
				var smooth := controls._follow_at.distance_to(spawn) < death.distance_to(spawn) \
					and controls._follow_at.distance_to(spawn) > 1.0
				seat.state = Game.State.POOL
				for frame in 360:
					controls._update_view(1.0 / 72.0)
					controls._update_follow(1.0 / 72.0)
				var held := controls._follow_at.distance_to(spawn) < 0.01
				seat.state = Game.State.LAUNCHING
				vehicle.health = 100.0
				vehicle.position = spawn
				vehicle.x = seat.pad.x
				vehicle.z = seat.pad.y
				controls._update_view(1.0 / 72.0)
				controls._update_follow(1.0 / 72.0)
				held = held and not controls._chasing and controls._follow_at.distance_to(spawn) < 0.01
				seat.state = Game.State.DRIVING
				controls._update_view(1.0 / 72.0)
				_check(centred and smooth and held and controls._chasing == chase,
					"%s death starts at vehicle, pans to own spawn, holds through lift and restores chosen view (chase %s, follow %s)" % [kind, chase, follow])
	seat.state = Game.State.DEAD
	vehicle.health = 0.0
	controls._chase_requested = true
	controls._update_view(1.0 / 72.0)
	controls.toggle_view()
	controls._update_view(1.0 / 72.0)
	seat.state = Game.State.DRIVING
	vehicle.health = 100.0
	controls._update_view(1.0 / 72.0)
	_check(not controls._chasing and not controls._chase_requested,
		"changing view preference during respawn cancels automatic chase restoration")


func _test_respawn_heading(controls: Tabletop, game: Game, vehicle: Vehicle, seat: Game.Seat,
		head: XRPositionalTracker, neutral: Transform3D) -> void:
	for follow in [false, true]:
		Progress.set_setting(Tabletop.FOLLOW_SETTING, follow)
		for kind in ["jeep", "tank", "asv", "helicopter"]:
			vehicle.kind = kind
			for pitch in [0.0, deg_to_rad(-89.0), deg_to_rad(-91.0)]:
				var aligned := true
				for sample in 12:
					var heading: float = [0.0, PI / 2.0, PI, -PI / 2.0][sample % 4]
					var yaw: float = [0.8, -1.2, PI][sample / 4]
					var current_front := neutral
					current_front.basis = Basis(Vector3.UP, yaw)
					head.set_pose("default", neutral, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
					seat.state = Game.State.DRIVING
					vehicle.health = 100.0
					controls._chase_requested = true
					controls._update_view(0.0)
					seat.state = Game.State.DEAD
					vehicle.health = 0.0
					controls._update_view(0.0)
					var selecting := current_front
					selecting.basis = Basis.from_euler(Vector3(pitch, yaw, 0.0))
					head.set_pose("default", selecting, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
					seat.state = Game.State.POOL
					controls._update_view(0.0)
					vehicle.rotation.y = -heading
					seat.state = Game.State.DRIVING
					vehicle.health = 100.0
					controls._update_view(0.0)
					head.set_pose("default", current_front, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
					controls._update_view(0.0)
					var forward := (game.basis * MapWorld.to_3d(sin(heading), cos(heading))).normalized()
					var facing := (controls._origin.basis * -current_front.basis.z).normalized()
					aligned = aligned and controls._chasing and facing.dot(forward) > 0.999
				_check(aligned, "%s respawn chase recenters to current front after selection pitch %s, follow %s" % [kind, pitch, follow])
	seat.state = Game.State.DEAD
	vehicle.health = 0.0
	controls._update_view(0.0)
	head.set_pose("default", neutral, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_NONE)
	controls._camera.transform = Transform3D(Basis(Vector3.UP, 0.8 + PI), neutral.origin)
	seat.state = Game.State.DRIVING
	vehicle.health = 100.0
	controls._update_view(0.0)
	_check(controls._chase_recenter_pending, "chase restoration waits for actual tracking instead of keeping a stale camera heading")
	head.set_pose("default", neutral, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	controls._update_spawn(0.3)
	var forward := (game.basis * -vehicle.basis.z).normalized()
	var view := (controls._origin.basis * -neutral.basis.z).normalized()
	_check(not controls._chase_recenter_pending and view.dot(forward) > 0.999,
		"late tracking recenters chase once on the current front without a physical turn")
	controls._chase_recenter_pending = true
	controls._spawn_wait = 0.0
	seat.state = Game.State.DEAD
	vehicle.health = 0.0
	var table_yaw := controls._yaw
	controls._update_spawn(0.3)
	controls._update_view(0.0)
	_check(not controls._chasing and is_equal_approx(controls._yaw, table_yaw),
		"death during pending recenter preserves table rotation and the normal death transition")
	seat.state = Game.State.DRIVING
	vehicle.health = 100.0
	controls._update_view(0.0)
	head.set_pose("default", neutral, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)


func _test_resolution_selection() -> void:
	var media := OS.get_environment("OPENFIRE_TEST_MEDIA")
	if media == "":
		return
	var saved_override := GamePaths.data_override
	var saved_dev := GamePaths.dev_media
	var saved_forced := OriginalArt.forced
	GamePaths.dev_media = false
	GamePaths.data_override = "user://missing-quest-resolution-test"
	GamePaths.refresh()
	var main: Node = load("res://scripts/main.gd").new()
	var probe := ResolutionProbe.new()
	main.set("_quest_tabletop", probe)
	OriginalArt.forced = OriginalArt.ORIGINAL
	main.call("_relook")
	_check(not probe.original, "missing Original art uses Open Fire graphics")
	GamePaths.data_override = media
	GamePaths.refresh()
	main.call("_relook")
	_check(probe.original, "available Original art can be selected")
	main.call("_use_look")
	_check(probe.original and OriginalArt.in_use(), "starting with Original art applies its graphics")
	OriginalArt.forced = OriginalArt.OPEN_FIRE
	main.call("_use_look")
	_check(not probe.original and not OriginalArt.in_use(), "switching to Open Fire applies its graphics")
	main.get("_ui").free()
	main.free()
	probe.free()
	OriginalArt.forced = saved_forced
	GamePaths.data_override = saved_override
	GamePaths.dev_media = saved_dev
	GamePaths.refresh()


## Whatever the table's turn, the player's side and the vehicle's heading, the left stick drives the way it points.
func _test_driving() -> void:
	var at := Vector3(0.0, 0.74, -0.65)
	for turn: float in [0.0, PI / 2, 2.5]:
		var table := Basis(Vector3.UP, turn).scaled(Vector3.ONE * 0.01)
		for side: float in [0.0, PI / 2, PI]:
			var from := at + Vector3(0.0, 0.0, 0.7).rotated(Vector3.UP, side)
			var head := Transform3D(Basis.IDENTITY, from + Vector3.UP * 0.6).looking_at(at)
			for stick: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				# Vector2.UP is (0, -1), while a thumbstick pushed up reads +1.
				var push := Vector2(stick.x, -stick.y)
				var wanted := Vector3(stick.x, 0.0, stick.y).rotated(Vector3.UP, side)
				var heading := 1.0
				var throttle := 0.0
				for i in 120:
					var input: Dictionary = Tabletop.drive_toward(push, head, at, table, heading, "tank", throttle < 0.0)
					heading += float(input["steer"]) * 0.05
					throttle = input["throttle"]
				# A stick behind the nose backs that way.
				var facing := (table * MapWorld.to_3d(sin(heading), cos(heading))).normalized() * signf(throttle)
				_check(facing.dot(wanted) > 0.99 and absf(throttle) > 0.95,
					"stick %s drives that way (table %.1f, side %.1f)" % [push, turn, side])
	var behind: Dictionary = Tabletop.drive_toward(Vector2(0, -1), Transform3D(Basis.IDENTITY, at + Vector3(0, 0.6, 0.7)), at, Basis.IDENTITY, 0.0, "tank")
	_check(behind["throttle"] == -1.0 and behind["steer"] == 0.0, "the stick opposite the nose backs up")
	var table_head := Transform3D(Basis.IDENTITY, at + Vector3(0, 0.6, 0.7))
	var aside := Vector2(sin(deg_to_rad(45.0)), -cos(deg_to_rad(45.0)))  # 135° off the nose
	var turning: Dictionary = Tabletop.drive_toward(aside, table_head, at, Basis.IDENTITY, 0.0, "tank")
	var backing: Dictionary = Tabletop.drive_toward(aside, table_head, at, Basis.IDENTITY, 0.0, "tank", true)
	_check(turning["throttle"] >= 0.0 and backing["throttle"] < 0.0, "135 degrees turns, unless already backing")
	_check(Tabletop.drive_toward(Vector2(0, -1), table_head, at, Basis.IDENTITY, 0.0, "helicopter")["throttle"] >= 0.0, "the helicopter turns round instead")
	_check(Tabletop.drive_toward(Vector2.ZERO, Transform3D.IDENTITY, at, Basis.IDENTITY, 0.0, "jeep")["throttle"] == 0.0, "a centred stick stops")


func _test_tracked_spawn_path() -> void:
	var previous_interface := XRServer.primary_interface
	var tracking_interface := UnknownTrackingInterface.new()
	XRServer.add_interface(tracking_interface)
	XRServer.primary_interface = tracking_interface
	var controls := Tabletop.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(controls)
	var origin := XROrigin3D.new()
	controls.add_child(origin)
	controls._origin = origin
	var camera := XRCamera3D.new()
	origin.add_child(camera)
	camera.current = false
	controls._camera = camera
	var tracker := XRPositionalTracker.new()
	tracker.type = XRServer.TRACKER_CAMERA
	tracker.name = "head"
	XRServer.add_tracker(tracker)
	var head := Transform3D(Basis(Vector3.UP, 1.1), Vector3(2, 1.6, -3))
	tracker.set_pose("default", head, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	controls._update_spawn(1.0)
	_check(controls._needs_spawn, "startup menus cannot consume the round's tracked spawn")
	var game := Game.new()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(game)
	game.quest_controls = controls
	controls.place_game(game)
	var arena := RfmMap.blank()
	arena.tiles.fill(1)
	arena.tiles[90 * MapWorld.COLS + 100] = 57
	arena.tiles[110 * MapWorld.COLS + 120] = 77
	_check(game.start({"id": "random:15", "rfm": arena}, Game.Mode.SOLO), "actual Game.start accepts a sparse, mostly unrevealed map")
	_check(controls._map_half == Vector3(256, 0, 256) and controls._map_center == Vector3.ZERO,
		"actual game framing uses the complete 512-unit RFM, not island or reveal-circle bounds")
	var playable := AABB(Vector3(game.terrain.sea_area.position.x, 0, game.terrain.sea_area.position.y),
		Vector3(game.terrain.sea_area.size.x, 0, game.terrain.sea_area.size.y))
	_check(controls._playable_center == playable.get_center() and controls._playable_center.length() > 100.0,
		"off-centre playable islands have their own pivot, separate from the full grid and sea origin")
	tracker.set_pose("default", head, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_NONE)
	controls._update_spawn(0.3)
	_check(controls._needs_spawn and not game.visible, "missing head tracking cannot place or briefly show a map at the stale origin")
	tracker.set_pose("default", head, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	camera.transform = Transform3D.IDENTITY
	controls._update_spawn(0.3)
	_check(not controls._needs_spawn and game.visible, "valid head tracking places the round despite unknown interface-wide tracking status")
	var centre := game.transform * controls._playable_center
	_check(((centre - head.origin) * Vector3(1, 0, 1)).normalized().is_equal_approx(-head.basis.z),
		"actual head tracker places the off-centre playable area ahead even before the camera node updates")
	_check(not (game.transform * controls._map_center).is_equal_approx(centre),
		"placing the playable area does not mistake the grid origin for its centre")
	controls._panel = controls._make_panel(root)
	origin.add_child(controls._panel)
	controls.position_panel(controls._tracked_head())
	_check(controls._dock_edge == Vector3(0, 0, -256), "the dock picks the far full-map edge after tracked spawning")
	var dock := controls._dock_edge
	head.origin += Vector3(3, 0, 1)
	head.basis = Basis(Vector3.UP, -1.3)
	tracker.set_pose("default", head, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	controls.position_panel(controls._tracked_head())
	_check(controls._dock_edge == dock, "walking and turning cannot reselect the full-map dock")
	controls.place_game(game)
	controls.frame_map(AABB(Vector3(-256, 0, -256), Vector3(512, 0, 512)), playable)
	camera.transform = Transform3D.IDENTITY
	controls._update_spawn(0.3)
	centre = game.transform * controls._playable_center
	_check(((centre - head.origin) * Vector3(1, 0, 1)).normalized().is_equal_approx(-head.basis.z),
		"each round uses the player's new tracked position and heading, not startup placement")
	controls._zoom = Tabletop.MAX_ZOOM
	controls._request_spawn()
	controls._update_spawn(0.3)
	var ahead := true
	for x: float in [playable.position.x, playable.end.x]:
		for z: float in [playable.position.z, playable.end.z]:
			var corner := game.transform * Vector3(x, 0, z)
			ahead = ahead and (corner - head.origin).dot(-head.basis.z) > 0.2
	_check(ahead, "the entire enlarged playable area spawns ahead, independently of the full grid pivot")
	XRServer.remove_tracker(tracker)
	game.free()
	controls._update_view(1.0 / 60.0)
	_check(controls._local_vehicle() == null, "returning to menus safely handles the freed match")
	controls.free()
	XRServer.primary_interface = previous_interface
	XRServer.remove_interface(tracking_interface)


## Exercise the bound XR input through the real controllers, seat dispatch and tank tick, not just the heading maths.
func _test_controller_path() -> void:
	var controls := PointerProbe.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(controls)
	controls.set_process(false)
	var placed := Node3D.new()
	controls.add_child(placed)
	controls.place_game(placed)
	var camera := XRCamera3D.new()
	controls.add_child(camera)
	controls._camera = camera
	var trackers: Array[XRControllerTracker] = []
	for hand: String in ["left_hand", "right_hand"]:
		var tracker := XRControllerTracker.new()
		tracker.type = XRServer.TRACKER_CONTROLLER
		tracker.name = hand
		tracker.set_pose("aim", Transform3D.IDENTITY, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		XRServer.add_tracker(tracker)
		trackers.append(tracker)
		var controller := XRController3D.new()
		controller.tracker = hand
		controller.pose = "aim"
		controls.add_child(controller)
		if hand == "left_hand":
			controls.left_controller = controller
		else:
			controls.right_controller = controller
	await process_frame
	await _test_handed_pointer(controls, trackers)
	var dispatcher := Game.new()
	dispatcher.quest_controls = controls
	var arena := RfmMap.blank()
	var world := MapWorld.new()
	world.load_rfm(arena)
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle-stats.json"))["vehicles"]
	var tank := Vehicle.new()
	placed.add_child(tank)
	tank.setup("tank", 0, world, stats["tank"], Vector2.ZERO)
	var seat := Game.Seat.new()
	seat.vehicle = tank
	var saved_hand := controls.left_hand_mode()
	controls.set_left_hand_mode(false)
	trackers[0].set_input("drive", Vector2(0.7, 0.6))
	trackers[0].set_input("secondary", 1.0)
	trackers[1].set_input("aim", Vector2(0.8, 0.0))
	trackers[1].set_input("primary", 0.0)
	var original_input := controls.read_vehicle_input(tank)
	controls.set_left_hand_mode(true)
	_check(controls.read_vehicle_input(tank) == original_input and original_input["secondary"]
		and not original_input["primary"] and original_input["turret"] > 0.0,
		"switching pointing hands does not change driving, aiming, or weapon inputs")
	controls.set_left_hand_mode(saved_hand)
	for turn: float in [0.0, PI / 2]:
		placed.rotation.y = turn
		for side: Vector3 in [Vector3.BACK, Vector3.RIGHT]:
			tank.x = 0.0
			tank.z = 0.0
			tank.heading = PI
			tank.drive_speed = 0.0
			camera.transform = Transform3D(Basis.IDENTITY, side * 2.0 + Vector3.UP).looking_at(Vector3.ZERO)
			trackers[0].set_input("drive", Vector2(0, 1))
			trackers[0].set_input("secondary", 0.0)
			trackers[0].set_input("tertiary", false)
			trackers[1].set_input("aim", Vector2.ZERO)
			trackers[1].set_input("primary", 0.0)
			await process_frame
			_check(controls.left_controller.get_vector2("drive") == Vector2(0, 1), "bound XR drive input reaches left controller")
			for i in 240:
				tank.tick(1.0 / 60.0, dispatcher._seat_input(seat))
			var travelled := placed.basis * MapWorld.to_3d(tank.x, tank.z)
			var world_travelled := placed.basis.inverse() * travelled
			_check(world_travelled.length() > 5.0 and travelled.normalized().dot(-side) > 0.9,
				"controller -> seat -> tank moves away from viewer, table %.1f, side %s, travelled %s" % [turn, side, travelled])
	trackers[0].set_input("drive", Vector2.ZERO)
	await process_frame
	var stopped := dispatcher._seat_input(seat)
	_check(stopped["throttle"] == 0.0 and stopped["steer"] == 0.0, "releasing controller stick releases driving input")
	dispatcher.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(dispatcher)
	var origin := XROrigin3D.new()
	controls.add_child(origin)
	camera.reparent(origin, false)
	controls._origin = origin
	controls.place_game(dispatcher)
	tank.reparent(dispatcher, false)
	dispatcher.seats = [seat]
	seat.state = Game.State.DRIVING
	var head_tracker := XRPositionalTracker.new()
	head_tracker.type = XRServer.TRACKER_CAMERA
	head_tracker.name = "head"
	XRServer.add_tracker(head_tracker)
	var head_pose := Transform3D(Basis(Vector3.UP, 1.2), Vector3(2, 1.6, -3))
	head_tracker.set_pose("default", head_pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	camera.current = false
	var tracked_head := camera.transform
	controls.toggle_view()
	controls._update_view(1.0 / 60.0)
	_check(controls._chasing and controls._chase_requested, "mode switch activates chase for the local driving vehicle")
	_check(camera.transform.is_equal_approx(tracked_head), "chase moves the XR origin without changing tracked head pose")
	var forward := (dispatcher.basis * MapWorld.to_3d(sin(tank.heading), cos(tank.heading))).normalized()
	var eye := origin.transform * camera.position
	var car := dispatcher.transform * tank.position
	_check((eye - car).dot(forward) < -2.0 and eye.y > car.y, "third-person eye follows behind and above vehicle")
	var view := origin.transform * controls._tracked_head()
	_check((-view.basis.z * Vector3(1, 0, 1)).normalized().dot(forward) > 0.999,
		"seated chase faces the vehicle despite the player's nonzero tracked head yaw")
	var before_lean := origin.transform
	head_pose.origin += Vector3.RIGHT * 0.2
	head_tracker.set_pose("default", head_pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	controls._update_view(1.0 / 60.0)
	_check(origin.transform.is_equal_approx(before_lean), "chase does not cancel the user's independent tracked head lean")
	head_pose.basis = Basis(Vector3.UP, 1.6)
	head_tracker.set_pose("default", head_pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	controls._update_view(1.0 / 60.0)
	view = origin.transform * controls._tracked_head()
	_check(origin.basis.is_equal_approx(before_lean.basis) and is_equal_approx((-view.basis.z).angle_to(forward), 0.4),
		"actual tracked head rotation remains independent after seated chase alignment")
	var map_before_recenter := dispatcher.transform
	head_pose = Transform3D(Basis(Vector3.UP, -0.8), Vector3(-4, 1.5, 2))
	head_tracker.set_pose("default", head_pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	controls._request_spawn()
	controls._update_spawn(0.3)
	view = origin.transform * controls._tracked_head()
	_check((-view.basis.z * Vector3(1, 0, 1)).normalized().dot(forward) > 0.999
		and dispatcher.transform.is_equal_approx(map_before_recenter),
		"headset recenter puts the vehicle ahead without moving the simulated battlefield")
	tank.x = 0.0
	tank.z = 0.0
	tank.heading = 0.0
	tank.drive_speed = 0.0
	trackers[0].set_input("drive", Vector2(0.5, 0.8))
	var turns: Array[float] = [0.0, 0.0]
	var continuous := true
	for tick in 360:
		var input := dispatcher._seat_input(seat)
		continuous = continuous and input["steer"] > 0.4 and input["throttle"] > 0.7
		var previous := tank.heading
		tank.tick(1.0 / 60.0, input)
		turns[0 if tick < 180 else 1] += angle_difference(previous, tank.heading)
		controls._update_view(1.0 / 60.0)
	_check(continuous and turns[0] > 0.6 and turns[1] > 0.6,
		"held chase right input continuously turns the actual tank through both halves of a six-second drive")
	tank.x = 0.0
	tank.z = 0.0
	tank.heading = 0.0
	tank.drive_speed = 0.0
	trackers[0].set_input("drive", Vector2(0, -1))
	for tick in 120:
		tank.tick(1.0 / 60.0, dispatcher._seat_input(seat))
	_check(tank.z < -1.0 and tank.drive_speed < 0.0 and is_zero_approx(tank.heading),
		"chase down input reverses the actual tank without turning it around")
	trackers[0].set_input("drive", Vector2.ZERO)
	_check(dispatcher._seat_input(seat)["steer"] == 0.0 and dispatcher._seat_input(seat)["throttle"] == 0.0,
		"centering the chase stick releases steering and throttle")
	var asv := Vehicle.new()
	dispatcher.add_child(asv)
	asv.setup("asv", 0, world, stats["asv"], Vector2.ZERO)
	dispatcher.projectiles.world = world
	dispatcher.add_child(dispatcher.projectiles)
	asv.fired.connect(dispatcher.projectiles.spawn)
	seat.vehicle = asv
	for hand in 2:
		trackers[hand].set_input("tertiary", true)
		var before := dispatcher.projectiles.mine_list().size()
		asv.tick(1.0 / 60.0, dispatcher._seat_input(seat))
		_check(dispatcher.projectiles.mine_list().size() == before + 1,
			"Touch %s through the XR tracker and seat lays an ASV mine on land" % ("Y" if hand == 0 else "B"))
		trackers[hand].set_input("tertiary", false)
		asv.tick(Vehicle.MINE_COOLDOWN + 0.1, dispatcher._seat_input(seat))
	seat.vehicle = tank
	asv.free()
	var heli := Vehicle.new()
	dispatcher.add_child(heli)
	heli.setup("helicopter", 0, world, stats["helicopter"], Vector2.ZERO)
	heli.altitude = Vehicle.HELI_CRUISE_ALTITUDE
	var fired: Array[String] = []
	heli.fired.connect(func(spec: Dictionary) -> void: fired.append(spec["weapon"]))
	seat.vehicle = heli
	for hand in 2:
		trackers[hand].set_input("tertiary", true)
		heli.tick(1.0 / 60.0, dispatcher._seat_input(seat))
		_check(heli.heli_missiles, "Touch %s switches an airborne helicopter to missiles" % ("Y" if hand == 0 else "B"))
		trackers[hand].set_input("tertiary", false)
		trackers[1].set_input("primary", 1.0)
		heli._cooldown = 0.0
		heli.tick(1.0 / 60.0, dispatcher._seat_input(seat))
		_check(not fired.is_empty() and fired.back() == "heliMissile", "right trigger fires the selected helicopter missile")
		trackers[1].set_input("primary", 0.0)
		heli.tick(1.0 / 60.0, dispatcher._seat_input(seat))
		trackers[hand].set_input("tertiary", true)
		heli.tick(1.0 / 60.0, dispatcher._seat_input(seat))
		_check(not heli.heli_missiles, "Touch %s switches the helicopter back to shells" % ("Y" if hand == 0 else "B"))
		trackers[hand].set_input("tertiary", false)
		trackers[0].set_input("secondary", 1.0)
		heli._cooldown = 0.0
		heli.tick(1.0 / 60.0, dispatcher._seat_input(seat))
		_check(not fired.is_empty() and fired.back() == "heliShellAA", "left trigger fires the selected helicopter shell")
		trackers[0].set_input("secondary", 0.0)
		heli.tick(1.0 / 60.0, dispatcher._seat_input(seat))
	seat.vehicle = tank
	heli.free()
	controls._panel = controls._make_panel(root)
	origin.add_child(controls._panel)
	seat.state = Game.State.POOL
	controls._update_view(1.0 / 60.0)
	_check(not controls._chasing and origin.transform == Transform3D.IDENTITY, "vehicle selection returns to tabletop view")
	_check(controls._chase_requested, "vehicle selection preserves selected chase mode")
	_check(not controls._needs_spawn and dispatcher.visible and controls._panel.visible and controls._panel_placed,
		"chase-to-selection immediately shows the refreshed table and selector without gripping or resizing")
	_check(((dispatcher.transform * controls._follow_at - head_pose.origin) * Vector3(1, 0, 1)).normalized().is_equal_approx(-head_pose.basis.z),
		"returning from recentered chase puts the focused vehicle ahead of the seated player")
	await _test_follow_and_wrist(controls, dispatcher, tank, seat, world, stats, trackers[0], trackers[1])
	var configured := {"opened": false}
	dispatcher.configure_requested.connect(func() -> void: configured["opened"] = true)
	var receiver := PauseInput.new()
	receiver.game = dispatcher
	receiver.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(receiver)
	controls._window = root
	controls._laser = controls._make_laser()
	controls.add_child(controls._laser)
	for tracker in trackers:
		tracker.set_input("table_grip", 0.0)
		tracker.set_input("back", false)
		tracker.set_input("tertiary", false)
		trackers[0].set_input("pause", false)
	controls._chase_requested = false
	seat.state = Game.State.DRIVING
	trackers[1].set_input("back", true)
	controls._process(0.0)
	await process_frame
	_check(dispatcher.pause_menu() == null, "Touch A does not open pause while driving")
	trackers[1].set_input("back", false)
	controls._process(0.0)
	trackers[0].set_input("pause", true)
	controls._process(0.0)
	await process_frame
	_check(dispatcher.pause_menu() == null, "left stick click does not open pause while driving")
	trackers[0].set_input("pause", false)
	controls._process(0.0)
	trackers[0].set_input("back", true)
	controls._process(0.0)
	_check(not controls._chasing and controls._sprite_facing_active(),
		"tabletop mode enables local headset-facing sprites")
	await process_frame
	_check(dispatcher.pause_menu() != null and paused, "Touch X opens the pause menu from a match")
	trackers[0].set_input("back", false)
	controls._process(0.0)
	trackers[1].set_input("back", true)
	controls._process(0.0)
	_check(bool(controls._button_states["back"]), "Touch A still acts as Back while a menu is open")
	trackers[1].set_input("back", false)
	controls._process(0.0)
	if dispatcher.pause_menu():
		_check(dispatcher.pause_menu().can_configure, "match pause enables CONFIGURE settings")
		dispatcher.pause_menu().plates[1].pressed.emit()
		_check(configured["opened"], "controller-navigable CONFIGURE requests the match settings")
		dispatcher.pause_menu().resumed.emit()
	trackers[1].set_input("back", false)
	controls._process(0.0)
	await process_frame
	receiver.free()
	for node: Node in [dispatcher.terrain, dispatcher.fx, dispatcher.projectiles, dispatcher.turrets,
			dispatcher.troops, dispatcher.hazards, dispatcher.audio, dispatcher._ui, dispatcher.track_marks]:
		node.free()
	dispatcher.free()
	for tracker in trackers:
		XRServer.remove_tracker(tracker)
	XRServer.remove_tracker(head_tracker)
	controls.free()


func _test_handed_pointer(controls: PointerProbe, trackers: Array[XRControllerTracker]) -> void:
	var previous := controls.left_hand_mode()
	controls.set_left_hand_mode(false)
	_check(not controls.left_hand_mode() and controls._pointing_controller() == controls.right_controller,
		"default mode points with the right controller")
	var saved_game := controls._game
	controls._game = null
	controls._window = root
	controls._panel = controls._make_panel(root)
	controls.add_child(controls._panel)
	controls._panel.transform = Transform3D.IDENTITY
	controls._panel_placed = true
	controls._laser = controls._make_laser()
	controls.add_child(controls._laser)
	trackers[0].set_pose("aim", Transform3D(Basis.IDENTITY, Vector3(-0.2, 0, 1)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	trackers[1].set_pose("aim", Transform3D(Basis.IDENTITY, Vector3(0.2, 0, 1)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await process_frame
	controls._point(0.0)
	_check(controls._pointed.x > root.get_visible_rect().size.x * 0.5, "default pointer uses the right tracked pose")
	trackers[1].set_input("primary", 1.0)
	controls._process(0.0)
	_check(controls._clicking and not bool(controls._button_states.get("primary", false)), "right pointing click consumes right trigger")
	trackers[0].set_input("secondary", 1.0)
	controls.set_left_hand_mode(true)
	var fresh := Tabletop.new()
	_check(fresh.left_hand_mode(), "left-hand mode is persisted for new tabletop instances")
	fresh.free()
	_check(not controls._clicking and not controls._laser.visible and controls.clicks.back() == Vector2i(MOUSE_BUTTON_LEFT, 0),
		"switching hands releases an active click and hides the old laser")
	controls._process(0.0)
	_check(not controls._clicking and controls._pointed.x < root.get_visible_rect().size.x * 0.5
		and not bool(controls._button_states.get("secondary", false)),
		"left pose takes over without a spurious held-trigger click or secondary menu action")
	trackers[0].set_input("secondary", 0.0)
	trackers[1].set_input("primary", 0.0)
	controls._process(0.0)
	trackers[0].set_input("secondary", 1.0)
	controls._process(0.0)
	_check(controls._clicking and not bool(controls._button_states.get("secondary", false)),
		"left trigger clicks without also sending the secondary joy button")
	trackers[1].set_input("aim", Vector2(0, 1))
	controls._scroll_wait = 0.0
	controls._process(0.0)
	_check(controls.clicks.has(Vector2i(MOUSE_BUTTON_WHEEL_UP, 1)), "right stick still scrolls in left-hand mode")
	trackers[1].set_pose("aim", Transform3D(Basis.IDENTITY, Vector3(2, 0, 1)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await process_frame
	_check(controls._pointing_controller() == controls.left_controller and controls._point(1.0),
		"an off-panel right controller does not steal the left pointer")
	controls.set_left_hand_mode(false)
	_check(not controls._clicking, "switching back releases a left-hand click")
	controls.set_left_hand_mode(previous)
	trackers[0].set_input("secondary", 0.0)
	trackers[1].set_input("primary", 0.0)
	trackers[1].set_input("aim", Vector2.ZERO)
	for tracker in trackers:
		tracker.set_pose("aim", Transform3D.IDENTITY, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	controls._panel.free()
	controls._panel = null
	controls._laser.free()
	controls._laser = null
	controls._game = saved_game
	await process_frame


func _test_follow_and_wrist(controls: Tabletop, dispatcher: Game, tank: Vehicle, seat: Game.Seat, world: MapWorld, stats: Dictionary, left: XRPositionalTracker, right: XRPositionalTracker) -> void:
	var previous: Variant = Progress.setting(Tabletop.FOLLOW_SETTING, false)
	var previous_hand := controls.left_hand_mode()
	controls.set_left_hand_mode(false)
	controls._chase_requested = false
	controls._window = root
	seat.state = Game.State.DRIVING
	seat.vehicle = tank
	controls._update_view(0.0)
	controls._apply()
	var table := controls._table_position
	var scale_before := dispatcher.basis
	tank.x = controls._playable_center.x + 40.0
	tank.z = controls._playable_center.z - 30.0
	var at := MapWorld.to_3d(tank.x, tank.z)
	var docked := controls._panel.transform
	Progress.set_setting(Tabletop.FOLLOW_SETTING, true)
	for i in 120:
		controls._update_follow(1.0 / 60.0)
	_check((dispatcher.transform * at).is_equal_approx(table), "keep centered slides the vehicle to the table's middle")
	_check(dispatcher.basis.is_equal_approx(scale_before), "keep centered never turns or resizes the map")
	_check(controls._panel.transform.is_equal_approx(docked), "the docked screen stays put while the map slides")
	controls._chasing = true
	var chase_follow := controls._follow_at
	var chase_map := dispatcher.transform
	tank.x += 20.0
	controls._update_follow(1.0 / 120.0)
	_check(controls._follow_at == chase_follow and dispatcher.transform == chase_map,
		"tabletop follow never changes the map during chase view")
	controls._chasing = false
	var old_pad := seat.pad
	var had_pad := seat.has_pad
	seat.has_pad = true
	seat.pad = Vector2(-20, 60)
	seat.state = Game.State.DEAD
	var death_focus := controls._follow_at
	var spawn_focus := MapWorld.to_3d(seat.pad.x, seat.pad.y)
	controls._update_follow(1.0 / 120.0)
	_check(not controls._follow_at.is_equal_approx(spawn_focus)
		and controls._follow_at.distance_to(spawn_focus) < death_focus.distance_to(spawn_focus),
		"death begins a smooth pan toward the local spawn instead of jumping")
	seat.state = Game.State.POOL
	var pan_frames := ceili(controls._follow_at.distance_to(spawn_focus) * controls.table_scale()
		/ Tabletop.SPAWN_PAN_SPEED * 120.0) + 2
	for frame in pan_frames:
		controls._update_follow(1.0 / 120.0)
	_check((dispatcher.transform * MapWorld.to_3d(seat.pad.x, seat.pad.y)).is_equal_approx(table),
		"the map stays centered on spawn while choosing another vehicle")
	seat.state = Game.State.DRIVING
	controls._update_follow(1.0 / 120.0)
	_check((dispatcher.transform * MapWorld.to_3d(tank.x, tank.z)).is_equal_approx(table),
		"the new vehicle is immediately centered at render-frame rate")
	seat.pad = old_pad
	seat.has_pad = had_pad
	Progress.set_setting(Tabletop.FOLLOW_SETTING, false)
	for i in 120:
		controls._update_follow(1.0 / 60.0)
	_check((dispatcher.transform * controls._playable_center).is_equal_approx(table), "turning it off puts the map back")
	var zoom := controls._zoom
	controls._zoom = Tabletop.MAX_ZOOM
	controls._apply()
	_check(controls._panel.basis.x.length() < dispatcher.basis.x.length() * (controls._map_half.x * 2.0 / Tabletop.PANEL_WIDTH),
		"zooming far in leaves the screen within reach")
	controls._zoom = zoom
	controls._apply()
	var view := PlayerView.new()
	dispatcher._ui.add_child(view)
	view.setup(0, 0, world, stats, "test", {}, true, true)
	seat.view = view
	controls._wrist = controls._make_panel(root)
	controls.add_child(controls._wrist)
	var head := controls._tracked_head()
	controls._update_wrist(head)
	_check(not controls._wrist.visible, "no wrist dashboard on the tabletop")
	controls._chasing = true
	left.set_pose("aim", Transform3D(Basis.IDENTITY, Vector3(-0.2, 1.1, -0.3)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await process_frame
	await process_frame
	controls._update_wrist(head)
	var material := (controls._wrist.mesh as QuadMesh).material as StandardMaterial3D
	_check(controls._wrist.visible and material.uv1_scale.y < 0.5 and (controls._wrist.mesh as QuadMesh).size.x <= 0.25,
		"the chase view wears the dashboard on the left wrist")
	_check(controls._wrist.position.is_equal_approx(controls.left_controller.transform * Vector3(0.0, 0.06, 0.1)),
		"default dashboard follows the left tracked pose")
	right.set_pose("aim", Transform3D(Basis.IDENTITY, Vector3(0.4, 1.0, -0.5)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await process_frame
	controls.set_left_hand_mode(true)
	controls._update_wrist(head)
	_check(controls._wrist.visible and controls._wrist.position.is_equal_approx(controls.right_controller.transform * Vector3(0.0, 0.06, 0.1)),
		"switching during chase moves the dashboard to the right wrist")
	right.invalidate_pose("aim")
	await process_frame
	controls._update_wrist(head)
	_check(not controls._wrist.visible, "dashboard hides when the selected wrist loses tracking")
	right.set_pose("aim", Transform3D(Basis.IDENTITY, Vector3(0.4, 1.0, -0.5)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await process_frame
	controls._update_wrist(head)
	_check(controls._wrist.visible, "dashboard reattaches when right wrist tracking returns")
	controls._chasing = false
	controls._update_wrist(head)
	_check(not controls._wrist.visible, "dashboard hides when returning to tabletop")
	controls._chasing = true
	controls._update_wrist(head)
	_check(controls._wrist.visible and controls._wrist_controller() == controls.right_controller,
		"dashboard reattaches to the selected wrist after returning to chase")
	controls._chasing = false
	controls.set_left_hand_mode(previous_hand)
	controls._wrist.free()
	controls._wrist = null
	seat.view = null
	view.free()
	Progress.set_setting(Tabletop.FOLLOW_SETTING, previous)


func _test_original_shadow_path() -> void:
	var media := OS.get_environment("OPENFIRE_TEST_MEDIA")
	if media == "":
		return
	GamePaths.data_override = media
	_check(OriginalArt.use(true), "supplied PC art loads for real helicopter shadow regression")
	var space := Node3D.new()
	root.add_child(space)
	space.transform = Transform3D(Basis(Vector3.UP, 0.8).scaled(Vector3.ONE * 0.006), Vector3(1, 0.8, -2))
	var world := MapWorld.new()
	world.load_rfm(RfmMap.blank())
	var heli := Vehicle.new()
	space.add_child(heli)
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle-stats.json"))["vehicles"]
	heli.setup("helicopter", 0, world, stats["helicopter"], Vector2(20, 30))
	heli.altitude = 40.0
	heli.rising = 0.0
	heli._sync_visual()
	var shadow := heli._original._shadow
	var local := space.global_transform.affine_inverse() * shadow.global_transform
	var offset := OriginalArt.shadow_offset("helicopter") * Models.VEHICLE_SCALE
	_check(local.origin.is_equal_approx(Vector3(heli.position.x + offset.x, 0, heli.position.z + offset.z)),
		"airborne helicopter shadow lies on the tabletop ground, not the room floor")
	_check(is_equal_approx(shadow.global_basis.x.length(), 0.006 * Models.VEHICLE_SCALE),
		"real helicopter shadow inherits miniature battlefield scale")
	var before := shadow.global_transform
	var change := Transform3D(Basis(Vector3.UP, 1.1), Vector3(-0.3, 0.2, 0.4))
	space.transform = change * space.transform
	heli._sync_visual()
	_check(shadow.global_transform.is_equal_approx(change * before), "helicopter shadow moves and rotates with the table")
	space.free()
	OriginalArt.use(false)
