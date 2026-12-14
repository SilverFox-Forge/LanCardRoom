extends "res://network/matches/lan_game.gd"
## Old Maid over LAN. Night points: every safe player +1, the first player out +1 more,
## the Joker holder 0.

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Profile = preload("res://ui/profile.gd")
const Solo = preload("res://games/old_maid/solo_round.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const ID := "old_maid"
const TITLE := "Old Maid"

var _round := Round.new()
var _finish: Array[int] = []
var _drawer := NO_SEAT
var _drawn := INVALID_CARD


func min_players() -> int:
	return Round.MIN_PLAYERS


func start(seat_count: int, _first_seat: int) -> bool:
	if not _round.start(seat_count):
		return false
	_finish.clear()
	_track_finish()
	return true


func is_running() -> bool:
	return _round.public_state().loser_seat == Round.NO_SEAT


func turn() -> int:
	return _round.public_state().turn


func apply(seat: int, kind: String, turn_id: int, args: Array) -> bool:
	match kind:
		"draw":
			if args.size() != 1:
				return false
			var card := _round.draw(seat, turn_id, int(args[0]))
			if card == Round.INVALID_CARD:
				return false
			_drawer = seat
			_drawn = card
			_track_finish()
			return true
		"arrange":
			return args.size() <= Round.CARD_COUNT and _round.arrange(seat, args)
	return false


func public_view() -> Dictionary:
	var view := _round.public_state()
	view.finish_order = _finish.duplicate()
	return view


func seat_view(seat: int) -> Dictionary:
	return {"hand": _round.hand_for(seat), "drawn_card": _drawn if seat == _drawer else INVALID_CARD}


func spectator_view() -> Dictionary:
	return {"hand": [], "drawn_card": INVALID_CARD}


func after_publish() -> void:
	_drawer = NO_SEAT
	_drawn = INVALID_CARD


func finish_order() -> Array[int]:
	return _finish.duplicate()


func night_points() -> Array[int]:
	var points: Array[int] = []
	var loser: int = _round.public_state().loser_seat
	for seat in range(_round.public_state().hand_sizes.size()):
		var first := not _finish.is_empty() and _finish[0] == seat
		points.append(0 if seat == loser else (2 if first else 1))
	return points


## Like solo: the bot reaches (Easy bots think longer), then draws.
func bot_delay(_seat: int, speed: int, skill: int, pace: float) -> float:
	var think: float = Solo.AIM_DELAYS[speed] * (1.4 if skill == Difficulty.EASY else 1.0)
	return (think + Solo.DRAW_DELAYS[speed]) * pace


## A random hidden slot of the target: the bot knows only the public hand size.
func bot_moves(seat: int, _skill: int) -> Array:
	var state := _round.public_state()
	var target: int = state.target_seat
	if seat != state.active_seat or target < 0 or state.hand_sizes[target] <= 0:
		return []
	return [["draw", [randi_range(0, state.hand_sizes[target] - 1)]]]


## The host's helper for tests and the rejoin check. Never sent to clients.
func card_at_slot(slot: int) -> int:
	return _round.card_at_slot(slot)


## Record the local player's finished round in the profile stats (mode "lan").
static func record_stats(view: Dictionary) -> void:
	var seat: int = view.your_seat
	var safe: bool = seat != int(view.loser_seat)
	var place: int = (view.get("finish_order", []) as Array).find(seat) + 1 if safe else 0
	Profile.record_game("lan", safe, place)


## Append every seat whose hand is newly empty, so place is finish_order.find(seat) + 1.
func _track_finish() -> void:
	var sizes: Array = _round.public_state().hand_sizes
	for seat in range(sizes.size()):
		if sizes[seat] == 0 and not _finish.has(seat):
			_finish.append(seat)
