## Real XR tracker input on a Quest-compatible ENet guest reaches prediction, RPC and the host's actual tank.
extends "res://tests/guest_prediction_test.gd"


func _initialize() -> void:
	await process_frame
	_check(await _join({}, true), "two Quest-compatible peers authenticate and start a match")
	if _host == null:
		_finish()
		return
	_check(_guest.fog_of_war == _host.fog_of_war, "two-player guest uses the host's fog choice")
	var controls := QuestTabletop.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	_sides[1].add_child(controls)
	var head := XRCamera3D.new()
	controls.add_child(head)
	controls._camera = head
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
	_guest.quest_controls = controls
	controls.place_game(_guest)
	_host.turrets._turrets.clear()
	_host.troops.set_physics_process(false)
	_host.hazards.set_physics_process(false)
	_host.deploy(_host.seats[1], "tank")
	var wait := 0
	while wait < 600 and (_guest.seats[1].state != Game.State.DRIVING or _guest.seats[1].vehicle == null or _guest.seats[1].vehicle.rising > 0.0):
		await physics_frame
		wait += 1
	var guest := _guest.seats[1]
	var host := _host.seats[1]
	_check(guest.vehicle != null and guest.state == Game.State.DRIVING, "guest selects and launches a tank over the network")
	if guest.vehicle != null:
		var at := _guest.transform * MapWorld.to_3d(guest.vehicle.x, guest.vehicle.z)
		head.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1, 2)).looking_at(at)
		var begin := Vector2(guest.vehicle.x, guest.vehicle.z)
		trackers[0].set_input("drive", Vector2(0, 1))
		trackers[0].set_input("secondary", 0.0)
		trackers[0].set_input("tertiary", false)
		trackers[1].set_input("aim", Vector2.ZERO)
		trackers[1].set_input("primary", 0.0)
		for tick in 240:
			await physics_frame
		var predicted := Vector2(guest.vehicle.x, guest.vehicle.z)
		var authoritative := Vector2(host.vehicle.x, host.vehicle.z)
		_check(predicted.distance_to(begin) > 5.0 and authoritative.distance_to(begin) > 5.0,
			"bound Quest stick moves the real guest and host tank via existing gameplay networking: %s -> %s / %s" % [begin, predicted, authoritative])
		_check(_guest._input_seq > 0 and host.input_ack > 0, "host acknowledges Quest guest controller frames")
		_check(predicted.distance_to(authoritative) < 5.0, "guest prediction and host remain close")
		trackers[0].set_input("drive", Vector2.ZERO)
		_host.quest_controls = controls
		var local := _host.seats[0]
		local.vehicle = host.vehicle
		_check(_host._seat_input(local)["throttle"] == 0.0, "host local seat uses Quest controls independently")
		_host.quest_controls = null
		_guest._open_pause()
		controls._chase_requested = true
		controls._chasing = true
		_check(not paused and controls._in_menu(), "online pause/settings are controller-accessible without pausing the shared match")
	for tracker in trackers:
		XRServer.remove_tracker(tracker)
	await _leave()
	_finish()
