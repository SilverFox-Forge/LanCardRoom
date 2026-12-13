extends "res://games/journey/boss.gd"
## Murlan boss tricks, used by murlan_session.gd at boss levels (see boss_cast.gd).
## - "bomb" (Bomb Bag): the boss starts every round holding a bomb. At the deal it trades its
##   lowest cards for the missing cards of its best four of a kind (or the two Jokers when only
##   the Joker bomb counts), using Round.swap_cards before anyone plays. No bomb on "none".
## - "bait" (Bait & Bomb): the boss also gets a hidden bomb, passes once when it could beat a
##   play ("I'll pass… for now"), then bombs the next play it can. Both are announced.

const Rules = preload("res://games/murlan/murlan_rules.gd")
const Round = preload("res://games/murlan/murlan_round.gd")

var _armed := false
var _baited := false
var _round_number := 0


static func for_level(level: int) -> RefCounted:
	return load("res://games/murlan/murlan_boss.gd").new().setup("murlan", level)


func start_round(round_number: int) -> void:
	super(round_number)
	_round_number = round_number
	_armed = false
	_baited = false


## Right after the deal: rig the boss's bomb.
func deal(round: Round) -> void:
	if not (has("bomb") or has("bait")) or Rules.bombs == "none":
		return
	var hand := round.hand_for(seat)
	for option: Dictionary in Rules.legal_plays(hand, {}):
		if option.combo.kind == "bomb":
			_rigged()
			return
	var seats: int = round.public_state().hand_sizes.size()
	var keep := [Rules.THREE_OF_SPADES]
	for other in range(seats):
		var swap: Dictionary = round.exchange_for(other)
		if swap.has("taken"):
			keep.append(int(swap.taken))
	for wanted: Array in _candidates(hand):
		if wanted.any(func(card: int) -> bool: return keep.has(card) and not hand.has(card)):
			continue
		for card: int in wanted:
			if round.hand_for(seat).has(card):
				continue
			var holder := -1
			for other in range(seats):
				if other != seat and round.hand_for(other).has(card):
					holder = other
			var give := _spare(round.hand_for(seat), wanted, keep)
			if holder < 0 or give < 0 or not round.swap_cards(seat, give, holder, card):
				return
		_rigged()
		return


## The boss's bot picked cards (or [] to pass). Bait: pass once, then bomb.
func decide(round: Round, seat_id: int, cards: Array[int]) -> Array[int]:
	if seat_id != seat or not has("bait"):
		return cards
	var table := round.trick_combo()
	if table.is_empty():
		return cards
	var hand := round.hand_for(seat_id)
	var bombs: Array[Dictionary] = []
	for option: Dictionary in Rules.legal_plays(hand, table):
		if option.combo.kind == "bomb":
			bombs.append(option)
	if _armed:
		if bombs.is_empty() or not ready_to("bait"):
			return cards
		_armed = false
		use("bait", "Gotcha! Bait and bomb! 💥")
		var bomb: Array[int] = []
		bomb.assign(bombs[0].cards)
		return bomb
	if _baited or not ready_to("bait") or cards.is_empty() or cards.size() >= hand.size() or bombs.is_empty() or not round.can_pass(seat_id):
		return cards
	_baited = true
	_armed = true
	say("I'll pass… for now. 😏")
	var none: Array[int] = []
	return none


## The boss holds its bomb. From the second round on, Bomb Bag says so again.
func _rigged() -> void:
	fired["bomb"] = int(fired.get("bomb", 0)) + 1
	if has("bomb") and _round_number > 1:
		say("My bomb bag is full again. 💣")


## Bombs to build, best first: the two Jokers, or four of a kind of the rank held most.
func _candidates(hand: Array[int]) -> Array:
	if Rules.bombs == "jokers":
		return [[Rules.BLACK_JOKER, Rules.RED_JOKER]]
	var groups := Rules.by_power(hand)
	var powers: Array = range(1, Rules.TWO + 1)
	powers.sort_custom(func(a: int, b: int) -> bool:
		return groups[a].size() > groups[b].size() or (groups[a].size() == groups[b].size() and a < b))
	var out: Array = []
	for value: int in powers:
		var rank := (value + 2) % 13
		out.append([rank, 13 + rank, 26 + rank, 39 + rank])
	return out


## The boss's lowest card that is not part of the bomb and must not move.
func _spare(hand: Array[int], wanted: Array, keep: Array) -> int:
	for card: int in Rules.sorted(hand):
		if not wanted.has(card) and not keep.has(card) and not Rules.is_joker(card):
			return card
	return -1
