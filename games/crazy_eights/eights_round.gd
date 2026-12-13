extends RefCounted
## Crazy Eights rules, host side, no UI. Seats are zero-based.
##
## Rules:
## - 2-6 players. Deal 7 cards each (5 each with 5-6 players). Flip one card to start
##   the discard pile; an 8 is put back into the deck and the next card is flipped.
## - On your turn play a card that matches the top card's suit or rank, or any 8
##   (then you choose the suit that is now in force).
## - If you cannot or do not want to play, draw one card. If that card is playable you
##   may play it, otherwise (or if you prefer) pass. You draw at most once per turn.
## - You may pass without drawing only when the draw pile is gone and you cannot play.
## - When the draw pile is empty, the discard pile except its top card is reshuffled.
## - First to empty their hand wins the round. Everyone else scores penalty points:
##   8 = 50, K/Q/J = 10, A = 1, other cards face value.
## - If nobody can draw or play, the round is blocked: the lowest penalty wins.
## Journey options (solo levels only, set in `options` before start; LAN leaves it empty):
## - "deal": int, cards dealt to each player instead of 7/5.
## - "draw2": playing a 2 makes the next player draw 2 unless they answer with a 2 (they stack).
## - "skip_queens": playing a Queen skips the next player (with 2 players you go again).
## Card IDs are suit * 13 + rank (suits: clubs, diamonds, hearts, spades; rank 0 = Ace).
## public_state() never contains a hand while the round is running.

const MIN_PLAYERS := 2
const MAX_PLAYERS := 6
const CARD_COUNT := 52
const EIGHT := 7
const NO_SEAT := -1
const INVALID_CARD := -1
const QUEEN := 11
const TWO := 1

## Rule twists, see the header. Read when the round starts and while it runs.
var options := {}

var _hands: Array[Array] = []
var _draw: Array[int] = []  ## index 0 is the top of the draw pile
var _discard: Array[int] = []  ## the last element is the top card
var _suit := 0
var _active := NO_SEAT
var _winner := NO_SEAT
var _turn := 0
var _moves := 0
var _drew := INVALID_CARD
var _stalled := 0
var _blocked := false
var _last: Dictionary = {}
var _penalties: Array[int] = []
var _places: Array[int] = []
var _revealed: Array = []
var _pending := 0  ## cards the next player must draw (draw2 option)


static func suit_of(card: int) -> int:
	return int(card / 13.0)


static func rank_of(card: int) -> int:
	return card % 13


static func penalty_of(card: int) -> int:
	var rank := rank_of(card)
	if rank == EIGHT:
		return 50
	return 10 if rank >= 10 else rank + 1


static func is_playable(card: int, top: int, suit: int) -> bool:
	return rank_of(card) == EIGHT or suit_of(card) == suit or rank_of(card) == rank_of(top)


static func hand_size_for(player_count: int) -> int:
	return 7 if player_count <= 4 else 5


## An ordered deck may be supplied for tests: dealt round-robin from the front, then the
## next card starts the discard pile and the rest is the draw pile. A rejected start
## leaves the current round intact.
func start(player_count: int, ordered_deck: Array[int] = [], first_seat := 0) -> bool:
	if player_count < MIN_PLAYERS or player_count > MAX_PLAYERS:
		return false
	var deck := ordered_deck
	var shuffled := deck.is_empty()
	if shuffled:
		deck = []
		deck.assign(range(CARD_COUNT))
		deck.shuffle()
	elif not _is_complete_deck(deck):
		return false
	_hands.clear()
	_discard.clear()
	_penalties.clear()
	_places.clear()
	_revealed.clear()
	_last = {}
	_winner = NO_SEAT
	_blocked = false
	_turn = 0
	_moves = 0
	_stalled = 0
	_drew = INVALID_CARD
	_pending = 0
	for seat in range(player_count):
		var hand: Array[int] = []
		_hands.append(hand)
	var index := 0
	for lap in range(int(options.get("deal", hand_size_for(player_count)))):
		for seat in range(player_count):
			_hands[seat].append(deck[index])
			index += 1
	_draw.assign(deck.slice(index))
	var starter: int = _draw.pop_front()
	while rank_of(starter) == EIGHT:
		_draw.append(starter)
		if shuffled:
			_draw.shuffle()
		starter = _draw.pop_front()
	_discard.append(starter)
	_suit = suit_of(starter)
	_active = posmod(first_seat, player_count)
	return true


func is_running() -> bool:
	return _active != NO_SEAT


func play(seat: int, turn: int, card: int, chosen_suit := 0) -> bool:
	if not _valid(seat, turn) or not _hands[seat].has(card):
		return false
	if _drew != INVALID_CARD and card != _drew:
		return false
	if not is_playable(card, _discard[-1], _suit):
		return false
	if _pending > 0 and rank_of(card) != TWO:
		return false
	var eight := rank_of(card) == EIGHT
	if eight and (chosen_suit < 0 or chosen_suit > 3):
		return false
	_hands[seat].erase(card)
	_discard.append(card)
	_suit = chosen_suit if eight else suit_of(card)
	_stalled = 0
	_moves += 1
	_last = {"seat": seat, "kind": "play", "card": card, "suit": _suit}
	if options.get("draw2", false) and rank_of(card) == TWO:
		_pending += 2
	var skip: bool = options.get("skip_queens", false) and rank_of(card) == QUEEN
	if _hands[seat].is_empty():
		_finish(seat, false)
	else:
		_advance()
		if skip:
			_last.skipped = _active
			_advance()
	return true


## The drawn card for the drawing seat, or INVALID_CARD when the request is rejected.
func draw(seat: int, turn: int) -> int:
	if not can_draw(seat) or turn != _turn:
		return INVALID_CARD
	if _pending > 0:
		return _draw_penalty(seat)
	if _draw.is_empty():
		_refill()
	var card: int = _draw.pop_front()
	_hands[seat].append(card)
	_drew = card
	_moves += 1
	_last = {"seat": seat, "kind": "draw"}
	return card


func pass_turn(seat: int, turn: int) -> bool:
	if not can_pass(seat) or turn != _turn:
		return false
	_pending = 0
	var stuck := not _draw_available() and legal_cards(seat).is_empty()
	_stalled = _stalled + 1 if stuck else 0
	_moves += 1
	_last = {"seat": seat, "kind": "pass"}
	if _stalled >= _hands.size():
		var best := 0
		for each in range(_hands.size()):
			if _hand_penalty(each) < _hand_penalty(best):
				best = each
		_finish(best, true)
	else:
		_advance()
	return true


func can_draw(seat: int) -> bool:
	return seat == _active and _drew == INVALID_CARD and _draw_available()


func can_pass(seat: int) -> bool:
	if seat != _active:
		return false
	if _drew != INVALID_CARD:
		return true
	return not _draw_available() and legal_cards(seat).is_empty()


## Cards the seat may play now. After drawing, only the drawn card qualifies.
func legal_cards(seat: int) -> Array[int]:
	var cards: Array[int] = []
	if seat != _active:
		return cards
	for card: int in _hands[seat]:
		if (_drew == INVALID_CARD or card == _drew) and is_playable(card, _discard[-1], _suit) \
				and (_pending == 0 or rank_of(card) == TWO):
			cards.append(card)
	return cards


## Only the session may show this to the active seat itself.
func drawn_card() -> int:
	return _drew


func hand_for(seat: int) -> Array[int]:
	var cards: Array[int] = []
	if seat >= 0 and seat < _hands.size():
		cards.assign(_hands[seat])
	return cards


func public_state() -> Dictionary:
	var sizes: Array[int] = []
	for hand in _hands:
		sizes.append(hand.size())
	return {
		"hand_sizes": sizes, "active_seat": _active, "top_card": _discard[-1],
		"current_suit": _suit, "draw_count": _draw.size(), "discard_count": _discard.size(),
		"turn": _turn, "moves": _moves, "winner_seat": _winner, "has_drawn": _drew != INVALID_CARD,
		"last_action": _last.duplicate(), "blocked": _blocked,
		"penalties": _penalties.duplicate(), "finish_order": _places.duplicate(),
		"revealed_hands": _revealed.duplicate(true), "pending_draw": _pending,
	}


## Boss trick (solo journeys, eights_boss.gd): play any card as if it were an 8.
func play_wild(seat: int, turn: int, card: int, chosen_suit: int) -> bool:
	if not _valid(seat, turn) or not _hands[seat].has(card) or _drew != INVALID_CARD or _pending > 0:
		return false
	if chosen_suit < 0 or chosen_suit > 3:
		return false
	_hands[seat].erase(card)
	_discard.append(card)
	_suit = chosen_suit
	_stalled = 0
	_moves += 1
	_last = {"seat": seat, "kind": "play", "card": card, "suit": _suit, "wild": true}
	if _hands[seat].is_empty():
		_finish(seat, false)
	else:
		_advance()
	return true


## Boss trick: seat takes count cards from the draw pile without using a turn. Returns how many.
func boss_draw(seat: int, count: int) -> int:
	var taken := 0
	if _active == NO_SEAT or seat < 0 or seat >= _hands.size():
		return 0
	while taken < count and _draw_available():
		if _draw.is_empty():
			_refill()
		_hands[seat].append(_draw.pop_front())
		taken += 1
	return taken


## Draw the stacked penalty cards at once and end the turn. Returns the last card drawn.
func _draw_penalty(seat: int) -> int:
	var taken := 0
	var card := INVALID_CARD
	while taken < _pending and _draw_available():
		if _draw.is_empty():
			_refill()
		card = _draw.pop_front()
		_hands[seat].append(card)
		taken += 1
	_pending = 0
	_moves += 1
	_last = {"seat": seat, "kind": "draw", "count": taken, "forced": true}
	_advance()
	return card


func _valid(seat: int, turn: int) -> bool:
	return _active != NO_SEAT and seat == _active and turn == _turn


func _draw_available() -> bool:
	return not _draw.is_empty() or _discard.size() > 1


func _refill() -> void:
	var top: int = _discard.pop_back()
	_draw.assign(_discard)
	_draw.shuffle()
	_discard.clear()
	_discard.append(top)


func _advance() -> void:
	_active = (_active + 1) % _hands.size()
	_turn += 1
	_drew = INVALID_CARD


func _hand_penalty(seat: int) -> int:
	var total := 0
	for card: int in _hands[seat]:
		total += penalty_of(card)
	return total


func _finish(winner: int, blocked: bool) -> void:
	_winner = winner
	_blocked = blocked
	_active = NO_SEAT
	_drew = INVALID_CARD
	for seat in range(_hands.size()):
		_penalties.append(_hand_penalty(seat))
		_revealed.append(Array(_hands[seat]))
	var others: Array[int] = []
	for seat in range(_hands.size()):
		if seat != winner:
			others.append(seat)
	others.sort_custom(func(a: int, b: int) -> bool:
		return _penalties[a] < _penalties[b] or (_penalties[a] == _penalties[b] and a < b))
	_places = [winner]
	_places.append_array(others)


func _is_complete_deck(deck: Array[int]) -> bool:
	if deck.size() != CARD_COUNT:
		return false
	var seen := {}
	for card in deck:
		if card < 0 or card >= CARD_COUNT or seen.has(card):
			return false
		seen[card] = true
	return true
