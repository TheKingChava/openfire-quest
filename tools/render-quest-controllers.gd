extends SceneTree


func _initialize() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 900)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.35
	world.add_child(environment)
	var models: Array[Node3D] = []
	for side in ["left", "right"]:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file("res://tools/quest-controller-models/%s.glb" % side, state)
		if err != OK:
			push_error("Cannot load %s controller: %s" % [side, error_string(err)])
			quit(1)
			return
		var model := doc.generate_scene(state) as Node3D
		world.add_child(model)
		models.append(model)
		model.position.x = -0.085 if side == "left" else 0.085
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.30
	camera.look_at_from_position(Vector3(0, 0.5, -0.25), Vector3(0, 0, -0.02), Vector3(0, 0, -1))
	camera.current = true
	for rotation in [Vector3(-45, -35, 0), Vector3(-30, 130, 0)]:
		var light := DirectionalLight3D.new()
		world.add_child(light)
		light.rotation_degrees = rotation
		light.light_energy = 0.5
	await process_frame
	var anchors := {}
	for i in 2:
		var side := "left" if i == 0 else "right"
		anchors[side] = {}
		for node_name in ["trigger", "squeeze"]:
			var mesh := models[i].find_child(node_name, true, false) as MeshInstance3D
			var point := camera.unproject_position(mesh.global_transform * mesh.get_aabb().get_center())
			anchors[side][node_name] = [point.x, point.y]
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var err := image.save_png("res://tools/quest-controller-models/controllers.png")
	if err != OK:
		push_error("Cannot save controller render: %s" % error_string(err))
		quit(1)
		return
	var file := FileAccess.open("res://tools/quest-controller-models/anchors.json", FileAccess.WRITE)
	if file == null:
		push_error("Cannot save controller mesh anchors")
		quit(1)
		return
	file.store_string(JSON.stringify(anchors, "\t") + "\n")
	quit(0)
