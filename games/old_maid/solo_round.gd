extends Node
## Offline session for one human at seat zero and up to five computer opponents.

signal match_changed

const Round = preload("res://games/old_maid/old_maid_round.gd")
const BOT_NAMES := ["Clover", "Hazel", "Pip", "Fern", "Moss"]
const BOT_DELAY := 0.85

var _round: Round
var _roster: Array[Dictionary] = []
var _view: Dictionary = {}
var _round_id := 0
var _round_number := 0
var _round_started := 0
var _turn_started := 0
var _finished_at := 0


func play(bot_count: int) -> bool:
	if _round != null or bot_count < 1 or bot_count > BOT_NAMES.size():
		return false
	if _roster.size() != bot_count + 1:
		_roster.clear()
		_roster.append(_player(0, "You"))
		for index in range(bot_count):
			_roster.append(_player(index + 1, BOT_NAMES[index]))
		_round_number = 0
	return start_match()


func start_match() -> bool:
	if _roster.size() < Round.MIN_PLAYERS:
		return false
	if _round != null and _view.loser_seat == Round.NO_SEAT:
		return false
	_round = Round.new()
	_round.start(_roster.size())
	_round_id += 1
	_round_number += 1
	_round_started = Time.get_ticks_msec()
	_turn_started = _round_started
	_finished_at = 0
	_publish_turn(Round.INVALID_CARD)
	return true


func request_draw(round_id: int, turn: int, slot: int) -> void:
	if _round == null or round_id != _round_id:
		return
	var card := _round.draw(0, turn, slot)
	if card != Round.INVALID_CARD:
		_turn_started = Time.get_ticks_msec()
		_publish_turn(card)


func return_to_lobby() -> bool:
	if _round == null:
		return false
	_round = null
	_view.clear()
	_round_id += 1
	match_changed.emit()
	return true


func is_hosting() -> bool:
	return true


func players() -> Array[Dictionary]:
	return _roster.duplicate(true)


func match_view() -> Dictionary:
	return _view.duplicate(true)


func match_clock() -> Vector2i:
	if _round == null:
		return Vector2i.ZERO
	var now := _finished_at if _view.loser_seat != Round.NO_SEAT else Time.get_ticks_msec()
	return Vector2i(now - _round_started, now - _turn_started)


func _publish_turn(drawn_card: int) -> void:
	_view = _round.public_state()
	_view.round_id = _round_id
	_view.round_number = _round_number
	_view.seat_names = _roster.map(func(player: Dictionary) -> String: return player.name)
	_view.your_seat = 0
	_view.hand = _round.hand_for(0)
	_view.drawn_card = drawn_card

	var loser: int = _view.loser_seat
	if loser != Round.NO_SEAT:
		_finished_at = Time.get_ticks_msec()
		for seat in range(_roster.size()):
			if seat == loser:
				_roster[seat].joker_rounds += 1
			else:
				_roster[seat].safe_rounds += 1

	var turn: int = _view.turn
	var seat: int = _view.active_seat
	var round_id := _round_id
	match_changed.emit()
	if seat > 0 and _round != null and round_id == _round_id:
		get_tree().create_timer(BOT_DELAY).timeout.connect(_play_bot_turn.bind(round_id, turn, seat))


func _play_bot_turn(round_id: int, turn: int, seat: int) -> void:
	if _round == null or _round_id != round_id or _view.turn != turn or _view.active_seat != seat:
		return

	# Bots choose a slot using only the public hand size.
	var target_count: int = _view.hand_sizes[_view.target_seat]
	var slot := randi_range(0, target_count - 1)
	if _round.draw(seat, turn, slot) != Round.INVALID_CARD:
		_turn_started = Time.get_ticks_msec()
		_publish_turn(Round.INVALID_CARD)


func _player(seat: int, display_name: String) -> Dictionary:
	return {"id": seat, "name": display_name, "safe_rounds": 0, "joker_rounds": 0}
