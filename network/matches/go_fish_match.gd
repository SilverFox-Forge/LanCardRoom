extends "res://network/matches/lan_game.gd"
## Go Fish over LAN. Night points: +3 for each player with the most books (ties share),
## +1 for the next best book count when at least three play. Places follow book counts.
## Views carry counts, books and the public ask log only. A seat's own view adds its hand
## and the card it just fished; spectators get none of that.

const Rules = preload("res://games/go_fish/fish_round.gd")
const Profile = preload("res://ui/profile.gd")
const Bot = preload("res://games/go_fish/fish_bot.gd")
const Session = preload("res://games/go_fish/fish_session.gd")
const ID := "fish"
const TITLE := "Go Fish"

var _round := Rules.new()
## What bot seats remember of the public ask log, shared like in solo.
var _memory := Bot.new()


func min_players() -> int:
	return Rules.MIN_PLAYERS


func start(seat_count: int, first_seat: int) -> bool:
	var deck: Array[int] = []
	if not _round.start(seat_count, deck, first_seat):
		return false
	_memory.reset()
	_memory.observe(_round.public_state().last_action)
	return true


func is_running() -> bool:
	return _round.is_running()


func turn() -> int:
	return _round.public_state().turn


func apply(seat: int, kind: String, turn_id: int, args: Array) -> bool:
	if kind == "ask" and args.size() == 2 and _round.ask(seat, turn_id, int(args[0]), int(args[1])):
		_memory.observe(_round.public_state().last_action)
		return true
	return false


func public_view() -> Dictionary:
	return _round.public_state()


func seat_view(seat: int) -> Dictionary:
	return {
		"hand": _round.hand_for(seat), "ranks": _round.askable_ranks(seat), "targets": _round.targets(seat),
		"drawn_card": _round.drawn_card_for(seat), "asking": {}, "quip": {},
	}


func spectator_view() -> Dictionary:
	return {"hand": [], "ranks": [], "targets": [], "drawn_card": INVALID_CARD, "asking": {}, "quip": {}}


func finish_order() -> Array[int]:
	var order: Array[int] = []
	order.assign(_round.public_state().finish_order)
	return order


func winners() -> Array[int]:
	return _round.winners()


func night_points() -> Array[int]:
	var state := _round.public_state()
	var counts: Array = state.book_counts
	var top: Array = state.winner_seats
	var runner_up := -1
	for seat in range(counts.size()):
		if not top.has(seat):
			runner_up = maxi(runner_up, counts[seat])
	var points: Array[int] = []
	for seat in range(counts.size()):
		if top.has(seat):
			points.append(3)
		elif counts.size() >= 3 and counts[seat] == runner_up and runner_up > 0:
			points.append(1)
		else:
			points.append(0)
	return points


## Like solo: think, then the question hangs before the answer.
func bot_delay(_seat: int, speed: int, _skill: int, pace: float) -> float:
	return (Session.THINK_DELAYS[speed] + Session.ASK_DELAYS[speed]) * pace


## fish_bot.gd with this seat's hand and the public ask log; else the first open ask.
func bot_moves(seat: int, skill: int) -> Array:
	var targets := _round.targets(seat)
	var ranks := _round.askable_ranks(seat)
	if targets.is_empty() or ranks.is_empty():
		return []
	var choice := Bot.decide(_memory, seat, _round.hand_for(seat), targets, Session.RECALL[skill])
	return [["ask", [int(choice.target), int(choice.rank)]], ["ask", [targets[0], ranks[0]]]]


## Record the local player's finished round in the profile stats (mode "fish").
static func record_stats(view: Dictionary) -> void:
	var seat: int = view.your_seat
	var won: bool = (view.get("winner_seats", []) as Array).has(seat)
	var place: int = 1 if won else (view.get("finish_order", []) as Array).find(seat) + 1
	Profile.record_game("fish", won, place)
	preload("res://ui/friends.gd").record_view(view, won)
