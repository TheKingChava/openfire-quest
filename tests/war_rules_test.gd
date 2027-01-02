extends SceneTree

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	for preset in 4:
		for humans in [[0], [1], [0, 1], [1, 1, 1, 1], [0, 0, 1, 1]]:
			var rules := WarRules.new()
			check(rules.configure(preset, humans, 13), "Valid War configuration")
			for team in 2:
				check(rules.roster.filter(func(p: Dictionary) -> bool: return p["team"] == team).size() == WarRules.TARGETS[preset], "Exact field roster")
				check(rules.remaining(team) == WarRules.TARGETS[preset] * 3, "Exact finite fleet")
				var counts: Array = rules.fleets[team].values()
				check(int(counts.max()) - int(counts.min()) <= 1, "Even type distribution")
			check(rules.fleets[0] == rules.fleets[1], "Fair remainder for both sides")
			check(rules.roster.filter(func(p: Dictionary) -> bool: return not p["bot"]).size() == humans.size(), "Humans replace bots")
	var rules := WarRules.new()
	rules.configure(0, [0], 0)
	check(rules.reserve(0, 0, 0, "tank", 0.0), "First reservation")
	check(not rules.reserve(0, 0, 1, "tank", 0.0), "Exclusive reservation")
	check(rules.reserve(1, 0, 20, "tank", 0.0), "Team-specific points")
	check(not rules.reserve(1, 1, 2, "tank", 0.0), "Enemy spawn cannot be selected")
	rules.release(0)
	check(not rules.available(0, 0, 1, 4.999), "Five-second cooldown retained after vacating")
	check(rules.available(0, 0, 1, 5.0), "Available at exactly five seconds")
	rules.fleets[0]["jeep"] = 0
	check(not rules.reserve(0, 1, 3, "jeep", 6.0), "Empty vehicle type rejected")
	check(rules.points[0][1]["unit"] == -1, "Failed pick does not reserve point")
	rules.destroyed[1] = 2
	check(rules.winner([20, 20]) == -1, "Two objectives do not win")
	rules.destroyed[1] = 3
	check(rules.winner([20, 20]) == 0, "Three objectives win")
	rules.destroyed[1] = 0
	check(rules.winner([20, 20], 1) == 1, "Any flag return wins")
	for kind in WarRules.KINDS:
		rules.fleets[1][kind] = 0
	check(rules.winner([20, 1]) == -1, "Empty reserve with live vehicle is not elimination")
	check(rules.winner([20, 0]) == 0, "Empty reserve and no live units wins")
	print("War rules: ", failures, " failures")
	quit(1 if failures else 0)
