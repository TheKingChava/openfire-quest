extends "res://tests/test_base.gd"

var keyboard: QuestKeyboard
var field: LineEdit
var changes: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	field = LineEdit.new()
	field.position = Vector2(30, 30)
	field.size = Vector2(300, 50)
	field.max_length = 6
	field.text_changed.connect(func(value: String) -> void: changes.append(value))
	ui.add_child(field)
	keyboard = QuestKeyboard.new()
	root.add_child(keyboard)
	keyboard.setup(root)
	await process_frame
	field.grab_focus()
	await process_frame
	_check(keyboard.visible, "focused text field opens the Quest keyboard")
	_check(_button("Q") != null and _button("q") == null, "keyboard opens in capitals")
	for key in ["R", "P", "Y", "1", "2", "3"]:
		keyboard._press(key)
	await process_frame
	_check(field.text == "RPY123" and not changes.is_empty() and changes.back() == field.text,
		"typing sends changes to the focused field")
	keyboard._press("4")
	_check(field.text == "RPY123", "field length limit remains effective")
	keyboard._press("backspace")
	keyboard._press("4")
	_check(field.text == "RPY124", "backspace edits at the caret")
	keyboard._press("left")
	keyboard._press("backspace")
	_check(field.text == "RPY14", "caret movement and backspace work together")
	keyboard._press("symbols")
	keyboard._press(".")
	_check(field.text == "RPY1.4", "symbols can be inserted at the caret")
	keyboard._press("done")
	_check(not keyboard.visible and not field.has_focus(), "Done closes the keyboard and releases focus")
	field.grab_focus()
	await process_frame
	_check(keyboard.visible, "the same field can reopen the keyboard")
	var button := _button("Q")
	_check(button != null and button.size.x > 0 and button.size.y > 0, "controller keyboard lays out pointer targets")
	field.select_all()
	await _click(button.get_global_rect().get_center())
	_check(field.text == "Q", "panel pointer click replaces selected text")
	keyboard._press("case")
	_check(_button("q") != null, "case toggle enables lowercase")
	field.queue_free()
	await process_frame
	await process_frame
	_check(not keyboard.visible, "removing the field closes the keyboard")
	var multi := TextEdit.new()
	multi.size = Vector2(300, 100)
	ui.add_child(multi)
	multi.grab_focus()
	await process_frame
	keyboard._press("X")
	keyboard._press("space")
	keyboard._press("Y")
	keyboard._press("enter")
	keyboard._press("Z")
	_check(keyboard.visible and multi.text == "X Y\nZ", "multiline text fields accept controller entry and newlines")
	keyboard.close()
	ui.free()
	keyboard.free()
	_finish()


func _button(text: String) -> Button:
	for node in keyboard._rows.find_children("*", "Button", true, false):
		if node.text == text:
			return node
	return null


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)
		await process_frame
