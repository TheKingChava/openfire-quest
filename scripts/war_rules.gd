## Authoritative War roster, finite team fleets and deployment reservations.
class_name WarRules
extends RefCounted

const TARGETS := [20, 35, 40, 50]
const MAP_NAMES := ["Small", "Medium", "Large", "War-sized"]
const KINDS := ["jeep", "tank", "asv", "helicopter"]
const SPAWNS := 10
const OBJECTIVES := 3
const COOLDOWN := 5.0

var preset := 0
var roster: Array[Dictionary] = []
var fleets: Array[Dictionary] = []
var initial_fleets: Array[Dictionary] = []
var points: Array = []
var destroyed := [0, 0]


func configure(choice: int, human_teams: Array, seed_value: int) -> bool:
	if choice < 0 or choice >= TARGETS.size() or human_teams.is_empty() or human_teams.size() > 4 \
			or not human_teams.all(func(t: Variant) -> bool: return t is int and t in [0, 1]):
		push_error("Invalid War preset or human teams.")
		return false
	preset = choice
	roster.clear()
	fleets.clear()
	initial_fleets.clear()
	points.clear()
	destroyed = [0, 0]
	var counts := [0, 0]
	for team: int in human_teams:
		roster.append({"team": team, "bot": false})
		counts[team] += 1
	for team in 2:
		for i in TARGETS[preset] - counts[team]:
			roster.append({"team": team, "bot": true})
		var fleet := {}
		var total: int = TARGETS[preset] * 3
		for kind in KINDS:
			fleet[kind] = total / KINDS.size()
		# Both sides receive the same remainder; the seed rotates which types get it.
		for i in total % KINDS.size():
			fleet[KINDS[posmod(seed_value + i, KINDS.size())]] += 1
		fleets.append(fleet)
		initial_fleets.append(fleet.duplicate())
		var spawn_points := []
		for i in SPAWNS:
			spawn_points.append({"unit": -1, "ready": 0.0})
		points.append(spawn_points)
	return true


func available(team: int, point: int, unit: int, now: float) -> bool:
	if team not in [0, 1] or point < 0 or point >= SPAWNS:
		return false
	if unit < 0 or unit >= roster.size() or roster[unit]["team"] != team:
		return false
	var state: Dictionary = points[team][point]
	return (state["unit"] == -1 or state["unit"] == unit) and now >= float(state["ready"])


func reserve(team: int, point: int, unit: int, kind: String, now: float) -> bool:
	if not available(team, point, unit, now) or int(fleets[team].get(kind, 0)) <= 0:
		return false
	fleets[team][kind] -= 1
	points[team][point]["unit"] = unit
	points[team][point]["ready"] = now + COOLDOWN
	return true


func release(unit: int) -> void:
	for team_points: Array in points:
		for point: Dictionary in team_points:
			if point["unit"] == unit:
				point["unit"] = -1


func remaining(team: int) -> int:
	var count := 0
	for kind in KINDS:
		count += int(fleets[team][kind])
	return count


func winner(live: Array, returned_by: int = -1) -> int:
	if returned_by in [0, 1]:
		return returned_by
	for team in 2:
		if destroyed[1 - team] == OBJECTIVES or (remaining(1 - team) == 0 and int(live[1 - team]) == 0):
			return team
	return -1
