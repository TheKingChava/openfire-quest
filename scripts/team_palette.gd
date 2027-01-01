## Team colour sets players pick from in match setup. Team 0 defaults to brown and team 1 to olive green, as in the
## original. Each set carries every shade a team shows: the matte model paint, the brighter UI tint, the radar's
## walls, turrets and vehicles (all readable on the radar's blue), the radar's exposed-flag icon, the flag cloth and,
## for brown and green, the original's colour on buildings and vehicles (`body`).
## The game reads the sets of the current match through the static functions below; `use()` switches them.
class_name TeamPalette
extends RefCounted

const PRESETS := [
	{"name": "Brown", "paint": Color(0.42, 0.29, 0.17), "ui": Color(0.86, 0.6, 0.32), "wall": Color("be8a5d"),
		"turret": Color("e1ae8c"), "vehicle": Color("f0d1c3"), "flag": Color8(252, 106, 0), "cloth": Color(0.52, 0.28, 0.1),
		"body": Color("874d30")},
	{"name": "Green", "paint": Color(0.4, 0.46, 0.24), "ui": Color(0.52, 0.72, 0.36), "wall": Color("3c9a0b"),
		"turret": Color("77dc30"), "vehicle": Color("7eff5e"), "flag": Color.WHITE, "cloth": Color(0.2, 0.55, 0.15),
		"body": Color("446b11")},
	{"name": "Gold", "paint": Color("a07a24"), "ui": Color(1.0, 0.82, 0.3), "wall": Color("d9a91c"),
		"turret": Color("f2cc55"), "vehicle": Color("fff1b0"), "flag": Color("ffe14d"), "cloth": Color(0.85, 0.64, 0.12)},
	{"name": "Blue", "paint": Color(0.2, 0.28, 0.46), "ui": Color(0.48, 0.64, 0.96), "wall": Color("6ec8ff"),
		"turret": Color("a8e0ff"), "vehicle": Color("e0f6ff"), "flag": Color("00f0ff"), "cloth": Color(0.15, 0.3, 0.72)},
	{"name": "Red", "paint": Color("a2362f"), "ui": Color(0.93, 0.42, 0.37), "wall": Color("d0463c"),
		"turret": Color("f07a6e"), "vehicle": Color("ffb8ad"), "flag": Color("ff2a2a"), "cloth": Color(0.72, 0.12, 0.1)},
	{"name": "Pink", "paint": Color("b0507e"), "ui": Color(0.96, 0.56, 0.76), "wall": Color("e0609e"),
		"turret": Color("f09ac4"), "vehicle": Color("ffd6ea"), "flag": Color("ffd23f"), "cloth": Color(0.85, 0.3, 0.55)},
	{"name": "Black", "paint": Color(0.16, 0.17, 0.18), "ui": Color(0.66, 0.67, 0.7), "wall": Color("2a2c30"),
		"turret": Color("5c6068"), "vehicle": Color("b4bac4"), "flag": Color("c84dff"), "cloth": Color(0.11, 0.11, 0.12)},
	{"name": "Purple", "paint": Color(0.36, 0.22, 0.46), "ui": Color(0.76, 0.56, 0.96), "wall": Color("a463e0"),
		"turret": Color("c99af0"), "vehicle": Color("f0dcff"), "flag": Color("ff4dff"), "cloth": Color(0.46, 0.18, 0.64)},
]
## Preset index per team when nobody has picked: brown, green.
const DEFAULT := [0, 1]
const LOCAL_SETTING := "quest_local_colour"

static var _chosen: Array = DEFAULT.duplicate()


static func preset(team: int) -> Dictionary:
	return PRESETS[index(team)]


## The preset a team plays in: its pick, or, for a third or fourth side nobody picked for, the next colour not taken.
static func index(team: int) -> int:
	if team >= 0 and team < _chosen.size():
		return _chosen[team]
	if team < _chosen.size():
		return _chosen[0]
	var taken := _chosen.duplicate()
	var out := 0
	for extra in team - _chosen.size() + 1:
		for i in [2, 3, 4, 5, 6, 7, 0, 1]:
			if not i in taken:
				out = i
				break
		taken.append(out)
	return out


static func paint(team: int) -> Color:
	return preset(team)["paint"]


static func ui(team: int) -> Color:
	return preset(team)["ui"]


## The team colour on buildings and vehicles: the original's own ramps for brown and green (their mid shades), the
## model paint for the other sets.
static func body(team: int) -> Color:
	return preset(team).get("body", paint(team))


static func wall(team: int) -> Color:
	return preset(team)["wall"]


static func turret(team: int) -> Color:
	return preset(team)["turret"]


static func vehicle(team: int) -> Color:
	return preset(team)["vehicle"]


static func flag(team: int) -> Color:
	return preset(team)["flag"]


static func cloth(team: int) -> Color:
	return preset(team)["cloth"]


static func team_name(team: int) -> String:
	return preset(team)["name"]


## The preset indices in play, [team 0, team 1] (and teams 2 and 3 where they picked).
static func chosen() -> Array:
	return _chosen.duplicate()


## `choice`: preset indices [team 0, team 1], or up to four of them. Anything invalid or a clash falls back to the
## defaults. Team meshes are cached by team number, so they are dropped when the colours change.
static func use(choice: Array, teams: Array = []) -> void:
	var next := sanitize(choice, teams)
	if next == _chosen:
		return
	_chosen = next
	Models.forget_meshes()
	Troops.forget_meshes()
	Projectiles.forget_meshes()


static func sanitize(choice: Array, teams: Array = []) -> Array:
	if not teams.is_empty():
		if not OnlineMatch.valid_teams(teams) or choice.size() != 4:
			return DEFAULT.duplicate()
		var pair := [choice[teams.find(0)], choice[teams.find(1)]]
		if sanitize(pair) != pair:
			return DEFAULT.duplicate()
		for i in 4:
			if choice[i] != pair[teams[i]]:
				return DEFAULT.duplicate()
		return choice.duplicate()
	if choice.size() < 2 or choice.size() > 4:
		return DEFAULT.duplicate()
	var out := []
	for v in choice:
		if not (v is int or v is float) or int(v) < 0 or int(v) >= PRESETS.size() or int(v) in out:
			return DEFAULT.duplicate()
		out.append(int(v))
	return out


## The players' saved picks, [player 1, player 2].
static func saved() -> Array:
	return sanitize(Progress.setting("team_colors", DEFAULT) as Array).slice(0, 2)


static func local_index() -> int:
	var picked := int(Progress.setting(LOCAL_SETTING, DEFAULT[0]))
	return picked if picked >= 0 and picked < PRESETS.size() and picked != DEFAULT[1] else DEFAULT[0]


static func local_colors() -> Array:
	return [local_index(), DEFAULT[1]]


static func save_local(index: int) -> void:
	if index < 0 or index >= PRESETS.size() or index == DEFAULT[1]:
		push_warning("That colour is unavailable for a local Quest match.")
		return
	Progress.set_setting(LOCAL_SETTING, index)
	use(local_colors())


## Training's colours: your pick, and the island's defences in the original green (brown if you took green). Training
## shows only your own colour, so player 2's pick from other modes never shows up there.
static func training() -> Array:
	var p1: int = saved()[0]
	return [p1, DEFAULT[1] if p1 != DEFAULT[1] else DEFAULT[0]]


## Save `slot`'s pick. Taking the other player's colour swaps the two, so the sides never match.
static func save(slot: int, index: int) -> void:
	var picks := saved()
	var other := 1 - slot
	if picks[other] == index:
		picks[other] = picks[slot]
	picks[slot] = index
	Progress.set_setting("team_colors", picks)
	use(picks)
