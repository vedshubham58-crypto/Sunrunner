extends Node
## Player progress, kept in user://save.json.

const PATH := "user://save.json"

var shards := 0 ## to spend
var total := 0 ## every shard ever collected (unlocks worlds, lights Haven)
var best := 0 ## best distance, metres
var runs := 0
var ship := "ember"
var owned: Array = ["ember"]
var upgrades := {} ## ship id -> [speed, handling, solar, shield] levels
var worlds_done: Array = [] ## worlds whose Dawn Gate you reached
var world := "dunes"
var worlds_announced: Array = ["dunes"] ## worlds whose unlock was already shown
var sound := true
var music := true
var no_ads := false
var free_upgrade_day := "" ## last day the free (reward video) upgrade was used
var intro_seen := false
var res_step := 0 ## auto resolution step (Run.RES_STEPS), settled after each flight
var intro_ver := 0 ## which intro film was last shown (2 = Haven story film)
var runs_since_ad := 0
var tutorial_done := false ## the guided first flight is finished
var graphics := -1 ## graphics level 0 low, 1 medium, 2 high; -1 = not chosen (high)
var review_run := 0 ## run count when Google's rating card was last asked for
var notif_asked := false ## asked for permission to send reminders
var tilt := false ## steer by tilting the phone instead of dragging


func _ready() -> void:
	load_game()


func load_game() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return
	for k in d:
		if k in self and typeof(get(k)) == typeof(d[k]) or (k in self and typeof(get(k)) == TYPE_INT and typeof(d[k]) == TYPE_FLOAT):
			set(k, d[k])
	for id in upgrades:  # JSON numbers come back as floats
		upgrades[id] = upgrades[id].map(func(v): return int(v))
	if not owned.has("ember"):
		owned.append("ember")


func save_game() -> void:
	var d := {}
	for k in ["shards", "total", "best", "runs", "ship", "owned", "upgrades", "worlds_done", "world", "worlds_announced",
			"sound", "music", "no_ads", "free_upgrade_day", "intro_seen", "intro_ver", "res_step", "runs_since_ad", "graphics", "tilt", "tutorial_done", "review_run", "notif_asked"]:
		d[k] = get(k)
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


func add_shards(n: int) -> void:
	shards += n
	total += n


func levels(id: String) -> Array:
	return upgrades.get(id, [0, 0, 0, 0])


## A ship's four stats with upgrades, as floats.
func stats(id: String) -> Array:
	var base: Array = Ships.LIST[Ships.index_of(id)].stats
	var lv := levels(id)
	return [0, 1, 2, 3].map(func(k): return Rules.stat(base[k], lv[k]))


func buy_ship(id: String) -> bool:
	var price: int = Ships.LIST[Ships.index_of(id)].price
	if owned.has(id) or shards < price:
		return false
	shards -= price
	owned.append(id)
	ship = id
	save_game()
	return true


## Pays for and applies the next level of stat [param k]. [param free] skips the price
## (the daily reward-video upgrade).
func upgrade(id: String, k: int, free := false) -> bool:
	var lv := levels(id).duplicate()
	var cost := Rules.upgrade_cost(lv[k])
	if cost < 0 or (not free and shards < cost):
		return false
	if not free:
		shards -= cost
	lv[k] += 1
	upgrades[id] = lv
	save_game()
	return true


static func day_key() -> String:
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0))
	return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + bias * 60)


func free_upgrade_ready() -> bool:
	return free_upgrade_day != day_key()


func reset() -> void:
	for k in ["shards", "total", "best", "runs", "runs_since_ad"]:
		set(k, 0)
	ship = "ember"
	owned = ["ember"]
	upgrades = {}
	worlds_done = []
	world = "dunes"
	worlds_announced = ["dunes"]
	free_upgrade_day = ""
	intro_seen = false
	intro_ver = 0
	tutorial_done = false
