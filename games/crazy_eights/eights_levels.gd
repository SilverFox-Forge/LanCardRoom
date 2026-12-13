extends "res://games/journey/journey_def.gd"
## Crazy Eights journey: 15 levels in 3 worlds. Each level picks a rule twist that eights_round.gd
## and eights_session.gd really apply. Level 15 is a best-of-3 against King Howl.
## Stars per round: win 3, top half 2, otherwise 1, last place 0 (a failed level).

static var _shared: RefCounted


static func def() -> RefCounted:
	if _shared == null:
		_shared = load("res://games/crazy_eights/eights_levels.gd").new()
	return _shared


func _init() -> void:
	game = "eights"
	title = "Eights Road"
	game_name = "Crazy Eights"
	bots_pref = "eights_bots"
	worlds = [
		{"name": "Dusty Diner", "color": Color("#f2b45a"), "cast": 0},
		{"name": "Neon Strip", "color": Color("#c98af0"), "cast": 1},
		{"name": "Skyline Roof", "color": Color("#7fd0e8"), "cast": 4},
	]
	rows = [
		[1, 1, "normal"], [2, 1, "normal"], [2, 1, "short_hand"], [3, 1, "normal"], [3, 1, "skip_queens"],
		[3, 1, "draw2"], [3, 1, "speed"], [4, 1, "skip_queens"], [4, 1, "short_hand"], [4, 1, "draw2"],
		[3, 1, "hard"], [4, 1, "draw2"], [5, 1, "speed"], [4, 1, "chaos"], [5, 3, "chaos"],
	]
	rules = {
		"draw2": ["+2 Draw 2s", "Draw 2s: play a 2 and the next player draws 2, unless they answer with a 2 (it stacks)!"],
		"skip_queens": ["♛ Skip Queens", "Skip Queens: playing a Queen skips the next player!"],
		"short_hand": ["✋ Short hand", "Short hand: everyone is dealt just 5 cards."],
		"speed": ["⚡ Speed", "Speed: the bots play fast!"],
		"hard": ["🎯 Hard bots", "Hard bots: the bots play their sharpest game."],
		"chaos": ["🌪 Chaos", "Chaos: Draw 2s, Skip Queens and Hard bots all at once!"],
	}


func rule_options(rule: String) -> Dictionary:
	match rule:
		"draw2":
			return {"draw2": true}
		"skip_queens":
			return {"skip_queens": true}
		"short_hand":
			return {"deal": 5}
		"speed":
			return {"speed": true}
		"hard":
			return {"hard": true}
		"chaos":
			return {"draw2": true, "skip_queens": true, "hard": true}
	return {}


func goal_text(level: Dictionary) -> String:
	if level.rounds > 1:
		return "Win at least 2 of %d rounds. Be first to empty your hand!" % level.rounds
	return "Be the first to empty your hand!"


func star_rules(level: Dictionary) -> Array:
	if level.rounds > 1:
		return [[2, "Win 2 rounds"], [3, "Win all %d rounds" % level.rounds]]
	if level.bots == 1:
		return [[3, "Win the round"]]
	return [[1, "Don't finish last"], [2, "Finish in the top half"], [3, "Win the round"]]
