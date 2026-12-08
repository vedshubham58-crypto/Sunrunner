extends SceneTree
## Game rule checks for CI: godot --headless --path godot -s tests/sim.gd
## (Only uses class_name scripts, no autoloads.)

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: ", what)


func _init() -> void:
	# upgrades
	check(Rules.upgrade_cost(0) == 500 and Rules.upgrade_cost(4) == 8000, "upgrade costs 500..8000")
	check(Rules.upgrade_cost(5) == -1, "level 5 is max")
	check(is_equal_approx(Rules.stat(3, 5), 5.5), "stat with upgrades")
	# ships
	check(Ships.LIST.size() >= 6, "six crafts")
	var prices := Ships.LIST.map(func(s): return s.price)
	check(prices == [0, 6000, 9000, 15000, 22000, 40000], "ship prices")
	for s in Ships.LIST:
		check(Ships.RARITY_COL.has(s.rarity), "rarity colour for " + s.id)
		check(s.stats.size() == 4, "4 stats for " + s.id)
	# worlds: shard milestones and gates
	check(Rules.world_unlocked(0, 0, []), "Coral Dunes always open")
	check(not Rules.world_unlocked(1, 1999, ["dunes"]), "Crystal Sea needs 2k shards")
	check(not Rules.world_unlocked(1, 9000, []), "Crystal Sea needs the Dunes gate")
	check(Rules.world_unlocked(1, 2000, ["dunes"]), "Crystal Sea opens at 2k + gate")
	check(Rules.WORLDS.map(func(w): return w.need) == [0, 2000, 6000, 15000, 30000], "world milestones")
	# sun: a run without shards lasts about a minute, and a continue is about 15 s
	var secs := 1.0 / Rules.drain(3.0, 0.0)
	check(secs > 50.0 and secs < 80.0, "sun lasts ~1 min without shards (%.0f s)" % secs)
	var cont := Rules.CONTINUE_SUN / Rules.drain(3.0, 0.0)
	check(cont > 13.0 and cont < 20.0, "continue gives ~15 s (%.1f s)" % cont)
	check(Rules.shield_hits(2.0) == 1 and Rules.shield_hits(5.0) == 2, "shield hits")
	check(Rules.speed(5.0, 3000.0) > Rules.speed(3.0, 0.0), "speed grows")
	check(Rules.haven_percent(0, []) == 0 and Rules.haven_percent(10 ** 7, []) == 19 and Rules.haven_percent(9000, ["dunes"]) == 38, "haven: shards light 19 %, each Dawn Gate a district")
	check(Rules.haven_percent(0, ["dunes", "crystal", "canyons", "storm", "sunwell"]) == 100, "haven whole after the Sunwell")
	# ads: never in the first runs, at most 1 in 3
	check(Rules.FIRST_AD_AFTER_RUNS >= 3 and Rules.RUNS_PER_INTERSTITIAL >= 3, "interstitial pacing")
	# every craft builds, with engines and guns
	for s in Ships.LIST:
		var n := Ships.build(s.id)
		check(n.get_meta("engines").size() > 0, "engines on " + s.id)
		check(n.get_meta("guns").size() > 0, "guns on " + s.id)
		n.free()
	if fails == 0:
		print("All Sunrunner rule checks passed")
	quit(1 if fails > 0 else 0)
