extends RefCounted
## Crazy Eights bot brain. Uses only its own hand, the legal cards and public counts.

const Rules = preload("res://games/crazy_eights/eights_round.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")


## {action: "play", card, suit} | {action: "draw"} | {action: "pass"}.
## legal: cards it may play now. drew: it already drew this turn.
## threat: the smallest opponent hand size.
## skill: a Difficulty level. next_short: suits the next player seems to lack, inferred only
## from public events (they drew while that suit was in force). Hard uses it, nothing else leaks.
static func decide(hand: Array, legal: Array, can_draw: bool, drew: bool, threat: int,
		skill := Difficulty.NORMAL, next_short: Array = []) -> Dictionary:
	if skill == Difficulty.EASY:
		return _easy(hand, legal, can_draw, drew)
	if skill == Difficulty.HARD:
		return _hard(hand, legal, can_draw, drew, threat, next_short)
	var plain := legal.filter(func(card: int) -> bool: return Rules.rank_of(card) != Rules.EIGHT)
	var eights := legal.filter(func(card: int) -> bool: return Rules.rank_of(card) == Rules.EIGHT)
	if not plain.is_empty():
		var best: int = plain[0]
		var best_score := -1000.0
		for card: int in plain:
			var rest := hand.duplicate()
			rest.erase(card)
			var score := _suit_counts(rest)[Rules.suit_of(card)] * 2.0 + Rules.penalty_of(card) / 10.0 + randf() * 0.5
			if score > best_score:
				best = card
				best_score = score
		return {"action": "play", "card": best, "suit": Rules.suit_of(best)}
	if not eights.is_empty():
		var only_eights := hand.all(func(card: int) -> bool: return Rules.rank_of(card) == Rules.EIGHT)
		var hurry := hand.size() <= 3 or threat <= 2 or only_eights
		if hurry or (not can_draw and not drew):
			var eight: int = eights[0]
			var rest := hand.duplicate()
			rest.erase(eight)
			return {"action": "play", "card": eight, "suit": best_suit(rest)}
	if can_draw and not drew:
		return {"action": "draw"}
	return {"action": "pass"}


## Easy: the first legal card, with no planning at all.
static func _easy(hand: Array, legal: Array, can_draw: bool, drew: bool) -> Dictionary:
	if not legal.is_empty():
		var card: int = legal[0]
		var rest := hand.duplicate()
		rest.erase(card)
		var suit := best_suit(rest) if Rules.rank_of(card) == Rules.EIGHT else Rules.suit_of(card)
		return {"action": "play", "card": card, "suit": suit}
	return {"action": "draw"} if can_draw and not drew else {"action": "pass"}


## Hard: saves 8s for when it is stuck or nearly out, dumps its biggest suit, steers towards
## suits the next player seems short of, and names the suit it holds most.
static func _hard(hand: Array, legal: Array, can_draw: bool, drew: bool, threat: int, next_short: Array) -> Dictionary:
	var plain := legal.filter(func(card: int) -> bool: return Rules.rank_of(card) != Rules.EIGHT)
	if not plain.is_empty():
		var counts := _suit_counts(hand)
		var best: int = plain[0]
		var best_score := -1000.0
		for card: int in plain:
			var suit := Rules.suit_of(card)
			# Keep a chain going: how many of the other cards could follow this one.
			var follow := 0
			for other: int in hand:
				if other != card and (Rules.suit_of(other) == suit or Rules.rank_of(other) == Rules.rank_of(card)):
					follow += 1
			var score := counts[suit] * 1.5 + follow * 1.5 + Rules.penalty_of(card) / 8.0 + randf() * 0.2
			if next_short.has(suit):
				score += 2.0
			if score > best_score:
				best = card
				best_score = score
		return {"action": "play", "card": best, "suit": Rules.suit_of(best)}
	var eights := legal.filter(func(card: int) -> bool: return Rules.rank_of(card) == Rules.EIGHT)
	if not eights.is_empty():
		var only_eights := hand.all(func(card: int) -> bool: return Rules.rank_of(card) == Rules.EIGHT)
		var stuck := not can_draw
		if stuck or only_eights or hand.size() <= 3 or threat <= 2:
			var eight: int = eights[0]
			var rest := hand.duplicate()
			rest.erase(eight)
			return {"action": "play", "card": eight, "suit": _hard_suit(rest, next_short)}
	if can_draw and not drew:
		return {"action": "draw"}
	return {"action": "pass"}


static func _hard_suit(hand: Array, next_short: Array) -> int:
	var counts := _suit_counts(hand)
	var best := 0
	var best_score := -1.0
	for suit in range(4):
		var score := counts[suit] * 2.0 + (3.0 if next_short.has(suit) else 0.0) + randf() * 0.1
		if score > best_score:
			best = suit
			best_score = score
	return best


## The suit the hand holds most of; random among ties.
static func best_suit(hand: Array) -> int:
	var counts := _suit_counts(hand)
	var best: Array[int] = []
	var top := -1
	for suit in range(4):
		if counts[suit] > top:
			top = counts[suit]
			best = [suit]
		elif counts[suit] == top:
			best.append(suit)
	return best[randi_range(0, best.size() - 1)]


static func _suit_counts(hand: Array) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	for card: int in hand:
		counts[Rules.suit_of(card)] += 1
	return counts
