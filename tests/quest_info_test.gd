## Configure → Info: a headset-only tab whose descriptions the stick can walk to the end of, and back out.
extends "res://tests/test_base.gd"

const Guide := preload("res://scripts/info_guide.gd")


func _init() -> void:
	_run()


func _run() -> void:
	var main: Node = load("res://scripts/main.gd").new()
	root.add_child(main)
	await process_frame
	var left := [false]
	main.set("_settings_back", func() -> void: left[0] = true)
	main.call("_show_settings", "info")
	_check(main.get("_settings_section") == "controls" and _entries(main).is_empty(), "no Info tab outside the headset")
	var headset: Node = load("res://scripts/quest_tabletop.gd").new()
	headset.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(headset)
	main.set("_quest_tabletop", headset)
	main.call("_show_settings", "info")
	for i in 3:
		await process_frame
	var screen: Control = main.get("_screen")
	var entries := _entries(main)
	var count := 0
	for section: Array in Guide.SECTIONS:
		count += (section[1] as Array).size()
	_check(main.get("_settings_section") == "info" and entries.size() == count, "the headset lists every description")
	if not entries.is_empty():
		var scroll := entries[0].get_parent().get_parent() as ScrollContainer
		var tab := root.gui_get_focus_owner()
		var at := tab
		var seen := 0
		for i in count + 2:
			at = at.find_valid_focus_neighbor(SIDE_BOTTOM) if at else null
			if not at in entries:
				break
			at.grab_focus()
			await process_frame
			seen += 1
		_check(seen == count, "down from the tab walks every description (%d of %d)" % [seen, count])
		_check(scroll.scroll_vertical > 0 and scroll.get_global_rect().intersects(entries[-1].get_global_rect()),
			"the list scrolls to the last description")
		var fits := entries.all(func(e: Control) -> bool: return e.size.x <= scroll.size.x)
		_check(fits, "descriptions wrap inside the screen")
		_check(at != null and at != tab, "the stick can leave the list for the plate bar")
	(screen.get_meta("back") as Callable).call()
	_check(left[0], "Back leaves Configure")
	main.set("_quest_tabletop", null)
	headset.queue_free()
	main.queue_free()
	await process_frame
	_finish()


func _entries(main: Node) -> Array:
	return (main.get("_screen") as Node).find_children("*", "PanelContainer", true, false).filter(
		func(n: Node) -> bool: return n is Guide.Entry)
