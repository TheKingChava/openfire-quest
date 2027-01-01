## The lobby of a three or four player online match (`Main`'s child, named the same on every computer: its RPCs go by
## the path). Every joining player picks a colour; one somebody else has is greyed out, and the host settles two
## picking the same (the first one in has it). The match starts by itself once every seat is taken and coloured.
## Two-player matches don't come through here.
class_name OnlineLobby
extends Node

## The main menu (`Main`), which draws the screens and starts the match.
var main
## Host: how many sides the map being hosted has; 0 when this isn't a three or four player game.
var sides := 0
## Host: peer id -> {"slot", "name", "color" (a `TeamPalette.PRESETS` index, -1 for not picked yet)}.
var guests := {}
## For `Main._start`: the match's "slot", "names", "colors", "fog" and the host's "peer_slots". Empty for two players.
var match_info := {}
var _ready_peers := {}
var _list: VBoxContainer  # host: who is in
var _named := false  # guest: the host has this player's name
var team_mode := false
var host_team := -1
var team_colours := [-1, -1]


## How many sides `entry`'s map is for (the shipped maps are all for two).
static func sides_of(entry: Dictionary) -> int:
	if bool(entry.get("team_mode", false)) and int(entry.get("players", 2)) == 4:
		return 4
	return (entry["rfm"] as RfmMap).sides() if entry.get("rfm") != null else 2


func reset() -> void:
	sides = 0
	guests.clear()
	match_info = {}
	_ready_peers.clear()
	_named = false
	team_mode = false
	host_team = -1
	team_colours = [-1, -1]


## Host: the lobby screen opens for `entry`; `parent` takes the list of players.
func open(entry: Dictionary, parent: VBoxContainer) -> void:
	sides = sides_of(entry)
	team_mode = sides == 4 and bool(entry.get("team_mode", false))
	if sides <= 2:
		sides = 0
		return
	_list = VBoxContainer.new()
	parent.add_child(_list)
	_show_players(_list, _players())
	main._set_status(_waiting(), Kit.AMBER)


## Host: somebody connected.
func join(id: int) -> void:
	if guests.size() >= sides - 1:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	var slot := 1
	while guests.values().any(func(g: Dictionary) -> bool: return g["slot"] == slot):
		slot += 1
	guests[id] = {"slot": slot, "name": "Player %d" % (slot + 1), "color": -1, "team": -1}
	_send()


## Host: somebody left, in the lobby or in the match.
func leave(id: int) -> void:
	if main._game:
		var slot: int = main._game.peer_slots.get(id, -1)
		main._game.peer_slots.erase(id)
		guests.erase(id)
		if slot > 0:
			main._game.drop_player(slot)
			_check_ready()
	elif guests.erase(id):
		_send()


## Whether `index` can be `id`'s colour: a real one that neither the host nor another guest has.
func free_colour(id: int, index: int) -> bool:
	if team_mode:
		var team: int = host_team if id == 1 else int(guests.get(id, {}).get("team", -1))
		return team in [0, 1] and index >= 0 and index < TeamPalette.PRESETS.size() and index != team_colours[1 - team]
	if index < 0 or index >= TeamPalette.PRESETS.size() or index == TeamPalette.saved()[0]:
		return false
	return not guests.keys().any(func(other: int) -> bool: return other != id and guests[other]["color"] == index)


## Host: a guest's name and pick (-1: just the name). A colour that's gone leaves the guest's as it was; the list
## sent back shows it greyed out.
func pick(id: int, index: int, player_name: String) -> void:
	if team_mode and id == 1:
		if free_colour(id, index):
			team_colours[host_team] = index
		_send()
		if can_begin():
			_begin()
		return
	if not guests.has(id):
		return
	var clean := player_name.strip_edges().left(16)
	if clean != "":
		guests[id]["name"] = clean
	if free_colour(id, index):
		if team_mode:
			team_colours[int(guests[id]["team"])] = index
		else:
			guests[id]["color"] = index
	_send()
	if can_begin():
		_begin()


func can_begin() -> bool:
	if guests.size() != sides - 1 or not guests.values().all(func(g: Dictionary) -> bool: return g["color"] >= 0):
		return false
	return not team_mode or OnlineMatch.valid_teams(_players().map(func(p: Dictionary) -> int: return int(p.get("team", -1))))


func free_team(slot: int, choice: int) -> bool:
	return choice in [0, 1] and _players().filter(func(p: Dictionary) -> bool:
		return p["slot"] != slot and p.get("team", -1) == choice).size() < 2


func pick_team(id: int, choice: int) -> void:
	if not team_mode or main._game or (id != 1 and not guests.has(id)):
		return
	var slot: int = 0 if id == 1 else guests[id]["slot"]
	if free_team(slot, choice):
		if id == 1:
			host_team = choice
			if team_colours[choice] < 0:
				var preferred: int = TeamPalette.saved()[0]
				team_colours[choice] = preferred if preferred != team_colours[1 - choice] else (preferred + 1) % TeamPalette.PRESETS.size()
		else:
			guests[id]["team"] = choice
	_send()
	if can_begin():
		_begin()


@rpc("any_peer", "call_remote", "reliable")
func net_team(choice: int) -> void:
	if multiplayer.is_server():
		pick_team(multiplayer.get_remote_sender_id(), choice)


@rpc("any_peer", "call_remote", "reliable")
func net_pick(index: int, player_name: String) -> void:
	if multiplayer.is_server() and sides > 2 and not main._game:
		pick(multiplayer.get_remote_sender_id(), index, player_name)


## Guest: who is in and which colours they have; `slot` is this player's seat.
@rpc("authority", "call_remote", "reliable")
func net_lobby(count: int, players: Array, slot: int, teams: bool = false) -> void:
	if main._game:
		return
	if main._beacon:
		main._beacon.queue_free()
		main._beacon = null
	sides = count
	team_mode = teams and count == 4
	if not _named:
		_named = true
		var wanted := int(main._args["color"]) if main._args.has("color") else -1
		net_pick.rpc_id(1, wanted, Progress.player_name(0))
	_show_guest(players, slot)


func _players() -> Array:
	if team_mode:
		for g: Dictionary in guests.values():
			g["color"] = team_colours[g["team"]] if g["team"] in [0, 1] else -1
	var out := [{"slot": 0, "name": Progress.player_name(0),
		"color": (team_colours[host_team] if host_team >= 0 else -1) if team_mode else TeamPalette.saved()[0], "team": host_team}]
	out.append_array(guests.values())
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["slot"] < b["slot"])
	return out


func _waiting() -> String:
	if guests.size() < sides - 1:
		return "Waiting for players · %d of %d in…" % [guests.size() + 1, sides]
	if team_mode:
		return "Choose teams and shared team colours · two players per team · friendly fire on."
	return "Everyone is in. Waiting for colour picks…"


func _send() -> void:
	var players := _players()
	for id: int in guests:
		net_lobby.rpc_id(id, sides, players, guests[id]["slot"], team_mode)
	if is_instance_valid(_list):
		_show_players(_list, players)
	main._set_status(_waiting(), Kit.AMBER)


func _show_players(parent: VBoxContainer, players: Array) -> void:
	for c in parent.get_children():
		parent.remove_child(c)
		c.queue_free()
	parent.add_child(MenuParts.caption("Players · %d of %d" % [players.size(), sides], 16))
	for p: Dictionary in players:
		var colour: String = "choosing a colour…" if p["color"] < 0 else str(TeamPalette.PRESETS[p["color"]]["name"])
		if team_mode:
			colour += " · " + ("choose team" if p.get("team", -1) < 0 else ("Team A" if p["team"] == 0 else "Team B"))
		parent.add_child(MenuParts.table_row([MenuParts.line(str(p["name"]), 17), MenuParts.line(colour, 17)], [1.4, 1.0], false, 4))
	if team_mode and multiplayer.is_server():
		_team_choices(parent, players, 0, true)
		_colour_choices(parent, players, 0, true)


func _team_choices(parent: VBoxContainer, players: Array, slot: int, host: bool) -> void:
	parent.add_child(MenuParts.caption("Your team · friendly fire on", 16))
	var mine := -1
	for p: Dictionary in players:
		if p["slot"] == slot:
			mine = int(p.get("team", -1))
	var choices := MenuParts.chips(["Team A", "Team B"], mine, func(i: int) -> void:
		if host:
			pick_team(1, i)
		else:
			net_team.rpc_id(1, i), 18, "lobby-team")
	for i in 2:
		var count := players.filter(func(p: Dictionary) -> bool:
			return p["slot"] != slot and p.get("team", -1) == i).size()
		choices.get_child(i).disabled = count >= 2
	parent.add_child(choices)


func _show_guest(players: Array, slot: int) -> void:
	var parts: Array = main._online_frame(1, "How it links", main._show_new_game)
	var radio: VBoxContainer = parts[0]
	radio.add_child(Kit.heading("Lobby · %d players" % sides, 24))
	var list := VBoxContainer.new()
	radio.add_child(list)
	_show_players(list, players)
	if team_mode:
		_team_choices(radio, players, slot, false)
	radio.add_child(main._gap(12))
	_colour_choices(radio, players, slot, false)


func _colour_choices(radio: VBoxContainer, players: Array, slot: int, host: bool) -> void:
	radio.add_child(MenuParts.caption("Your team's colour" if team_mode else "Your colour", 16))
	var taken := {}
	var mine := -1
	var my_team := -1
	for p: Dictionary in players:
		if p["slot"] == slot:
			my_team = int(p.get("team", -1))
	for p: Dictionary in players:
		if p["slot"] == slot:
			mine = p["color"]
		elif p["color"] >= 0 and (not team_mode or p.get("team", -1) != my_team):
			taken[p["color"]] = ("Team A" if p["team"] == 0 else "Team B") if team_mode else p["name"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	radio.add_child(row)
	var group := ButtonGroup.new()
	var first: Chip
	for i in TeamPalette.PRESETS.size():
		var preset: Dictionary = TeamPalette.PRESETS[i]
		var c := Chip.new("", 16)
		c.name = "Colour%d" % i
		c.swatch = (preset["paint"] as Color).lightened(0.15)
		c.custom_minimum_size = Vector2(48, 48)
		c.button_group = group
		c.button_pressed = i == mine
		c.tooltip_text = str(preset["name"])
		MenuParts.named(c, str(preset["name"]))
		if taken.has(i) or (team_mode and my_team < 0):
			c.disabled = true
			c.focus_mode = Control.FOCUS_NONE
			c.tooltip_text = "%s · taken by %s" % [preset["name"], taken[i]] if taken.has(i) else "Choose your team first"
		else:
			if first == null or i == mine:
				first = c
			c.pressed.connect(func() -> void:
				if host:
					pick(1, i, Progress.player_name(0))
				else:
					net_pick.rpc_id(1, i, Progress.player_name(0)))
		row.add_child(c)
	radio.add_child(main._gap(8))
	var status := "Choose your team first." if team_mode and my_team < 0 else ("Pick a colour. Greyed ones are taken." if mine < 0 \
			else "%s · waiting for the others…" % TeamPalette.PRESETS[mine]["name"])
	radio.add_child(Kit.text(status, 18, Kit.TEXT))
	if not host:
		main._focus(first)


## Host: everyone is in and coloured.
func _begin() -> void:
	if not can_begin():
		return
	var colors := []
	var names := []
	var peer_slots := {}
	for p: Dictionary in _players():
		colors.append(p["color"])
		names.append(p["name"])
	for id: int in guests:
		peer_slots[id] = guests[id]["slot"]
	var fog := bool(Progress.setting("online_fog_of_war", true))
	match_info = {"slot": 0, "names": names, "colors": colors, "fog": fog, "peer_slots": peer_slots}
	var entry: Dictionary = main._pending_map
	if team_mode:
		var teams := _players().map(func(p: Dictionary) -> int: return int(p["team"]))
		var shared := OnlineMatch.shared_map(entry["rfm"], teams)
		if shared == null:
			main._set_status("Could not create the shared-team bases.", Kit.AMBER)
			return
		entry = entry.duplicate()
		entry["rfm"] = shared
		match_info["teams"] = teams
	var bytes: PackedByteArray = main._map_bytes(entry)
	var payload: Dictionary = OnlineMatch.quest_payload(entry, bytes) if main._quest_tabletop else OnlineMatch.payload(entry, bytes)
	payload["fog_of_war"] = fog
	for id: int in guests:
		main.rpc_id(id, "net_begin", payload, Progress.player_name(0), colors, FollowCamera.style_wanted(),
			{"slot": guests[id]["slot"], "names": names, "fog": fog, "teams": match_info.get("teams", [])})
	main._stop_radio()
	multiplayer.multiplayer_peer.refuse_new_connections = true
	main._pending_map = {}
	main._start(entry, Game.Mode.HOST)


## Host: a guest has the match up; it gets under way once they all have.
func client_ready(id: int) -> void:
	_ready_peers[id] = true
	_check_ready()


func _check_ready() -> void:
	var game: Game = main._game
	if game == null or game.net_ready or not game.peer_slots.keys().all(func(id: int) -> bool: return _ready_peers.has(id)):
		return
	# Cells destroyed while the others were still loading.
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			var s := game.world.cell_stage(col, row)
			if s != MapWorld.Stage.INTACT:
				for id: int in game.peer_slots:
					game.rpc_id(id, "net_cell", col, row, s, false)
	game.net_ready = true
