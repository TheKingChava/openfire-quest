## Run with a real OpenGL renderer and OPENFIRE_TEST_MEDIA pointing at a private PC import.
extends "res://tests/test_base.gd"


func _initialize() -> void:
	await process_frame
	var media := OS.get_environment("OPENFIRE_TEST_MEDIA")
	if media == "":
		print("SKIP: real PC art and a windowed renderer are required")
		_finish()
		return
	GamePaths.data_override = media
	_check(OriginalArt.use(true), "actual imported PC art loads for the sprite render regression")
	RenderingServer.global_shader_parameter_set("quest_sprite_facing", true)
	RenderingServer.global_shader_parameter_set("tabletop_active", false)
	var arena := RfmMap.blank()
	arena.tiles[64 * MapWorld.COLS + 64] = 124
	var world := MapWorld.new()
	world.load_rfm(arena)
	var terrain := TerrainView.new()
	terrain.world = world
	terrain.batched = true
	root.add_child(terrain)
	terrain._show_original(64, 64)
	var tree: MeshInstance3D = terrain._props[world.idx(64, 64)]
	tree.position = Vector3(7, 0, 9)
	terrain._batch(Vector2i(4, 4))
	var group: Node3D = terrain._tree_batches[Vector2i(4, 4)]
	_check(tree.layers == 0 and group.get_child_count() > 0 and group.get_child(0) is MultiMeshInstance3D,
		"Quest renders trees through individually transformed MultiMesh batches")
	var rendered := group.get_child(0) as MultiMeshInstance3D
	terrain.scale = Vector3.ONE * 0.25
	terrain.position = -tree.position * 0.25
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.position = Vector3(0, 1, 3)
	camera.look_at(Vector3(0, 0.7, 0))
	var front := await _pixels()
	camera.position = Vector3(3, 1, 0)
	camera.look_at(Vector3(0, 0.7, 0))
	var side := await _pixels()
	rendered.set_instance_shader_parameter("face_viewer", false)
	var uncorrected := await _pixels()
	print("Batched Original tree pixels front/side/uncorrected: ", front, "/", side, "/", uncorrected)
	_check(front > 100 and side > front * 0.75 and side > uncorrected * 1.25,
		"Quest-batched Original pine faces the chase camera instead of becoming edge-on")
	rendered.set_instance_shader_parameter("face_viewer", true)
	var table_flagged := await _pixels()
	rendered.set_instance_shader_parameter("face_viewer", false)
	var table_plain := await _pixels()
	_check(table_flagged > table_plain * 1.25, "tabletop tree faces the viewer, as in chase")
	group.visible = false
	(terrain._batches[Vector2i(4, 4)] as Node3D).visible = false
	var troops := Troops.new()
	root.add_child(troops)
	var soldier := troops._make_soldier(0) as MeshInstance3D
	troops.add_child(soldier)
	soldier.mesh = OriginalSprites.soldier(0, 0.0, 0)
	soldier.scale = Vector3.ONE * 2.0
	camera.position = Vector3(3, 0.7, 0)
	camera.look_at(Vector3(0, 0.4, 0))
	var soldier_facing := await _pixels()
	soldier.set_instance_shader_parameter("face_viewer", false)
	var soldier_edge := await _pixels()
	print("Original soldier pixels facing/edge: ", soldier_facing, "/", soldier_edge)
	_check(soldier_facing > soldier_edge * 1.25 and soldier_facing > 20,
		"actual soldier sprite faces the chase camera")
	soldier.set_instance_shader_parameter("face_viewer", true)
	var soldier_table := await _pixels()
	soldier.set_instance_shader_parameter("face_viewer", false)
	_check(soldier_table > (await _pixels()) * 1.25, "tabletop soldier faces the viewer, as in chase")
	RenderingServer.global_shader_parameter_set("quest_sprite_facing", false)
	OriginalArt.use(false)
	troops.free()
	terrain.free()
	camera.free()
	_finish()


func _pixels() -> int:
	for frame in 6:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var background := image.get_pixel(0, 0)
	var count := 0
	for row in image.get_height():
		for col in image.get_width():
			var pixel := image.get_pixel(col, row)
			if Vector3(pixel.r - background.r, pixel.g - background.g, pixel.b - background.b).length_squared() > 0.01:
				count += 1
	return count
