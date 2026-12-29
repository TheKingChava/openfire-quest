## What nobody sees isn't drawn: through a match (the motor pool, driving, the vehicle lost, the pool again) and in both
## looks, every off-screen view whose panel is hidden stands still, and the ones that show are drawn. A hidden view costs
## as much GPU time as a shown one, and Godot keeps drawing it unless told not to.
##   Godot --headless --path . --fixed-fps 60 -s tests/hidden_views_test.gd
extends "res://tests/test_base.gd"

const DRAWING := [SubViewport.UPDATE_WHEN_PARENT_VISIBLE, SubViewport.UPDATE_ALWAYS]


func _initialize() -> void:
	verbose = false
	TileDb.ensure_loaded()
	await _match("Open Fire's graphics")
	if OriginalArt.available():
		OriginalArt.forced = OriginalArt.ORIGINAL
		OriginalArt.use(true)
		await _match("the Original graphics")
		OriginalArt.forced = ""
		OriginalArt.use(false)
	else:
		print("SKIP: the Original graphics need the original's art (an imported copy or media/art)")
	_finish()


func _match(look: String) -> void:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	game.input_source = func(_seat: Game.Seat) -> Dictionary: return {}
	var seat: Game.Seat = game.seats[0]
	var view := seat.view
	await _ticks(5)
	_check(view.pool.visible and not view.death.visible, "%s: a match begins in the motor pool" % look)
	_views(game, "%s, in the pool" % look)

	game.deploy(seat, "tank")
	view.hide_pool()
	await _ticks(60)
	_check(not view.pool.visible and _drawn(view.viewport), "%s: driving, the match is drawn" % look)
	_views(game, "%s, driving" % look)

	seat.vehicle.rising = 0.0
	seat.vehicle.take_damage(9999.0, true)
	var skull := 0
	var wrong := 0
	for i in 60 * 15:
		await physics_frame
		skull += int(view.death.visible)
		wrong += int(view.death.visible != _drawn(view.death._viewport))
		if skull and view.pool.visible:
			break
	_check(skull > 60 and wrong == 0, "%s: the skull screen is drawn while it shows (%d ticks) and only then (%d wrong)" % [look, skull, wrong])
	_views(game, "%s, back in the pool" % look)
	game.queue_free()
	await process_frame


func _drawn(v: SubViewport) -> bool:
	return v.render_target_update_mode in DRAWING


func _views(game: Game, when: String) -> void:
	for v: SubViewport in game.find_children("*", "SubViewport", true, false):
		var panel := v.get_parent() as CanvasItem
		if panel and not panel.is_visible_in_tree():
			_check(not _drawn(v), "%s: %s is hidden and not drawn" % [when, v.get_path()])


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
