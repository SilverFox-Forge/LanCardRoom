extends RefCounted
## Daily missions: three a day, picked from POOL with a seed made from the date (so they are
## the same all day and on every device). Progress comes from small hooks:
## Missions.note_game (Coins.reward_round), note("reaction"), note("star3"), note("puzzle"),
## note("bomb"). Each finished mission is claimed for coins and XP; claiming all three opens
## the mission chest. Finishing the chest every day for 7 days in a row pays a streak bonus.
## Saved under missions/: date, ids, p0..p2 (progress), c0..c2 (claimed), chest, streak, last, best.

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const Xp = preload("res://ui/xp.gd")
const COUNT := 3
const CHEST_COINS := 150
const CHEST_XP := 80
const STREAK_DAYS := 7
const STREAK_COINS := 300
## [id, text, event, target, coins, xp]
const POOL := [
	["play3", "Play 3 games", "game", 3, 30, 25],
	["play5", "Play 5 games", "game", 5, 50, 40],
	["win1", "Win a game", "win", 1, 30, 25],
	["win_fish", "Win a game of Go Fish", "win_fish", 1, 40, 30],
	["win_eights", "Win a Crazy Eights round", "win_eights", 1, 40, 30],
	["win_murlan", "Win a Murlan round", "win_murlan", 1, 40, 30],
	["win_maid", "Win an Old Maid round", "win_maid", 1, 40, 30],
	["bomb", "Play a bomb in Murlan", "bomb", 1, 40, 30],
	["star3", "Finish a journey level with 3 stars", "star3", 1, 60, 50],
	["react2", "Send 2 reactions", "reaction", 2, 25, 20],
	["puzzle", "Solve the daily puzzle", "puzzle", 1, 50, 40],
	["lan", "Play a LAN game", "lan", 1, 40, 30],
]


static func today() -> String:
	return Time.get_date_string_from_system()


static func _yesterday() -> String:
	var unix := Time.get_unix_time_from_datetime_string(today() + "T12:00:00") - 86400
	return Time.get_date_string_from_unix_time(unix)


## The mission ids for a date: shuffled with a date seed, one per event, play missions first.
static func ids_for(date: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(date)
	var order: Array = range(POOL.size())
	for index in range(order.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var held: int = order[index]
		order[index] = order[other]
		order[other] = held
	var picked: Array = []
	var events := {}
	for index: int in order:
		var event: String = POOL[index][2]
		if events.has(event):
			continue
		events[event] = true
		picked.append(POOL[index][0])
		if picked.size() == COUNT:
			break
	return picked


static func _info(id: String) -> Array:
	for entry: Array in POOL:
		if entry[0] == id:
			return entry
	return POOL[0]


## Start a new day's missions when the date changed.
static func _ensure() -> void:
	if String(SaveData.value("missions", "date", "")) == today():
		return
	SaveData.store("missions", "date", today())
	SaveData.store("missions", "ids", ids_for(today()))
	for index in range(COUNT):
		SaveData.store("missions", "p%d" % index, 0)
		SaveData.store("missions", "c%d" % index, false)
	SaveData.store("missions", "chest", false)


## Today's missions: [{index, id, text, target, progress, coins, xp, done, claimed}].
static func today_list() -> Array[Dictionary]:
	_ensure()
	var list: Array[Dictionary] = []
	var ids: Array = SaveData.value("missions", "ids", [])
	for index in range(mini(COUNT, ids.size())):
		var info := _info(String(ids[index]))
		var progress := mini(int(SaveData.value("missions", "p%d" % index, 0)), int(info[3]))
		list.append({"index": index, "id": info[0], "text": info[1], "target": info[3], "progress": progress,
			"coins": info[4], "xp": info[5], "done": progress >= int(info[3]),
			"claimed": bool(SaveData.value("missions", "c%d" % index, false))})
	return list


## Count progress for an event ("game", "win", "bomb", "reaction", "star3", "puzzle", "lan"...).
static func note(event: String, amount := 1) -> void:
	_ensure()
	var ids: Array = SaveData.value("missions", "ids", [])
	var done_now: Array[String] = []
	for index in range(mini(COUNT, ids.size())):
		var info := _info(String(ids[index]))
		if info[2] != event:
			continue
		var key := "p%d" % index
		var before := int(SaveData.value("missions", key, 0))
		if before >= int(info[3]):
			continue
		SaveData.store("missions", key, before + amount)
		if before + amount >= int(info[3]):
			done_now.append(info[1])
	for text in done_now:
		_toast("Mission done: %s" % text)


## One finished round. mode is a Profile mode ("solo", "daily", "lan", "eights", "fish", "murlan").
static func note_game(mode: String, won: bool) -> void:
	note("game")
	if won:
		note("win")
		note("win_" + _game_of(mode))
	if mode == "lan":
		note("lan")


static func _game_of(mode: String) -> String:
	return mode if mode in ["eights", "fish", "murlan"] else "maid"


## Claim mission index. Returns {coins, xp} or {} when it is not claimable.
static func claim(index: int) -> Dictionary:
	for mission in today_list():
		if mission.index == index and mission.done and not mission.claimed:
			SaveData.store("missions", "c%d" % index, true)
			Coins.add(int(mission.coins))
			Xp.add(int(mission.xp))
			return {"coins": mission.coins, "xp": mission.xp}
	return {}


static func all_claimed() -> bool:
	var list := today_list()
	for mission in list:
		if not mission.claimed:
			return false
	return not list.is_empty()


static func chest_ready() -> bool:
	return all_claimed() and not bool(SaveData.value("missions", "chest", false))


static func chest_opened() -> bool:
	_ensure()
	return bool(SaveData.value("missions", "chest", false))


## Open the mission chest. Returns {coins, xp, streak, bonus (coins), pack (bool)} or {}.
static func claim_chest() -> Dictionary:
	if not chest_ready():
		return {}
	SaveData.store("missions", "chest", true)
	var run := streak_now() + 1 if String(SaveData.value("missions", "last", "")) == _yesterday() else 1
	SaveData.store("missions", "last", today())
	SaveData.store("missions", "streak", run)
	SaveData.store("missions", "best", maxi(run, int(SaveData.value("missions", "best", 0))))
	var reward := {"coins": CHEST_COINS, "xp": CHEST_XP, "streak": run, "bonus": 0, "pack": false}
	if run % STREAK_DAYS == 0:
		reward.bonus = STREAK_COINS
		reward.pack = true
		load("res://ui/packs.gd").add_free(1)
	Coins.add(int(reward.coins) + int(reward.bonus))
	Xp.add(int(reward.xp))
	return reward


## Days in a row the chest was opened, still counting if the last was yesterday.
static func streak_now() -> int:
	var last := String(SaveData.value("missions", "last", ""))
	if last == today() or last == _yesterday():
		return int(SaveData.value("missions", "streak", 0))
	return 0


static func best_streak() -> int:
	return maxi(int(SaveData.value("missions", "best", 0)), streak_now())


## Things waiting to be claimed (finished missions and the chest), for the red dot.
static func claimable() -> int:
	var count := 0
	for mission in today_list():
		if mission.done and not mission.claimed:
			count += 1
	if chest_ready():
		count += 1
	return count


static func _toast(message: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var toast := tree.root.get_node_or_null("Toast") if tree != null else null
	if toast != null:
		toast.say(message)
