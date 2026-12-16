extends RefCounted
## Solo level path. Every level is regular Old Maid; levels change the number of
## opponents, the number of rounds, and an optional time limit for your draws.

const SaveData = preload("res://ui/save_data.gd")

## bots, rounds, seconds per draw (0 = no limit), rule
const LEVELS := [
	[1, 1, 0, "normal"], [2, 1, 0, "normal"], [2, 1, 0, "normal"], [3, 1, 0, "normal"], [2, 3, 0, "normal"],
	[3, 1, 0, "no_shuffle"], [3, 1, 15, "normal"], [4, 1, 0, "reverse"], [4, 1, 10, "speed"], [3, 3, 15, "normal"],
	[4, 1, 12, "normal"], [5, 1, 0, "reverse"], [5, 1, 12, "no_shuffle"], [5, 1, 10, "normal"], [4, 3, 12, "no_shuffle"],
	[5, 1, 10, "reverse"], [5, 1, 6, "speed"], [4, 3, 8, "normal"], [5, 1, 6, "no_shuffle"], [5, 3, 8, "speed"],
	[5, 1, 8, "normal"], [5, 1, 8, "reverse"], [5, 1, 6, "no_shuffle"], [5, 1, 5, "speed"], [5, 3, 6, "normal"],
]
const WORLDS := ["Clover Meadow", "Fountain Steps", "Cloud Isles", "Sky Castle", "Starlight Summit"]
## Badge text and one-line explanation for each rule.
const RULES := {
	"reverse": ["🔄 Reverse", "Reverse: whoever ends with the Joker wins the round!"],
	"speed": ["⚡ Speed", "Speed: the bots play fast and your time is short!"],
	"no_shuffle": ["🔒 No shuffle", "No shuffle: nobody may rearrange their cards!"],
}


static func count() -> int:
	return LEVELS.size()


static func info(level: int) -> Dictionary:
	var row: Array = LEVELS[clampi(level, 1, LEVELS.size()) - 1]
	return {
		"level": level,
		"bots": row[0],
		"rounds": row[1],
		"turn_limit": row[2],
		"rule": row[3],
		"boss": row[1] > 1,
		"world": WORLDS[clampi(int((level - 1) / 5.0), 0, WORLDS.size() - 1)],
	}


static func is_unlocked(level: int) -> bool:
	return level == 1 or SaveData.stars(level - 1) > 0


static func goal_text(level: Dictionary) -> String:
	var reverse: bool = level.get("rule", "normal") == "reverse"
	if level.boss:
		return "End with the Joker in at least 2 of 3 rounds." if reverse else "Stay safe in at least 2 of 3 rounds."
	return "Be the one left holding the Joker!" if reverse else "Don't be left holding the Joker."


static func rule_badge(rule: String) -> String:
	return RULES[rule][0] if RULES.has(rule) else ""


static func rule_text(rule: String) -> String:
	return RULES[rule][1] if RULES.has(rule) else ""


## Lines of [stars, text] explaining how stars are earned.
static func star_rules(level: Dictionary) -> Array:
	var reverse: bool = level.get("rule", "normal") == "reverse"
	if level.boss:
		if reverse:
			return [[2, "Joker in 2 rounds"], [3, "Joker in all 3 rounds"]]
		return [[2, "Safe in 2 rounds"], [3, "Safe in all 3 rounds"]]
	if reverse:
		return [[1, "Finish safe"], [2, "Be the last one out"], [3, "End holding the Joker"]]
	return [[1, "Stay safe"], [2, "Finish in the top half"], [3, "Get rid of your cards first"]]


## Stars for one regular round. place is 1-based among all players; 0 means you kept the Joker.
## In a reverse level the Joker holder wins: 3 stars, the last player out 2, anyone else 1.
static func round_stars(place: int, players: int, rule := "normal") -> int:
	if rule == "reverse":
		if place <= 0:
			return 3
		return 2 if place >= players - 1 else 1
	if place <= 0:
		return 0
	if place == 1:
		return 3
	return 2 if place <= ceili(players / 2.0) else 1


## Did a round count as a win? (Safe normally; holding the Joker in reverse.)
static func round_won(kept_joker: bool, rule: String) -> bool:
	return kept_joker if rule == "reverse" else not kept_joker


## Stars for a three-round boss level.
static func boss_stars(safe_rounds: int) -> int:
	if safe_rounds >= 3:
		return 3
	return 2 if safe_rounds == 2 else 0
