## What two computers agree on before an online match: the same Open Fire version, and the same map.
##
## Version: both sides send `hello` in Godot's authentication step (SceneMultiplayer `auth_callback`), before any RPC,
## and go on only when the other's matches exactly (`check`). An exact match, because RPCs are numbered by name across
## the whole node, so any change to them between versions would call the wrong one. A game from before this check
## sends nothing there and times out.
##
## Map: the host sends the map itself (`payload`: a .rfm is about 36 KB) with its SHA-256, so the guest plays exactly
## the host's island, even one the guest doesn't have: a map from the editor, or a shipped map from another release of
## the CD. A random map is sent the same way, as its tiles, and not as its seed for the guest to generate from: the
## generator's sums could come out a tile apart on another kind of processor. A custom map is kept in the guest's
## maps folder (`keep`) as "<name> (from <host>)", once per checksum, so it can be played or edited again.
class_name OnlineMatch
extends RefCounted

const GAME := "openfire"
const QUEST_PROTOCOL := 7


static func valid_teams(teams: Array) -> bool:
	return teams.size() == 4 and teams.all(func(t: Variant) -> bool: return t is int and t in [0, 1]) \
		and teams.count(0) == 2 and teams.count(1) == 2


## Keep colour ownership with each team's first player, without duplicating its physical base.
static func shared_map(source: RfmMap, teams: Array) -> RfmMap:
	if not valid_teams(teams):
		push_error("A shared-base match requires two players on each team.")
		return null
	var map := RfmMap.parse(source.to_bytes())
	var world := MapWorld.new()
	world.load_rfm(source)
	map.owners.resize(map.tiles.size())
	map.owners.fill(RfmMap.NO_OWNER)
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			var owner := world.cell_owner(col, row)
			if owner in [0, 1]:
				map.owners[row * MapWorld.COLS + col] = teams.find(owner)
	return map


## This computer's authentication data.
static func hello(quest := false) -> PackedByteArray:
	var info := {"game": GAME, "version": Updater.current_version()}
	if quest:
		info["quest_protocol"] = QUEST_PROTOCOL
	return JSON.stringify(info).to_utf8_buffer()


## "" when the other computer's `hello` matches this one; otherwise why not, for the player.
static func check(data: PackedByteArray, quest := false) -> String:
	var json := JSON.new()
	var other: Variant = json.data if not data.is_empty() and json.parse(data.get_string_from_utf8()) == OK else null
	if not other is Dictionary or other.get("game") != GAME:
		return "The other computer runs an older Open Fire. You both need the same version (you have %s)." % Updater.current_version()
	if quest and other.get("quest_protocol") != QUEST_PROTOCOL:
		return "Quest multiplayer requires the same compatible Quest build on both headsets."
	if not quest and other.has("quest_protocol"):
		return "This game is for Quest builds only. Desktop builds cannot join it."
	var theirs := str(other.get("version", ""))
	if theirs != Updater.current_version():
		return "The other computer runs Open Fire %s and you have %s. You both need the same version." % [theirs, Updater.current_version()]
	return ""


## Shipped PC maps aren't redistributed: Quest peers must already own the matching map locally.
static func quest_payload(entry: Dictionary, bytes: PackedByteArray) -> Dictionary:
	var supplied := not entry.has("rfm") and not str(entry.get("id", "")).begins_with("random:") \
		and not str(entry.get("id", "")).begins_with("custom:")
	var out := payload(entry, PackedByteArray() if supplied else bytes)
	if supplied:
		out["local_map_sha256"] = sha256(bytes)
	return out


## What the host sends for `entry`: its id, name, player mode and level, and (but for a random map) the map's bytes
## and their SHA-256.
static func payload(entry: Dictionary, map_bytes: PackedByteArray) -> Dictionary:
	var out := {"id": str(entry.get("id", "")), "name": str(entry.get("name", "")),
		"playerMode": str(entry.get("playerMode", "2player")), "level": int(entry.get("level", 0))}
	out["players"] = int(entry.get("players", 2))
	out["team_mode"] = bool(entry.get("team_mode", false))
	if entry.has("war"):
		out["war"] = entry["war"]
	if not map_bytes.is_empty():
		out["map"] = map_bytes
		out["sha256"] = sha256(map_bytes)
	return out


## The match entry the guest plays from the host's `payload`: the host's own map when it came with one, {} when its
## bytes don't match their checksum or don't read as a map. Without map bytes the guest finds the map itself, by
## its id (a random map's id holds its seed).
static func entry_from(p: Dictionary) -> Dictionary:
	var entry := {"id": str(p.get("id", "")), "name": str(p.get("name", "")), "playerMode": str(p.get("playerMode", "2player")),
		"level": int(p.get("level", 0)), "path": ""}
	entry["players"] = int(p.get("players", 2))
	entry["team_mode"] = bool(p.get("team_mode", false))
	if p.has("war"):
		if not p["war"] is Dictionary:
			return {}
		entry["war"] = p["war"]
	if not p.has("map"):
		return entry
	var bytes: PackedByteArray = p["map"]
	if sha256(bytes) != str(p.get("sha256", "")):
		return {}
	var m := RfmMap.parse(bytes)
	if m == null:
		return {}
	entry["rfm"] = m
	return entry


## Keeps a custom map the guest was sent in `dir` (the editor's maps folder), unless a map with the same bytes is
## already there. Returns the file written, or "" when it was already there or couldn't be written.
static func keep(bytes: PackedByteArray, title: String, host: String, dir: String) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var digest := sha256(bytes)
	for f in DirAccess.get_files_at(dir):
		if f.to_lower().ends_with(".rfm") and FileAccess.get_sha256(dir.path_join(f)) == digest:
			return ""
	var base := ("%s (from %s)" % [title, host if host.strip_edges() != "" else "the host"]).validate_filename()
	var path := dir.path_join(base + ".rfm")
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s %d.rfm" % [base, n])
		n += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	return path


static func sha256(bytes: PackedByteArray) -> String:
	if bytes.is_empty():
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()
