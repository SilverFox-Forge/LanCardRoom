extends Node
## Offline Crazy Eights session: you at seat zero against 1-5 bots. Same interface style as
## games/old_maid/solo_round.gd. Bots show what they will do (highlight the card or the draw
## pile) before they do it. A LAN host can reuse the round and the request_* actions.

signal match_changed

const Rules = preload("res://games/crazy_eights/eights_round.gd")
const Bot = preload("res://games/crazy_eights/eights_bot.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Solo = preload("res://games/old_maid/solo_round.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const Profile = preload("res://ui/profile.gd")
const Levels = preload("res://games/crazy_eights/eights_levels.gd")
const JourneyRun = preload("res://games/journey/journey_run.gd")
const SaveData = preload("res://ui/save_data.gd")
const EightsBoss = preload("res://games/crazy_eights/eights_boss.gd")
const MAX_BOTS := 5
## Seconds a bot thinks, then holds its choice visibly before acting, by speed setting.
const THINK_DELAYS := [2.2, 1.6, 0.9]
const ACT_DELAYS := [1.3, 0.95, 0.5]

## The journey level being played ({} in quick play), see eights_levels.gd.
var level: Dictionary = {}
## The boss of a boss level (eights_boss.gd); inert elsewhere.
var boss: RefCounted = EightsBoss.new()

var _round: Rules
var _run: RefCounted
var _roster: Array[Dictionary] = []
var _view: Dictionary = {}
var _round_id := 0
var _round_number := 0
var _round_started := 0
var _turn_started := 0
var _finished_at := 0
var _recorded := true
## Per seat, the suits it seemed to lack when it drew. Built from public moves only.
var _short: Array[Array] = []


static func saved_bots() -> int:
	return clampi(int(SaveData.value("prefs", "eights_bots", 3)), 1, MAX_BOTS)


static func save_bots(count: int) -> void:
	SaveData.store("prefs", "eights_bots", clampi(count, 1, MAX_BOTS))


## Seat you and bot_count bots at a fresh table and deal.
func play(bot_count: int) -> bool:
	if _running() or bot_count < 1 or bot_count > MAX_BOTS:
		return false
	level = {}
	boss = EightsBoss.new()
	_run = null
	return _seat(bot_count, Bots.random(bot_count)) and start_match()


## Start a journey level from its config, Levels.def().info(number): bots, rounds, rule, options.
func play_level(config: Dictionary) -> bool:
	if _running():
		return false
	level = config.duplicate(true)
	_run = JourneyRun.new(Levels.def(), level)
	boss = EightsBoss.for_level(level.level)
	return _seat(level.bots, Levels.def().opponents(level.level, level.bots)) and boss.seat_in(_roster) and start_match()


## done: the level is decided. stars: 0 until done, and when failed. place: your place in the last round.
func level_progress() -> Dictionary:
	if _run == null:
		return {}
	var progress: Dictionary = _run.progress()
	progress.detail = _detail(progress)
	return progress


func _seat(bot_count: int, names: Array) -> bool:
	_roster.clear()
	_roster.append(_player(0, "You", Profile.face()))
	for index in range(bot_count):
		_roster.append(_player(index + 1, names[index], Bots.face(names[index])))
	_round_number = 0
	return true


func _detail(progress: Dictionary) -> String:
	var places := ["first", "second", "third", "fourth", "fifth", "sixth"]
	var text := "You emptied your hand first!" if progress.place == 1 else "You finished %s of %d." % [places[progress.place - 1], progress.players]
	if progress.rounds > 1:
		text += " Rounds won: %d of %d." % [progress.wins, progress.played]
	return text


func _options() -> Dictionary:
	return level.get("options", {})


func _skill() -> int:
	return Difficulty.HARD if _options().get("hard", false) else Difficulty.current()


## Speed levels make every bot play at the Fast pace.
func _pace() -> int:
	return Solo.SPEEDS.size() - 1 if _options().get("speed", false) else Solo.speed()


func start_match() -> bool:
	if _roster.size() < Rules.MIN_PLAYERS or _running():
		return false
	_round = Rules.new()
	preload("res://ui/album.gd").meet(_roster)
	_round.options = _options().duplicate()
	var deck: Array[int] = []
	_round.start(_roster.size(), deck, _round_number % _roster.size())
	_round_id += 1
	_round_number += 1
	boss.start_round(_round_number)
	_round_started = Time.get_ticks_msec()
	_turn_started = _round_started
	_finished_at = 0
	_recorded = false
	_short.clear()
	for seat in range(_roster.size()):
		_short.append([])
	_view = {}
	_publish()
	return true


func request_play(round_id: int, turn: int, card: int, suit: int) -> void:
	if _ours(round_id) and _round.play(0, turn, card, suit):
		_publish()


func request_draw(round_id: int, turn: int) -> void:
	if _ours(round_id) and _round.draw(0, turn) != Rules.INVALID_CARD:
		_publish()


func request_pass(round_id: int, turn: int) -> void:
	if _ours(round_id) and _round.pass_turn(0, turn):
		_publish()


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
	var now := _finished_at if _view.winner_seat != Rules.NO_SEAT else Time.get_ticks_msec()
	return Vector2i(now - _round_started, now - _turn_started)


func _running() -> bool:
	return _round != null and _round.is_running()


func _ours(round_id: int) -> bool:
	return _round != null and round_id == _round_id


func _publish() -> void:
	var before := _view
	_view = _round.public_state()
	_view.round_id = _round_id
	_view.round_number = _round_number
	_view.seat_names = _roster.map(func(player: Dictionary) -> String: return player.name)
	_view.seat_faces = _roster.map(func(player: Dictionary) -> int: return player.face)
	_view.your_seat = 0
	_view.hand = _round.hand_for(0)
	_view.legal = _round.legal_cards(0)
	_view.can_draw = _round.can_draw(0)
	_view.can_pass = _round.can_pass(0)
	_view.drawn_card = _round.drawn_card() if _view.active_seat == 0 else Rules.INVALID_CARD
	_view.aim_card = Rules.INVALID_CARD
	_view.aim_draw = false
	_view.quip = {}
	_view.round_over = _view.winner_seat != Rules.NO_SEAT
	_view.rule = level.get("rule", "normal")
	_view.rule_badge = Levels.def().rule_badge(_view.rule)
	_view.rule_text = Levels.def().rule_text(_view.rule)
	if not level.is_empty():
		_view.level = level.level
		_view.level_round = _run.played + (0 if _recorded else 1)
		_view.level_rounds = level.rounds
	if before.get("turn", -1) != _view.turn or before.get("round_id", -1) != _round_id:
		_turn_started = Time.get_ticks_msec()
	_learn(before)
	var winner: int = _view.winner_seat
	if winner != Rules.NO_SEAT:
		_finished_at = Time.get_ticks_msec()
		if not _recorded:
			_recorded = true
			for seat in range(_roster.size()):
				_roster[seat].rounds += 1
			_roster[winner].wins += 1
			if _run != null:
				_run.record(Array(_view.finish_order).find(0) + 1, _roster.size())
			if winner > 0:
				_view.quip = {"seat": winner, "text": Bots.line(_roster[winner].name, "safe")}
	var round_id := _round_id
	match_changed.emit()
	if _round == null or round_id != _round_id or winner != Rules.NO_SEAT:
		return
	var seat: int = _view.active_seat
	if seat > 0:
		var follow_up: bool = _view.has_drawn
		var think: float = THINK_DELAYS[_pace()] * Bots.pace(_roster[seat].name) * (0.5 if follow_up else 1.0)
		_after(think, _bot_think.bind(round_id, _view.moves, seat))


## Note which suit a seat lacked when it drew, and forget it once the seat plays that suit.
## Uses only what every player sees: the suit in force before the move and the move itself.
func _learn(before: Dictionary) -> void:
	var last: Dictionary = _view.last_action
	if last.is_empty() or last.get("forced", false) or before.is_empty() or before.get("round_id", -1) != _round_id or before.moves == _view.moves:
		return
	var seat: int = last.seat
	if seat < 0 or seat >= _short.size():
		return
	var suit: int = before.current_suit
	if last.kind == "draw" and not _short[seat].has(suit):
		_short[seat].append(suit)
	elif last.kind == "play":
		_short[seat].erase(Rules.suit_of(last.card))


func _bot_think(round_id: int, moves: int, seat: int) -> void:
	if not _still(round_id, moves, seat):
		return
	var threat := 99
	for other in range(_roster.size()):
		if other != seat:
			threat = mini(threat, _view.hand_sizes[other])
	var next := (seat + 1) % _roster.size()
	var choice := Bot.decide(_round.hand_for(seat), _round.legal_cards(seat), _round.can_draw(seat),
		_view.has_drawn, threat, _skill(), _short[next].duplicate())
	choice = boss.think(seat, choice, _round)
	if choice.action == "play":
		_view.aim_card = choice.card
	elif choice.action == "draw":
		_view.aim_draw = true
	match_changed.emit()
	_after(ACT_DELAYS[_pace()] * Bots.pace(_roster[seat].name), _bot_act.bind(round_id, moves, seat, choice))


func _bot_act(round_id: int, moves: int, seat: int, choice: Dictionary) -> void:
	if not _still(round_id, moves, seat):
		return
	var turn: int = _view.turn
	var done := false
	match choice.action:
		"play":
			done = _round.play(seat, turn, choice.card, choice.suit)
		"draw":
			done = _round.draw(seat, turn) != Rules.INVALID_CARD
		"wild":
			done = boss.wild(_round, seat, turn, choice)
		_:
			done = _round.pass_turn(seat, turn)
	if not done:
		# Never leave a bot stuck: fall back to passing, or drawing.
		done = _round.pass_turn(seat, turn) or _round.draw(seat, turn) != Rules.INVALID_CARD
	if done:
		boss.after_play(_round, seat, choice)
		_publish()


func _still(round_id: int, moves: int, seat: int) -> bool:
	return _round != null and _round_id == round_id and _view.moves == moves and _view.active_seat == seat


func _after(seconds: float, action: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(action)


func _player(seat: int, display_name: String, face: int) -> Dictionary:
	return {"id": seat, "name": display_name, "face": face, "wins": 0, "rounds": 0}
