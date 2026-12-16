extends "res://network/matches/lan_game.gd"
## Crazy Eights over LAN. Night points: the winner +3, second place +1 when at least three
## play, everyone else 0. Places come from the round: winner first, then lowest penalty.

const Rules = preload("res://games/crazy_eights/eights_round.gd")
const Profile = preload("res://ui/profile.gd")
const Bot = preload("res://games/crazy_eights/eights_bot.gd")
const Session = preload("res://games/crazy_eights/eights_session.gd")
const ID := "eights"
const TITLE := "Crazy Eights"

var _round := Rules.new()


func min_players() -> int:
	return Rules.MIN_PLAYERS


func start(seat_count: int, first_seat: int) -> bool:
	var deck: Array[int] = []
	return _round.start(seat_count, deck, first_seat)


func is_running() -> bool:
	return _round.is_running()


func turn() -> int:
	return _round.public_state().turn


func apply(seat: int, kind: String, turn_id: int, args: Array) -> bool:
	match kind:
		"play":
			return args.size() == 2 and _round.play(seat, turn_id, int(args[0]), int(args[1]))
		"draw":
			return _round.draw(seat, turn_id) != Rules.INVALID_CARD
		"pass":
			return _round.pass_turn(seat, turn_id)
	return false


func public_view() -> Dictionary:
	return _round.public_state()


func seat_view(seat: int) -> Dictionary:
	var active: bool = _round.public_state().active_seat == seat
	return {
		"hand": _round.hand_for(seat), "legal": _round.legal_cards(seat),
		"can_draw": _round.can_draw(seat), "can_pass": _round.can_pass(seat),
		"drawn_card": _round.drawn_card() if active else INVALID_CARD,
		"aim_card": INVALID_CARD, "aim_draw": false, "quip": {},
	}


func spectator_view() -> Dictionary:
	return {
		"hand": [], "legal": [], "can_draw": false, "can_pass": false,
		"drawn_card": INVALID_CARD, "aim_card": INVALID_CARD, "aim_draw": false, "quip": {},
	}


func finish_order() -> Array[int]:
	var order: Array[int] = []
	order.assign(_round.public_state().finish_order)
	return order


func night_points() -> Array[int]:
	var order := finish_order()
	var points: Array[int] = []
	for seat in range(_round.public_state().hand_sizes.size()):
		var place := order.find(seat)
		points.append(3 if place == 0 else (1 if place == 1 and order.size() >= 3 else 0))
	return points


## Like solo: think (half as long after drawing), then hold the choice before acting.
func bot_delay(_seat: int, speed: int, _skill: int, pace: float) -> float:
	var drew: bool = _round.public_state().has_drawn
	return (Session.THINK_DELAYS[speed] * (0.5 if drew else 1.0) + Session.ACT_DELAYS[speed]) * pace


## eights_bot.gd with this seat's hand and public counts; pass or draw if that fails.
func bot_moves(seat: int, skill: int) -> Array:
	var state := _round.public_state()
	var threat := 99
	for other in range(state.hand_sizes.size()):
		if other != seat:
			threat = mini(threat, state.hand_sizes[other])
	var choice := Bot.decide(_round.hand_for(seat), _round.legal_cards(seat), _round.can_draw(seat),
		state.has_drawn, threat, skill)
	var moves := []
	if choice.action == "play":
		moves.append(["play", [int(choice.card), int(choice.suit)]])
	elif choice.action == "draw":
		moves.append(["draw", []])
	moves.append(["pass", []])
	moves.append(["draw", []])
	return moves


## Record the local player's finished round in the profile stats (mode "eights").
static func record_stats(view: Dictionary) -> void:
	var seat: int = view.your_seat
	var place: int = (view.get("finish_order", []) as Array).find(seat) + 1
	Profile.record_game("eights", int(view.winner_seat) == seat, place)
	preload("res://ui/friends.gd").record_view(view, int(view.winner_seat) == seat)
