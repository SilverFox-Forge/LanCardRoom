extends "res://games/journey/journey_def.gd"
## Murlan journey: 15 levels in 3 worlds, same format as the Crazy Eights and Go Fish journeys.
## Murlan seats 2-4 players, so a level has 1-3 bots. Place 1 is first out; the Murlan (last
## player with cards) is last place and earns 0 stars. Level 15 is a best-of-3 against King Howl.
## The rule options are flags the Murlan session must really apply (see rule_options):
## - "bombs": "none" (no bomb of any kind) or "jokers" (only the pair of Jokers is a bomb).
## - "first_out": the round ends the moment one player is out; the winner is first out.
## - "speed": bots use the Fast pace.  - "hard": bots use Hard difficulty.
## Level 5 has no bomb rule because its boss, Ember, always starts with a bomb (boss_cast.gd).

static var _shared: RefCounted


static func def() -> RefCounted:
	if _shared == null:
		_shared = load("res://games/murlan/murlan_levels.gd").new()
	return _shared


func _init() -> void:
	game = "murlan"
	title = "Murlan Mountains"
	game_name = "Murlan"
	max_bots = 3
	bots_pref = "murlan_bots"
	worlds = [
		{"name": "Village Square", "color": Color("#f2b45a"), "cast": 0},
		{"name": "Mountain Pass", "color": Color("#9fc6d1"), "cast": 3},
		{"name": "Eagle Fortress", "color": Color("#e88a9c"), "cast": 4},
	]
	rows = [
		[1, 1, "normal"], [2, 1, "normal"], [2, 1, "first_out"], [3, 1, "no_bombs"], [3, 1, "normal"],
		[2, 1, "joker_bomb"], [3, 1, "speed"], [3, 1, "first_out"], [3, 1, "no_bombs"], [3, 1, "joker_bomb"],
		[2, 1, "hard"], [3, 1, "speed"], [3, 1, "no_bombs"], [3, 1, "chaos"], [3, 3, "hard"],
	]
	rules = {
		"no_bombs": ["🚫 No bombs", "No bombs: four of a kind and the Jokers cannot be played as bombs."],
		"joker_bomb": ["🃏 Joker bomb only", "Joker bomb only: just the two Jokers together can bomb; four of a kind is an ordinary set."],
		"first_out": ["🏁 Short game", "Short game: the round ends as soon as one player is out, and that player wins!"],
		"speed": ["⚡ Speed", "Speed: the bots play fast!"],
		"hard": ["🎯 Hard bots", "Hard bots: the bots play their sharpest game."],
		"chaos": ["🌪 Chaos", "Chaos: Hard bots, only the Joker bomb, and a short game!"],
	}


func rule_options(rule: String) -> Dictionary:
	match rule:
		"no_bombs":
			return {"bombs": "none"}
		"joker_bomb":
			return {"bombs": "jokers"}
		"first_out":
			return {"first_out": true}
		"speed":
			return {"speed": true}
		"hard":
			return {"hard": true}
		"chaos":
			return {"hard": true, "bombs": "jokers", "first_out": true}
	return {}


func goal_text(level: Dictionary) -> String:
	if level.rounds > 1:
		return "Win at least 2 of %d rounds. Be the first out!" % level.rounds
	return "Be the first to play all your cards!"


func star_rules(level: Dictionary) -> Array:
	if level.rounds > 1:
		return [[2, "Win 2 rounds"], [3, "Win all %d rounds" % level.rounds]]
	if level.bots == 1:
		return [[3, "Win the round"]]
	return [[1, "Don't be the Murlan"], [2, "Finish in the top half"], [3, "Be first out"]]
