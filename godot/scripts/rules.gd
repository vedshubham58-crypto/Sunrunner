class_name Rules
## Game numbers in one place, so the tests (tests/sim.gd) can check them.

## Shard cost of upgrade level 1..5 for any stat.
const UPGRADE_COST := [500, 1000, 2000, 4000, 8000]
const MAX_LEVEL := 5
const STAT_NAMES := ["SPEED", "HANDLING", "SOLAR", "SHIELD"]

## The five chapters. A world opens when the shard total reaches [code]need[/code]
## AND the Dawn Gate of the world before it was reached once ([code]goal[/code] metres).
const WORLDS := [
	{"id": "dunes", "name": "CORAL DUNES", "district": "Harbour District", "need": 0, "goal": 3000, "ready": true},
	{"id": "crystal", "name": "CRYSTAL SEA", "district": "Glass Market", "need": 2000, "goal": 3500, "ready": true},
	{"id": "canyons", "name": "GLASS CANYONS", "district": "Old Quarter", "need": 6000, "goal": 4000, "ready": false},
	{"id": "storm", "name": "STORM MESAS", "district": "Sky Towers", "need": 15000, "goal": 4500, "ready": false},
	{"id": "sunwell", "name": "THE SUNWELL", "district": "Heartlight", "need": 30000, "goal": 5000, "ready": false},
]

## Sunlight (0..1) given back by one sun shard, and by a continue.
const SHARD_SUN := 0.03
const CONTINUE_SUN := 0.25  # about 15 seconds of flying
## Runs between full-screen ads (never during a run, never in the first runs).
const RUNS_PER_INTERSTITIAL := 3
const FIRST_AD_AFTER_RUNS := 3


## A stat with its upgrades: base 2..5, +0.5 per level, so 2..7.5.
static func stat(base: int, level: int) -> float:
	return base + 0.5 * clampi(level, 0, MAX_LEVEL)


## Cost of the next level, or -1 when maxed.
static func upgrade_cost(level: int) -> int:
	return UPGRADE_COST[level] if level < MAX_LEVEL else -1


## Forward speed in m/s: faster crafts and further runs go quicker.
static func speed(speed_stat: float, dist: float) -> float:
	return 33.0 + speed_stat * 3.0 + minf(dist / 100.0, 30.0)


## How fast steering follows your thumb (higher = snappier).
static func handling(h: float) -> float:
	return 5.0 + h * 1.4


## Sunlight lost per second. Solar cells slow the sunset; long runs speed it up.
static func drain(solar: float, dist: float) -> float:
	return 0.016 * (1.08 - solar * 0.04) * (1.0 + minf(dist / 15000.0, 0.5))


## Hits the hull shield can take before a crash ends the run.
static func shield_hits(shield: float) -> int:
	return int(shield / 2.0)


## Seconds of Flare Dash, and charge gained per second in a Sunbeam lane.
const FLARE_TIME := 2.6
static func flare_rate(ship_id: String) -> float:
	return 0.7 if ship_id == "wraith" else 0.35


static func world_index(id: String) -> int:
	for i in WORLDS.size():
		if WORLDS[i].id == id:
			return i
	return 0


static func world_unlocked(i: int, total: int, done: Array) -> bool:
	if i <= 0:
		return true
	return total >= WORLDS[i].need and done.has(WORLDS[i - 1].id)


## How much of Haven is lit again, 0..100. Haven has five districts: each world's
## Dawn Gate relights one (20 %), and shards bring up to 19 % of the next one, so the
## city is only whole after The Sunwell relights the Heartlight.
static func haven_percent(total: int, done: Array) -> int:
	var d := done.size()
	if d >= WORLDS.size():
		return 100
	return clampi(d * 20 + mini(19, int(total / 500.0)), 0, 99)
