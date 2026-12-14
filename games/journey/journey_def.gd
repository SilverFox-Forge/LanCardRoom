extends RefCounted
## A journey: the data behind one game's level map. Subclasses (eights_levels.gd,
## fish_levels.gd, murlan_levels.gd) fill in the fields in _init and say how stars are earned.
## Stars are saved as levels/<game>_<level> (SaveData.game_stars), so SaveData.total_stars()
## counts every journey. Old Maid has its own older levels.gd and keeps bare level numbers.

const SaveData = preload("res://ui/save_data.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const BossCast = preload("res://games/journey/boss_cast.gd")

## Save key prefix, e.g. "eights".
var game := ""
var title := ""
## Name shown on the map's Quick play bar and in toasts.
var game_name := ""
## Fewest bots quick play allows (Blackjack may play the dealer alone).
var min_bots := 1
var max_bots := 5
## Prefs key that remembers the quick-play bot count.
var bots_pref := ""
## Worlds of five levels: {name, color, cast} where cast indexes Bots.WORLD_CAST.
var worlds: Array[Dictionary] = []
## Rows of [bots, rounds, rule]. Every fifth level is a boss; rounds above 1 means best of rounds.
var rows: Array = []
## rule -> [badge, one-line explanation].
var rules: Dictionary = {}


func count() -> int:
	return rows.size()


func info(level: int) -> Dictionary:
	var index := clampi(level, 1, rows.size())
	var row: Array = rows[index - 1]
	var world := clampi(int((index - 1) / 5.0), 0, worlds.size() - 1)
	return {
		"level": index, "bots": row[0], "rounds": row[1], "rule": row[2],
		"boss": row[1] > 1 or index % 5 == 0, "world": worlds[world].name, "world_index": world,
		"game": game, "options": rule_options(row[2]),
	}


## What a rule changes in the game. Subclasses return the option flags their session reads.
func rule_options(_rule: String) -> Dictionary:
	return {}


func is_unlocked(level: int) -> bool:
	return level == 1 or stars(level - 1) > 0


func stars(level: int) -> int:
	return SaveData.game_stars(game, level)


func record_stars(level: int, earned: int) -> bool:
	return SaveData.record_game_stars(game, level, earned)


func next_level() -> int:
	return SaveData.next_game_level(game, rows.size())


func total_stars() -> int:
	var total := 0
	for level in range(1, rows.size() + 1):
		total += stars(level)
	return total


func rule_badge(rule: String) -> String:
	return rules[rule][0] if rules.has(rule) else ""


func rule_text(rule: String) -> String:
	return rules[rule][1] if rules.has(rule) else ""


func goal_text(level: Dictionary) -> String:
	if level.boss and level.rounds > 1:
		return "Win at least 2 of %d rounds." % level.rounds
	return "Win the round!" if level.boss else "Finish in a good place."


## Lines of [stars, text] explaining how stars are earned.
func star_rules(level: Dictionary) -> Array:
	if level.rounds > 1:
		return [[2, "Win 2 rounds"], [3, "Win all %d rounds" % level.rounds]]
	return [[1, "Don't finish last"], [2, "Finish in the top half"], [3, "Win"]]


## Stars for one regular round. place is 1-based among players; 0 = failed.
## Win 3, last 0, top half 2, otherwise 1. A tie for the win counts as a win (place 1).
func round_stars(place: int, players: int) -> int:
	if place == 1:
		return 3
	if place <= 0 or place >= players:
		return 0
	return 2 if place <= ceili(players / 2.0) else 1


## Stars for a best-of-rounds boss level.
func boss_stars(wins: int, rounds: int) -> int:
	if wins >= rounds:
		return 3
	return 2 if wins >= rounds - 1 else 0


## The opponents of a level: its world's residents rotated so neighbours differ; the last
## level is led by King Howl. Boss levels seat their boss (games/journey/boss_cast.gd).
func opponents(level: int, bot_count: int) -> Array:
	return BossCast.place(game, clampi(level, 1, rows.size()), _residents(level, bot_count))


func _residents(level: int, bot_count: int) -> Array:
	var index := clampi(level, 1, rows.size())
	var available := Bots.available()
	if index >= rows.size() and available.has(Bots.BOSS):
		var team := _residents(index - 1, bot_count - 1).filter(func(bot: String) -> bool: return bot != Bots.BOSS)
		return ([Bots.BOSS] + team).slice(0, bot_count)
	var world := clampi(int((index - 1) / 5.0), 0, worlds.size() - 1)
	var pool: Array = Bots.WORLD_CAST[worlds[world].cast].filter(func(bot: String) -> bool: return available.has(bot))
	if pool.size() < bot_count:
		pool = Bots.CLASSIC.duplicate()
	var start := (index - 1) % pool.size()
	var picked := []
	for step in range(bot_count):
		picked.append(pool[(start + step) % pool.size()])
	return picked


func saved_bots() -> int:
	return clampi(int(SaveData.value("prefs", bots_pref, 3)), min_bots, max_bots)
