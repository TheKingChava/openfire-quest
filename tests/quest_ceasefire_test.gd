## Real-map Quest versus-computer ceasefire and headset notice.
extends "res://tests/test_base.gd"


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	_check(OriginalArt.use(true), "original graphics load from the local media")
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var entry: Dictionary = entries.filter(func(m) -> bool: return m["id"] == "2player_l1_rfmap102")[0]
	var controls := QuestTabletop.new()
	root.add_child(controls)
	controls._camera = XRCamera3D.new()
	controls.add_child(controls._camera)
	var game := Game.new()
	game.quest_controls = controls
	game.ceasefire_sec = 60.0
	root.add_child(game)
	_check(game.start(entry, Game.Mode.VS_CPU), "real two-player map loads")
	game.seats[1].ai = null
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
	var notice := game._quest_ceasefire
	_check(notice != null and notice.get_parent() == controls._camera and notice.visible
		and notice.text.contains("1:00") and notice.text.contains("ENEMIES CANNOT BE DAMAGED"),
		"headset notice explains the full one-minute ceasefire")
	controls._chasing = true
	_check(notice.visible, "notice remains visible in chase view when the panel is hidden")

	var a := game.seats[0]
	var b := game.seats[1]
	a.local = false
	b.local = false
	game.deploy(a, "asv")
	game.deploy(b, "tank")
	for s in [a, b]:
		s.vehicle.rising = 0.0
		s.state = Game.State.DRIVING
	var at := a.pad + Vector2(20, 0)
	b.vehicle.x = at.x
	b.vehicle.z = at.y
	var hp := b.vehicle.health
	await physics_frame
	_shoot(game, "asvMissile", a, Vector3(at.x - 12.0, 10.544 / 8.0, at.y), Vector2.RIGHT)
	for i in 70:
		await physics_frame
	_check(b.vehicle.health == hp, "enemy tank takes no ASV missile damage during ceasefire")
	_check(notice.visible and not notice.text.contains("1:00"), "the headset countdown advances")

	var house: Vector2i = game.world.flag_buildings[1][0]
	var hc := game.world.cell_center(house.x, house.y)
	for i in 20:
		_shoot(game, "asvMissile", a, Vector3(hc.x - 4.0, 10.544 / 8.0, hc.y), Vector2.RIGHT)
	for i in 40:
		await physics_frame
	var idx := game.world.idx(house.x, house.y)
	_check(game.world.cell_stage(house.x, house.y) == MapWorld.Stage.INTACT and game.world.hits[idx] == 0,
		"twenty ASV missiles leave enemy flag house undamaged during ceasefire")
	game.ceasefire_left = 0.05
	game._update_quest_ceasefire()
	_check(notice.visible and notice.text.contains("0:01"), "the final fraction of a second is not shown as zero")
	for i in 10:
		await physics_frame
	_check(not notice.visible and not game.in_ceasefire(), "notice disappears when ceasefire ends")
	_shoot(game, "asvMissile", a, Vector3(at.x - 4.0, 10.544 / 8.0, at.y), Vector2.RIGHT)
	for i in 60:
		await physics_frame
	_check(b.vehicle.health == hp, "a close ASV ground missile passes over a tank even after ceasefire")
	_shoot(game, "asvMissile", a, Vector3(at.x - 12.0, 10.544 / 8.0, at.y), Vector2.RIGHT)
	for i in 60:
		await physics_frame
	_check(b.vehicle.health < hp, "same ASV shot damages enemy after ceasefire")
	_shoot(game, "asvMissile", a, Vector3(hc.x - 4.0, 10.544 / 8.0, hc.y), Vector2.RIGHT)
	for i in 40:
		await physics_frame
	_check(game.world.hits[idx] > 0 or game.world.cell_stage(house.x, house.y) != MapWorld.Stage.INTACT,
		"same ASV missile damages flag house after ceasefire")
	print("Enemy tank health: %.1f -> %.1f; flag house hits after ceasefire: %d" % [hp, b.vehicle.health, game.world.hits[idx]])
	game.queue_free()
	await process_frame
	_check(not is_instance_valid(notice), "headset notice is removed with the match")
	controls.queue_free()
	await process_frame
	_finish()


func _shoot(game: Game, weapon: String, seat: Game.Seat, origin: Vector3, dir: Vector2) -> void:
	game.projectiles.spawn({"weapon": weapon, "team": seat.team, "shooter": seat.vehicle, "origin": origin, "dir": dir})
