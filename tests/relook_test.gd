## Another look over a match under way (`Game.relook`): in the middle of a fight with a bit of everything (a palm, a
## bridge, a wall, a building and a turret down, an open gate, a battered tank, a wreck, a helicopter on the lift,
## soldiers and a dead one, rounds, mines, drones, the submarine and its missile, a flag on the ground and one carried)
## and with the match paused, every look the player can pick is put on in turn. Nothing the match goes by changes, for a
## guest either; every cell shows what it would in a match built in that look; the same look put on again shows the
## same picture; nothing of the last look is left; no node is lost; and the match goes on. The Original graphics are
## among them where the original's files are. Both, and the shadows, are picked from the pause menu's CONFIGURE.
##   Godot --headless --path . --fixed-fps 60 -s tests/relook_test.gd
extends "res://tests/test_base.gd"

const DT := 1.0 / 60.0

var game: Game
var guest := {}  # what a guest draws of the same match: {projectiles, troops, hazards}


func _initialize() -> void:
	verbose = false
	seed(1996)
	await process_frame
	Daylight.forced = Daylight.CYCLE
	var looks: Array = Scenery.keys()
	if OriginalArt.available():
		looks.append("original")
	else:
		print("SKIP: the Original graphics (they need an imported copy or media/art)")
	_dress(looks[0])
	_begin()
	await _set_the_scene()
	for i in looks.size() * 2:
		var look: String = looks[(i + 1) % looks.size()]
		await _fire()
		paused = true
		var before := _what_counts()
		var hour := game.daylight.clock if game.daylight else -1.0
		var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
		_dress(look)
		var from := Time.get_ticks_usec()
		_relook()
		print("%s in %.0f ms" % [look, (Time.get_ticks_usec() - from) / 1000.0])
		_check(_what_counts() == before, "%s: the match stands as it stood" % look)
		_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans, "%s: no node is left over" % look)
		_check((game.daylight == null) == (look == "original"), "%s: the day goes on, but in the Original graphics" % look)
		if game.daylight and hour >= 0.0:
			_check(game.daylight.clock == hour, "%s: at the same hour" % look)
		_cells(look)
		_nothing_else(look)
		var picture := _picture()
		_relook()
		var again := _picture()
		for part: String in picture:
			_check(picture[part] == again[part], "%s: put on again, %s shows the same (%d, %d): %s" % [look, part, picture[part].size(), again[part].size(),
				picture[part].filter(func(e: String) -> bool: return e not in again[part]).slice(0, 3)])
		paused = false
		for k in 45:
			await _tick()
		_check(game.seats[0].vehicle != null and game.result < 0, "%s: the match goes on" % look)
		_nothing_else(look)
		_check(game.wrecks.size() == 1 and game.wrecks[0].get_node_or_null("Wreck") != null, "%s: the wreck lies there" % look)
	game.queue_free()
	for n: Node in guest.values():
		n.queue_free()
	Daylight.forced = ""
	OriginalArt.forced = ""
	await process_frame
	await _from_the_menu()
	_finish()


## The way there is to it: the pause menu's CONFIGURE, the Screen page's Scenery and Graphics rows.
func _from_the_menu() -> void:
	var saved := {"scenery": Progress.setting("scenery", Scenery.TROPICAL), OriginalArt.SETTING: Progress.setting(OriginalArt.SETTING, OriginalArt.OPEN_FIRE), "shadows": Progress.setting("shadows", "high")}
	Progress.set_setting("scenery", Scenery.TROPICAL)
	Progress.set_setting(OriginalArt.SETTING, OriginalArt.OPEN_FIRE)
	Progress.set_setting("shadows", "high")
	var main: Node = (load("res://scripts/main.gd") as GDScript).new()
	root.add_child(main)
	await process_frame
	main.call("_start", {"id": "custom:relook", "name": "Relook", "playerMode": "2player", "level": 0, "path": "", "rfm": MapGenerator.generate(12, 2)}, Game.Mode.HOTSEAT)
	for i in 10:
		await physics_frame
	var under: Game = main.get("_game")
	_check(under.terrain._ground == null and Scenery.in_use() == Scenery.TROPICAL, "a match starts in the look that was picked")
	under._open_pause()
	main.call("_open_settings_page")
	main.call("_show_settings", "screen")
	await process_frame
	var sand := under.terrain._shown(0, 0)
	_press(main, "scenery:%d" % Scenery.keys().find(Scenery.WINTER))
	_check(Scenery.in_use() == Scenery.WINTER and under.terrain._shown(0, 0) != sand and under._snow.size() == 2, "another scenery comes to the paused match at once")
	_shadows(main, under)
	if OriginalArt.available():
		_press(main, "graphics:1")
		await process_frame
		await process_frame
		_check(under.terrain._ground != null and Scenery.in_use() == Scenery.TROPICAL and under._snow.is_empty(), "the Original graphics too, in their one scenery")
		_press(main, "shadows:1")
		_check(not under._environment.ssao_enabled and not under._sun.shadow_enabled, "which has no shadows to set")
		_press(main, "shadows:0")
		_press(main, "graphics:0")
		await process_frame
		await process_frame
		_check(under.terrain._ground == null and Scenery.in_use() == Scenery.WINTER, "and back, in the scenery that was picked")
		var land := under.terrain.get_child(0)
		_press(main, "graphics:0")
		_check(is_instance_valid(land) and under.terrain.get_child(0) == land, "the same pick again builds nothing")
	_check(paused, "the match is paused all the while")
	main.call("_close_settings_page")
	paused = false
	for i in 10:
		await physics_frame
	main.queue_free()
	await process_frame
	for key: String in saved:
		Progress.set_setting(key, saved[key])
	Scenery.use(Scenery.TROPICAL)


## The Shadows row reaches the match under the menu at once: only High works out an edge that softens with its distance,
## and Low leaves the corners unshaded. The motor pool keeps its edges.
func _shadows(main: Node, under: Game) -> void:
	for i: int in [1, 2, 0]:
		_press(main, "shadows:%d" % i)
		var pick: String = Display.SHADOWS[i]
		_check((under._sun.light_angular_distance > 0.0) == (pick == "high") and under._sun.shadow_blur > 0.0, "%s shadows: the sun's edges" % pick)
		_check(under.seats[0].view.pool._sun.light_angular_distance > 0.0, "%s shadows: the motor pool's" % pick)
		_check(under._environment.ssao_enabled == (pick != "low"), "%s shadows: the shade in corners" % pick)


func _press(main: Node, key: String) -> void:
	var chip := _tagged(main, key)
	_check(chip != null, "Configure → Screen has %s" % key)
	if chip:
		(chip as BaseButton).pressed.emit()


func _tagged(from: Node, key: String) -> Control:
	if from is Control and str(from.get_meta("focus_key", "")) == key and not from.is_queued_for_deletion():
		return from
	for c in from.get_children():
		var hit := _tagged(c, key)
		if hit:
			return hit
	return null


func _dress(look: String) -> void:
	OriginalArt.forced = OriginalArt.ORIGINAL if look == "original" else OriginalArt.OPEN_FIRE
	OriginalArt.use(OriginalArt.wanted())
	Scenery.use(Scenery.TROPICAL if look == "original" else look)


func _relook() -> void:
	game.relook()
	guest["projectiles"].relook(game.fx)
	guest["troops"].relook()
	guest["hazards"].relook(game.fx)


func _begin() -> void:
	game = Game.new()
	root.add_child(game)
	var map := MapGenerator.generate(12, 2)
	for col in 5:  # it has no bridge
		map.set_tile(2 + col, 2, 48)
	game.start({"id": "custom:relook", "name": "Relook", "playerMode": "2player", "level": 0, "path": "", "rfm": map}, Game.Mode.HOTSEAT)
	guest = {"projectiles": Projectiles.new(), "troops": Troops.new(), "hazards": Hazards.new()}
	for n: Node3D in guest.values():
		n.set("remote", true)
		root.add_child(n)
	guest["projectiles"].setup(game.world, game.fx)
	guest["troops"].setup(game.world, guest["projectiles"])
	guest["hazards"].setup(game.world, guest["projectiles"], game.fx, game.turrets, 0)


## A tick of the match, for the guest too. The tank stays as badly hurt as it is.
func _tick() -> void:
	var v := game.seats[0].vehicle
	v.health = v.max_health * 0.2
	await physics_frame
	await process_frame  # what the tick took away is gone
	_to_guest()
	await process_frame


## A round of every kind in the air, a man just shot, and what would be over by now is not: the submarine's missile is on
## its way, the helicopter on the lift, the wreck still there.
func _fire() -> void:
	var v := game.seats[0].vehicle
	var weapons: Array = Projectiles.DEFS.keys()
	for i in weapons.size():
		game.projectiles.spawn({"weapon": weapons[i], "origin": Vector3(v.x, 6.0, v.z), "dir": Vector2(sin(i * 0.5), cos(i * 0.5)), "team": 0, "shooter": v})
	game.troops._spawn(Vector2(v.x + 6, v.z + 9), 1, 0.3)
	game.troops._kill(game.troops._troops[-1])
	game.seats[1].vehicle.rising = Vehicle.RISE_TIME * 0.6
	game.wrecks[0].set_meta("wreck_age", 0.0)
	if game.hazards._drones.is_empty():  # a round can meet one
		game.hazards._spawn_drone(v)
	var missile: Dictionary = game.hazards._sub["missile"]
	if not missile.is_empty():
		missile["pos"] = Vector3(v.x - 90.0, 20.0, v.z + 90.0)
		missile["life"] = 10.0
	await _tick()
	await _tick()
	_check(game.projectiles._shots.size() > 3 and guest["projectiles"]._remote_nodes.size() == game.projectiles._shots.size(), "rounds are in the air, for the guest too")
	_check(not game.hazards._drones.is_empty() and not (game.hazards._sub["missile"] as Dictionary).is_empty() and guest["hazards"]._sub.has("mnode"),
		"a drone, the submarine and its missile are about, for the guest too")
	_check(game.seats[1].vehicle.on_lift() and game.terrain._booms.size() > 0, "a helicopter is on the lift, and there are gates")


func _to_guest() -> void:
	guest["projectiles"].apply_state(game.projectiles.export_state(), DT)
	guest["troops"].apply_state(game.troops.export_state())
	guest["hazards"].apply_state(game.hazards.export_state())


func _set_the_scene() -> void:
	var w := game.world
	game.deploy(game.seats[0], "tank")
	var v := game.seats[0].vehicle
	for i in 200:
		await physics_frame
	# A tank that lies there as a wreck, and the seat's own, badly hurt.
	var wreck := game._spawn_vehicle(game.seats[0], "tank")
	wreck.x += 6.0
	wreck.take_damage(100000.0, true)
	game.seats[0].state = Game.State.DRIVING  # it wasn't the seat's
	for i in 12:
		wreck.tick(DT, {})
	game._add_wreck(wreck, 0.0)
	v.max_health = 1000000.0  # but not to be killed
	var fell := {}
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			var t := w.tile_info(col, row)
			var what := "span" if game.terrain._is_span(col, row) else str(t.get("item"))
			if what in ["palm", "span", "wall", "turret"] or what.begins_with("building"):
				if not fell.has(what) and what != "buildingPaint":
					fell[what] = true
					w._set_stage(col, row, MapWorld.Stage.DESTROYED)
	_check(fell.has("palm") and fell.has("span") and fell.has("wall") and fell.has("turret") and fell.size() > 4, "something of each is down: %s" % [fell.keys()])
	for i in 150:
		await physics_frame  # what falls is down
	game.deploy(game.seats[1], "helicopter")
	var here := Vector2(v.x, v.z)
	for i in 4:
		game.troops._spawn(here + Vector2(6 + i, 6), i % 2, i * 1.1)
	game.hazards._spawn_drone(v)
	game.hazards._sub = {"pos": here + Vector2(-90, 90), "t": Hazards.SUB_SURFACE_TIME + Hazards.SUB_FIRE_DELAY - 0.3, "phase": "surfacing", "target": v, "node": game.hazards._submarine_node(), "missile": {}, "heading": 0.4}
	game.hazards.add_child(game.hazards._sub["node"])
	game.projectiles._add_mine(here + Vector2(3, -12), 1, 1000.0)
	game.projectiles._add_mine(here + Vector2(-3, -12), 1, 0.0)
	for i in 24:
		await _tick()
	game.flags[0]["state"] = "ground"
	game.flags[0]["pos"] = here + Vector2(0, 14)
	game.flags[1]["state"] = "carried"
	game.flags[1]["carrier"] = 0
	for b in game.terrain._booms.values():
		b["open"] = true
		b["angle"] = 0.5


## Everything the match goes by, and what a guest is sent.
func _what_counts() -> Array:
	var gates := []
	for b in game.terrain._booms.values():
		gates.append([b["open"], b["angle"]])
	var pads := []
	for p in game.terrain._pads.values():
		pads.append([p["slide"], p["down"], p["lit"]])
	var flags := game.flags.map(func(f: Dictionary) -> Array: return [f["state"], f["pos"], f["carrier"], f["building"]])
	return [game._snapshot(), game.world.stage.duplicate(), gates, pads, flags, game.wrecks.map(func(w: Vehicle) -> Dictionary: return w.get_state()),
		guest["projectiles"]._remote_nodes.size(), guest["troops"]._troops.size()]


## Every cell, gate and lift against a map laid out in this look from the start.
func _cells(look: String) -> void:
	var fresh := TerrainView.new()
	fresh._broken = game.terrain._broken.duplicate()
	root.add_child(fresh)
	fresh.build(game.world)
	for part in ["_props", "_decks"]:
		var mine: Dictionary = game.terrain.get(part)
		var new: Dictionary = fresh.get(part)
		var same := mine.size() == new.size()
		for i in new:
			same = same and mine.has(i) and mine[i].mesh == new[i].mesh and mine[i].position == new[i].position and mine[i].visible
		_check(same and not new.is_empty(), "%s: the map's %s are what they would be (%d, %d)" % [look, part, mine.size(), new.size()])
	_check(game.terrain._stubs.size() == fresh._stubs.size() and not fresh._stubs.is_empty(), "%s: the broken bridge has its stubs" % look)
	_check(game.terrain._booms.keys() == fresh._booms.keys() and game.terrain._pads.keys() == fresh._pads.keys(), "%s: its gates and lifts are there" % look)
	for b in game.terrain._booms.values():
		var shown: bool = b["px"] > 0 if look == "original" else (b["leaves"][0] as Node3D).scale.x < 0.9
		_check(shown or b["angle"] < 0.1, "%s: a gate is as far open as it was" % look)
	fresh.free()


## No mesh of another look is in sight.
func _nothing_else(look: String) -> void:
	var parts: Array = [game] + guest.values()
	for seat in game.seats:
		var pool := seat.view.pool
		parts += pool._vehicles.values()
		_check((pool._original != null) == (look == "original") and (pool._stage == null) == (look == "original"), "%s: its own bunker, and only that" % look)
	var odd := {}
	for part: Node in parts:
		for c in part.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi.mesh == null or mi.mesh == OriginalArt.pit() or mi.mesh.get_surface_count() == 0 or not mi.is_visible_in_tree() or (mi.get_viewport() != game.get_viewport() and part == game):
				continue
			var shader := ""
			var mat := mi.get_active_material(0)
			if mat is ShaderMaterial:
				shader = (mat as ShaderMaterial).shader.resource_path.get_file()
			if shader.begins_with("original_") != (look == "original"):
				odd["%s %s %s %s" % [game.get_path_to(mi), shader, mat, mi.mesh.get_aabb()]] = true
	_check(odd.is_empty(), "%s: nothing of another look in sight: %s" % [look, odd.keys().slice(0, 6)])
	var v := game.seats[0].vehicle
	_check((v._original != null) == (look == "original") and v._damage_level == (0 if look == "original" else 2), "%s: the tank is its own, and as battered" % look)
	_check((game.get_node_or_null("Sky") == null) == (look == "original") and game.track_marks.visible == (look != "original"), "%s: clouds and tracks only in Open Fire's" % look)
	_check(game._sun.shadow_enabled == (look != "original"), "%s: the sun works out shadows only where there are any" % look)


## What is drawn, part by part: the box of every mesh in sight and where it is, but for what sways by the clock or lies as
## it fell.
func _picture() -> Dictionary:
	var out := {}
	var parts := {"the land": game.terrain, "the rounds and mines": game.projectiles, "the guns": game.turrets, "the soldiers": game.troops, "the hazards": game.hazards,
		"a guest's rounds": guest["projectiles"], "a guest's soldiers": guest["troops"], "a guest's hazards": guest["hazards"]}
	for i in 2:
		parts["vehicle %d" % i] = game.seats[i].vehicle
		parts["flag %d" % i] = game.flags[i]["node"]
		parts["pool %d" % i] = game.seats[i].view.pool
	for part: String in parts:
		var sways: bool = part.contains("hazards") or part.begins_with("flag")
		var seen: Array[String] = []
		for c in [parts[part]] + (parts[part] as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi and mi.mesh and mi.visible:
				var box := mi.mesh.get_aabb()
				seen.append("%s %s %s" % [box.position.snappedf(0.01), box.size.snappedf(0.01), Vector3.ZERO if sways else mi.global_position.snappedf(0.05)] if not part.contains("soldiers") else "a mesh")
		seen.sort()
		out[part] = seen
	return out
