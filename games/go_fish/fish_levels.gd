extends "res://games/journey/journey_def.gd"
## Go Fish journey: 15 levels in 3 worlds. Each level picks a rule twist that fish_round.gd and
## fish_session.gd really apply. Level 15 is a best-of-3 against King Howl.
## Stars per round: most books 3 (a shared win counts), top half 2, otherwise 1, fewest books 0.

static var _shared: RefCounted


static func def() -> RefCounted:
	if _shared == null:
		_shared = load("res://games/go_fish/fish_levels.gd").new()
	return _shared


func _init() -> void:
	game = "fish"
	title = "Fishing Trail"
	game_name = "Go Fish"
	bots_pref = "fish_bots"
	worlds = [
		{"name": "Lily Pond", "color": Color("#8fdc9c"), "cast": 2},
		{"name": "Harbour Docks", "color": Color("#f2b45a"), "cast": 1},
		{"name": "Deep Sea", "color": Color("#6fb4f0"), "cast": 3},
	]
	rows = [
		[1, 1, "normal"], [2, 1, "normal"], [2, 1, "lucky"], [3, 1, "normal"], [3, 1, "small_pond"],
		[3, 1, "race"], [3, 1, "speed"], [4, 1, "lucky"], [4, 1, "small_pond"], [4, 1, "race"],
		[3, 1, "hard"], [4, 1, "lucky"], [5, 1, "speed"], [4, 1, "chaos"], [5, 3, "chaos"],
	]
	rules = {
		"small_pond": ["🐟 Small pond", "Small pond: everyone is dealt 7 cards, so the pond is small."],
		"lucky": ["🍀 Double luck", "Double luck: a lucky catch (the rank you asked for) also draws a bonus card!"],
		"race": ["🏁 Race to 4", "Race to 4: the first player to lay down 4 books wins at once."],
		"speed": ["⚡ Speed", "Speed: the bots play fast!"],
		"hard": ["🎯 Hard bots", "Hard bots: the bots remember every clue."],
		"chaos": ["🌪 Chaos", "Chaos: Small pond, Double luck and Hard bots all at once!"],
	}


func rule_options(rule: String) -> Dictionary:
	match rule:
		"small_pond":
			return {"deal": 7}
		"lucky":
			return {"lucky": true}
		"race":
			return {"race": 4}
		"speed":
			return {"speed": true}
		"hard":
			return {"hard": true}
		"chaos":
			return {"deal": 7, "lucky": true, "hard": true}
	return {}


func goal_text(level: Dictionary) -> String:
	var race: bool = level.options.has("race")
	if level.rounds > 1:
		return "Win at least 2 of %d rounds. Collect the most books!" % level.rounds
	return "Be first to 4 books!" if race else "Collect the most books!"


func star_rules(level: Dictionary) -> Array:
	if level.rounds > 1:
		return [[2, "Win 2 rounds"], [3, "Win all %d rounds" % level.rounds]]
	if level.bots == 1:
		return [[3, "Win the round"]]
	return [[1, "Don't finish last"], [2, "Finish in the top half"], [3, "Win the round"]]
