extends RefCounted
## Murlan bot brains. A bot sees only its own hand, the play on the table and the public
## card counts. decide() returns the cards to play, or [] to pass.
##
## Easy: plays the lowest legal combination, sometimes passes for no reason.
## Normal: the lowest play that beats the table, but holds bombs, 2s and Jokers back
##   until it is close to going out or an opponent is.
## Hard: plans its hand (bombs, runs, then sets), avoids breaking pairs, triples and runs,
##   leads the low combinations it has most of, and bombs when an opponent is nearly out.

const Rules = preload("res://games/murlan/murlan_rules.gd")
const EASY := 0
const NORMAL := 1
const HARD := 2
const EASY_PASS := 0.25


## hand: the bot's cards. table: the combination to beat ({} when leading).
## counts: card counts of the opponents still holding cards.
static func decide(hand: Array, table: Dictionary, level: int, counts: Array) -> Array[int]:
	var plays := Rules.legal_plays(hand, table)
	var none: Array[int] = []
	if plays.is_empty():
		return none
	for option: Dictionary in plays:
		if option.cards.size() == hand.size():
			return option.cards  # goes out
	var danger := 99
	for count: int in counts:
		danger = mini(danger, count)
	if table.is_empty():
		return _lead(hand, plays, level, danger)
	return _follow(hand, plays, table, level, danger)


## The card the winner hands back in the exchange: its lowest, keeping pairs when it can.
static func give_back(hand: Array) -> int:
	var groups := Rules.by_power(hand)
	for value in range(15):
		if groups[value].size() == 1:
			return groups[value][0]
	return Rules.sorted(hand)[0]


static func _lead(hand: Array, plays: Array[Dictionary], level: int, danger: int) -> Array[int]:
	var groups := Rules.by_power(hand)
	var low := Rules.power(Rules.sorted(hand)[0])
	if level == EASY:
		var lowest: Array = groups[low]
		var take := lowest.size() if lowest.size() <= 3 and randf() < 0.4 and low <= Rules.TWO else 1
		return _typed(lowest.slice(0, take))
	if level == NORMAL:
		for value in range(15):
			var cards: Array = groups[value]
			if cards.is_empty() or (cards.size() == 4 and hand.size() > 4):
				continue
			if cards.size() == 1 and danger <= 1:
				continue  # never feed a single to someone on their last card
			return _typed(cards.slice(0, mini(cards.size(), 3)) if value <= Rules.TWO else cards.slice(0, 1))
		return _highest_single(hand, plays)
	return _hard_lead(hand, plays, danger)


static func _hard_lead(hand: Array, plays: Array[Dictionary], danger: int) -> Array[int]:
	var plan := plan_hand(hand)
	var tally := {}
	for part: Dictionary in plan:
		var kind: String = part.combo.kind
		if kind == "bomb" or (int(part.combo.power) >= Rules.TWO and kind != "run"):
			continue
		if kind == "single" and danger <= 1:
			continue
		tally[kind] = int(tally.get(kind, 0)) + int(part.cards.size())
	var best_kind := ""
	for kind: String in ["run", "triple", "pair", "single"]:
		if tally.has(kind) and (best_kind.is_empty() or tally[kind] > tally[best_kind]):
			best_kind = kind
	for part: Dictionary in plan:
		if part.combo.kind == best_kind and (int(part.combo.power) < Rules.TWO or best_kind == "run"):
			return part.cards
	# Only strong cards left: lead the weakest planned set that is not a bomb.
	for part: Dictionary in plan:
		if part.combo.kind != "bomb" and not (part.combo.kind == "single" and danger <= 1):
			return part.cards
	return _highest_single(hand, plays) if danger <= 1 else plan[0].cards


static func _follow(hand: Array, plays: Array[Dictionary], table: Dictionary, level: int, danger: int) -> Array[int]:
	var none: Array[int] = []
	if level == EASY:
		if randf() < EASY_PASS:
			return none
		var easy := plays.duplicate()
		easy.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a) < _rank(b))
		return easy[0].cards
	var near_out := hand.size() <= 5
	var groups := Rules.by_power(hand)
	var plan: Array[Dictionary] = []
	if level == HARD:
		plan = plan_hand(hand)
	var best: Dictionary = {}
	var best_cost := INF
	for option: Dictionary in plays:
		var value: Dictionary = option.combo
		var bomb: bool = value.kind == "bomb"
		var premium: bool = int(value.power) >= Rules.TWO and not bomb
		if bomb and not (danger <= 2 or near_out or (level == HARD and (danger <= 3 or int(table.power) >= Rules.TWO))):
			continue
		if premium and not (near_out or danger <= 3 or hand.size() <= 7):
			continue
		var cost := float(value.power)
		if bomb:
			cost += 30.0
		cost += _breaks(option.cards, groups) * (6.0 if level == HARD else 1.0)
		if level == HARD:
			cost += _plan_cost(option.cards, plan)
		if cost < best_cost:
			best_cost = cost
			best = option
	if best.is_empty():
		return none
	# Hard passes rather than tear its hand apart while nobody is close to going out.
	if level == HARD and best_cost >= 14.0 and danger > 4 and not near_out:
		return none
	return best.cards


## How many pairs, triples or bombs a play tears apart.
static func _breaks(cards: Array, groups: Array) -> int:
	var used := {}
	for card: int in cards:
		var value := Rules.power(card)
		used[value] = int(used.get(value, 0)) + 1
	var broken := 0
	for value: int in used:
		if groups[value].size() > used[value]:
			broken += 2 if groups[value].size() == 4 else 1
	return broken


## Extra cost for a play that takes cards out of a planned run.
static func _plan_cost(cards: Array, plan: Array) -> float:
	var cost := 0.0
	for part: Dictionary in plan:
		if part.combo.kind != "run" or part.cards == cards:
			continue
		for card: int in cards:
			if part.cards.has(card):
				cost += 4.0
	return cost


## Splits a hand into bombs, runs (when they absorb loose cards), then pairs, triples and
## singles: [{cards, combo}], weakest first within each kind.
static func plan_hand(hand: Array) -> Array[Dictionary]:
	var groups := Rules.by_power(hand)
	var plan: Array[Dictionary] = []
	for value in range(13):
		if groups[value].size() == 4:
			_add(plan, groups[value])
			groups[value] = []
	if groups[13].size() == 1 and groups[14].size() == 1:
		_add(plan, [Rules.BLACK_JOKER, Rules.RED_JOKER])
		groups[13] = []
		groups[14] = []
	var start := 0
	while start <= Rules.RUN_TOP:
		var finish := start
		while finish <= Rules.RUN_TOP and not groups[finish].is_empty():
			finish += 1
		var length := finish - start
		if length >= Rules.MIN_RUN:
			var loose := 0
			for value in range(start, finish):
				loose += 1 if groups[value].size() == 1 else 0
			if loose * 2 >= length:
				var run: Array = []
				for value in range(start, finish):
					run.append(groups[value].pop_front())
				_add(plan, run)
		start = finish + 1
	for value in range(15):
		if not groups[value].is_empty():
			_add(plan, groups[value])
	plan.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a) < _rank(b))
	return plan


static func _add(plan: Array[Dictionary], cards: Array) -> void:
	var typed := _typed(cards)
	plan.append({"cards": typed, "combo": Rules.classify(typed)})


## Sort key: ordinary plays by power, bombs last.
static func _rank(option: Dictionary) -> int:
	return int(option.combo.power) + (1000 if option.combo.kind == "bomb" else 0)


static func _highest_single(hand: Array, plays: Array[Dictionary]) -> Array[int]:
	var cards := Rules.sorted(hand)
	for option: Dictionary in plays:
		if option.cards.size() == hand.size():
			return option.cards
	return _typed([cards[-1]])


static func _typed(cards: Array) -> Array[int]:
	var typed: Array[int] = []
	typed.assign(cards)
	return typed
