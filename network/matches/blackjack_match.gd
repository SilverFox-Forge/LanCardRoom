extends "res://network/matches/lan_game.gd"
## Blackjack over LAN: up to 5 seats play their own hands against the house, which the host
## runs (games/blackjack/bj_round.gd). One room round is one hand: everyone bets (any order),
## the deal follows the last bet, then insurance when the dealer shows an Ace, then each seat
## plays in turn and the host runs the dealer to the end at once (the tables animate it).
## Actions travel as LanLobby.request_play(round_id, turn, code, amount), i.e. kind "play"
## with [code, amount] and the bj_round.gd codes; the turn id is the round's move counter.
## Hidden information: the hole card is -1 in every view until the dealer reveals it, and the
## shoe never leaves the host. Hands are face up, so seat_view() adds nothing private.
## Real coins: every player plays with the coins in their OWN wallet. The host never knows or
## changes anyone's wallet. Its round only keeps virtual table stacks (refreshed every hand, so
## doubling and splitting always work on the host) and the public results; each device debits
## and credits its own wallet from those results (games/blackjack/bj_wallet.gd), and limits
## its own player's bets, doubles and insurance to that wallet. A player who cannot cover the
## minimum sits the hand out (SIT_OUT). The table minimum and cap are TABLE_MIN and TABLE_MAX.
## Bots (network/lan_bots.gd, negative ids) play with virtual stacks. LAN bots (network/lan_bots.gd, negative
## ids) bet and decline insurance by themselves, then play through bot_moves().
## Night points: +3 for ending the hand ahead, +1 for breaking even.

const Round = preload("res://games/blackjack/bj_round.gd")
const Bot = preload("res://games/blackjack/bj_bot.gd")
const Profile = preload("res://ui/profile.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const ID := "blackjack"
const TITLE := "Blackjack"
const SEATS := 5
## Table limits (the cap guards a big bet), and the virtual stack the host gives a person
## each hand: enough for the biggest bet plus doubles, splits and insurance.
const TABLE_MIN := 10
const TABLE_MAX := 500
const PERSON_STACK := TABLE_MAX * 5
const BOT_STACK := 1000
const DEALER_NAME := "Honey"
const DEALER_FACE := 12
const THINK_DELAYS := [2.0, 1.4, 0.9]

var _round := Round.new()
var _ids: Array[int] = []


func min_players() -> int:
	return 1


func max_players() -> int:
	return SEATS


func start(seat_count: int, _first_seat: int) -> bool:
	if seat_count < 1 or seat_count > SEATS:
		return false
	_ids.clear()
	var lobby := _lobby()
	if lobby != null:
		var roster: Array = lobby.players()
		for index in range(mini(seat_count, roster.size())):
			_ids.append(int(roster[index].id))
	while _ids.size() < seat_count:
		_ids.append(-90000 - _ids.size())
	var stacks := []
	for id: int in _ids:
		stacks.append(BOT_STACK if id < 0 else PERSON_STACK)
	_round.rng.randomize()
	_round.setup(seat_count, stacks, {"min_bet": TABLE_MIN, "max_bet": TABLE_MAX})
	_round.begin_hand()
	for seat in range(seat_count):
		if _ids[seat] < 0 and lobby != null:
			_round.bet(seat, Bot.bet(_round.chips[seat], _round.min_bet(), Difficulty.current()))
	_after_change()
	return true


func is_running() -> bool:
	return _round.is_running()


func turn() -> int:
	return _round.moves


func apply(seat: int, kind: String, turn_id: int, args: Array) -> bool:
	if kind != "play" or args.size() != 2 or seat < 0 or seat >= _ids.size():
		return false
	var code := int(args[0])
	var done := false
	match code:
		Round.BET:
			done = _round.bet(seat, int(args[1]))
		Round.INSURE, Round.DECLINE:
			done = _round.insure(seat, code == Round.INSURE)
		Round.SIT_OUT:
			done = _round.sit_out(seat)
		_:
			if Round.ACTIONS.has(code):
				done = _round.act(seat, turn_id, Round.ACTIONS[code])
	if done:
		_after_change()
	return done


## Deal once everyone bet, let bots answer insurance, and run the dealer when it is its turn.
func _after_change() -> void:
	if _round.ready_to_deal():
		_round.deal()
	for seat: int in _round.undecided():
		if _ids[seat] < 0:
			_round.insure(seat, false)
	_round.finish_dealer()


func public_view() -> Dictionary:
	var view := _round.public_state()
	view.hand_no = 1
	# Seat chips are virtual on the host: tables show only your own wallet.
	view.real_money = true
	view.hide_chips = true
	view.dealer_name = DEALER_NAME
	view.dealer_face = DEALER_FACE
	return view


func seat_view(_seat: int) -> Dictionary:
	return {"quip": {}}


func spectator_view() -> Dictionary:
	return {"quip": {}}


## Seats by chips won this hand, best first.
func finish_order() -> Array[int]:
	var order: Array[int] = []
	for seat in range(_ids.size()):
		order.append(seat)
	order.sort_custom(func(a: int, b: int) -> bool: return _round.net(a) > _round.net(b))
	return order


func winners() -> Array[int]:
	return _round.winners()


func night_points() -> Array[int]:
	var points: Array[int] = []
	for seat in range(_ids.size()):
		var net := _round.net(seat)
		points.append(3 if net > 0 else (1 if net == 0 and int(_round.seats[seat].staked) > 0 else 0))
	return points


func bot_delay(seat: int, speed: int, _skill: int, pace: float) -> float:
	return THINK_DELAYS[clampi(speed, 0, THINK_DELAYS.size() - 1)] * pace + 0.5 * _new_cards(seat)


## The bot's playing decision, then Stand as the fallback.
func bot_moves(seat: int, skill: int) -> Array:
	if _round.phase != "playing" or _round.active_seat != seat:
		return []
	var cards: Array = _round.seats[seat].hands[_round.active_hand].cards
	var choice := Bot.decide(cards, _round.dealer[0], _round.legal(seat), skill)
	var code := Round.STAND
	for each: int in Round.ACTIONS:
		if Round.ACTIONS[each] == choice:
			code = each
	return [["play", [code, 0]], ["play", [Round.STAND, 0]]]


## Right after the deal, give the table time to show every card before the first bot moves.
func _new_cards(_seat: int) -> int:
	return 2 * _ids.size() + 2 if _round.last.get("kind", "") == "deal" else 1


## Record the local player's finished hand in the profile stats (mode "blackjack").
## A win is a hand that ended with net profit. False when you had no stake (watching).
static func record_stats(view: Dictionary) -> bool:
	var seat: int = view.get("your_seat", -1)
	var seats: Array = view.get("seats", [])
	if seat < 0 or seat >= seats.size() or Array(seats[seat].get("hands", [])).is_empty():
		return false
	var net: int = seats[seat].get("net", 0)
	Profile.record_game("blackjack", net > 0, 1 if net > 0 else 0)
	preload("res://ui/friends.gd").record_view(view, net > 0)
	return true


static func _lobby() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("LanLobby") if tree != null else null
