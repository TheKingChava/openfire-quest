## What nobody sees isn't drawn: through a match (the motor pool, driving, the vehicle lost, the pool again) and in both
## looks, every off-screen view whose panel is hidden stands still, and the ones that show are drawn. A hidden view costs
## as much GPU time as a shown one, and Godot keeps drawing it unless told not to.
##   Godot --headless --path . --fixed-fps 60 -s tests/hidden_views_test.gd
extends "res://tests/test_base.gd"

const DRAWING := [SubViewport.UPDATE_WHEN_PARENT_VISIBLE, SubViewport.UPDATE_ALWAYS]


func _initialize() -> void:
	verbose = false
	TileDb.ensure_loaded()
	OriginalArt.forced = OriginalArt.OPEN_FIRE
	OriginalArt.use(false)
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
	var switched := false
	for i in 60 * 15:
		await physics_frame
		skull += int(view.death.visible)
		wrong += int((view.death.visible and not OriginalArt.in_use()) != _drawn(view.death._viewport))
		if view.death.visible and not switched:
			switched = true
			_skull_style(view.death, look)
			var before := OriginalArt.forced
			if OriginalArt.available():
				OriginalArt.forced = OriginalArt.OPEN_FIRE if OriginalArt.in_use() else OriginalArt.ORIGINAL
				OriginalArt.use(OriginalArt.forced == OriginalArt.ORIGINAL)
				game.relook()
				view.death._process(0.0)
				_skull_style(view.death, "switching during death")
				OriginalArt.forced = before
				OriginalArt.use(before == OriginalArt.ORIGINAL)
				game.relook()
				view.death._process(0.0)
				_skull_style(view.death, "switching back during death")
		if skull and view.pool.visible:
			break
	_check(skull > 60 and wrong == 0, "%s: the skull screen is drawn while it shows (%d ticks) and only then (%d wrong)" % [look, skull, wrong])
	_views(game, "%s, back in the pool" % look)
	game.queue_free()
	await process_frame


func _skull_style(death: DeathOverlay, when: String) -> void:
	_check(death._original_view.visible == OriginalArt.in_use() and death._skull_view.visible != OriginalArt.in_use(),
		"%s: only the selected graphics mode's skull is shown" % when)
	if OriginalArt.in_use():
		_check(death._original_frames.size() == 7 and death._original_view.texture in death._original_frames,
			"%s: the original skull uses its imported animation" % when)
		_check(death._original_frames[0].get_image().get_data() == OriginalArt.picture(2133).get_data(),
			"%s: brown's enemy uses the authentic green PC skull artwork" % when)
		_check(not _drawn(death._viewport), "%s: the original skull does not render Open Fire's 3D viewport" % when)
	else:
		_check(_drawn(death._viewport) and death._original_frames.is_empty(),
			"%s: Open Fire draws its 3D skull without stale original artwork" % when)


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
