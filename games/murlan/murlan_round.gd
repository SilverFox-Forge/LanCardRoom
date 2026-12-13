extends RefCounted
## One round of Murlan, host side, no UI. Seats are zero-based, play goes to seat + 1.
##
## Rules (classic Albanian Murlan, 2-4 players):
## - 54 cards (52 + two Jokers), dealt one at a time from options.first; the first seats get
##   the leftovers (4 players: 14, 14, 13, 13).
## - Round 1: the holder of the 3 of spades leads (any play; the 3 need not be in it).
## - From round 2 the room may pass options.exchange = [winner, loser] (last round's first
##   out and its Murlan). The Murlan's single highest card goes to the winner at the deal,
##   then the winner must give() one card of their choice back. Only then does play start,
##   and the winner leads. options.leader also sets the leader without an exchange.
## - The leader plays any combination (murlan_rules.gd). Each next player with cards must
##   beat it with the same kind and size, or a bomb, or pass. Passing does not lock you out
##   of the trick. When everyone else with cards has passed in a row after a play, the trick
##   is cleared and its player leads; if they went out, the next seat with cards leads.
## - Emptying your hand takes the next place. The last player with cards is the Murlan.
## - options.teams (exactly 4 seats): Team Murlan, 0 + 2 vs 1 + 3 (murlan_teams.gd). Partners may
##   not bomb each other's play, and the round stops once both partners of a team are out.
## Card IDs reach public_state() only for cards played face up on the table.

const Rules = preload("res://games/murlan/murlan_rules.gd")
const Teams = preload("res://games/murlan/murlan_teams.gd")
const MIN_PLAYERS := 2
const MAX_PLAYERS := 4
const NO_SEAT := -1
const LOG_SIZE := 8

var _hands: Array[Array] = []
var _played: Array[int] = []  ## every card played this round, in order
var _active := NO_SEAT
var _turn := 0
var _moves := 0
var _phase := "done"  ## "exchange", "play" or "done"
var _trick: Dictionary = {}  ## {seat, cards, combo} of the play to beat, or {} on a lead
var _trick_plays: Array = []  ## [{seat, cards}] in the current trick, oldest first
var _passed: Array[int] = []
var _out: Array[int] = []
var _loser := NO_SEAT
var _last: Dictionary = {}
var _log: Array[Dictionary] = []
var _exchange: Dictionary = {}  ## {winner, loser, taken, given}; cards stay private
var _first_out := false  ## journey option: the round ends as soon as one player is out
var _rest: Array[int] = []  ## seats still holding cards at the end, fewest cards first
var _teams := false  ## Team Murlan, 4 seats


## options: deck (ordered Array[int], for tests), first (deal start seat),
## exchange ([winner, loser]), leader (seat). A rejected start keeps the current round.
func start(player_count: int, options: Dictionary = {}) -> bool:
	if player_count < MIN_PLAYERS or player_count > MAX_PLAYERS:
		return false
	var deck: Array[int] = []
	deck.assign(options.get("deck", []))
	if deck.is_empty():
		deck.assign(range(Rules.DECK_SIZE))
		deck.shuffle()
	elif not _complete(deck):
		return false
	_hands.clear()
	for seat in range(player_count):
		var hand: Array[int] = []
		_hands.append(hand)
	var first := posmod(int(options.get("first", 0)), player_count)
	for index in range(deck.size()):
		_hands[(first + index) % player_count].append(deck[index])
	_played.clear()
	_trick = {}
	_trick_plays.clear()
	_passed.clear()
	_out.clear()
	_log.clear()
	_loser = NO_SEAT
	_first_out = bool(options.get("first_out", false))
	_teams = bool(options.get("teams", false)) and player_count == Teams.SEATS
	_rest.clear()
	_turn = 0
	_moves = 0
	_exchange = {}
	_last = {"kind": "deal"}
	var swap: Array = options.get("exchange", [])
	var leader := int(options.get("leader", NO_SEAT))
	if swap.size() == 2 and _seat_ok(int(swap[0])) and _seat_ok(int(swap[1])) and swap[0] != swap[1]:
		var winner := int(swap[0])
		var loser := int(swap[1])
		var card := Rules.highest(_hands[loser])
		_hands[loser].erase(card)
		_hands[winner].append(card)
		_exchange = {"winner": winner, "loser": loser, "taken": card, "given": -1}
		_phase = "exchange"
		_active = winner
		_last = {"kind": "deal", "exchange": true, "seat": loser, "target": winner}
		return true
	_phase = "play"
	if _seat_ok(leader):
		_active = leader
	else:
		_active = 0
		for seat in range(player_count):
			if _hands[seat].has(Rules.THREE_OF_SPADES):
				_active = seat
	_last.seat = _active
	return true


func is_running() -> bool:
	return _phase != "done" and _active != NO_SEAT


func phase() -> String:
	return _phase


func turn() -> int:
	return _turn


## The exchange: last round's winner gives one card back to the Murlan.
func give(seat: int, turn_id: int, card: int) -> bool:
	if _phase != "exchange" or seat != _active or turn_id != _turn or not _hands[seat].has(card):
		return false
	var loser: int = _exchange.loser
	_hands[seat].erase(card)
	_hands[loser].append(card)
	_exchange.given = card
	_phase = "play"
	_turn += 1
	_moves += 1
	_record({"kind": "exchange", "seat": seat, "target": loser})
	return true


## Play cards from seat's hand on the table. Returns false when the play is not allowed.
func play(seat: int, turn_id: int, cards: Array) -> bool:
	if not can_play(seat, cards) or turn_id != _turn:
		return false
	var value := Rules.classify(cards)
	var typed := Rules.sorted(cards)
	for card in typed:
		_hands[seat].erase(card)
		_played.append(card)
	_trick = {"seat": seat, "cards": typed, "combo": value}
	_trick_plays.append({"seat": seat, "cards": typed})
	_passed.clear()
	var entry := {"kind": "play", "seat": seat, "cards": typed, "combo": value, "out": false, "place": 0}
	if _hands[seat].is_empty():
		_out.append(seat)
		entry.out = true
		entry.place = _out.size()
	_turn += 1
	_moves += 1
	var left := _with_cards()
	if left.size() <= 1 or (_first_out and not _out.is_empty()) or (_teams and Teams.team_out(_out)):
		_finish(left)
	else:
		_active = _next_with_cards(seat)
	_record(entry)
	return true


func can_play(seat: int, cards: Array) -> bool:
	if _phase != "play" or seat != _active:
		return false
	for card in cards:
		if not (card is int) or not _hands[seat].has(card):
			return false
	var value := Rules.classify(cards)
	if _teams and not _trick.is_empty() and value.get("kind", "") == "bomb" and int(_trick.seat) == Teams.partner(seat):
		return false  # no bombing your partner
	return Rules.beats(value, _trick.get("combo", {}))


func can_pass(seat: int) -> bool:
	return _phase == "play" and seat == _active and not _trick.is_empty()


func pass_turn(seat: int, turn_id: int) -> bool:
	if not can_pass(seat) or turn_id != _turn:
		return false
	_passed.append(seat)
	_turn += 1
	_moves += 1
	var owner: int = _trick.seat
	var entry := {"kind": "pass", "seat": seat, "cleared": false}
	var waiting := _with_cards().filter(func(other: int) -> bool: return other != owner and not _passed.has(other))
	if waiting.is_empty():
		entry.cleared = true
		entry.owner = owner
		_active = owner if not _hands[owner].is_empty() else _next_with_cards(owner)
		entry.leader = _active
		_trick = {}
		_trick_plays.clear()
		_passed.clear()
	else:
		_active = _next_with_cards(seat)
	_record(entry)
	return true


## Boss trick (solo journeys, murlan_boss.gd): trade two cards between hands before anyone plays.
func swap_cards(seat_a: int, card_a: int, seat_b: int, card_b: int) -> bool:
	if _moves > 0 or not _seat_ok(seat_a) or not _seat_ok(seat_b) or seat_a == seat_b:
		return false
	if not _hands[seat_a].has(card_a) or not _hands[seat_b].has(card_b):
		return false
	_hands[seat_a].erase(card_a)
	_hands[seat_b].erase(card_b)
	_hands[seat_a].append(card_b)
	_hands[seat_b].append(card_a)
	return true


## Every play the seat may make now ([] when it is not its turn).
func legal_plays(seat: int) -> Array[Dictionary]:
	if _phase != "play" or seat != _active:
		return []
	var plays := Rules.legal_plays(_hands[seat], _trick.get("combo", {}))
	if _teams and not _trick.is_empty() and int(_trick.seat) == Teams.partner(seat):
		plays.assign(plays.filter(func(option: Dictionary) -> bool: return option.combo.kind != "bomb"))
	return plays


func hand_for(seat: int) -> Array[int]:
	var cards: Array[int] = []
	if _seat_ok(seat):
		cards.assign(Rules.sorted(_hands[seat]))
	return cards


## The exchange as seen by seat: only the winner and the Murlan learn the cards.
func exchange_for(seat: int) -> Dictionary:
	if _exchange.is_empty() or (seat != _exchange.winner and seat != _exchange.loser):
		return {}
	var mine := _exchange.duplicate()
	mine.role = "winner" if seat == _exchange.winner else "loser"
	return mine


func trick_combo() -> Dictionary:
	return _trick.get("combo", {}).duplicate()


func places() -> Array[int]:
	var order: Array[int] = _out.duplicate()
	order.append_array(_rest)
	return order


## Every card is in one hand or on the played pile.
func card_total() -> int:
	var total := _played.size()
	for hand in _hands:
		total += hand.size()
	return total


func public_state() -> Dictionary:
	var sizes: Array[int] = []
	for hand in _hands:
		sizes.append(hand.size())
	var trick := {}
	if not _trick.is_empty():
		trick = {"seat": _trick.seat, "cards": _trick.cards.duplicate(), "combo": _trick.combo.duplicate(), "label": Rules.describe(_trick.combo)}
	var swap := {}
	if not _exchange.is_empty():
		swap = {"winner": _exchange.winner, "loser": _exchange.loser, "done": _phase != "exchange"}
	return {
		"hand_sizes": sizes, "active_seat": _active, "turn": _turn, "moves": _moves, "phase": _phase,
		"finished": _phase == "done", "trick": trick, "trick_plays": _trick_plays.duplicate(true),
		"passed": _passed.duplicate(), "out_order": _out.duplicate(), "finish_order": places(),
		"loser_seat": _loser, "winner_seat": _out[0] if not _out.is_empty() else NO_SEAT,
		"last_action": _last.duplicate(true), "log": _log.duplicate(true), "exchange": swap,
		"played_count": _played.size(), "teams": _teams, "winning_team": _winning_team(),
		"next_exchange": _next_exchange(),
	}


## Team Murlan only: the winning team once the round is over, else -1.
func _winning_team() -> int:
	return Teams.winning_team(places()) if _teams and _phase == "done" else -1


## [winner, loser] of the exchange before the next round (empty while running).
func _next_exchange() -> Array:
	if _phase != "done":
		return []
	var order := places()
	return Teams.exchange_pair(order) if _teams else [order[0], order[-1]]


func _finish(left: Array) -> void:
	_phase = "done"
	_active = NO_SEAT
	_rest.assign(left)
	_rest.sort_custom(func(a: int, b: int) -> bool:
		return _hands[a].size() < _hands[b].size() or (_hands[a].size() == _hands[b].size() and a < b))
	_loser = _rest[-1] if not _rest.is_empty() else NO_SEAT


func _record(entry: Dictionary) -> void:
	_last = entry
	_log.append(entry)
	if _log.size() > LOG_SIZE:
		_log.pop_front()


func _with_cards() -> Array[int]:
	var seats: Array[int] = []
	for seat in range(_hands.size()):
		if not _hands[seat].is_empty():
			seats.append(seat)
	return seats


func _next_with_cards(from_seat: int) -> int:
	var count := _hands.size()
	for step in range(1, count + 1):
		var seat := (from_seat + step) % count
		if not _hands[seat].is_empty():
			return seat
	return NO_SEAT


func _seat_ok(seat: int) -> bool:
	return seat >= 0 and seat < _hands.size()


func _complete(deck: Array[int]) -> bool:
	if deck.size() != Rules.DECK_SIZE:
		return false
	var seen := {}
	for card in deck:
		if card < 0 or card >= Rules.DECK_SIZE or seen.has(card):
			return false
		seen[card] = true
	return true
