extends "res://games/journey/journey_def.gd"
## Casino Garden: the blackjack journey, 15 levels in 3 worlds. A level is a run of hands
## against the dealer with your REAL coins (ui/coins.gd): what you win you keep, what you lose
## is gone. Each level has a table minimum (GOALS), a bet cap of 20 minimums and a goal measured
## in profit: earn a profit target, survive a number of hands, win hands in a row, get a
## blackjack, or end ahead. Every fifth level the boss deals (boss_cast.gd "blackjack": Bandit,
## Ember, King Howl). You need 10 minimum bets in your wallet to sit down; dropping below the
## minimum bet fails the level. rows are [bots, 1, rule]: the rounds column stays 1.

## [kind, hands, target, table minimum bet] per level.
## kind: "reach" (profit of target x the minimum bet), "survive" (play all hands without going
## broke), "streak" (target wins in a row), "blackjack" (target naturals), "beat" (end ahead).
const GOALS := [
	["reach", 10, 10, 10], ["survive", 10, 0, 10], ["blackjack", 20, 1, 10], ["streak", 15, 2, 10], ["beat", 10, 0, 10],
	["reach", 12, 12, 25], ["survive", 15, 0, 25], ["streak", 20, 3, 25], ["reach", 15, 8, 25], ["beat", 12, 0, 25],
	["reach", 15, 10, 50], ["blackjack", 15, 1, 50], ["survive", 20, 0, 50], ["streak", 15, 3, 50], ["beat", 12, 0, 50],
]
## The biggest bet at a level table is this many times its minimum (guardrail).
const MAX_BET_UNITS := 20
## You need this many minimum bets in your wallet to sit down at a level.
const ENTRY_UNITS := 10
const Coins = preload("res://ui/coins.gd")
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
		"high_roller": ["💎 High roller", "High roller: the table minimum is doubled."],
		"speed": ["⚡ Speed", "Speed: the bots play fast!"],
	}


## The level with its table limits: minimum bet, bet cap and the rule's options.
func info(level: int) -> Dictionary:
	var config := super.info(level)
	var spec := goal(level)
	var low: int = spec.min_bet
	var options: Dictionary = config.options.duplicate()
	if config.rule == "high_roller":
		low *= 2
	options.min_bet = low
	options.max_bet = low * MAX_BET_UNITS
	config.options = options
	return config


## Coins you need in your wallet to start the level.
func entry_cost(level: int) -> int:
	return int(info(level).options.min_bet) * ENTRY_UNITS


## "" when you may play the level, else why not (shown as a banner).
func entry_problem(level: int) -> String:
	var need := entry_cost(level)
	if Coins.balance() >= need:
		return ""
	return "You need %d coins to sit at this table (you have %d). Earn coins from the daily chest, missions, the wheel or other games." % [need, Coins.balance()]


func rule_options(rule: String) -> Dictionary:
	match rule:
		"bonus_bj":
			return {"bonus_bj": true}
		"short_shoe":
			return {"decks": 2}
		"speed":
			return {"speed": true}
	return {}


## {kind, hands, target, min_bet} for a level.
func goal(level: int) -> Dictionary:
	var row: Array = GOALS[clampi(level, 1, GOALS.size()) - 1]
	return {"kind": row[0], "hands": row[1], "target": row[2], "min_bet": row[3]}


func goal_text(level: Dictionary) -> String:
	var spec := goal(level.level)
	var low: int = level.options.get("min_bet", spec.min_bet)
	var need := "Table %d-%d coins, you need %d to sit down. " % [low, level.options.get("max_bet", low * MAX_BET_UNITS), low * ENTRY_UNITS]
	match spec.kind:
		"reach":
			return need + "Win %d coins within %d hands!" % [spec.target * low, spec.hands]
		"survive":
			return need + "Survive %d hands without going broke!" % spec.hands
		"streak":
			return need + "Win %d hands in a row within %d hands!" % [spec.target, spec.hands]
		"blackjack":
			return need + "Get a blackjack within %d hands!" % spec.hands
	return need + "Play %d hands and finish with a profit!" % spec.hands


func star_rules(level: Dictionary) -> Array:
	var spec := goal(level.level)
	var low: int = level.options.get("min_bet", spec.min_bet)
	var quick := ceili(spec.hands * 0.5)
	match spec.kind:
		"reach":
			return [[1, "Win %d coins" % (spec.target * low)], [2, "...within %d hands" % ceili(spec.hands * 0.8)], [3, "...within %d hands" % quick]]
		"survive":
			return [[1, "Finish %d hands with coins to spare" % spec.hands], [2, "End with a profit (no loss)"], [3, "End %d coins ahead" % (low * 5)]]
		"streak", "blackjack":
			return [[1, "Make it"], [2, "...without losing coins overall"], [3, "...and within %d hands" % quick]]
	return [[1, "End ahead"], [2, "End %d coins ahead" % (low * 5)], [3, "End %d coins ahead" % (low * 10)]]


## The verdict after a hand. stats: {hands, chips, start, streak, blackjacks, min_bet}. chips is
## your wallet now, start your wallet when the level began. Returns {done, success, stars}.
func evaluate(level: int, stats: Dictionary) -> Dictionary:
	var spec := goal(level)
	var hands: int = stats.hands
	var low: int = stats.min_bet
	var profit: int = int(stats.chips) - int(stats.start)
	var out_of_hands: bool = hands >= spec.hands
	var met := false
	match spec.kind:
		"reach":
			met = profit >= spec.target * low
		"streak":
			met = int(stats.streak) >= spec.target
		"blackjack":
			met = int(stats.blackjacks) >= spec.target
	if met:
		var stars := 1
		if spec.kind == "reach":
			stars = 3 if hands <= ceili(spec.hands * 0.5) else (2 if hands <= ceili(spec.hands * 0.8) else 1)
		else:
			stars = 1 + (1 if profit >= 0 else 0) + (1 if profit >= 0 and hands <= ceili(spec.hands * 0.5) else 0)
		return {"done": true, "success": true, "stars": stars}
	if int(stats.chips) < low:
		return {"done": true, "success": false, "stars": 0}
	if not out_of_hands:
		return {"done": false, "success": false, "stars": 0}
	match spec.kind:
		"survive":
			return {"done": true, "success": true, "stars": 3 if profit >= low * 5 else (2 if profit >= 0 else 1)}
		"beat":
			var stars := 0
			if profit > 0:
				stars = 3 if profit >= low * 10 else (2 if profit >= low * 5 else 1)
			return {"done": true, "success": stars > 0, "stars": stars}
	return {"done": true, "success": false, "stars": 0}


## One line for the table: progress toward the goal.
func progress_line(level: int, stats: Dictionary) -> String:
	var spec := goal(level)
	var hand := "Hand %d/%d" % [mini(int(stats.hands) + 1, spec.hands), spec.hands]
	var profit: int = int(stats.chips) - int(stats.start)
	var low: int = stats.min_bet
	match spec.kind:
		"reach":
			return "%s  ·  Profit %+d / %d coins" % [hand, profit, spec.target * low]
		"survive":
			return "%s  ·  Profit %+d  ·  stay in the game" % [hand, profit]
		"streak":
			return "%s  ·  Streak %d/%d" % [hand, stats.streak, spec.target]
		"blackjack":
			return "%s  ·  Blackjacks %d/%d" % [hand, stats.blackjacks, spec.target]
	return "%s  ·  Profit %+d  ·  end ahead" % [hand, profit]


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
