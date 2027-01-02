extends "res://tests/test_base.gd"


func _initialize() -> void:
	await process_frame
	_test_repeated_reveal()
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
	if DisplayServer.get_name() != "headless":
		await _check_surface_pixels(fog)
	fog.free()
	_check(newcomer.layers == 1, "removing fog restores object render layers")
	game.hazards._engine.free()
	for node: Node in [game.fx, game.projectiles, game.turrets, game.troops, game.hazards, game.audio, game._ui, game.track_marks]:
		node.free()
	game.free()
	_finish()

func _test_repeated_reveal() -> void:
	var fog := FogOfWar.new()
	root.add_child(fog)
	fog.setup(Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS))
	var first := Vector2(-100.3, 60.17)
	var second := Vector2(100.11, -60.43)
	fog.reveal(first, FogOfWar.HELI_SIGHT_RADIUS, 0)
	fog.reveal(second, FogOfWar.HELI_SIGHT_RADIUS, 2)
	var version := fog.version
	var image := fog._mask_image.get_data()
	for frame in 60:
		fog.reveal(first, FogOfWar.HELI_SIGHT_RADIUS, 0)
		fog.reveal(second, FogOfWar.HELI_SIGHT_RADIUS, 2)
	_check(fog.version == version and fog._mask_image.get_data() == image,
		"stationary teammates do not repeatedly upload unchanged shared fog")
	for frame in 2:
		fog.reveal(first, FogOfWar.HELI_SIGHT_RADIUS)
		fog.reveal(second, FogOfWar.HELI_SIGHT_RADIUS)
	_check(fog.version == version, "quantized feather pixels do not produce false fog changes")
	first.x += MapWorld.TILE
	fog.reveal(first, FogOfWar.HELI_SIGHT_RADIUS, 0)
	_check(fog.version > version and fog.is_explored(first) and fog.is_explored(second),
		"moving one teammate reveals new ground without losing the other teammate's exploration")
	fog._update_coverage()
	_check(fog._has_unexplored(0, 0, MapWorld.COLS, MapWorld.ROWS),
		"broad geometry bounds remain concealed while any covered tile is unexplored")
	fog.reveal(Vector2.ZERO, MapWorld.COLS)
	fog._update_coverage()
	_check(not fog._has_unexplored(0, 0, MapWorld.COLS, MapWorld.ROWS),
		"broad geometry coverage updates after the remaining ground is revealed")
	fog.free()


func _check_surface_pixels(fog: FogOfWar) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(128, 128)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color.MAGENTA
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 1.0
	viewport.add_child(environment)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.0
	viewport.add_child(camera)
	camera.position = Vector3(0, 4, 2)
	camera.look_at(Vector3.ZERO)
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4, 4)
	surface.mesh = plane
	viewport.add_child(surface)
	var opaque := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	opaque.fill(Color.WHITE)
	var transparent := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	transparent.fill(Color.TRANSPARENT)
	var hidden_mask := ImageTexture.create_from_image(opaque)
	var revealed_mask := ImageTexture.create_from_image(transparent)
	for shader: Shader in [preload("res://shaders/terrain.gdshader"), preload("res://shaders/quest_model.gdshader"),
			preload("res://shaders/sea_floor.gdshader"), preload("res://shaders/water.gdshader")]:
		var material := ShaderMaterial.new()
		material.shader = shader
		if shader.resource_path in ["res://shaders/terrain.gdshader", "res://shaders/water.gdshader"]:
			material.set_shader_parameter("grain", TerrainView.grain())
		if shader.resource_path == "res://shaders/water.gdshader":
			material.set_shader_parameter("solid", true)
		plane.material = material
		RenderingServer.global_shader_parameter_set("exploration_enabled", true)
		RenderingServer.global_shader_parameter_set("exploration_mask", hidden_mask)
		var hidden := await _surface_pixels(viewport)
		RenderingServer.global_shader_parameter_set("exploration_mask", revealed_mask)
		var revealed := await _surface_pixels(viewport)
		RenderingServer.global_shader_parameter_set("exploration_mask", hidden_mask)
		RenderingServer.global_shader_parameter_set("exploration_enabled", false)
		var no_fog := await _surface_pixels(viewport)
		print("%s pixels hidden/revealed/fog-off: %d/%d/%d" % [shader.resource_path, hidden, revealed, no_fog])
		_check(hidden == 0 and revealed > 100 and no_fog > 100,
			"Open Fire %s obeys fog masking and remains visible with fog off" % shader.resource_path.get_file())
	await _check_grain_pixels(viewport, camera, plane)
	RenderingServer.global_shader_parameter_set("exploration_enabled", true)
	RenderingServer.global_shader_parameter_set("exploration_mask", fog.mask_texture)
	viewport.free()


func _surface_pixels(viewport: SubViewport) -> int:
	for frame in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	_check(image != null and not image.is_empty(), "surface test reads actual rendered pixels")
	if image == null or image.is_empty():
		return -1
	var count := 0
	for row in image.get_height():
		for col in image.get_width():
			var pixel := image.get_pixel(col, row)
			if pixel.r < 0.95 or pixel.g > 0.05 or pixel.b < 0.95:
				count += 1
	return count


func _check_grain_pixels(viewport: SubViewport, camera: Camera3D, plane: PlaneMesh) -> void:
	plane.size = Vector2(64, 64)
	camera.size = 96.0
	camera.position = Vector3(0, 60, 30)
	camera.look_at(Vector3.ZERO)
	var plain := TerrainView.grain().get_image()
	plain.clear_mipmaps()
	var mipmapped := plain.duplicate() as Image
	if mipmapped.generate_mipmaps() != OK:
		_check(false, "grain mipmaps can be built for the rendering comparison")
		return
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/terrain.gdshader")
	plane.material = material
	var variances: Array[float] = []
	for image: Image in [plain, mipmapped]:
		material.set_shader_parameter("grain", ImageTexture.create_from_image(image))
		for frame in 3:
			await process_frame
			await RenderingServer.frame_post_draw
		var rendered := viewport.get_texture().get_image()
		_check(rendered != null and not rendered.is_empty(), "grain comparison reads rendered pixels")
		if rendered == null or rendered.is_empty():
			return
		var sum := 0.0
		var squared := 0.0
		for y in range(48, 80):
			for x in range(48, 80):
				var value := rendered.get_pixel(x, y).r
				sum += value
				squared += value * value
		variances.append(squared / 1024.0 - pow(sum / 1024.0, 2.0))
	print("Minified terrain variance unmipped/mipmapped: ", variances)
	_check(variances[0] > 0.00001 and variances[1] < variances[0] * 0.5,
		"mip-filtered Open Fire grain reduces minification noise without lowering eye resolution")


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
