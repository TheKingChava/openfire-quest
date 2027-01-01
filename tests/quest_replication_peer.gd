## Run as two OS processes, with -- --role=host|guest --report-dir=<scratch directory> [--net-lag=75,25,2].
## Uses actual Main authentication/start/disconnect and Game input, selection, combat, flags and snapshots.
extends "res://tests/test_base.gd"

const MainScript := preload("res://scripts/main.gd")
var _main: Node
var _controls: QuestTabletop
var _trackers: Array[XRControllerTracker] = []
var _dir := ""
var _role := ""
var _last_phase := ""
var _report_tick := 0
var _reporting := false
var _round := 0
var _branch: Node


func _initialize() -> void:
	verbose = true
	Engine.max_fps = 60
	var args := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		args[pair[0]] = pair[1] if pair.size() > 1 else "true"
	_role = str(args.get("role", ""))
	_dir = str(args.get("report-dir", ""))
	if _dir == "" or _role not in ["host", "guest"]:
		_check(false, "supply host/guest and a scratch report directory")
		_finish()
		return
	GamePaths.data_override = _dir.path_join(_role + "-data")
	GamePaths.dev_media = false
	GamePaths.refresh()
	var original := GamePaths.original_dir()
	OriginalImport._store(original.path_join("maps/1player/level1/rfmap001.rfm"), RfmMap.blank().to_bytes())
	OriginalImport._store(original.path_join(OriginalImport.MANIFEST), JSON.stringify({"format": OriginalImport.PLAYABLE_FORMAT, "maps": 1, "art": false}).to_utf8_buffer())
	OriginalImport._store(original.path_join(".ready"), "ready".to_utf8_buffer())
	OriginalArt.forced = str(args.get("graphics", "openfire"))
	if OriginalArt.forced == "original":
		var scratch := GamePaths.data_override
		GamePaths.data_override = OS.get_environment("OPENFIRE_TEST_MEDIA")
		GamePaths.refresh()
		if not OriginalArt.use(true):
			_check(false, "Original graphics require a private PC import")
			_finish()
			return
		GamePaths.data_override = scratch
		GamePaths.refresh()
	await process_frame
	_branch = Node.new()
	_branch.name = "Peer"
	root.add_child(_branch)
	set_multiplayer(SceneMultiplayer.new(), _branch.get_path())
	_controls = QuestTabletop.new()
	_controls.process_mode = Node.PROCESS_MODE_DISABLED
	_branch.add_child(_controls)
	_controls._table_position = Vector3(2, 0.8, -3) if _role == "host" else Vector3(-1, 1.1, 2)
	_controls._yaw = 0.7 if _role == "host" else -1.2
	_controls._zoom = 0.7 if _role == "host" else 1.4
	var origin := XROrigin3D.new()
	_controls.add_child(origin)
	_controls._origin = origin
	var head := XRCamera3D.new()
	head.position = Vector3(0, 1.7, 2)
	origin.add_child(head)
	_controls._camera = head
	for hand: String in ["left_hand", "right_hand"]:
		var tracker := XRControllerTracker.new()
		tracker.type = XRServer.TRACKER_CONTROLLER
		tracker.name = hand
		tracker.set_pose("aim", Transform3D.IDENTITY, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		XRServer.add_tracker(tracker)
		_trackers.append(tracker)
		tracker.set_input("drive", Vector2.ZERO)
		tracker.set_input("aim", Vector2.ZERO)
		tracker.set_input("primary", 0.0)
		tracker.set_input("secondary", 0.0)
		tracker.set_input("tertiary", false)
		tracker.set_input("view_mode", false)
		var controller := XRController3D.new()
		controller.tracker = hand
		controller.pose = "aim"
		_controls.add_child(controller)
		if hand == "left_hand":
			_controls.left_controller = controller
		else:
			_controls.right_controller = controller
	_main = MainScript.new()
	_main.name = "Main"
	_main._quest_tabletop = _controls
	_branch.add_child(_main)
	_main.multiplayer.peer_connected.connect(func(id: int) -> void: print(_role, " connected peer ", id))
	(_main.multiplayer as SceneMultiplayer).peer_authentication_failed.connect(func(id: int) -> void: print(_role, " authentication failed ", id))
	_main._args["no-radio"] = "true"
	_report("boot")
	_reporting = true
	if _role == "host":
		Progress.set_setting("fog_of_war", true)  # the guest takes the host's setting
		await _host()
	else:
		await _guest()
	_reporting = false
	if _main._game != null:
		_main._back_to_menu("")
	await process_frame
	_main._close_peer()
	var api := _main.multiplayer as SceneMultiplayer
	api.auth_callback = Callable()
	for connection: Dictionary in api.get_signal_connection_list("peer_authenticating"):
		api.peer_authenticating.disconnect(connection["callable"])
	_main.free()
	for tracker in _trackers:
		XRServer.remove_tracker(tracker)
	_controls.free()
	_branch.free()
	_finish()


func _arena() -> Dictionary:
	var map := RfmMap.blank()
	map.multiplayer = true
	map.map_name = "Replication Arena"
	map.set_tile(20, 64, 57)
	map.set_tile(107, 64, 77)
	map.set_tile(24, 40, 180)
	map.set_tile(104, 40, 220)
	return {"id": "random:991726", "name": map.map_name, "playerMode": "2player", "level": 0, "rfm": map, "path": ""}


func _game() -> Game:
	return _main._game as Game


func _write(file: String, data: Dictionary) -> void:
	if not OriginalImport._store(_dir.path_join(file), JSON.stringify(data).to_utf8_buffer()):
		_check(false, "could not write test report " + file)


func _read(file: String) -> Dictionary:
	var path := _dir.path_join(file)
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


func _phase(value: String) -> void:
	_write("phase.json", {"phase": value, "round": _round})
	_take_phase(value)


func _report(status: String = "") -> void:
	var data := {"status": status, "round": _round, "pid": OS.get_process_id(), "phase": _last_phase, "connected": _main.multiplayer.get_peers().size() > 0}
	var game := _game()
	data["game"] = game != null
	data["message"] = _main._status.text if is_instance_valid(_main._status) else ""
	if game != null:
		var seats := []
		for seat: Game.Seat in game.seats:
			var vehicle := seat.vehicle
			seats.append({"state": seat.state, "selected": seat.sel, "deploys": seat.deploys, "lost": seat.lost,
				"kind": vehicle.kind if vehicle else "", "x": vehicle.x if vehicle else 0.0, "z": vehicle.z if vehicle else 0.0,
				"health": vehicle.health if vehicle else 0.0, "ammo": vehicle.ammo if vehicle else 0.0,
				"flag": vehicle.carrying_flag if vehicle else false})
		data["seats"] = seats
		data["flags"] = game.flags.map(func(flag: Dictionary) -> String: return flag["state"])
		data["result"] = game.result
		data["cell"] = game.world.cell_stage(24, 40)
		data["end"] = game.get_children().any(func(node: Node) -> bool: return node is EndScreen)
		data["table_scale"] = game.scale.x
		data["table_x"] = game.position.x
		data["chasing"] = _controls._chasing
		data["view_count"] = game.seats.filter(func(seat: Game.Seat) -> bool: return seat.view != null).size()
		data["full_view"] = game.seats.any(func(seat: Game.Seat) -> bool: return seat.view != null and seat.view.camera.pane == -1)
		var local_index := 0 if _role == "host" else 1
		var local_seat := game.seats[local_index]
		var remote_seat := game.seats[1 - local_index]
		if game._fog:
			data["fog_local_pad"] = game._fog.is_explored(local_seat.pad)
			data["fog_remote_pad"] = game._fog.is_explored(remote_seat.pad)
			if local_seat.vehicle:
				data["fog_local_vehicle"] = game._fog.is_explored(Vector2(local_seat.vehicle.x, local_seat.vehicle.z))
			if remote_seat.vehicle:
				game._fog._cull_geometry()
				var geometry := remote_seat.vehicle.find_children("*", "GeometryInstance3D", true, false)
				data["fog_remote_geometry_hidden"] = not geometry.is_empty() and geometry.all(func(node: Node) -> bool:
					return (node as GeometryInstance3D).layers == 0)
			if local_seat.view:
				data["fog_remote_marker"] = local_seat.view.minimap.markers.any(func(m: Dictionary) -> bool:
					return m.get("team") == remote_seat.team and m.get("type") in ["bunker", "vehicle", "heli"])
	_write(_role + ".json", data)


func _process(_delta: float) -> bool:
	if not _reporting:
		return false
	if _role == "guest":
		var phase := _read("phase.json")
		if not phase.is_empty():
			_round = int(phase.get("round", 0))
			var value := str(phase.get("phase", ""))
			if value != _last_phase:
				_take_phase(value)
	_report_tick += 1
	if _report_tick % 6 == 0:
		_report()
	return false


func _take_phase(value: String) -> void:
	_last_phase = value
	_trackers[0].set_input("drive", Vector2.ZERO)
	_trackers[1].set_input("primary", 0.0)
	var game := _game()
	if game != null:
		if value in [_role + "_chase", _role + "_table"]:
			_trackers[1].set_input("view_mode", true)
			_controls._read_view_toggle()
			_trackers[1].set_input("view_mode", false)
			_controls._read_view_toggle()
			_controls._update_view(1.0 / 60.0)
		elif value.begins_with("select"):
			var kind := 0 if value == "select_jeep" else 2
			if _role == "guest":
				game.rpc_id(1, "net_pool", "pick", kind)
			else:
				game.pool_action(game.seats[0], "pick", kind)
		elif value == "move":
			var vehicle := game.seats[0 if _role == "host" else 1].vehicle
			if vehicle != null:
				var at := game.transform * MapWorld.to_3d(vehicle.x, vehicle.z)
				_controls._camera.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1, 2)).looking_at(at)
				_trackers[0].set_input("drive", Vector2(0, 1))
		elif value == "combat" and _role == "host":
			_trackers[1].set_input("primary", 1.0)
	if _role == "guest" and value == "disconnect":
		_main._back_to_menu("Replication test disconnect")
		_report("left")


func _wait(done: Callable, ticks: int = 900) -> bool:
	for tick in ticks:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _delay(ticks: int) -> void:
	for tick in ticks:
		await physics_frame


func _driving(kind: String) -> bool:
	var game := _game()
	return game != null and game.seats.all(func(seat: Game.Seat) -> bool:
		return seat.state == Game.State.DRIVING and seat.vehicle != null and seat.vehicle.kind == kind and seat.vehicle.rising <= 0.0 and seat.vehicle.leaving <= 0)


func _at(vehicle: Vehicle, position: Vector2, heading: float = 0.0) -> void:
	vehicle.x = position.x
	vehicle.z = position.y
	vehicle.heading = heading
	vehicle.turret_yaw = 0.0
	vehicle.drive_speed = 0.0
	vehicle.vel = Vector2.ZERO
	vehicle.horizontal_speed = 0.0
	vehicle.rising = 0.0
	vehicle.leaving = 0
	vehicle._sync_visual()


func _host() -> void:
	_main._host(_arena())
	_phase("connect")
	if not await _wait(func() -> bool: return _game() != null and _game().net_ready):
		_check(false, "separate Quest-compatible Main processes start")
		_phase("done")
		return
	_check(true, "separate Quest-compatible Main processes authenticate and exchange a generated map")
	_check(_game()._fog != null and _game()._fog.private_online, "host has private multiplayer exploration")
	_check(_game()._fog.is_explored(_game().seats[0].pad) and not _game()._fog.is_explored(_game().seats[1].pad),
		"host starts with only its own pad revealed")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.get("fog_local_pad", false) and not report.get("fog_remote_pad", true), 180),
		"guest independently starts with only its own pad revealed")
	_quiet()
	await _wait(func() -> bool: return _game().seats.all(func(seat: Game.Seat) -> bool: return seat.pool_light >= MotorPool.LIT))
	_phase("select_tank")
	if not await _wait(func() -> bool: return _driving("tank")):
		_check(false, "both normal pool picks deploy tanks")
		_phase("done")
		return
	_check(_game().seats[0].sel == 2 and _game().seats[1].sel == 2, "host pick and guest reliable net_pool select and launch tanks")
	_game()._update_views()
	_game()._fog._cull_geometry()
	_check(not _game()._fog.is_explored(Vector2(_game().seats[1].vehicle.x, _game().seats[1].vehicle.z)),
		"the remote tank does not reveal the host's map")
	var enemy_geometry := _game().seats[1].vehicle.find_children("*", "GeometryInstance3D", true, false)
	_check(not enemy_geometry.is_empty() and enemy_geometry.all(func(node: Node) -> bool:
		return (node as GeometryInstance3D).layers == 0), "the host cannot see the unexplored opponent vehicle")
	_check(await _wait(func() -> bool: return _read("guest.json").get("fog_remote_geometry_hidden", false), 180),
		"the guest cannot see the unexplored opponent vehicle")
	_check(not _game().seats[0].view.minimap.markers.any(func(m: Dictionary) -> bool:
		return m.get("team") == 1 and m.get("type") in ["bunker", "vehicle", "heli"]),
		"the host's minimap omits unexplored opponent markers")
	_check(await _wait(func() -> bool: return not _read("guest.json").get("fog_remote_marker", true), 180),
		"the guest's minimap omits unexplored opponent markers")
	var local_views := _game().seats.filter(func(seat: Game.Seat) -> bool: return seat.view != null)
	_check(local_views.size() == 1 and local_views[0].view.camera.pane == -1, "host has one full view, not split screen")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.get("view_count", 0) == 1 and report.get("full_view", false), 180),
		"guest has one full view, not split screen")
	var fog := _game()._fog
	_phase("host_chase")
	_check(_controls._chasing and _game()._fog == fog and fog.is_explored(_game().seats[0].pad),
		"host stick click enters chase without resetting exploration")
	fog._cull_geometry()
	_check(enemy_geometry.all(func(node: Node) -> bool: return (node as GeometryInstance3D).layers == 0),
		"host chase still conceals unexplored opponent geometry")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.get("phase") == "host_chase" and not report.get("chasing", true) and report.get("fog_local_pad", false), 180),
		"host chase does not change the guest's tabletop or exploration")
	_phase("guest_chase")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.get("phase") == "guest_chase" and report.get("chasing", false) and report.get("fog_local_pad", false) \
			and report.get("fog_remote_geometry_hidden", false) and not report.get("fog_remote_marker", true), 180),
		"guest chase retains exploration and conceals the opponent")
	_phase("host_table")
	_check(not _controls._chasing and _game()._fog == fog and fog.is_explored(_game().seats[0].pad),
		"host returns to tabletop with exploration intact")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.get("phase") == "host_table" and report.get("chasing", false), 180),
		"host returning to tabletop leaves the guest in chase")
	_phase("guest_table")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.get("phase") == "guest_table" and not report.get("chasing", true) and report.get("fog_local_pad", false), 180),
		"guest returns independently to tabletop with exploration intact")
	var starts := _game().seats.map(func(seat: Game.Seat) -> Vector2: return Vector2(seat.vehicle.x, seat.vehicle.z))
	_phase("move")
	await _delay(240)
	_phase("stop")
	await _delay(90)
	for index in 2:
		var vehicle := _game().seats[index].vehicle
		_check(Vector2(vehicle.x, vehicle.z).distance_to(starts[index]) > 5.0, "Quest controller moves player %d on the authoritative server" % index)
	_check(_game()._fog.is_explored(Vector2(_game().seats[0].vehicle.x, _game().seats[0].vehicle.z)),
		"host's own moving vehicle reveals its local map")
	_check(await _wait(func() -> bool: return _read("guest.json").get("fog_local_vehicle", false), 180),
		"guest's own moving vehicle reveals its local map")
	_check(await _wait(_converged, 180), "both clients converge in simulation coordinates despite independent rotated/scaled tables")
	var guest_report := _read("guest.json")
	_check(not is_equal_approx(float(guest_report.get("table_scale", 0)), _game().scale.x), "each player retains independent table scale")
	var attacker := _game().seats[0].vehicle
	var target := _game().seats[1].vehicle
	_at(attacker, Vector2(-12, 40), PI / 2)
	_at(target, Vector2(0, 40))
	var health := target.health
	var ammo := attacker.ammo
	_phase("combat")
	_check(await _wait(func() -> bool: return target.health < health, 240), "real primary-fire projectiles damage the opponent on the server")
	_check(attacker.ammo < ammo, "server weapon ammunition is consumed")
	_phase("stop")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.has("seats") and float(report["seats"][1]["health"]) < health, 180), "damage reaches the remote player's vehicle")
	if not target.is_destroyed():
		target.take_damage(9999, true)
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.has("seats") and int(report["seats"][1]["state"]) == Game.State.DEAD and float(report["seats"][1]["health"]) <= 0, 180),
		"death, lost vehicle and zero health replicate")
	_check(await _wait(func() -> bool: return _game().seats[1].state == Game.State.POOL and _game().seats[1].pool_light >= MotorPool.LIT, 900), "death sequence returns the guest to its fully lit motor pool")
	_phase("select_jeep")
	if not await _wait(func() -> bool:
		var seat := _game().seats[1]
		return seat.state == Game.State.DRIVING and seat.vehicle != null and seat.vehicle.kind == "jeep" and seat.vehicle.rising <= 0 and seat.vehicle.leaving <= 0):
		_check(false, "guest selects a jeep after destruction")
		_phase("done")
		return
	var flag: Dictionary = _game().flags[0]
	flag["relocations"] = -1
	var building: Vector2i = flag["building"]
	_game().world.set_stage(building.x, building.y, MapWorld.Stage.DESTROYED)
	_check(await _wait(func() -> bool: return int(_read("guest.json").get("cell", 0)) == MapWorld.Stage.DESTROYED, 180), "building destruction replicates through net_cell")
	var jeep := _game().seats[1].vehicle
	_at(jeep, flag["pos"])
	_check(await _wait(func() -> bool: return flag["state"] == "carried" and jeep.carrying_flag, 120), "guest jeep picks up exposed enemy flag on server")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return report.has("flags") and report["flags"][0] == "carried" and bool(report["seats"][1]["flag"]), 180), "flag carrier and vehicle flag state replicate")
	_at(jeep, _game().seats[1].pad)
	_check(await _wait(func() -> bool: return _game().result == 1, 120), "bringing the enemy flag home wins on the server")
	_check(await _wait(func() -> bool:
		var report := _read("guest.json")
		return int(report.get("result", -1)) == 1 and bool(report.get("end", false)), 180), "remote match result and victory screen agree")
	_phase("disconnect")
	_check(await _wait(func() -> bool: return _game() == null and _main.multiplayer.get_peers().is_empty(), 300), "guest leave cleans up the host's match and connection")
	_round = 1
	_main._host(_arena())
	_phase("rejoin")
	_check(await _wait(func() -> bool: return _game() != null and _game().net_ready, 600), "the same separate processes reconnect through normal Main host/join")
	if _game() != null:
		_quiet()
		_check(_game().result == -1 and _game().seats[1].deploys == 0 and _game().flags[0]["state"] == "hidden", "rejoin starts a fresh match without old result/vehicle/flag state")
		_check(await _wait(func() -> bool:
			var report := _read("guest.json")
			return bool(report.get("game", false)) and int(report.get("round", 0)) == 1 and int(report.get("result", 0)) == -1 \
				and int(report["seats"][1]["deploys"]) == 0 and report["flags"][0] == "hidden", 300), "guest also receives the fresh rejoined match")
	_phase("done")
	_report("complete")


func _converged() -> bool:
	var report := _read("guest.json")
	if not report.has("seats"):
		return false
	for index in 2:
		var at: Dictionary = report["seats"][index]
		var vehicle := _game().seats[index].vehicle
		if Vector2(float(at["x"]), float(at["z"])).distance_to(Vector2(vehicle.x, vehicle.z)) > 2.0:
			return false
	return true


## Presses the fourth swatch on the colour picker when it is up; the host's colour must be greyed out.
func _pick_colour() -> bool:
	if _main._screen == null or _game() != null:
		return false
	var swatches: Array = _main._screen.find_children("*", "Button", true, false).filter(
		func(b: Node) -> bool: return b is Chip and (b as Chip).swatch.a > 0.0)
	if swatches.size() != TeamPalette.PRESETS.size() or (swatches[3] as Button).disabled:
		return false
	_check((swatches[0] as Button).disabled, "the host's colour is greyed out")
	(swatches[3] as Button).pressed.emit()
	return true


func _quiet() -> void:
	_game().turrets._turrets.clear()
	_game().troops.set_physics_process(false)
	_game().hazards.set_physics_process(false)


func _guest() -> void:
	if not await _wait(func() -> bool: return _read("phase.json").get("phase", "") == "connect", 600):
		_check(false, "host process reaches its lobby")
		return
	_main._show_join()
	_main._join("127.0.0.1")
	_check(await _wait(func() -> bool: return _pick_colour() or _game() != null, 600), "guest is asked for a team colour")
	_check(await _wait(func() -> bool: return _game() != null, 600), "guest starts through actual Main authentication and net_begin")
	_check(TeamPalette.chosen() == [0, 3], "the match uses the host's colour and the guest's pick: %s" % str(TeamPalette.chosen()))
	_check(_game().fog_of_war, "the guest plays with the host's fog of war setting")
	var joined_again := false
	for tick in 5400:
		if _last_phase == "rejoin" and not joined_again:
			joined_again = true
			_main._show_join()
			_main._join("127.0.0.1")
		_pick_colour()
		if _last_phase == "done":
			_check(failures.is_empty(), "guest received all replication phases")
			_report("complete")
			return
		await physics_frame
	_check(false, "host replication scenario completed before deadline")
