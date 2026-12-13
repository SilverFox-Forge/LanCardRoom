extends RefCounted
## Murlan puzzle "Go out in N plays". You lead every trick with a fully visible hand; the
## rival answers by a fixed rule, so nothing is left to luck. Pure rules, no UI.
## State: {hand, opp, plays}. A play is a move {cards, combo}.

const Rules = preload("res://games/murlan/murlan_rules.gd")
const Search = preload("res://games/puzzle/puzzle_search.gd")
const TYPE := "murlan"
const TITLE := "Murlan"
const RULE := "Rival answers each play with its lowest play that beats it (never a bomb), spending those cards. Otherwise it passes. Then you lead again. If the rival empties its hand first, you lose."


static func generate(rng: RandomNumberGenerator) -> Dictionary:
	for _try in range(30):
		var p := _attempt(rng)
		if not p.is_empty():
			return p
	return _fallback()


static func start_state(p: Dictionary) -> Dictionary:
	return {"hand": p.hand.duplicate(), "opp": p.opp.duplicate(), "plays": 0}


static func key(s: Dictionary) -> String:
	return "%s|%s|%d" % [s.hand, s.opp, s.plays]


static func status(p: Dictionary, s: Dictionary) -> String:
	if s.hand.is_empty():
		return "won"
	if s.opp.is_empty() or int(s.plays) >= int(p.limit):
		return "lost"
	return "playing"


static func lost_reason(p: Dictionary, s: Dictionary) -> String:
	if s.opp.is_empty():
		return "The rival went out first."
	return "You used all %d plays and still hold cards." % int(p.limit)


static func moves(_p: Dictionary, s: Dictionary) -> Array:
	var out: Array = []
	for play in Rules.legal_plays(s.hand, {}):
		out.append({"cards": play.cards, "combo": play.combo})
	return out


## The move for the cards a player selected (same kind, size and power), or {}.
static func match_selection(s: Dictionary, cards: Array) -> Dictionary:
	var value := Rules.classify(cards)
	if value.is_empty():
		return {}
	for move: Dictionary in moves({}, s):
		if move.combo == value:
			return move
	return {}


static func describe(move: Dictionary) -> String:
	return Rules.describe(move.combo)


static func apply(_p: Dictionary, s: Dictionary, move: Dictionary) -> Dictionary:
	var next: Dictionary = s.duplicate(true)
	for card: int in move.cards:
		next.hand.erase(card)
	next.plays = int(next.plays) + 1
	var log := "You: %s." % Rules.describe(move.combo)
	if next.hand.is_empty():
		return {"state": next, "log": log}
	var answer := answer_for(next.opp, move.combo)
	if answer.is_empty():
		log += " The rival cannot beat it and passes."
	else:
		for card: int in answer.cards:
			next.opp.erase(card)
		log += " Rival answers: %s." % Rules.describe(answer.combo)
	return {"state": next, "log": log}


## The rival's rule: its lowest legal play that is not a bomb, or {} (it passes).
static func answer_for(opp: Array, table: Dictionary) -> Dictionary:
	for play in Rules.legal_plays(opp, table):
		if play.combo.kind != "bomb":
			return play
	return {}


static func _build(hand: Array, opp: Array, limit: int) -> Dictionary:
	return {"type": TYPE, "hand": Rules.sorted(hand), "opp": Rules.sorted(opp), "limit": limit,
		"goal": "Go out in %d plays" % limit, "rule": RULE}


static func _attempt(rng: RandomNumberGenerator) -> Dictionary:
	var shapes := [[3, 2, 2, 1], [2, 2, 2, 1, 1], [3, 3, 1, 1], [2, 2, 1, 1, 1, 1], [3, 2, 1, 1, 1], [2, 2, 2, 2], [4, 2, 1, 1]]
	var shape: Array = shapes[rng.randi_range(0, shapes.size() - 1)]
	var low := rng.randi_range(0, 6)
	var powers: Array[int] = []
	for value in range(low, low + 7):
		powers.append(value)
	_shuffle(powers, rng)
	var hand: Array = []
	for index in range(shape.size()):
		var suits: Array[int] = [0, 1, 2, 3]
		_shuffle(suits, rng)
		for take in range(int(shape[index])):
			hand.append(suits[take] * 13 + (powers[index] + 2) % 13)
	if rng.randf() < 0.3:
		hand[hand.size() - 1] = Rules.BLACK_JOKER if rng.randf() < 0.5 else Rules.RED_JOKER
	var rest: Array[int] = []
	for card in range(Rules.DECK_SIZE):
		if not hand.has(card):
			rest.append(card)
	_shuffle(rest, rng)
	var opp: Array = rest.slice(0, rng.randi_range(2, 4))
	var best := 0
	for limit in range(2, 5):
		var p := _build(hand, opp, limit)
		if Search.solve(load(p_path()), p, start_state(p)) != null:
			best = limit
			break
	if best == 0:
		return {}
	var tight := _build(hand, opp, best)
	if greedy_wins(tight, true) and greedy_wins(tight, false):
		return {}
	if Search.count(load(p_path()), tight, start_state(tight), 61) > 60:
		return {}
	return tight


static func p_path() -> String:
	return "res://games/puzzle/puzzle_murlan.gd"


## A naive player: always the biggest play (or always the lowest play). Used to reject easy puzzles.
static func greedy_wins(p: Dictionary, biggest: bool) -> bool:
	var s := start_state(p)
	while status(p, s) == "playing":
		var options := moves(p, s)
		var pick: Dictionary = options[0]
		for move: Dictionary in options:
			var better: bool = move.cards.size() > pick.cards.size() if biggest else move.combo.power < pick.combo.power
			if better:
				pick = move
		s = apply(p, s, pick).state
	return status(p, s) == "won"


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for index in range(list.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var held: Variant = list[index]
		list[index] = list[other]
		list[other] = held


static func _fallback() -> Dictionary:
	return _build([2, 15, 28, 3, 16, 4, 17, 5], [10, 23], 4)
