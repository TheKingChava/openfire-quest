extends "res://tests/test_base.gd"


func _initialize() -> void:
	await process_frame
	OriginalArt.use(false)
	var arena := RfmMap.blank()
	arena.tiles.fill(1)
	arena.tiles[64 * MapWorld.COLS + 64] = 121
	var world := MapWorld.new()
	world.load_rfm(arena)
	var game := Game.new()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(game)
	game.world = world
	game.position = Vector3(3, 1, -2)
	game.scale = Vector3.ONE * 0.02
	game.terrain.batched = true
	game.add_child(game.terrain)
	game.terrain.build(world)
	var fog := FogOfWar.new()
	game.add_child(fog)
	fog.setup(Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS))
	var cell := Vector2i(64, 64)
	var block := Vector2i(4, 4)
	game.terrain._batch(block)
	var batch := (game.terrain._batches[block] as MeshInstance3D).mesh
	var masked := false
	for surface in batch.get_surface_count():
		masked = masked or batch.surface_get_material(surface) == MeshKit.quest_material()
	_check(masked, "batched Open Fire trees and buildings use the exploration shader")
	var units: Array[MeshInstance3D] = []
	for label: String in ["vehicle", "turret", "soldier", "effect"]:
		var mi := MeshInstance3D.new()
		mi.name = label
		mi.mesh = BoxMesh.new()
		mi.position = MapWorld.to_3d(world.cell_center(cell.x, cell.y).x, world.cell_center(cell.x, cell.y).y)
		game.add_child(mi)
		units.append(mi)
	var ui := SubViewport.new()
	game.add_child(ui)
	var display := MeshInstance3D.new()
	display.mesh = BoxMesh.new()
	ui.add_child(display)
	fog._cull_geometry()
	for unit in units:
		_check(unit.layers == 0, "unexplored %s is hidden" % unit.name)
	_check(display.layers == 1, "motor-pool viewport is not hidden by map exploration")
	fog.reveal(world.cell_center(cell.x, cell.y), 1)
	fog._cull_geometry()
	for unit in units:
		_check(unit.layers == 1, "revealed %s becomes visible" % unit.name)
	var newcomer := MeshInstance3D.new()
	newcomer.mesh = BoxMesh.new()
	newcomer.position = MapWorld.to_3d(80, 80)
	game.add_child(newcomer)
	fog._cull_geometry()
	_check(newcomer.layers == 0, "newly spawned objects are hidden outside the reveal")
	var boundary := MeshInstance3D.new()
	boundary.mesh = BoxMesh.new()
	var edge := world.cell_center(cell.x + 1, cell.y)
	boundary.position = MapWorld.to_3d(edge.x + MapWorld.TILE / 2.0 - 0.1, edge.y)
	game.add_child(boundary)
	fog._cull_geometry()
	_check(boundary.layers == 0, "objects crossing into an unexplored tile remain concealed")
	fog.private_online = true
	var light := OmniLight3D.new()
	light.position = MapWorld.to_3d(120, 120)
	game.add_child(light)
	fog._cull_geometry()
	_check(light.light_cull_mask == 0, "unexplored multiplayer effects cannot illuminate the battlefield")
	_check(not Audio.allows_position(MapWorld.to_3d(120, 120)), "unexplored multiplayer sounds are suppressed")
	_check(Audio.allows_position(MapWorld.to_3d(world.cell_center(cell.x, cell.y).x, world.cell_center(cell.x, cell.y).y)),
		"explored multiplayer sounds remain audible")
	_check(not fog.is_explored(Vector2(MapWorld.HALF + 10, 0)), "outside-map multiplayer positions remain hidden")
	game._fog = fog
	var seat := Game.Seat.new()
	var jeep := Vehicle.new()
	jeep.kind = "jeep"
	jeep.health = 100.0
	var jeep_pos := world.cell_center(cell.x, cell.y)
	jeep.x = jeep_pos.x
	jeep.z = jeep_pos.y
	jeep.heading = atan2(120.0 - jeep.x, 120.0 - jeep.z)
	seat.vehicle = jeep
	seat.has_pad = false
	game.flags = [{}, {"state": "ground", "pos": Vector2(120, 120)}]
	_check(game._beacon(seat) == "off", "jeep beacon cannot locate an unexplored enemy flag")
	fog.reveal(Vector2(120, 120), 1)
	fog._cull_geometry()
	_check(light.light_cull_mask != 0 and Audio.allows_position(MapWorld.to_3d(120, 120)),
		"revealing a multiplayer effect restores its light and sound")
	_check(game._beacon(seat) == "flag_locked", "jeep beacon resumes after the flag is explored")
	jeep.free()
	game.flags.clear()
	fog.private_online = false
	_check_flags(game, fog, false)
	if OS.get_environment("OPENFIRE_TEST_MEDIA") != "":
		GamePaths.data_override = OS.get_environment("OPENFIRE_TEST_MEDIA")
		_check(OriginalArt.use(true), "private Original graphics load")
		fog.private_online = true
		fog._cull_geometry()
		_check(newcomer.layers == 0, "Original multiplayer hides unexplored dynamic objects")
		fog.private_online = false
		fog._cull_geometry()
		_check(newcomer.layers == 1, "switching to Original restores sprite visibility handling")
		_check_flags(game, fog, true)
		var troops := Troops.new()
		var soldier := troops._make_soldier(0)
		_check(soldier is MeshInstance3D and soldier.get_instance_shader_parameter("face_viewer") == true,
			"Original always uses headset-facing soldier sprites")
		soldier.free()
		troops.free()
		OriginalArt.use(false)
		fog._cull_geometry()
		_check(newcomer.layers == 0, "switching back to Open Fire conceals unexplored objects")
	fog.free()
	_check(newcomer.layers == 1, "removing fog restores object render layers")
	game.hazards._engine.free()
	for node: Node in [game.fx, game.projectiles, game.turrets, game.troops, game.hazards, game.audio, game._ui, game.track_marks]:
		node.free()
	game.free()
	_finish()


func _check_flags(game: Game, fog: FogOfWar, original: bool) -> void:
	var label := "Original" if original else "Open Fire"
	var unexplored := Vector2(180, 160)
	var explored := Vector2(120, 120)
	for team in 2:
		var node := game._make_flag(team)
		game.add_child(node)
		game.flags.append({"node": node, "state": "hidden", "pos": unexplored, "carrier": -1, "frame": 0.0})
	game._place_flag_nodes()
	_check(not (game.flags[0]["node"] as Node3D).visible, "%s flag inside its house is invisible" % label)
	game.flags[0]["pos"] = explored
	game._place_flag_nodes()
	_check(not (game.flags[0]["node"] as Node3D).visible, "%s flag remains hidden inside an explored house" % label)
	game.flags[0]["pos"] = unexplored
	game.flags[0]["state"] = "ground"
	game._place_flag_nodes()
	_check(not (game.flags[0]["node"] as Node3D).visible, "%s ground flag in unexplored area is invisible" % label)
	game.flags[0]["pos"] = explored
	game._place_flag_nodes()
	_check((game.flags[0]["node"] as Node3D).visible, "%s ground flag appears after exploration" % label)
	var seat := Game.Seat.new()
	var jeep := Vehicle.new()
	jeep.x = unexplored.x
	jeep.z = unexplored.y
	jeep.position = MapWorld.to_3d(jeep.x, jeep.z)
	seat.vehicle = jeep
	game.seats.append(seat)
	game.flags[0]["state"] = "carried"
	game.flags[0]["carrier"] = 0
	game._place_flag_nodes()
	fog._cull_geometry()
	var flag_node := game.flags[0]["node"] as Node3D
	if original:
		_check(not flag_node.visible, "Original carried flag is hidden with an unexplored jeep")
	else:
		var pieces := flag_node.find_children("*", "GeometryInstance3D", true, false)
		_check(not pieces.is_empty() and pieces.all(func(piece: Node) -> bool: return (piece as GeometryInstance3D).layers == 0),
			"Open Fire carried flag geometry is hidden with an unexplored jeep")
	jeep.x = explored.x
	jeep.z = explored.y
	jeep.position = MapWorld.to_3d(jeep.x, jeep.z)
	game._place_flag_nodes()
	fog._cull_geometry()
	_check(flag_node.visible, "%s carried flag appears in explored ground" % label)
	if not original:
		var pieces := flag_node.find_children("*", "GeometryInstance3D", true, false)
		_check(pieces.any(func(piece: Node) -> bool: return (piece as GeometryInstance3D).layers != 0),
			"Open Fire carried flag geometry returns after exploration")
	for flag in game.flags:
		(flag["node"] as Node3D).free()
	game.flags.clear()
	game.seats.clear()
	jeep.free()
