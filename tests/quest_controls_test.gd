extends "res://tests/test_base.gd"


func _initialize() -> void:
	await process_frame
	var main: Node = (load("res://scripts/main.gd") as GDScript).new()
	root.add_child(main)
	var controls := QuestTabletop.new()
	controls.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(controls)
	main.set("_quest_tabletop", controls)
	var exited := {"value": false}
	main.set("_settings_back", func() -> void: exited["value"] = true)
	main.call("_show_settings", "controls")
	await process_frame
	var screen: Node = main.get("_screen")
	var picture := screen.find_child("QuestControlsDiagram", true, false) as TextureRect
	_check(picture != null and picture.texture != null, "Quest Controls shows the shared controller diagram")
	if picture:
		var image := picture.texture.get_image()
		var letters := 0
		for y in range(185, 218):
			for x in range(25, 460):
				var c := image.get_pixel(x, y)
				if c.r + c.g + c.b > 1.0:
					letters += 1
		_check(letters > 40, "the diagram includes rendered binding labels")
	_check(main.call("_tagged", screen, "bind:0:forward") == null, "Quest Controls does not show Windows key bindings")
	_check(root.gui_get_focus_owner() != null, "the Quest settings screen gives controller navigation a focus")
	(screen.get_meta("back") as Callable).call()
	_check(exited["value"], "the Controls screen has a working Back action")
	main.set("_quest_tabletop", null)
	main.queue_free()
	controls.queue_free()
	await process_frame
	_finish()
