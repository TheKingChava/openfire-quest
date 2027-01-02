class_name WarSpawnPicker
extends PanelContainer

var game: Game
var seat: Game.Seat
var caption := Label.new()
var message := Label.new()
var buttons: Array[Button] = []
var vehicle_buttons := {}


func setup(p_game: Game, p_seat: Game.Seat) -> void:
	game = p_game
	seat = p_seat
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	position = Vector2(-350, 12)
	custom_minimum_size = Vector2(700, 150)
	var column := VBoxContainer.new()
	add_child(column)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	var grid := GridContainer.new()
	grid.columns = 5
	column.add_child(grid)
	for i in WarRules.SPAWNS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(132, 34)
		button.pressed.connect(func() -> void: game.pool_action(seat, "spawn", i))
		grid.add_child(button)
		buttons.append(button)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(message)
	var vehicles := HBoxContainer.new()
	column.add_child(vehicles)
	for kind: String in Game.KINDS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(165, 36)
		button.pressed.connect(func() -> void: game.pool_action(seat, "pick", Game.KINDS.find(kind)))
		vehicles.add_child(button)
		vehicle_buttons[kind] = button
	refresh()


func refresh() -> void:
	caption.text = "%s · %dv%d · %s · Reserve %d" % [WarRuntime.title(seat.team),
		WarRules.TARGETS[game.war.rules.preset], WarRules.TARGETS[game.war.rules.preset],
		WarRules.MAP_NAMES[game.war.rules.preset], game.war.rules.remaining(seat.team)]
	message.text = seat.pool_msg
	for i in buttons.size():
		var state: Dictionary = game.war.rules.points[seat.team][i]
		var seconds := maxf(0.0, float(state["ready"]) - game._match_time)
		buttons[i].text = "%sSpawn %d%s" % ["* " if int(game.war.picks[seat.slot]) == i else "", i + 1,
			" (%ds)" % ceili(seconds) if seconds > 0.0 else ""]
		buttons[i].disabled = seat.state != Game.State.POOL or not game.war.available(seat, i)
	for kind: String in vehicle_buttons:
		var button: Button = vehicle_buttons[kind]
		button.text = "%s (%d)" % [MotorPool.NAMES[kind], int(seat.lives[kind])]
		button.disabled = seat.state != Game.State.POOL or seat.pool_light < MotorPool.LIT \
			or int(seat.lives[kind]) <= 0 or int(game.war.picks[seat.slot]) < 0
