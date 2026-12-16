extends RefCounted
## One blackjack table against the house, pure and testable (no scene tree). The solo session
## (bj_session.gd) and the LAN match (network/matches/blackjack_match.gd) drive it.
##
## Rules: a shoe of 6 decks (options.decks), reshuffled before a hand once 75% was dealt. Each
## seat bets (min_bet..MAX_BET, never more than its chips), then two cards each and two for the
## dealer, the second face down. Dealer shows an Ace: every seat may buy insurance (half the
## bet, pays 2:1). The dealer then peeks when showing an Ace or a ten; a dealer blackjack ends
## the hand at once (a player natural pushes). Players act in seat order: hit, stand, double
## (any first two cards, also after a split), split (once, equal ranks; split Aces get one card
## each). 21 stands by itself. The dealer reveals, draws to 17 and stands on soft 17 (options.h17:
## hits it). A natural pays 3:2 rounded down (options.bonus_bj: 2:1), a win 1:1, a push returns
## the stake. options.push22: a dealer total of exactly 22 pushes every hand still standing.
## No surrender. Chips: each bet leaves the seat's stack at once; settlement pays back what is
## won; house_net counts what the house kept, so chips + house_net only change with add_chips().

const Rules = preload("res://games/blackjack/bj_rules.gd")
const DECKS := 6
const CUT := 0.75
const MIN_BET := 10
const MAX_BET := 5000
## Action codes, shared with the network (LanLobby.request_play(round, turn, code, amount)).
const BET := 0
const HIT := 1
const STAND := 2
const DOUBLE := 3
const SPLIT := 4
const INSURE := 5
const DECLINE := 6
## Sit the hand out (betting phase only).
const SIT_OUT := 7
const ACTIONS := {HIT: "hit", STAND: "stand", DOUBLE: "double", SPLIT: "split"}

## h17, push22, bonus_bj (bools), decks (int), min_bet (int).
var options: Dictionary = {}
var rng := RandomNumberGenerator.new()
var chips: Array[int] = []
## "idle", "betting", "insurance", "playing", "dealer", "done".
var phase := "idle"
var hand_no := 0
## Bumps on every change: the turn id that stale taps are checked against.
var moves := 0
## Per seat: {bet, out, hands: [{cards, bet, doubled, split, done, result, paid}], insurance,
## decided, staked, returned}.
var seats: Array = []
var dealer: Array[int] = []
var hole_shown := false
var dealer_bj := false
var active_seat := -1
var active_hand := 0
var house_net := 0
## Chips brought to the table after the start (rebuys), for the conservation check.
var added := 0
var shoe: Array[int] = []
var dealt := 0
var reshuffled := false
## The latest thing that happened: {kind, seat, hand}. kind: bet, deal, hit, stand, double,
## split, bust, insure, decline, peek, reveal, dealer_hit, settle.
var last: Dictionary = {}


func setup(seat_count: int, start_chips: Array, table_options := {}) -> void:
	options = table_options.duplicate()
	chips.clear()
	for seat in range(seat_count):
		chips.append(int(start_chips[seat]) if seat < start_chips.size() else 1000)
	seats.clear()
	for seat in range(seat_count):
		seats.append(_empty_seat())
	_reshuffle()
	phase = "idle"


func min_bet() -> int:
	return int(options.get("min_bet", MIN_BET))


## The table's own limit (options.max_bet), never above MAX_BET.
func table_max() -> int:
	return clampi(int(options.get("max_bet", MAX_BET)), min_bet(), MAX_BET)


func max_bet(seat: int) -> int:
	return mini(table_max(), chips[seat])


func shoe_size() -> int:
	return int(options.get("decks", DECKS)) * 52


## Bring chips to a seat (a rebuy). Only between hands.
func add_chips(seat: int, amount: int) -> void:
	if seat >= 0 and seat < chips.size() and amount > 0 and phase in ["idle", "done", "betting"]:
		chips[seat] += amount
		added += amount
		moves += 1


## Clear the table for the next hand. Seats without chips for the minimum sit out.
func begin_hand() -> bool:
	if phase not in ["idle", "done"]:
		return false
	reshuffled = false
	if dealt >= int(shoe.size() * CUT):
		_reshuffle()
		reshuffled = true
	for seat in range(seats.size()):
		seats[seat] = _empty_seat()
		seats[seat].out = chips[seat] < min_bet()
	dealer.clear()
	hole_shown = false
	dealer_bj = false
	active_seat = -1
	active_hand = 0
	hand_no += 1
	moves += 1
	phase = "betting"
	last = {"kind": "new_hand"}
	return true


func bet(seat: int, amount: int) -> bool:
	if phase != "betting" or not _valid(seat) or seats[seat].out or seats[seat].bet > 0:
		return false
	if amount < min_bet() or amount > max_bet(seat):
		return false
	chips[seat] -= amount
	seats[seat].bet = amount
	seats[seat].staked += amount
	moves += 1
	last = {"kind": "bet", "seat": seat}
	return true


## A seat that cannot or will not bet this hand (a player short of coins on LAN) sits it out.
## If nobody is left to play the hand ends empty. False once the seat has bet or after the deal. A seat that is already out may call it too.
func sit_out(seat: int) -> bool:
	if phase != "betting" or not _valid(seat) or seats[seat].bet > 0:
		return false
	seats[seat].out = true
	moves += 1
	last = {"kind": "sit_out", "seat": seat}
	if seats.all(func(each: Dictionary) -> bool: return each.out):
		phase = "done"
		active_seat = -1
		last = {"kind": "empty"}
	return true


## Every seat that can play has bet (and at least one has).
func ready_to_deal() -> bool:
	if phase != "betting":
		return false
	var any := false
	for seat: Dictionary in seats:
		if seat.out:
			continue
		if seat.bet <= 0:
			return false
		any = true
	return any


func deal() -> bool:
	if not ready_to_deal():
		return false
	for seat: Dictionary in seats:
		if not seat.out:
			seat.hands = [_new_hand([], seat.bet)]
	for _pass in range(2):
		for seat: Dictionary in seats:
			if not seat.out:
				seat.hands[0].cards.append(_draw())
		dealer.append(_draw())
	moves += 1
	last = {"kind": "deal"}
	if Rules.rank(dealer[0]) == 0:
		phase = "insurance"
		for index in range(seats.size()):
			var seat: Dictionary = seats[index]
			seat.decided = seat.out or chips[index] < Rules.insurance_cost(seat.bet)
		_maybe_end_insurance()
	elif Rules.points(dealer[0]) == 10:
		_peek()
	else:
		_start_play()
	return true


## Seats that still have to answer the insurance offer.
func undecided() -> Array[int]:
	var list: Array[int] = []
	if phase == "insurance":
		for index in range(seats.size()):
			if not seats[index].decided:
				list.append(index)
	return list


func insure(seat: int, take: bool) -> bool:
	if phase != "insurance" or not _valid(seat) or seats[seat].decided:
		return false
	var cost := Rules.insurance_cost(seats[seat].bet)
	if take:
		if chips[seat] < cost:
			return false
		chips[seat] -= cost
		seats[seat].insurance = cost
		seats[seat].staked += cost
	seats[seat].decided = true
	moves += 1
	last = {"kind": "insure" if take else "decline", "seat": seat}
	_maybe_end_insurance()
	return true


## Legal actions for seat right now: names from ACTIONS.
func legal(seat: int) -> Array[String]:
	var list: Array[String] = []
	if phase != "playing" or seat != active_seat:
		return list
	var hand: Dictionary = seats[seat].hands[active_hand]
	list.append("hit")
	list.append("stand")
	if hand.cards.size() == 2 and chips[seat] >= hand.bet:
		list.append("double")
		if seats[seat].hands.size() == 1 and Rules.is_pair(hand.cards):
			list.append("split")
	return list


## Apply one playing action ("hit", "stand", "double", "split") for the active seat.
func act(seat: int, turn: int, action: String) -> bool:
	if turn != moves or not legal(seat).has(action):
		return false
	var hand: Dictionary = seats[seat].hands[active_hand]
	last = {"kind": action, "seat": seat, "hand": active_hand}
	match action:
		"hit":
			hand.cards.append(_draw())
			_check_hand(hand)
		"stand":
			hand.done = true
		"double":
			chips[seat] -= hand.bet
			seats[seat].staked += hand.bet
			hand.bet *= 2
			hand.doubled = true
			hand.cards.append(_draw())
			hand.done = true
		"split":
			chips[seat] -= hand.bet
			seats[seat].staked += hand.bet
			var aces: bool = Rules.rank(hand.cards[0]) == 0
			var second := _new_hand([hand.cards[1]], hand.bet)
			hand.cards = [hand.cards[0]]
			for each: Dictionary in [hand, second]:
				each.split = true
				each.cards.append(_draw())
				each.done = aces
				_check_hand(each)
			seats[seat].hands.append(second)
	if Rules.busted(hand.cards):
		last.kind = "bust"
	moves += 1
	_advance()
	return true


## One dealer move: reveal the hole card, draw one card, or settle. Returns false outside the
## dealer phase. last.kind says which ("reveal", "dealer_hit" with soft17, "settle").
func dealer_step() -> bool:
	if phase != "dealer":
		return false
	moves += 1
	if not hole_shown:
		hole_shown = true
		last = {"kind": "reveal"}
	elif _live_hands() and Rules.dealer_hits(dealer, bool(options.get("h17", false))):
		var soft17 := Rules.value(dealer) == 17 and Rules.is_soft(dealer)
		dealer.append(_draw())
		last = {"kind": "dealer_hit", "soft17": soft17}
	else:
		_settle()
	return true


## Run the dealer to the end at once (the LAN host; the tables animate the steps).
func finish_dealer() -> void:
	while phase == "dealer":
		dealer_step()


func is_running() -> bool:
	return phase in ["betting", "insurance", "playing", "dealer"]


## Seats that ended the hand ahead.
func winners() -> Array[int]:
	var list: Array[int] = []
	if phase == "done":
		for index in range(seats.size()):
			if net(index) > 0:
				list.append(index)
	return list


## Chips won (positive) or lost this hand.
func net(seat: int) -> int:
	return int(seats[seat].returned) - int(seats[seat].staked)


## Everything every device may see. The hole card is -1 until revealed; the shoe stays private.
func public_state() -> Dictionary:
	var shown: Array[int] = dealer.duplicate()
	if not hole_shown and shown.size() > 1:
		shown[1] = Rules.HIDDEN
	var seat_views := []
	for index in range(seats.size()):
		var seat: Dictionary = seats[index]
		var hands := []
		for hand: Dictionary in seat.hands:
			var info := Rules.total(hand.cards)
			hands.append({
				"cards": hand.cards.duplicate(), "bet": hand.bet, "doubled": hand.doubled, "split": hand.split,
				"done": hand.done, "result": hand.result, "paid": hand.paid, "value": info.value, "soft": info.soft,
				"blackjack": Rules.is_blackjack(hand.cards, hand.split),
			})
		seat_views.append({
			"chips": chips[index], "bet": seat.bet, "out": seat.out, "hands": hands, "insurance": seat.insurance,
			"decided": seat.decided, "net": net(index) if phase == "done" else 0,
		})
	var dealer_info := Rules.total(shown)
	return {
		"phase": phase, "moves": moves, "turn": moves, "hand_no": hand_no, "seats": seat_views,
		"dealer_cards": shown, "dealer_value": dealer_info.value, "dealer_soft": dealer_info.soft,
		"hole_shown": hole_shown, "dealer_blackjack": dealer_bj and hole_shown,
		"active_seat": active_seat, "active_hand": active_hand, "legal": legal(active_seat) if active_seat >= 0 else [],
		"shoe_left": shoe.size() - dealt, "shoe_size": shoe.size(), "reshuffled": reshuffled,
		"min_bet": min_bet(), "max_bet": table_max(), "finished": phase == "done", "winner_seats": winners(),
		"last_action": last.duplicate(), "options": options.duplicate(),
	}


## For tests: put these cards on top of the shoe (next drawn first).
func stack(cards: Array) -> void:
	for index in range(cards.size()):
		if dealt + index < shoe.size():
			shoe[dealt + index] = int(cards[index])


func _maybe_end_insurance() -> void:
	if phase != "insurance" or not undecided().is_empty():
		return
	_peek()


func _peek() -> void:
	if Rules.is_blackjack(dealer):
		dealer_bj = true
		hole_shown = true
		for index in range(seats.size()):
			var paid: int = seats[index].insurance * 3
			chips[index] += paid
			seats[index].returned += paid
		last = {"kind": "peek", "blackjack": true}
		_settle()
	else:
		_start_play()


func _start_play() -> void:
	phase = "playing"
	for seat: Dictionary in seats:
		for hand: Dictionary in seat.hands:
			if Rules.is_blackjack(hand.cards, false):
				hand.done = true
	active_seat = -1
	active_hand = 0
	_advance()


## Move to the next hand that still needs a decision, or hand over to the dealer.
func _advance() -> void:
	for index in range(maxi(active_seat, 0), seats.size()):
		var hands: Array = seats[index].hands
		for which in range(hands.size()):
			if not hands[which].done:
				active_seat = index
				active_hand = which
				return
	active_seat = -1
	active_hand = 0
	phase = "dealer"


func _check_hand(hand: Dictionary) -> void:
	if Rules.value(hand.cards) >= 21:
		hand.done = true


## Is any hand still waiting on the dealer (not bust, not a natural already paid)?
func _live_hands() -> bool:
	for seat: Dictionary in seats:
		for hand: Dictionary in seat.hands:
			if not Rules.busted(hand.cards) and not Rules.is_blackjack(hand.cards, hand.split):
				return true
	return false


func _settle() -> void:
	var dealer_value := Rules.value(dealer)
	var push22: bool = options.get("push22", false) and dealer_value == 22
	for index in range(seats.size()):
		var seat: Dictionary = seats[index]
		for hand: Dictionary in seat.hands:
			var stake: int = hand.bet
			var mine := Rules.value(hand.cards)
			var result := "lose"
			var paid := 0
			if Rules.busted(hand.cards):
				result = "bust"
			elif Rules.is_blackjack(hand.cards, hand.split):
				if dealer_bj:
					result = "push"
					paid = stake
				else:
					result = "blackjack"
					paid = Rules.blackjack_return(stake, bool(options.get("bonus_bj", false)))
			elif dealer_bj:
				result = "lose"
			elif push22:
				result = "push"
				paid = stake
			elif dealer_value > 21 or mine > dealer_value:
				result = "win"
				paid = stake * 2
			elif mine == dealer_value:
				result = "push"
				paid = stake
			hand.result = result
			hand.paid = paid
			hand.done = true
			chips[index] += paid
			seat.returned += paid
		house_net += int(seat.staked) - int(seat.returned)
	hole_shown = true
	active_seat = -1
	phase = "done"
	moves += 1
	last = {"kind": "settle", "push22": push22}


func _draw() -> int:
	if dealt >= shoe.size():
		_reshuffle()
		reshuffled = true
	dealt += 1
	return shoe[dealt - 1]


func _reshuffle() -> void:
	shoe.clear()
	for _deck in range(int(options.get("decks", DECKS))):
		for card in range(52):
			shoe.append(card)
	for index in range(shoe.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var held := shoe[index]
		shoe[index] = shoe[other]
		shoe[other] = held
	dealt = 0


func _valid(seat: int) -> bool:
	return seat >= 0 and seat < seats.size()


func _new_hand(cards: Array, stake: int) -> Dictionary:
	return {"cards": cards.duplicate(), "bet": stake, "doubled": false, "split": false, "done": false, "result": "", "paid": 0}


func _empty_seat() -> Dictionary:
	return {"bet": 0, "out": false, "hands": [], "insurance": 0, "decided": true, "staked": 0, "returned": 0}
