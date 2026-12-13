extends RefCounted
## Go Fish rules, host side, no UI. Seats are zero-based.
##
## Rules:
## - 2-6 players, 52 cards, no Joker. Deal 7 each (5 each with 4 or more players);
##   the rest is the pond.
## - On your turn ask one opponent who still has cards for a rank you hold.
##   If they have any, they give you all of them and you go again.
##   Otherwise "Go fish!": draw one card from the pond. If it is the rank you asked
##   for you go again, otherwise the turn passes to the next seat that has cards.
##   With an empty pond a miss simply passes the turn.
## - Four of a rank make a book, laid down at once (also straight after the deal).
## - Whenever a hand empties, that player draws 1 card from the pond. With the pond
##   empty they are out for the rest of the round.
## - The round ends when all 13 books are made. Most books wins; ties share the win.
## Journey options (solo levels only, set in `options` before start; LAN leaves it empty):
## - "deal": int, cards dealt to each player instead of 7/5.
## - "lucky": a lucky catch (the fished card has the asked rank) also draws one bonus card.
## - "race": int, the round ends as soon as one player has that many books.
## Card IDs are suit * 13 + rank (suits: clubs, diamonds, hearts, spades; rank 0 = Ace).
## public_state() never contains a card ID: only counts, books and the ask log.

const MIN_PLAYERS := 2
const MAX_PLAYERS := 6
const CARD_COUNT := 52
const RANK_COUNT := 13
const NO_SEAT := -1
const INVALID_CARD := -1
const LOG_SIZE := 6

## Rule twists, see the header.
var options := {}

var _hands: Array[Array] = []
var _pond: Array[int] = []  ## index 0 is the top of the pond
var _books: Array[Array] = []  ## ranks booked, per seat, in the order they were made
var _active := NO_SEAT
var _turn := 0
var _moves := 0
var _finished := false
var _last: Dictionary = {}
var _log: Array[Dictionary] = []
var _drawn := INVALID_CARD  ## the last card drawn from the pond by an ask
var _drawer := NO_SEAT
var _places: Array[int] = []
var _winners: Array[int] = []


static func rank_of(card: int) -> int:
	return card % RANK_COUNT


static func hand_size_for(player_count: int) -> int:
	return 7 if player_count <= 3 else 5


## An ordered deck may be supplied for tests: dealt round-robin from the front, the rest
## is the pond. A rejected start leaves the current round intact.
func start(player_count: int, ordered_deck: Array[int] = [], first_seat := 0) -> bool:
	if player_count < MIN_PLAYERS or player_count > MAX_PLAYERS:
		return false
	var deck: Array[int] = ordered_deck.duplicate()
	if deck.is_empty():
		deck.assign(range(CARD_COUNT))
		deck.shuffle()
	elif not _is_complete_deck(deck):
		return false
	_hands.clear()
	_books.clear()
	_log.clear()
	_places.clear()
	_winners.clear()
	_last = {}
	_finished = false
	_turn = 0
	_moves = 0
	_drawn = INVALID_CARD
	_drawer = NO_SEAT
	for seat in range(player_count):
		var hand: Array[int] = []
		_hands.append(hand)
		var books: Array[int] = []
		_books.append(books)
	var index := 0
	for lap in range(int(options.get("deal", hand_size_for(player_count)))):
		for seat in range(player_count):
			_hands[seat].append(deck[index])
			index += 1
	_pond.assign(deck.slice(index))
	var opening: Array = []
	for seat in range(player_count):
		for rank in range(RANK_COUNT):
			if _book_if_complete(seat, rank):
				opening.append([seat, rank])
	_refill_empty_hands()
	_active = NO_SEAT
	_set_active(posmod(first_seat, player_count))
	if not opening.is_empty():
		_last = {"kind": "deal", "seat": NO_SEAT, "books": opening}
	return true


func is_running() -> bool:
	return not _finished and _active != NO_SEAT


## The active seat asks target for rank. Returns false when the request is rejected.
func ask(seat: int, turn: int, target: int, rank: int) -> bool:
	if not can_ask(seat, target, rank) or turn != _turn:
		return false
	var given: Array[int] = []
	for card: int in _hands[target]:
		if rank_of(card) == rank:
			given.append(card)
	var entry := {
		"kind": "ask", "seat": seat, "target": target, "rank": rank, "got": given.size(),
		"fished": false, "lucky": false, "again": false, "books": [], "refills": [], "out": [],
	}
	_drawn = INVALID_CARD
	_drawer = NO_SEAT
	if not given.is_empty():
		for card in given:
			_hands[target].erase(card)
			_hands[seat].append(card)
		entry.again = true
		if _book_if_complete(seat, rank):
			entry.books.append([seat, rank])
	elif not _pond.is_empty():
		var card: int = _pond.pop_front()
		_hands[seat].append(card)
		_drawn = card
		_drawer = seat
		entry.fished = true
		entry.lucky = rank_of(card) == rank
		entry.again = entry.lucky
		if _book_if_complete(seat, rank_of(card)):
			entry.books.append([seat, rank_of(card)])
		if entry.lucky and options.get("lucky", false) and not _pond.is_empty():
			var bonus: int = _pond.pop_front()
			_hands[seat].append(bonus)
			entry.bonus = true
			if _book_if_complete(seat, rank_of(bonus)):
				entry.books.append([seat, rank_of(bonus)])
	entry.refills = _refill_empty_hands()
	_moves += 1
	_turn += 1
	if _book_total() >= RANK_COUNT or _race_won():
		_finish()
	else:
		for each in range(_hands.size()):
			if _hands[each].is_empty():
				entry.out.append(each)
		if entry.again and not _hands[seat].is_empty():
			_active = seat
		else:
			entry.again = false
			_set_active((seat + 1) % _hands.size())
	_last = entry
	_log.append(entry)
	if _log.size() > LOG_SIZE:
		_log.pop_front()
	return true


func can_ask(seat: int, target: int, rank: int) -> bool:
	if not is_running() or seat != _active or target == seat:
		return false
	if target < 0 or target >= _hands.size() or rank < 0 or rank >= RANK_COUNT:
		return false
	return not _hands[target].is_empty() and has_rank(seat, rank)


func has_rank(seat: int, rank: int) -> bool:
	if seat < 0 or seat >= _hands.size():
		return false
	return _hands[seat].any(func(card: int) -> bool: return rank_of(card) == rank)


## Ranks the seat may ask for: the ones it holds, low to high.
func askable_ranks(seat: int) -> Array[int]:
	var ranks: Array[int] = []
	if seat < 0 or seat >= _hands.size():
		return ranks
	for card: int in _hands[seat]:
		if not ranks.has(rank_of(card)):
			ranks.append(rank_of(card))
	ranks.sort()
	return ranks


## Opponents the seat may ask now: everyone else who still holds cards.
func targets(seat: int) -> Array[int]:
	var seats: Array[int] = []
	for other in range(_hands.size()):
		if other != seat and not _hands[other].is_empty():
			seats.append(other)
	return seats


## The card the last ask fished from the pond, for the drawer only.
func drawn_card_for(seat: int) -> int:
	return _drawn if seat == _drawer and seat != NO_SEAT else INVALID_CARD


func hand_for(seat: int) -> Array[int]:
	var cards: Array[int] = []
	if seat >= 0 and seat < _hands.size():
		cards.assign(_hands[seat])
	return cards


func books_for(seat: int) -> Array[int]:
	var ranks: Array[int] = []
	if seat >= 0 and seat < _books.size():
		ranks.assign(_books[seat])
	return ranks


func pond_count() -> int:
	return _pond.size()


## Every card is in exactly one place: a hand, the pond, or a book (4 cards each).
func card_total() -> int:
	var total := _pond.size() + _book_total() * 4
	for hand in _hands:
		total += hand.size()
	return total


func winners() -> Array[int]:
	return _winners.duplicate()


func public_state() -> Dictionary:
	var sizes: Array[int] = []
	var book_counts: Array[int] = []
	var books: Array = []
	for seat in range(_hands.size()):
		sizes.append(_hands[seat].size())
		book_counts.append(_books[seat].size())
		books.append(_books[seat].duplicate())
	var out: Array[int] = []
	for seat in range(_hands.size()):
		if sizes[seat] == 0:
			out.append(seat)
	return {
		"hand_sizes": sizes, "book_counts": book_counts, "books": books, "pond_count": _pond.size(),
		"active_seat": _active, "turn": _turn, "moves": _moves, "finished": _finished,
		"last_action": _last.duplicate(true), "log": _log.duplicate(true), "out_seats": out,
		"winner_seat": _winners[0] if not _winners.is_empty() else NO_SEAT,
		"winner_seats": _winners.duplicate(), "finish_order": _places.duplicate(),
		"race_goal": int(options.get("race", 0)),
	}


## Boss trick (solo journeys, fish_boss.gd): seat takes the turn again right away.
func boss_turn(seat: int) -> bool:
	if not is_running() or seat < 0 or seat >= _hands.size() or _hands[seat].is_empty():
		return false
	_active = seat
	_turn += 1
	_last.again = true
	return true


## Boss trick: seat fishes one extra card from the pond (and books it if it completes one).
func boss_fish(seat: int) -> bool:
	if not is_running() or _pond.is_empty() or seat < 0 or seat >= _hands.size():
		return false
	var card: int = _pond.pop_front()
	_hands[seat].append(card)
	if _book_if_complete(seat, rank_of(card)):
		_last.books.append([seat, rank_of(card)])
		if _book_total() >= RANK_COUNT or _race_won():
			_finish()
	return true


func _set_active(from_seat: int) -> void:
	var count := _hands.size()
	for step in range(count):
		var seat := (from_seat + step) % count
		if not _hands[seat].is_empty():
			_active = seat
			return
	_finish()


func _book_if_complete(seat: int, rank: int) -> bool:
	var cards: Array = _hands[seat].filter(func(card: int) -> bool: return rank_of(card) == rank)
	if cards.size() < 4:
		return false
	for card in cards:
		_hands[seat].erase(card)
	_books[seat].append(rank)
	return true


## Every empty hand draws one card from the pond, in seat order. Returns the seats that drew.
func _refill_empty_hands() -> Array:
	var drew: Array = []
	for seat in range(_hands.size()):
		if _hands[seat].is_empty() and not _pond.is_empty():
			_hands[seat].append(_pond.pop_front())
			drew.append(seat)
	return drew


func _race_won() -> bool:
	var goal := int(options.get("race", 0))
	return goal > 0 and _books.any(func(books: Array) -> bool: return books.size() >= goal)


func _book_total() -> int:
	var total := 0
	for books in _books:
		total += books.size()
	return total


func _finish() -> void:
	_finished = true
	_active = NO_SEAT
	var seats: Array[int] = []
	seats.assign(range(_hands.size()))
	seats.sort_custom(func(a: int, b: int) -> bool:
		return _books[a].size() > _books[b].size() or (_books[a].size() == _books[b].size() and a < b))
	_places = seats
	_winners.clear()
	var best := _books[seats[0]].size()
	for seat in seats:
		if _books[seat].size() == best:
			_winners.append(seat)


func _is_complete_deck(deck: Array[int]) -> bool:
	if deck.size() != CARD_COUNT:
		return false
	var seen := {}
	for card in deck:
		if card < 0 or card >= CARD_COUNT or seen.has(card):
			return false
		seen[card] = true
	return true
