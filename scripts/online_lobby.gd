## Online roster and round setup (`Main`'s child, named identically for RPC routing).
## Initial larger matches start when filled; subsequent rounds require readiness and the host's Start.
class_name OnlineLobby
extends Node

## The main menu (`Main`), which draws the screens and starts the match.
var main
## Host: number of players; zero outside an online lobby.
var sides := 0
## Host: peer id -> {"slot", "name", "color" (a `TeamPalette.PRESETS` index, -1 for not picked yet)}.
var guests := {}
## For `Main._start`: local slot, names, colours, settings, round and the host's peer slots.
var match_info := {}
var _ready_peers := {}
var _list: VBoxContainer  # host: who is in
var _named := false  # guest: the host has this player's name
var team_mode := false
var war_mode := false
var host_team := -1
var team_colours := [-1, -1]
var between_rounds := false
var round_id := 0
var revision := 0
var returned := {}
var player_ready := {}
var next_entry := {}
var roster: Array = []
var local_slot := 0
var setup := {}
var host_colour := -1
var locked := false
var session_id := ""
var member_keys := {}
var recovering := {}

const LOCKED_MESSAGE := "This lobby has already started. Only its original players can reconnect. Ask the host to create a new lobby."


## How many sides `entry`'s map is for (the shipped maps are all for two).
static func sides_of(entry: Dictionary) -> int:
	if entry.has("war"):
		return 4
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
	war_mode = false
	host_team = -1
	team_colours = [-1, -1]
	between_rounds = false
	round_id = 0
	revision = 0
	returned.clear()
	player_ready.clear()
	next_entry = {}
	roster = []
	local_slot = 0
	setup = {}
	host_colour = -1
	locked = false
	session_id = ""
	member_keys.clear()
	recovering.clear()


func issue_member(id: int, slot: int) -> bool:
	var key := Crypto.new().generate_random_bytes(32)
	if key.size() != 32:
		push_error("Could not create a private lobby recovery key.")
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return false
	member_keys[slot] = key
	main.net_membership.rpc_id(id, session_id, slot, key)
	return true


func authenticate(id: int, info: Dictionary, challenge: String) -> String:
	if not locked:
		return ""
	var slot := auth_slot(info)
	if info.get("session", "") != session_id or not member_keys.has(slot):
		return LOCKED_MESSAGE
	var old := -1
	for peer: int in guests:
		if guests[peer]["slot"] == slot:
			old = peer
			break
	if old < 0 or guests[old].get("left", false):
		return LOCKED_MESSAGE
	var proof := str(info.get("proof", ""))
	var expected := Crypto.new().hmac_digest(HashingContext.HASH_SHA256, member_keys[slot],
		("%s:%d:%s" % [session_id, slot, challenge]).to_utf8_buffer()).hex_encode()
	if challenge == "" or not Crypto.new().constant_time_compare(expected.to_utf8_buffer(), proof.to_utf8_buffer()):
		return LOCKED_MESSAGE
	if (guests[old].get("connected", true) and old != id) or recovering.values().has(slot):
		return "Your player is still connected. Reconnecting when the old connection times out."
	recovering[id] = slot
	return ""


static func auth_slot(info: Dictionary) -> int:
	var value: Variant = info.get("slot", -1)
	if not (value is int or value is float) or not is_finite(float(value)) or value < 1 or value > 3:
		return -1
	return int(value) if float(value) == floorf(float(value)) else -1


func resume_member(id: int) -> void:
	var slot: int = recovering[id]
	recovering.erase(id)
	var old: int = -1
	for peer: int in guests:
		if guests[peer]["slot"] == slot:
			old = peer
			break
	if old < 0 or not member_keys.has(slot) or guests[old].get("left", false):
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	var member: Dictionary = guests[old]
	guests.erase(old)
	guests[id] = member
	member["connected"] = true
	if returned.erase(old):
		returned[id] = true
	player_ready.erase(old)
	_ready_peers.erase(old)
	if member.get("ready_revision", -1) == revision and member.get("was_ready", false):
		player_ready[id] = true
	if main._game:
		main._game.peer_slots.erase(old)
		main._game.peer_slots[id] = slot
		if id not in main._game.online_waiting:
			main._game.online_waiting.append(id)
		main._game.suspend_player(slot)
	_send()
	main._recover_member(id)


## Host: the lobby screen opens for `entry`; `parent` takes the list of players.
func open(entry: Dictionary, parent: VBoxContainer) -> void:
	sides = sides_of(entry)
	war_mode = entry.has("war")
	team_mode = war_mode or (sides == 4 and bool(entry.get("team_mode", false)))
	if war_mode:
		host_team = int(entry["war"]["teams"][0])
		team_colours = TeamPalette.saved().slice(0, 2)
	if sides <= 2:
		sides = 0
		return
	_list = VBoxContainer.new()
	parent.add_child(_list)
	_show_players(_list, _players())
	main._set_status(_waiting(), Kit.AMBER)


## Host: somebody connected.
func join(id: int) -> void:
	if locked:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	if guests.size() >= sides - 1:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	var slot := 1
	while guests.values().any(func(g: Dictionary) -> bool: return g["slot"] == slot):
		slot += 1
	guests[id] = {"slot": slot, "name": "Player %d" % (slot + 1), "color": -1, "team": -1, "connected": true}
	if not issue_member(id, slot):
		guests.erase(id)
		return
	_send()


## Host: somebody left, in the lobby or in the match.
func leave(id: int, explicit := false) -> void:
	if locked and guests.has(id):
		var member: Dictionary = guests[id]
		member["connected"] = false
		member["was_ready"] = bool(player_ready.get(id, false))
		member["ready_revision"] = revision
		player_ready.erase(id)
		_ready_peers.erase(id)
		if main._game:
			main._game.peer_slots.erase(id)
			main._game.suspend_player(member["slot"])
			if explicit:
				main._game.drop_player(member["slot"])
			_check_ready()
		if explicit:
			member["left"] = true
			member_keys.erase(member["slot"])
			invalidate()
		_send()
		return
	var existed := guests.has(id)
	var removed_slot: int = guests.get(id, {}).get("slot", -1)
	if main._game:
		var slot: int = main._game.peer_slots.get(id, -1)
		main._game.peer_slots.erase(id)
		guests.erase(id)
		if slot > 0:
			main._game.drop_player(slot)
			_check_ready()
	else:
		guests.erase(id)
	if existed:
		member_keys.erase(removed_slot)
		returned.erase(id)
		player_ready.erase(id)
		_ready_peers.erase(id)
		invalidate()
		if between_rounds or main._game == null:
			_send()


## Whether `index` can be `id`'s colour: a real one that neither the host nor another guest has.
func free_colour(id: int, index: int) -> bool:
	if team_mode:
		var team: int = host_team if id == 1 else int(guests.get(id, {}).get("team", -1))
		return team in [0, 1] and index >= 0 and index < TeamPalette.PRESETS.size() and index != team_colours[1 - team]
	if index < 0 or index >= TeamPalette.PRESETS.size() or index == (host_colour if host_colour >= 0 else TeamPalette.saved()[0]):
		return false
	return not guests.keys().any(func(other: int) -> bool: return other != id and guests[other]["color"] == index)


## Host: a guest's name and pick (-1: just the name). A colour that's gone leaves the guest's as it was; the list
## sent back shows it greyed out.
func pick(id: int, index: int, player_name: String) -> void:
	if between_rounds:
		invalidate()
	if team_mode and id == 1:
		if free_colour(id, index):
			team_colours[host_team] = index
		_send()
		if not war_mode and not between_rounds and can_begin():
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
	if not war_mode and not between_rounds and can_begin():
		_begin()


func can_begin() -> bool:
	if war_mode:
		return host_team in [0, 1] and guests.size() <= 3 and guests.values().all(func(g: Dictionary) -> bool:
			return g.get("team", -1) in [0, 1] and g.get("connected", true) and not g.get("left", false))
	if guests.size() != sides - 1 or not guests.values().all(func(g: Dictionary) -> bool: return g["color"] >= 0):
		return false
	if not guests.values().all(func(g: Dictionary) -> bool: return g.get("connected", true) and not g.get("left", false)):
		return false
	if team_mode and not OnlineMatch.valid_teams(_players().map(func(p: Dictionary) -> int: return int(p.get("team", -1)))):
		return false
	return not between_rounds or (not next_entry.is_empty() and returned.size() == sides and player_ready.size() == sides
		and player_ready.values().all(func(on: bool) -> bool: return on))


func free_team(slot: int, choice: int) -> bool:
	if war_mode:
		return choice in [0, 1]
	return choice in [0, 1] and _players().filter(func(p: Dictionary) -> bool:
		return p["slot"] != slot and p.get("team", -1) == choice).size() < 2


func pick_team(id: int, choice: int) -> void:
	if not team_mode or (main._game != null and not between_rounds) or (id != 1 and not guests.has(id)):
		return
	var slot: int = 0 if id == 1 else guests[id]["slot"]
	if free_team(slot, choice):
		if between_rounds:
			invalidate()
		if id == 1:
			host_team = choice
			if team_colours[choice] < 0:
				var preferred: int = TeamPalette.saved()[0]
				team_colours[choice] = preferred if preferred != team_colours[1 - choice] else (preferred + 1) % TeamPalette.PRESETS.size()
		else:
			guests[id]["team"] = choice
	_send()
	if not war_mode and not between_rounds and can_begin():
		_begin()


@rpc("any_peer", "call_remote", "reliable")
func net_team(choice: int) -> void:
	if multiplayer.is_server():
		pick_team(multiplayer.get_remote_sender_id(), choice)


@rpc("any_peer", "call_remote", "reliable")
func net_pick(index: int, player_name: String) -> void:
	if multiplayer.is_server() and sides >= 2 and (main._game == null or between_rounds):
		pick(multiplayer.get_remote_sender_id(), index, player_name)


## Guest: who is in and which colours they have; `slot` is this player's seat.
@rpc("authority", "call_remote", "reliable")
func net_lobby(count: int, players: Array, slot: int, teams: bool = false, waiting: bool = false,
		version: int = 0, settings: Dictionary = {}, readies: Dictionary = {}, epoch: int = 0) -> void:
	if main._closing:
		return
	if epoch < round_id or (waiting and version < revision):
		return
	if main._beacon:
		main._beacon.queue_free()
		main._beacon = null
	sides = count
	war_mode = bool(settings.get("war", false))
	team_mode = teams and (count == 4 or war_mode)
	roster = players
	local_slot = slot
	revision = version
	setup = settings
	locked = bool(settings.get("locked", locked))
	player_ready = readies
	round_id = epoch
	if waiting:
		between_rounds = true
	if not _named:
		_named = true
		var wanted := int(main._args["color"]) if main._args.has("color") else -1
		net_pick.rpc_id(1, wanted, Progress.player_name(0))
	if main._game:
		return
	if waiting:
		if not is_instance_valid(main._screen) or not main._screen.has_meta("online_hof"):
			main._show_persistent_lobby()
	else:
		_show_guest(players, slot)


func _players() -> Array:
	if team_mode:
		for g: Dictionary in guests.values():
			g["color"] = team_colours[g["team"]] if g["team"] in [0, 1] else -1
	var out := [{"slot": 0, "name": Progress.player_name(0),
		"color": (team_colours[host_team] if host_team >= 0 else -1) if team_mode else (host_colour if host_colour >= 0 else TeamPalette.saved()[0]), "team": host_team}]
	out.append_array(guests.values())
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["slot"] < b["slot"])
	return out


func _waiting() -> String:
	if war_mode:
		return "War · %d of 4 humans. Choose either team; the host starts when ready." % (guests.size() + 1)
	if guests.size() < sides - 1:
		return "Waiting for players · %d of %d in…" % [guests.size() + 1, sides]
	if team_mode:
		return "Choose teams and shared team colours · two players per team · friendly fire on."
	return "Everyone is in. Waiting for colour picks…"


func _send() -> void:
	var players := _players()
	for p: Dictionary in players:
		var peer: int = 1 if p["slot"] == 0 else guests.find_key(p)
		p["ready"] = bool(player_ready.get(peer, false))
		p["returned"] = returned.has(peer)
	roster = players
	setup = {"map": str(next_entry.get("name", "Host chooses the next map")),
		"fog": bool(Progress.setting("online_fog_of_war", true)), "ceasefire": int(Progress.setting("ceasefire_min", 0)),
		"selected": not next_entry.is_empty(), "description": str(next_entry.get("kind", "")), "locked": locked, "war": war_mode}
	for id: int in guests:
		if guests[id].get("connected", true):
			net_lobby.rpc_id(id, sides, players, guests[id]["slot"], team_mode, between_rounds, revision, setup, player_ready, round_id)
	if between_rounds:
		if main._game == null and is_instance_valid(main._screen) and main._screen.has_meta("persistent_lobby"):
			main._show_persistent_lobby()
		return
	if is_instance_valid(_list):
		_show_players(_list, players)
	main._set_status(_waiting(), Kit.AMBER)
	if war_mode and is_instance_valid(main._war_start):
		main._war_start.set_disabled_state(not can_begin())


func _show_players(parent: VBoxContainer, players: Array) -> void:
	for c in parent.get_children():
		parent.remove_child(c)
		c.queue_free()
	parent.add_child(MenuParts.caption("Players · %d of %d" % [players.size(), sides], 16))
	for p: Dictionary in players:
		var colour: String = "choosing a colour…" if p["color"] < 0 else str(TeamPalette.PRESETS[p["color"]]["name"])
		if team_mode:
			colour += " · " + ("choose team" if p.get("team", -1) < 0 else ("Team A" if p["team"] == 0 else "Team B"))
		var cells := [MenuParts.line(str(p["name"]), 17), MenuParts.line(colour, 17)]
		if between_rounds:
			var state := "Left" if p.get("left", false) else ("Reconnecting" if not p.get("connected", true) else
				("Ready" if p.get("ready", false) else ("Not ready" if p.get("returned", false) else "Results")))
			cells.append(MenuParts.line(state, 17))
		parent.add_child(MenuParts.table_row(cells, [1.1, 1.1, 0.6] if between_rounds else [1.4, 1.0], false, 4))
	if team_mode and multiplayer.is_server():
		_team_choices(parent, players, 0, true)
		_colour_choices(parent, players, 0, true)


func _team_choices(parent: VBoxContainer, players: Array, slot: int, host: bool) -> void:
	parent.add_child(MenuParts.caption("Your team · friendly fire off" if war_mode else "Your team · friendly fire on", 16))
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
		choices.get_child(i).disabled = not war_mode and count >= 2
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
	if war_mode:
		var sorted := guests.keys()
		sorted.sort_custom(func(a: int, b: int) -> bool: return guests[a]["slot"] < guests[b]["slot"])
		for i in sorted.size():
			var peer: int = sorted[i]
			if guests[peer]["slot"] != i + 1:
				member_keys.erase(guests[peer]["slot"])
				guests[peer]["slot"] = i + 1
				if not issue_member(peer, i + 1):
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
	if between_rounds:
		entry = next_entry
	if war_mode:
		entry = entry.duplicate(true)
		entry["war"]["teams"] = _players().map(func(p: Dictionary) -> int: return int(p["team"]))
		colors = team_colours.duplicate()
		match_info["colors"] = colors
	elif team_mode:
		var teams := _players().map(func(p: Dictionary) -> int: return int(p["team"]))
		var shared := OnlineMatch.shared_map(entry["rfm"], teams)
		if shared == null:
			main._set_status("Could not create the shared-team bases.", Kit.AMBER)
			return
		entry = entry.duplicate()
		entry["rfm"] = shared
		match_info["teams"] = teams
	var bytes: PackedByteArray = main._map_bytes(entry)
	if RfmMap.parse(bytes) == null:
		main._set_status("The selected map could not be loaded. Choose another map.", Kit.AMBER)
		return
	next_entry = {}
	round_id += 1
	locked = true
	between_rounds = false
	returned.clear()
	player_ready.clear()
	_ready_peers.clear()
	host_colour = colors[0]
	var payload: Dictionary = OnlineMatch.quest_payload(entry, bytes) if main._quest_tabletop else OnlineMatch.payload(entry, bytes)
	payload["fog_of_war"] = fog
	payload["round"] = round_id
	payload["ceasefire_min"] = int(Progress.setting("ceasefire_min", 0))
	match_info["round"] = round_id
	for id: int in guests:
		main.rpc_id(id, "net_begin", payload, Progress.player_name(0), colors, FollowCamera.style_wanted(),
			{"slot": guests[id]["slot"], "names": names, "fog": fog, "teams": match_info.get("teams", []), "round": round_id})
	main._stop_radio()
	main._pending_map = {}
	main._start(entry, Game.Mode.HOST)
	if war_mode:
		_check_ready()


## Host: a guest has the match up; it gets under way once they all have.
func client_ready(id: int, epoch: int = 0) -> void:
	if epoch != round_id or not guests.has(id) or not guests[id].get("connected", true):
		return
	if main._game:
		main._game.online_waiting.erase(id)
		main._game.suspend_player(guests[id]["slot"], false)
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
					game.rpc_id(id, "net_cell", col, row, s, false, round_id)
	game.net_ready = true


func adopt_two(id: int, colors: Array) -> bool:
	sides = 2
	host_colour = colors[0]
	guests[id] = {"slot": 1, "name": "Player 2", "color": colors[1], "team": -1}
	if not issue_member(id, 1):
		guests.erase(id)
		return false
	locked = true
	round_id = 1
	match_info = {"slot": 0, "names": [Progress.player_name(0), "Player 2"], "colors": colors,
		"fog": bool(Progress.setting("online_fog_of_war", true)), "peer_slots": {id: 1}, "round": round_id}
	return true


func invalidate() -> void:
	if between_rounds:
		revision += 1
		player_ready.clear()


func choose_map(entry: Dictionary) -> void:
	if not multiplayer.is_server() or not between_rounds or sides_of(entry) != sides \
			or bool(entry.get("team_mode", false)) != team_mode:
		main._set_status("Choose a map for this lobby's player count and match mode.", Kit.AMBER)
		return
	next_entry = entry.duplicate()
	invalidate()
	_send()


func return_to_lobby() -> void:
	if multiplayer.is_server():
		accept_return(1, round_id)
	else:
		net_return.rpc_id(1, round_id)


func accept_return(id: int, epoch: int) -> void:
	var game: Game = main._game if main._game != null else main._retired_game
	if epoch != round_id or game == null or game.result < 0 or (id != 1 and not guests.has(id)):
		return
	if not between_rounds:
		game._to_client("net_round_end", [game.result, game._win_reason])
		between_rounds = true
		invalidate()
	if id != 1:
		game.online_waiting.append(id)
	returned[id] = true
	if id == 1:
		main._retire_online_match()
		main._show_persistent_lobby()
	else:
		net_enter_lobby.rpc_id(id, round_id)
	_send()


@rpc("any_peer", "call_remote", "reliable")
func net_return(epoch: int) -> void:
	if multiplayer.is_server():
		accept_return(multiplayer.get_remote_sender_id(), epoch)


@rpc("authority", "call_remote", "reliable")
func net_enter_lobby(epoch: int) -> void:
	if epoch != round_id:
		return
	between_rounds = true
	main._retire_online_match()
	main._show_persistent_lobby()


func set_ready(id: int, on: bool, version: int) -> void:
	if not between_rounds or version != revision or not returned.has(id) or next_entry.is_empty():
		return
	player_ready[id] = on
	_send()


@rpc("any_peer", "call_remote", "reliable")
func net_ready(on: bool, version: int, epoch: int) -> void:
	if multiplayer.is_server() and epoch == round_id:
		set_ready(multiplayer.get_remote_sender_id(), on, version)


@rpc("any_peer", "call_remote", "reliable")
func net_leave() -> void:
	if multiplayer.is_server():
		leave(multiplayer.get_remote_sender_id(), true)
