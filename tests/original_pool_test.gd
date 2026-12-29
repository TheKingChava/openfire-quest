## The motor pool in the Original graphics (`OriginalPool`): the pane it is laid out in is the original's for one player
## and for two, and only grows wider with the window; its dice are the original's. With the original's files, in a
## match: every picture is there and nothing shines through the ground, whatever the window's shape; each vehicle stands
## in its bay, in its team's colours; a launch runs by the same script as in Open Fire's bunker, the vehicle on its
## bay's floor until the lift has it and then on the lift; an empty bay stays dark; and only the bunker of the look in
## use is there, also when that changes in the middle of a launch.
##   Godot --headless --path . --fixed-fps 60 -s tests/original_pool_test.gd
extends "res://tests/test_base.gd"

## From a vehicle's place in the table to the px its wheels end on: it is 3 px in and 16 high.
const TO_FLOOR := 19.0


func _initialize() -> void:
	verbose = false
	await process_frame
	_pane()
	_dice()
	if not OriginalArt.available():
		print("SKIP: the rest needs the original's art (an imported copy or media/art)")
		_finish()
		return
	TileDb.ensure_loaded()
	OriginalArt.forced = OriginalArt.ORIGINAL
	_check(OriginalArt.use(OriginalArt.wanted()), "picked, and in use")
	_pictures()
	_ground()
	await _launches()
	await _switched()
	OriginalArt.forced = ""
	OriginalArt.use(false)
	_finish()


func _pane() -> void:
	_check(OriginalPool.pane_for(Vector2(320, 152), true) == Vector2i(320, 152), "one player: the original's 320×152")
	_check(OriginalPool.pane_for(Vector2(156, 149), false) == Vector2i(156, 149), "two: 156×149 each")
	for view: Vector2 in [Vector2(1280, 576), Vector2(1706, 576), Vector2(1280, 816), Vector2(639, 592), Vector2(400, 700)]:
		for solo: bool in [true, false]:
			var pane := OriginalPool.pane_for(view, solo)
			_check(pane.x % 2 == 0 and pane.x >= 156 and pane.y >= 149, "%s: room for the cut, on whole pixels (%s)" % [view, pane])
			_check(absf(pane.x / float(pane.y) - view.x / view.y) < 0.02, "%s: the view's shape (%s)" % [view, pane])


## The C library's `rand` from the original's seed, worked out apart.
func _dice() -> void:
	var pool := OriginalPool.new()
	pool._seed(OriginalPool.SEED)
	var rolls := []
	for i in 12:
		rolls.append(pool._roll(4))
	_check(rolls == [2, 1, 0, 2, 2, 1, 1, 1, 0, 0, 2, 0], "the original's dice (%s)" % [rolls])
	pool.free()


func _pictures() -> void:
	for want: Array in [[OriginalPool.CUT, 132, 123], [OriginalPool.PLATFORM, 32, 6], [OriginalPool.RAM, 32, 6], [OriginalPool.BAY_SHADE, 32, 27],
			[OriginalPool.LAMPS, 35, 2], [OriginalPool.LAMPS + 2, 35, 2], [OriginalPool.EARTH, 32, 32], [OriginalPool.HATCH, 64, 32]]:
		_check(OriginalArt.picture(want[0]).get_size() == Vector2i(want[1], want[2]), "cel %d is %d×%d" % want)
	_check(OriginalArt.light_picture(OriginalPool.LAMPLIGHT).get_size() == Vector2i(36, 18), "the light is 36×18")
	var before := TeamPalette.chosen()
	for choice in [[0, 1], [1, 0], [2, 3], [4, 5], [6, 7]]:
		TeamPalette.use(choice)
		Models.forget_meshes()
		for team in 2:
			for kind: String in OriginalPool.BAYS:
				var img := OriginalArt.team_picture(OriginalPool.BAYS[kind]["cel"], team)
				_check(img.get_size() == Vector2i(64, 32), "%s: its picture is 64×32" % kind)
				var greens := 0
				for y in 32:
					for x in 64:
						var c := img.get_pixel(x, y)
						greens += int(c.a > 0.0 and c.g > c.r * 1.3 and c.g > c.b * 1.6)
				_check((greens > 20) == (choice[team] == 1), "%s in %s: %d green pixels" % [kind, TeamPalette.preset(team)["name"], greens])
	TeamPalette.use(before)
	Models.forget_meshes()


## The sky, the clouds, the earth and the cut leave no hole, for either player and any window.
func _ground() -> void:
	for slot in 2:
		var pool := OriginalPool.new()
		pool.setup(slot, slot, true)
		for pane: Vector2i in [Vector2i(320, 152), Vector2i(156, 149), Vector2i(452, 152), Vector2i(156, 274)]:
			pool._pane = pane
			var img := pool._build_backdrop()
			var holes := 0
			for y in pane.y:
				for x in pane.x:
					holes += int(img.get_pixel(x, y).a < 1.0)
			_check(img.get_size() == pane and holes == 0, "player %d, %s: %d holes" % [slot + 1, pane, holes])
		pool.free()


func _begin() -> Game:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	return game


func _launches() -> void:
	var game := _begin()
	await process_frame
	for seat in game.seats:
		var pool := seat.view.pool
		pool.set_process(false)
		var raised := []
		pool.launched.connect(func(kind: String) -> void: raised.append(kind))
		_one_bunker(pool, true, "a new match")
		var cut := pool._original
		_check(cut._pane == OriginalPool.pane_for(cut.size, false) and cut._viewport.size.y % (2 * cut._pane.y) == 0 and cut._backdrop.get_size() == Vector2(cut._pane),
			"player %d: laid out for its half (%s, drawn at %s)" % [seat.slot + 1, cut._pane, cut._viewport.size])
		for kind: String in MotorPool.KINDS:
			var at: Vector2 = OriginalPool.BAYS[kind]["vehicle"]
			var plan := MotorPool.launch_plan(kind)
			_check(at.y + TO_FLOOR == plan["floor"] + 1.0, "%s: it stands a px into its bay's floor" % kind)
			_check(absf(at.x + OriginalPool.VEHICLE_INSET.x + plan["roll_to"] - OriginalPool.LIFT_X) <= 1.0, "%s: it rolls to the middle of the lift" % kind)
			pool.set_active(false)
			pool.set_active(true)
			pool.refresh({"tank": 1, "jeep": 1, "asv": 1, "helicopter": 1}, MotorPool.KINDS.find(kind), "")
			pool._process(1.0 / 60.0)
			_check(cut._leaving == "" and cut._lift == MotorPool.REST_PX and cut._is_lit(), "%s: chosen, in its lit bay, the lift at rest" % kind)
			raised.clear()
			pool.play_launch(kind)
			var off := 0.0
			var last := 0.0
			for tick in int(plan["ticks"]):
				pool._process(1.0 / 60.0)
				var stands: float = plan["floor"] + cut._moved.y
				off = maxf(off, absf(stands - minf(plan["floor"], cut._lift)))
				last = cut._moved.x
			_check(cut._leaving == kind and off < 0.01 and absf(last - plan["roll_to"]) <= 0.5, "%s: along the floor, then up with the lift (%.2f px off)" % [kind, off])
			_check(cut._moved.y < -15.0 and pool._fade.color.a > 0.99 and raised == [kind], "%s: gone up into the dark, its dashboard told once" % kind)
		pool.set_active(false)
		pool.set_active(true)
		pool.refresh({"tank": 0, "jeep": 0, "asv": 2, "helicopter": 1}, MotorPool.KINDS.find("tank"), "")
		pool._process(1.0 / 60.0)
		_check(not cut._is_lit() and not cut._has_vehicle("jeep") and cut._has_vehicle("asv"), "a bay without a vehicle stays empty and dark")
	game.queue_free()
	await process_frame


## The other look in the middle of a launch: the other bunker, at the same moment of it.
func _switched() -> void:
	var game := _begin()
	await process_frame
	var pool := game.seats[0].view.pool
	pool.set_process(false)
	pool.refresh({"tank": 2, "jeep": 0, "asv": 1, "helicopter": 1}, MotorPool.KINDS.find("tank"), "")
	pool.play_launch("tank")
	for i in 170:
		pool._process(1.0 / 60.0)
	var was := [pool._original._leaving, pool._original._lift, pool._original._moved]
	var dark := pool._fade.color.a
	for i in 2:
		OriginalArt.use(false)
		game.relook()
		_one_bunker(pool, false, "Open Fire's graphics")
		_check((pool._bay_lights["tank"]["cone"] as Node3D).visible and not (pool._bay_lights["asv"]["cone"] as Node3D).visible and pool._camera.position.z > 1.0,
			"Open Fire's: the chosen bay's light and the camera are right at once, the match being paused or not")
		_check(not (pool._vehicles["jeep"] as Node3D).visible and (pool._vehicles["asv"] as Node3D).visible, "Open Fire's: the empty bay is empty")
		_check(absf(pool._lift.position.y - MotorPool._px_to_y(was[1])) < 0.01 and absf((pool._vehicles["tank"] as Node3D).position.y - pool._lift.position.y) < 0.01,
			"Open Fire's: the tank on its lift, as far up")
		OriginalArt.use(true)
		game.relook()
		_one_bunker(pool, true, "the Original graphics")
		_check([pool._original._leaving, pool._original._lift, pool._original._moved] == was and pool._fade.color.a == dark, "the original's: as far as it was")
		_check(pool._original._pane != Vector2i.ZERO and pool._original._backdrop != null, "and laid out")
		_check(pool._original._is_lit() and pool._original._has_vehicle("asv") and not pool._original._has_vehicle("jeep"), "with the vehicles that are left, at once")
	game.queue_free()
	await process_frame


func _one_bunker(pool: MotorPool, original: bool, when: String) -> void:
	var cuts := 0
	for c in pool.get_children():
		cuts += int(c is OriginalPool)
	_check(cuts == int(original) and (pool._original != null) == original, "%s: the original's bunker is %s" % [when, "there" if original else "gone"])
	_check((pool._stage == null) == original and pool._view.visible != original and pool._viewport.get_child_count() == int(not original), "%s: Open Fire's is %s" % [when, "gone" if original else "there"])
	_check((pool._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED) == (original or not pool.visible), "%s: and drawn only when it shows" % when)
