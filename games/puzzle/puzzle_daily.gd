extends RefCounted
## The daily puzzle: one per calendar day, the same for every player, rotating between
## Murlan, Crazy Eights and Old Maid. Saved under puzzle/: last (date of the last solve),
## streak, best, paid (date the coin reward was paid).

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const PuzzleMurlan = preload("res://games/puzzle/puzzle_murlan.gd")
const PuzzleEights = preload("res://games/puzzle/puzzle_eights.gd")
const PuzzleMaid = preload("res://games/puzzle/puzzle_maid.gd")
const TYPES := ["murlan", "eights", "maid"]
const REWARD := 40
const HINT_COST := 20


static func today() -> String:
	return Time.get_date_string_from_system()


static func seed_for(date: String) -> int:
	return hash("lan-card-room-puzzle-" + date)


static func day_index(date: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(date + "T00:00:00") / 86400.0)


static func type_for(date: String) -> String:
	return TYPES[posmod(day_index(date), TYPES.size())]


static func module_for(type: String) -> Variant:
	match type:
		"eights": return PuzzleEights
		"maid": return PuzzleMaid
	return PuzzleMurlan


## The puzzle of a day (deterministic from the date) or of any seed and type.
static func puzzle_for(date: String) -> Dictionary:
	return generate(type_for(date), seed_for(date))


static func generate(type: String, seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var p: Dictionary = module_for(type).generate(rng)
	p["seed"] = seed
	return p


static func solved_today() -> bool:
	return String(SaveData.value("puzzle", "last", "")) == today()


## Days in a row with a solved puzzle, counting today or yesterday.
static func streak() -> int:
	var last := String(SaveData.value("puzzle", "last", ""))
	if last != today() and last != _yesterday():
		return 0
	return int(SaveData.value("puzzle", "streak", 0))


static func best_streak() -> int:
	return maxi(int(SaveData.value("puzzle", "best", 0)), streak())


## Record a solve. The first solve of the day pays REWARD coins and extends the streak.
## Returns {first, reward, streak}.
static func record_solved() -> Dictionary:
	var date := today()
	var first := String(SaveData.value("puzzle", "last", "")) != date
	var reward := 0
	if first:
		var run := streak() + 1
		SaveData.store("puzzle", "streak", run)
		SaveData.store("puzzle", "best", maxi(run, int(SaveData.value("puzzle", "best", 0))))
		SaveData.store("puzzle", "last", date)
		load("res://ui/missions.gd").note("puzzle")
		load("res://ui/xp.gd").add(40)
	if String(SaveData.value("puzzle", "paid", "")) != date:
		SaveData.store("puzzle", "paid", date)
		Coins.add(REWARD)
		reward = REWARD
	return {"first": first, "reward": reward, "streak": streak()}


## Pay for a hint. False (and nothing spent) when the player has too few coins.
static func buy_hint() -> bool:
	return Coins.spend(HINT_COST)


static func _yesterday() -> String:
	var unix := Time.get_unix_time_from_datetime_string(today() + "T12:00:00") - 86400
	return Time.get_date_string_from_unix_time(int(unix))
