extends "res://games/journey/journey_def.gd"
## Casino Garden: the blackjack journey, 15 levels in 3 worlds. A level is a run of hands
## against the dealer with your own table chips (never shop coins). Each level has a goal
## (GOALS): reach a chip target, survive a number of hands, win hands in a row, get a
## blackjack, or beat the boss dealer (end ahead). Every fifth level the boss deals
## (boss_cast.gd "blackjack": Bandit, Ember, King Howl). Running out of chips for the minimum
## bet fails a level. rows are [bots, 1, rule]: the rounds column stays 1, hands live in GOALS.

## [kind, hands, target, starting chips] per level.
## kind: "reach" (chips >= target), "survive" (play all hands), "streak" (target wins in a row),
## "blackjack" (target naturals), "beat" (end all hands above the start).
const GOALS := [
	["reach", 10, 1250, 1000], ["survive", 10, 0, 500], ["blackjack", 20, 1, 1000], ["streak", 15, 2, 1000], ["beat", 10, 0, 1000],
	["reach", 12, 1500, 1000], ["survive", 15, 0, 600], ["streak", 20, 3, 1000], ["reach", 15, 800, 400], ["beat", 12, 0, 1000],
	["reach", 15, 2000, 1000], ["blackjack", 15, 1, 1000], ["survive", 20, 0, 500], ["streak", 15, 3, 1000], ["beat", 12, 0, 1000],
]
## Who deals in each world when no boss does.
const DEALERS := ["Hazel", "Honey", "Bramble"]
const BOT_CHIPS := 1000

static var _shared: RefCounted


static func def() -> RefCounted:
	if _shared == null:
		_shared = load("res://games/blackjack/bj_levels.gd").new()
	return _shared


func _init() -> void:
	game = "blackjack"
	title = "Casino Garden"
	game_name = "Blackjack"
	min_bots = 0
	max_bots = 4
	bots_pref = "blackjack_bots"
	worlds = [
		{"name": "Garden Gate", "color": Color("#8fdc9c"), "cast": 0},
		{"name": "Lantern Lounge", "color": Color("#f2b45a"), "cast": 1},
		{"name": "Royal Casino", "color": Color("#e88a9c"), "cast": 4},
	]
	rows = [
		[1, 1, "normal"], [1, 1, "normal"], [2, 1, "bonus_bj"], [2, 1, "normal"], [2, 1, "normal"],
		[2, 1, "short_shoe"], [3, 1, "speed"], [3, 1, "normal"], [3, 1, "high_roller"], [3, 1, "normal"],
		[3, 1, "high_roller"], [4, 1, "bonus_bj"], [4, 1, "speed"], [4, 1, "short_shoe"], [3, 1, "normal"],
	]
	rules = {
		"bonus_bj": ["🂡 Bonus blackjack", "Bonus blackjack: a natural pays 2:1 instead of 3:2!"],
		"short_shoe": ["🃏 Short shoe", "Short shoe: only 2 decks in the shoe."],
		"high_roller": ["💎 High roller", "High roller: the minimum bet is 50."],
		"speed": ["⚡ Speed", "Speed: the bots play fast!"],
	}


func rule_options(rule: String) -> Dictionary:
	match rule:
		"bonus_bj":
			return {"bonus_bj": true}
		"short_shoe":
			return {"decks": 2}
		"high_roller":
			return {"min_bet": 50}
		"speed":
			return {"speed": true}
	return {}


## {kind, hands, target, start} for a level.
func goal(level: int) -> Dictionary:
	var row: Array = GOALS[clampi(level, 1, GOALS.size()) - 1]
	return {"kind": row[0], "hands": row[1], "target": row[2], "start": row[3]}


func goal_text(level: Dictionary) -> String:
	var spec := goal(level.level)
	match spec.kind:
		"reach":
			return "Start with %d chips. Reach %d within %d hands!" % [spec.start, spec.target, spec.hands]
		"survive":
			return "Start with %d chips. Survive %d hands!" % [spec.start, spec.hands]
		"streak":
			return "Win %d hands in a row within %d hands!" % [spec.target, spec.hands]
		"blackjack":
			return "Get a blackjack within %d hands!" % spec.hands
	return "Beat the dealer: end %d hands with more than %d chips!" % [spec.hands, spec.start]


func star_rules(level: Dictionary) -> Array:
	var spec := goal(level.level)
	var quick := ceili(spec.hands * 0.5)
	match spec.kind:
		"reach":
			return [[1, "Reach %d chips" % spec.target], [2, "…within %d hands" % ceili(spec.hands * 0.8)], [3, "…within %d hands" % quick]]
		"survive":
			return [[1, "Still have chips after %d hands" % spec.hands], [2, "End with at least %d" % spec.start], [3, "End with %d or more" % int(spec.start * 1.5)]]
		"streak", "blackjack":
			return [[1, "Make it"], [2, "…without being below %d chips" % spec.start], [3, "…and within %d hands" % quick]]
	return [[1, "End above %d chips" % spec.start], [2, "End with %d or more" % int(spec.start * 1.25)], [3, "End with %d or more" % int(spec.start * 1.5)]]


## The verdict after a hand. stats: {hands, chips, streak, blackjacks, min_bet}.
## Returns {done, success, stars}.
func evaluate(level: int, stats: Dictionary) -> Dictionary:
	var spec := goal(level)
	var hands: int = stats.hands
	var chips: int = stats.chips
	var start: int = spec.start
	var out_of_hands: bool = hands >= spec.hands
	var met := false
	match spec.kind:
		"reach":
			met = chips >= spec.target
		"streak":
			met = int(stats.streak) >= spec.target
		"blackjack":
			met = int(stats.blackjacks) >= spec.target
	if met:
		var stars := 1
		if spec.kind == "reach":
			stars = 3 if hands <= ceili(spec.hands * 0.5) else (2 if hands <= ceili(spec.hands * 0.8) else 1)
		else:
			stars = 1 + (1 if chips >= start else 0) + (1 if chips >= start and hands <= ceili(spec.hands * 0.5) else 0)
		return {"done": true, "success": true, "stars": stars}
	if chips < int(stats.min_bet):
		return {"done": true, "success": false, "stars": 0}
	if not out_of_hands:
		return {"done": false, "success": false, "stars": 0}
	match spec.kind:
		"survive":
			return {"done": true, "success": true, "stars": 3 if chips >= start * 1.5 else (2 if chips >= start else 1)}
		"beat":
			var stars := 0
			if chips > start:
				stars = 3 if chips >= start * 1.5 else (2 if chips >= start * 1.25 else 1)
			return {"done": true, "success": stars > 0, "stars": stars}
	return {"done": true, "success": false, "stars": 0}


## One line for the table: progress toward the goal.
func progress_line(level: int, stats: Dictionary) -> String:
	var spec := goal(level)
	var hand := "Hand %d/%d" % [mini(int(stats.hands) + 1, spec.hands), spec.hands]
	match spec.kind:
		"reach":
			return "%s  ·  Goal: %d chips" % [hand, spec.target]
		"survive":
			return "%s  ·  Goal: keep chips to the end" % hand
		"streak":
			return "%s  ·  Streak %d/%d" % [hand, stats.streak, spec.target]
		"blackjack":
			return "%s  ·  Blackjacks %d/%d" % [hand, stats.blackjacks, spec.target]
	return "%s  ·  Goal: above %d chips" % [hand, spec.start]


## The players at the table: world residents, never the dealer or the final boss.
func opponents(level: int, bot_count: int) -> Array:
	var dealer := dealer_for(level)
	var pool := _residents(level, bot_count + 1).filter(func(bot: String) -> bool: return bot != dealer and bot != Bots.BOSS)
	return pool.slice(0, bot_count)


## The dealer of a level: its boss, or the world's dealer.
func dealer_for(level: int) -> String:
	var info := BossCast.boss(game, level)
	if not info.is_empty():
		return info.name
	var world := clampi(int((clampi(level, 1, rows.size()) - 1) / 5.0), 0, DEALERS.size() - 1)
	return DEALERS[world]
