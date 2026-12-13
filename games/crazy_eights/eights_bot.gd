extends RefCounted
## Crazy Eights bot brain. Uses only its own hand, the legal cards and public counts.

const Rules = preload("res://games/crazy_eights/eights_round.gd")


## {action: "play", card, suit} | {action: "draw"} | {action: "pass"}.
## legal: cards it may play now. drew: it already drew this turn.
## threat: the smallest opponent hand size.
static func decide(hand: Array, legal: Array, can_draw: bool, drew: bool, threat: int) -> Dictionary:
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
