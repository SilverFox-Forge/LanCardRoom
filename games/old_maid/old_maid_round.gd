extends RefCounted
## Host-side rules. Seats are zero-based, with the host at seat zero.
## Card IDs encode suit * 13 + rank. The Joker has its own ID.
## A hand's order is its owner's arrangement: draw slot n is the target's card n,
## so a player can hide the Joker anywhere in their fan. A drawn card lands at a
## random place in the drawer's hand.

const JOKER := 52
const CARD_COUNT := JOKER + 1
const RANK_COUNT := 13
const MIN_PLAYERS := 2
const MAX_PLAYERS := 6
const NO_SEAT := -1
const INVALID_CARD := -1

var _hands: Array[Array] = []
var _discard: Array[int] = []
var _arranged: Array[int] = []
var _active_seat := NO_SEAT
var _target_seat := NO_SEAT
var _loser_seat := NO_SEAT
var _turn := 0


## An ordered deck may be supplied for deterministic verification.
## An invalid start leaves the current round intact.
func start(player_count: int, ordered_deck: Array[int] = []) -> bool:
	if player_count < MIN_PLAYERS or player_count > MAX_PLAYERS:
		return false

	var deck := ordered_deck
	if deck.is_empty():
		deck = []
		deck.assign(range(CARD_COUNT))
		deck.shuffle()
	elif not _is_complete_deck(deck):
		return false

	_hands.clear()
	_discard.clear()
	_arranged.clear()
	_active_seat = NO_SEAT
	_target_seat = NO_SEAT
	_loser_seat = NO_SEAT
	_turn = 0

	for seat in range(player_count):
		var hand: Array[int] = []
		_hands.append(hand)
		_arranged.append(0)
	for index in range(deck.size()):
		_hands[index % player_count].append(deck[index])
	for hand: Array[int] in _hands:
		_remove_pairs(hand)

	_advance(NO_SEAT)
	return true


## Return the drawn card for the drawer alone, or INVALID_CARD for a rejected request.
func draw(seat: int, turn: int, slot: int) -> int:
	if _active_seat == NO_SEAT or seat != _active_seat or turn != _turn:
		return INVALID_CARD
	var target_hand: Array[int] = _hands[_target_seat]
	if slot < 0 or slot >= target_hand.size():
		return INVALID_CARD

	var card: int = target_hand.pop_at(slot)
	var hand: Array[int] = _hands[seat]
	hand.insert(randi_range(0, hand.size()), card)
	_remove_pairs(hand)
	_advance(seat)
	return card


func public_state() -> Dictionary:
	var hand_sizes: Array[int] = []
	for hand in _hands:
		hand_sizes.append(hand.size())
	return {
		"hand_sizes": hand_sizes,
		"active_seat": _active_seat,
		"target_seat": _target_seat,
		"loser_seat": _loser_seat,
		"turn": _turn,
		"discarded_pairs": _discard.size() >> 1,
		"last_pair": _discard.slice(maxi(0, _discard.size() - 2)),
		"arranged": _arranged.duplicate(),
	}


## Put a hand in a new order chosen by its owner. The order must hold exactly
## the same cards. Each change is counted publicly so tables can show a shuffle.
func arrange(seat: int, order: Array) -> bool:
	if _loser_seat != NO_SEAT or seat < 0 or seat >= _hands.size():
		return false
	var hand: Array[int] = _hands[seat]
	if order.size() != hand.size() or order == Array(hand):
		return false
	var remaining := Array(hand)
	for card in order:
		if not (card is int) or not remaining.has(card):
			return false
		remaining.erase(card)
	hand.assign(order)
	_arranged[seat] += 1
	return true


## The card behind a hidden draw slot. Only show it to the player who holds it.
func card_at_slot(slot: int) -> int:
	if _target_seat == NO_SEAT or slot < 0 or slot >= _hands[_target_seat].size():
		return INVALID_CARD
	return _hands[_target_seat][slot]


## A copy of the whole round state, so a booster can take a draw back.
func snapshot() -> Dictionary:
	var hands := []
	for hand in _hands:
		hands.append(hand.duplicate())
	return {"hands": hands, "discard": _discard.duplicate(), "arranged": _arranged.duplicate(),
		"active": _active_seat, "target": _target_seat, "loser": _loser_seat, "turn": _turn}


func restore(state: Dictionary) -> void:
	_hands.clear()
	for hand: Array in state.hands:
		var copy: Array[int] = []
		copy.assign(hand)
		_hands.append(copy)
	_discard.assign(state.discard)
	_arranged.assign(state.arranged)
	_active_seat = state.active
	_target_seat = state.target
	_loser_seat = state.loser
	_turn = state.turn


func hand_for(seat: int) -> Array[int]:
	if seat < 0 or seat >= _hands.size():
		return []
	return _hands[seat].duplicate()


func _is_complete_deck(deck: Array[int]) -> bool:
	if deck.size() != CARD_COUNT:
		return false
	var seen := {}
	for card in deck:
		if card < 0 or card >= CARD_COUNT or seen.has(card):
			return false
		seen[card] = true
	return true


func _remove_pairs(hand: Array[int]) -> void:
	var unpaired: Array[int] = []
	var by_rank := {}
	for card in hand:
		if card == JOKER:
			unpaired.append(card)
			continue

		var rank := card % RANK_COUNT
		if by_rank.has(rank):
			var matching_card: int = by_rank[rank]
			unpaired.erase(matching_card)
			by_rank.erase(rank)
			_discard.append(matching_card)
			_discard.append(card)
		else:
			by_rank[rank] = card
			unpaired.append(card)
	hand.assign(unpaired)


func _advance(previous_seat: int) -> void:
	if _discard.size() == CARD_COUNT - 1:
		_loser_seat = _next_nonempty_seat(previous_seat)
		_active_seat = NO_SEAT
		_target_seat = NO_SEAT
		return

	_active_seat = _next_nonempty_seat(previous_seat)
	_target_seat = _next_nonempty_seat(_active_seat)
	_turn += 1


func _next_nonempty_seat(after: int) -> int:
	for offset in range(1, _hands.size() + 1):
		var seat := (after + offset) % _hands.size()
		if not _hands[seat].is_empty():
			return seat
	return NO_SEAT
