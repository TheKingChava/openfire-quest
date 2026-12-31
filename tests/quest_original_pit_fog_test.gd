## Run with a windowed renderer and RECOMPLAUNCHER_DATA pointing at an imported PC copy.
extends "res://tests/test_base.gd"


func _initialize() -> void:
	await process_frame
	if not GamePaths.has_media():
		print("SKIP: needs imported PC art and a windowed renderer")
		_finish()
		return
	_check(OriginalArt.use(true), "imported Original graphics load")
	RenderingServer.set_default_clear_color(Color(1, 0, 1))
	RenderingServer.global_shader_parameter_set("tabletop_active", true)
	RenderingServer.global_shader_parameter_set("tabletop_bounds", Vector4(-256, -256, 256, 256))
	var arena := RfmMap.blank()
	arena.tiles[64 * MapWorld.COLS + 64] = 57
	var world := MapWorld.new()
	world.load_rfm(arena)
	var game := Game.new()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(game)
	game.terrain.world = world
	game.add_child(game.terrain)
	# Exercise the real Original bunker shaft created by TerrainView.
	game.terrain._ground = OriginalGround.new()
	game.terrain._refresh_pad(64, 64)
	var pit: MeshInstance3D
	for child in game.terrain.get_children():
		if child is MeshInstance3D and child.mesh == OriginalArt.pit():
			pit = child
	_check(pit != null, "Original bunker has a black shaft")
	var fog := FogOfWar.new()
	game.add_child(fog)
	fog.setup(Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS))
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var at := world.cell_center(64, 64)
	for view in ["tabletop", "chase"]:
		var scale_factor := 0.02 if view == "tabletop" else 1.0
		var basis := Basis(Vector3.UP, 0.7).scaled(Vector3.ONE * scale_factor)
		game.transform = Transform3D(basis, Vector3(1, 0.5, -2) - basis * MapWorld.to_3d(at.x, at.y))
		RenderingServer.global_shader_parameter_set("tabletop_inverse", game.transform.affine_inverse())
		var centre := game.to_global(MapWorld.to_3d(at.x, at.y))
		camera.position = centre + Vector3(0, 8, 7) * scale_factor
		camera.look_at(centre)
		fog.private_online = view == "chase"
		fog._cull_geometry()
		var hidden := await _black_pixels()
		fog.reveal(at, 2)
		fog._cull_geometry()
		var revealed := await _black_pixels()
		print("%s shaft black pixels hidden/revealed: %d/%d" % [view, hidden, revealed])
		_check(hidden == 0 and revealed > 100, "%s shaft is concealed until explored" % view)
		# Reset fog to exercise the other view with unrevealed ground.
		fog.free()
		fog = FogOfWar.new()
		game.add_child(fog)
		fog.setup(Rect2i(0, 0, MapWorld.COLS, MapWorld.ROWS))
	fog.free()
	RenderingServer.global_shader_parameter_set("tabletop_active", false)
	RenderingServer.global_shader_parameter_set("tabletop_inverse", Transform3D.IDENTITY)
	game.transform = Transform3D.IDENTITY
	var desktop_centre := MapWorld.to_3d(at.x, at.y)
	camera.position = desktop_centre + Vector3(0, 8, 7)
	camera.look_at(desktop_centre)
	var desktop := await _black_pixels()
	_check(desktop > 100, "shaft remains visible without Quest fog")
	game.terrain._ground.free()
	game.terrain._ground = null
	game.hazards._engine.free()
	for node: Node in [game.fx, game.projectiles, game.turrets, game.troops, game.hazards, game.audio, game._ui, game.track_marks]:
		node.free()
	game.free()
	camera.free()
	OriginalArt.use(false)
	_finish()


func _black_pixels() -> int:
	for frame in 5:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var count := 0
	for row in image.get_height():
		for col in image.get_width():
			var pixel := image.get_pixel(col, row)
			if pixel.r < 0.1 and pixel.g < 0.1 and pixel.b < 0.1:
				count += 1
	return count
