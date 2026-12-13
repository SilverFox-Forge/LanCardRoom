extends "res://games/journey/boss.gd"
## Crazy Eights boss tricks, used by eights_session.gd at boss levels (see boss_cast.gd).
## - "wild" (Wildfire): once per round, instead of drawing, the boss plays any card as if it
##   were an 8 and picks the suit (Rules.play_wild). It dumps its costliest card.
## - "tax" (Meteor Tax): once per round, when the boss plays while you hold 4 cards or fewer,
##   you draw 1 card (Rules.boss_draw). Both are announced in the boss bubble.

const Rules = preload("res://games/crazy_eights/eights_round.gd")
const SUITS := ["♣", "♦", "♥", "♠"]
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const TAX_AT := 4


static func for_level(level: int) -> RefCounted:
	return load("res://games/crazy_eights/eights_boss.gd").new().setup("eights", level)


## The bot's choice, turned into a wild play when the boss would otherwise draw.
func think(seat_id: int, choice: Dictionary, round: Rules) -> Dictionary:
	if seat_id != seat or choice.get("action", "") != "draw" or not ready_to("wild"):
		return choice
	var hand := round.hand_for(seat_id)
	if hand.is_empty() or round.public_state().pending_draw > 0:
		return choice
	var best := -1
	for card: int in hand:
		if Rules.rank_of(card) != Rules.EIGHT and (best < 0 or Rules.penalty_of(card) > Rules.penalty_of(best)):
			best = card
	if best < 0:
		return choice
	var counts := [0, 0, 0, 0]
	for card: int in hand:
		if card != best:
			counts[Rules.suit_of(card)] += 1
	var suit := counts.find(counts.max())
	return {"action": "wild", "card": best, "suit": suit}


## Play the wild card chosen by think().
func wild(round: Rules, seat_id: int, turn: int, choice: Dictionary) -> bool:
	if not round.play_wild(seat_id, turn, int(choice.card), int(choice.suit)):
		return false
	var card := int(choice.card)
	use("wild", "Wildfire! 🔥 My %s%s burns wild: %s!" % [RANKS[Rules.rank_of(card)], SUITS[Rules.suit_of(card)], SUITS[int(choice.suit)]])
	return true


## After the boss's move: the meteor tax lands on you once you are low on cards.
func after_play(round: Rules, seat_id: int, choice: Dictionary) -> void:
	if seat_id != seat or not ready_to("tax") or not round.is_running():
		return
	if not (choice.get("action", "") in ["play", "wild"]) or round.hand_for(0).size() > TAX_AT:
		return
	if round.boss_draw(0, 1) > 0:
		use("tax", "Meteor tax! ☄️ You draw 1 card.")
