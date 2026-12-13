extends Node
## Offline session for one human at seat zero and up to five computer opponents.
## Bots first show which card they are reaching for, then draw it, so every move can be followed.

signal match_changed

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const SaveData = preload("res://ui/save_data.gd")
const BOT_NAMES := ["Clover", "Hazel", "Pip", "Fern", "Moss"]
const SPEEDS := ["Relaxed", "Normal", "Fast"]
## Seconds a bot thinks before it reaches for a card, then holds that card before drawing.
const AIM_DELAYS := [1.5, 1.0, 0.5]
const DRAW_DELAYS := [1.1, 0.75, 0.35]

var level: Dictionary = {}

var _round: Round
var _roster: Array[Dictionary] = []
var _view: Dictionary = {}
var _round_id := 0
var _round_number := 0
var _round_started := 0
var _turn_started := 0
var _finished_at := 0
var _finish_order: Array[int] = []
var _level_safe := 0
var _level_played := 0
var _last_place := 0


static func speed() -> int:
	return clampi(int(SaveData.value("prefs", "bot_speed", 1)), 0, SPEEDS.size() - 1)


static func set_speed(value: int) -> void:
	SaveData.store("prefs", "bot_speed", posmod(value, SPEEDS.size()))


## Quick play: a free rematchable table without level goals.
func play(bot_count: int) -> bool:
	level = {}
	return _seat_bots(bot_count) and start_match()


func play_level(number: int) -> bool:
	level = Levels.info(number)
	_level_safe = 0
	_level_played = 0
	return _seat_bots(level.bots, true) and start_match()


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
	_finish_order.clear()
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


func local_player_id() -> int:
	return 0


func players() -> Array[Dictionary]:
	return _roster.duplicate(true)


func match_view() -> Dictionary:
	return _view.duplicate(true)


func match_clock() -> Vector2i:
	if _round == null:
		return Vector2i.ZERO
	var now := _finished_at if _view.loser_seat != Round.NO_SEAT else Time.get_ticks_msec()
	return Vector2i(now - _round_started, now - _turn_started)


## Level standing after the latest finished round.
## done: the level is decided. stars: 0 when failed. place: your finishing place, 0 with the Joker.
func level_progress() -> Dictionary:
	var rounds: int = level.get("rounds", 1)
	var losses := _level_played - _level_safe
	var stars := 0
	if rounds > 1:
		stars = Levels.boss_stars(_level_safe)
	else:
		stars = Levels.round_stars(_last_place, _roster.size())
	var done := _level_played >= rounds or losses > rounds - 2
	return {"done": done, "stars": stars if done else 0, "safe": _level_safe,
		"played": _level_played, "rounds": rounds, "place": _last_place}


func _seat_bots(bot_count: int, fresh := false) -> bool:
	var playing: bool = _round != null and _view.get("loser_seat", Round.NO_SEAT) == Round.NO_SEAT
	if playing or bot_count < 1 or bot_count > BOT_NAMES.size():
		return false
	if fresh or _roster.size() != bot_count + 1:
		_roster.clear()
		_roster.append(_player(0, "You"))
		for index in range(bot_count):
			_roster.append(_player(index + 1, BOT_NAMES[index]))
		_round_number = 0
	return true


func _publish_turn(drawn_card: int) -> void:
	_view = _round.public_state()
	_view.round_id = _round_id
	_view.round_number = _round_number
	_view.seat_names = _roster.map(func(player: Dictionary) -> String: return player.name)
	_view.your_seat = 0
	_view.hand = _round.hand_for(0)
	_view.drawn_card = drawn_card
	_view.aim_slot = -1
	_view.aim_card = Round.INVALID_CARD
	_view.turn_limit_ms = int(level.get("turn_limit", 0)) * 1000
	for seat in range(_view.hand_sizes.size()):
		if _view.hand_sizes[seat] == 0 and not _finish_order.has(seat):
			_finish_order.append(seat)
	_view.finish_order = _finish_order.duplicate()
	if not level.is_empty():
		_view.level = level.level
		_view.level_round = _level_played + 1
		_view.level_rounds = level.rounds

	var loser: int = _view.loser_seat
	if loser != Round.NO_SEAT:
		_finished_at = Time.get_ticks_msec()
		_record_result(loser)

	var turn: int = _view.turn
	var seat: int = _view.active_seat
	var round_id := _round_id
	match_changed.emit()
	if _round == null or round_id != _round_id or loser != Round.NO_SEAT:
		return
	if seat > 0:
		_after(AIM_DELAYS[speed()], _aim_bot.bind(round_id, turn, seat))
	elif _view.turn_limit_ms > 0:
		_after(_view.turn_limit_ms / 1000.0, _draw_for_you.bind(round_id, turn))


func _record_result(loser: int) -> void:
	for seat in range(_roster.size()):
		if seat == loser:
			_roster[seat].joker_rounds += 1
		else:
			_roster[seat].safe_rounds += 1
	_last_place = 0 if loser == 0 else _finish_order.find(0) + 1
	if not level.is_empty():
		_level_played += 1
		if loser != 0:
			_level_safe += 1


func _after(seconds: float, action: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(action)


func _still_turn(round_id: int, turn: int, seat: int) -> bool:
	return _round != null and _round_id == round_id and _view.turn == turn and _view.active_seat == seat


func _aim_bot(round_id: int, turn: int, seat: int) -> void:
	if not _still_turn(round_id, turn, seat):
		return
	# Bots choose a slot using only the public hand size.
	var slot := randi_range(0, _view.hand_sizes[_view.target_seat] - 1)
	_view.aim_slot = slot
	# You may see which of your own cards a bot is reaching for.
	_view.aim_card = _round.card_at_slot(slot) if _view.target_seat == 0 else Round.INVALID_CARD
	match_changed.emit()
	_after(DRAW_DELAYS[speed()], _play_bot_turn.bind(round_id, turn, seat, slot))


func _play_bot_turn(round_id: int, turn: int, seat: int, slot: int) -> void:
	if not _still_turn(round_id, turn, seat):
		return
	if _round.draw(seat, turn, slot) != Round.INVALID_CARD:
		_turn_started = Time.get_ticks_msec()
		_publish_turn(Round.INVALID_CARD)


## When a level has a time limit, a random card is drawn for you when time runs out.
func _draw_for_you(round_id: int, turn: int) -> void:
	if _still_turn(round_id, turn, 0):
		request_draw(round_id, turn, randi_range(0, _view.hand_sizes[_view.target_seat] - 1))


func _player(seat: int, display_name: String) -> Dictionary:
	return {"id": seat, "name": display_name, "safe_rounds": 0, "joker_rounds": 0}
