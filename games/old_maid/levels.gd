extends RefCounted
## Solo level path. Every level is regular Old Maid; levels change the number of
## opponents, the number of rounds, and an optional time limit for your draws.

const SaveData = preload("res://ui/save_data.gd")

## bots, rounds, seconds per draw (0 = no limit)
const LEVELS := [
	[1, 1, 0], [2, 1, 0], [2, 1, 0], [3, 1, 0], [2, 3, 0],
	[3, 1, 0], [3, 1, 15], [4, 1, 0], [4, 1, 15], [3, 3, 15],
	[4, 1, 12], [5, 1, 0], [5, 1, 12], [5, 1, 10], [4, 3, 12],
	[5, 1, 10], [5, 1, 8], [4, 3, 8], [5, 1, 6], [5, 3, 8],
]
const WORLDS := ["Clover Meadow", "Fountain Steps", "Cloud Isles", "Sky Castle"]


static func count() -> int:
	return LEVELS.size()


static func info(level: int) -> Dictionary:
	var row: Array = LEVELS[clampi(level, 1, LEVELS.size()) - 1]
	return {
		"level": level,
		"bots": row[0],
		"rounds": row[1],
		"turn_limit": row[2],
		"boss": row[1] > 1,
		"world": WORLDS[int((level - 1) / 5.0)],
	}


static func is_unlocked(level: int) -> bool:
	return level == 1 or SaveData.stars(level - 1) > 0


static func goal_text(level: Dictionary) -> String:
	if level.boss:
		return "Stay safe in at least 2 of 3 rounds."
	return "Don't be left holding the Joker."


## Lines of [stars, text] explaining how stars are earned.
static func star_rules(level: Dictionary) -> Array:
	if level.boss:
		return [[2, "Safe in 2 rounds"], [3, "Safe in all 3 rounds"]]
	return [[1, "Stay safe"], [2, "Finish in the top half"], [3, "Get rid of your cards first"]]


## Stars for one regular round. place is 1-based among all players; 0 means you kept the Joker.
static func round_stars(place: int, players: int) -> int:
	if place <= 0:
		return 0
	if place == 1:
		return 3
	return 2 if place <= ceili(players / 2.0) else 1


## Stars for a three-round boss level.
static func boss_stars(safe_rounds: int) -> int:
	if safe_rounds >= 3:
		return 3
	return 2 if safe_rounds == 2 else 0
