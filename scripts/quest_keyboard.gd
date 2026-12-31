## Controller-operated text entry on the Quest screen panel.
class_name QuestKeyboard
extends CanvasLayer

var _window: Viewport
var _target: Control
var _panel: Control
var _preview: Label
var _rows: VBoxContainer
var _symbols := false
var _shift := true


func setup(window: Viewport) -> void:
	_window = window
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	window.gui_focus_changed.connect(_focus_changed)


func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.02, 0.03, 0.04, 0.96)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)
	_panel = background
	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 40
	content.offset_right = -40
	content.offset_top = 18
	content.offset_bottom = -18
	content.add_theme_constant_override("separation", 6)
	background.add_child(content)
	var heading := Label.new()
	heading.text = "Enter text  -  point and use the right trigger"
	heading.add_theme_font_size_override("font_size", 25)
	content.add_child(heading)
	_preview = Label.new()
	_preview.custom_minimum_size.y = 48
	_preview.add_theme_font_size_override("font_size", 30)
	_preview.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(_preview)
	_rows = VBoxContainer.new()
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	content.add_child(_rows)
	_rebuild_keys()
	hide()


func _focus_changed(control: Control) -> void:
	if (control is LineEdit and control.editable) or (control is TextEdit and control.editable):
		_disconnect_target()
		_target = control
		if _target is LineEdit:
			_target.text_changed.connect(_update_preview.unbind(1))
		else:
			_target.text_changed.connect(_update_preview)
		_symbols = false
		_shift = true
		_rebuild_keys()
		_update_preview()
		show()


func _process(_delta: float) -> void:
	if visible and (not is_instance_valid(_target) or not _target.is_inside_tree() or not _target.is_visible_in_tree()):
		close()


func close() -> void:
	hide()
	_disconnect_target()
	if is_instance_valid(_target):
		_target.release_focus()
	_target = null


func _disconnect_target() -> void:
	if not is_instance_valid(_target):
		return
	var callback := _update_preview.unbind(1) if _target is LineEdit else _update_preview
	if _target.text_changed.is_connected(callback):
		_target.text_changed.disconnect(callback)


func _rebuild_keys() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var lines: Array = ["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm"]
	if _symbols:
		lines = ["!@#$%^&*()", "-_=+[]{}\\|", ";:'\",.<>/?", "`~"]
	for line: String in lines:
		var row := _row()
		for i in line.length():
			var value := line.substr(i, 1)
			if _shift and not _symbols:
				value = value.to_upper()
			_key(row, value, value)
	var actions := _row()
	_key(actions, "ABC" if _symbols else ("abc" if _shift else "ABC"), "case")
	_key(actions, "Symbols" if not _symbols else "Letters", "symbols")
	_key(actions, "Space", "space", 2.0)
	_key(actions, "<", "left")
	_key(actions, ">", "right")
	_key(actions, "Backspace", "backspace", 1.8)
	if _target is TextEdit:
		_key(actions, "Enter", "enter", 1.5)
	_key(actions, "Done", "done", 1.5)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)
	return row


func _key(row: HBoxContainer, label: String, action: String, weight: float = 1.0) -> void:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_stretch_ratio = weight
	button.add_theme_font_size_override("font_size", 24)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color8(45, 54, 65)
	normal.border_color = Color8(101, 114, 128)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color8(82, 96, 110)
	hover.border_color = Color8(240, 189, 78)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.pressed.connect(_press.bind(action))
	row.add_child(button)


func _press(action: String) -> void:
	if not is_instance_valid(_target):
		close()
		return
	match action:
		"done":
			close()
			return
		"case":
			_symbols = false
			_shift = not _shift
			_rebuild_keys()
			return
		"symbols":
			_symbols = not _symbols
			_rebuild_keys()
			return
		"space":
			_send_key(KEY_SPACE, 32)
		"left":
			_send_key(KEY_LEFT)
		"right":
			_send_key(KEY_RIGHT)
		"backspace":
			_send_key(KEY_BACKSPACE)
		"enter":
			_send_key(KEY_ENTER, 10)
		_:
			_send_key(KEY_NONE, action.unicode_at(0))
	_update_preview()


func _send_key(key: Key, unicode: int = 0) -> void:
	_target.grab_focus()
	var event := InputEventKey.new()
	event.keycode = key
	event.unicode = unicode
	event.pressed = true
	_window.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	_window.push_input(event, true)


func _update_preview() -> void:
	if not is_instance_valid(_target):
		return
	if _target is LineEdit:
		_preview.text = ("*" * _target.text.length()) if _target.secret else _target.text
	elif _target is TextEdit:
		_preview.text = _target.text.replace("\n", " ")


func _exit_tree() -> void:
	_disconnect_target()
	if is_instance_valid(_window) and _window.gui_focus_changed.is_connected(_focus_changed):
		_window.gui_focus_changed.disconnect(_focus_changed)
