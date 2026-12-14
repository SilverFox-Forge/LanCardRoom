extends Node
## Offline Murlan session: you at seat zero against 1-3 bots. The same interface the LAN
## room offers (match_view, request_play, request_pass, start_match, ...), so the table
## works with both. request_play(round_id, turn, mask, mode) takes the cards as a bit mask
## (Rules.to_mask); mode 0 plays them, mode 1 gives the one card back in the exchange.
##
## Pacing: a bot thinks THINK_DELAYS before every move (Go Fish's delays are the minimum),
## waits PLAY_HOLD longer after someone played so the cards can be read, and CLEAR_PAUSE
## longer after a trick is cleared before it leads.
##
## Rematches keep the table: the last round's Murlan hands its best card to the winner,
## the winner gives one back, and the winner leads.

signal match_changed
signal reaction(seat: int, emoji: String)

const Rules = preload("res://games/murlan/murlan_rules.gd")
const Round = preload("res://games/murlan/murlan_round.gd")
const Bot = preload("res://games/murlan/murlan_bot.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Solo = preload("res://games/old_maid/solo_round.gd")
const Profile = preload("res://ui/profile.gd")
const SaveData = preload("res://ui/save_data.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const Levels = preload("res://games/murlan/murlan_levels.gd")
const JourneyRun = preload("res://games/journey/journey_run.gd")
const MurlanBoss = preload("res://games/murlan/murlan_boss.gd")
const Teams = preload("res://games/murlan/murlan_teams.gd")
const MAX_BOTS := 3
const REACTIONS: Array[String] = ["😂", "😱", "👏", "🃏", "😎", "🙏"]
## By bot speed setting (Relaxed, Normal, Fast).
const THINK_DELAYS := [2.8, 2.0, 1.2]
const PLAY_HOLD := [1.4, 1.0, 0.6]
const CLEAR_PAUSE := 1.2

## The journey level being played (Levels.def().info(n)); empty in quick play.
var level: Dictionary = {}
## The boss of a boss level (murlan_boss.gd); inert elsewhere.
var boss: RefCounted = MurlanBoss.new()
## Quick play with 3 bots and the "murlan_teams" pref: you + the bot opposite vs the other two.
var _teams := false
## Tests set this to skip every delay.
var instant := false
## Overrides the saved difficulty when >= 0 (tests and levels).
var difficulty := -1

var _round: Round
var _run: RefCounted
var _roster: Array[Dictionary] = []
var _view: Dictionary = {}
var _round_id := 0
var _round_number := 0
var _round_started := 0
var _turn_started := 0
var _finished_at := 0
var _previous: Array = []  ## [winner, loser] of the last finished round at this table


static func saved_bots() -> int:
	return clampi(int(SaveData.value("prefs", "murlan_bots", 3)), 1, MAX_BOTS)


static func save_bots(count: int) -> void:
	SaveData.store("prefs", "murlan_bots", clampi(count, 1, MAX_BOTS))


## Seat you and bot_count bots at a fresh table and deal.
func play(bot_count: int) -> bool:
	if _running() or bot_count < 1 or bot_count > MAX_BOTS:
		return false
	level = {}
	boss = MurlanBoss.new()
	_teams = bot_count == Teams.SEATS - 1 and bool(SaveData.value("prefs", "murlan_teams", false))
	_run = null
	return _seat(Bots.random(bot_count)) and start_match()


## Start a journey level from its config, Levels.def().info(number): bots, rounds, rule, options.
func play_level(config: Dictionary) -> bool:
	if _running():
		return false
	level = config.duplicate(true)
	_teams = false
	_run = JourneyRun.new(Levels.def(), level)
	boss = MurlanBoss.for_level(level.level)
	return _seat(Levels.def().opponents(level.level, level.bots)) and boss.seat_in(_roster) and start_match()


## done: the level is decided. stars: 0 until done, and when failed. place: your place in the last round.
func level_progress() -> Dictionary:
	if _run == null:
		return {}
	var progress: Dictionary = _run.progress()
	var places := ["first", "second", "third", "fourth"]
	var text := "You went out first!" if progress.place == 1 else "You went out %s." % places[progress.place - 1]
	if progress.place == progress.players:
		text = "You were left holding cards: the Murlan!"
	if progress.rounds > 1:
		text += " Rounds won: %d of %d." % [progress.wins, progress.played]
	progress.detail = text
	return progress


func _seat(names: Array) -> bool:
	_roster.clear()
	_roster.append(_player(0, "You", Profile.face()))
	for index in range(names.size()):
		_roster.append(_player(index + 1, names[index], Bots.face(names[index])))
	_round_number = 0
	_previous.clear()
	return true


func _options() -> Dictionary:
	return level.get("options", {})


## Speed levels make every bot play at the Fast pace.
func _pace() -> int:
	return Solo.SPEEDS.size() - 1 if _options().get("speed", false) else Solo.speed()


func _skill() -> int:
	if _options().get("hard", false):
		return Difficulty.HARD
	return difficulty if difficulty >= 0 else Difficulty.current()


func _exit_tree() -> void:
	Rules.bombs = "all"


func start_match() -> bool:
	if _roster.size() < Round.MIN_PLAYERS or _running():
		return false
	_round = Round.new()
	preload("res://ui/album.gd").meet(_roster)
	var options := {"first": _round_number % _roster.size(), "first_out": _options().get("first_out", false), "teams": _teams}
	Rules.bombs = String(_options().get("bombs", "all"))
	if _previous.size() == 2:
		options.exchange = _previous.duplicate()
	_round.start(_roster.size(), options)
	_round_id += 1
	_round_number += 1
	boss.start_round(_round_number)
	boss.deal(_round)
	_round_started = Time.get_ticks_msec()
	_turn_started = _round_started
	_finished_at = 0
	_view = {}
	_publish()
	return true


func request_play(round_id: int, turn: int, mask: int, mode: int) -> void:
	if not _ours(round_id):
		return
	var cards := Rules.from_mask(mask)
	var done := false
	if mode == 1:
		done = cards.size() == 1 and _round.give(0, turn, cards[0])
	else:
		done = _round.play(0, turn, cards)
		if done and Rules.classify(cards).get("kind", "") == "bomb":
			load("res://ui/missions.gd").note("bomb")
	if done:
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


func send_reaction(emoji: String) -> void:
	if not REACTIONS.has(emoji) or _round == null:
		return
	reaction.emit(0, emoji)
	if _roster.size() > 1 and randf() < 0.5:
		var seat := randi_range(1, _roster.size() - 1)
		var answer: String = REACTIONS[randi_range(0, REACTIONS.size() - 1)]
		_after(randf_range(0.7, 1.4), func() -> void:
			if _round != null:
				reaction.emit(seat, answer))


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
	var now := _finished_at if _view.get("finished", false) else Time.get_ticks_msec()
	return Vector2i(now - _round_started, now - _turn_started)


## The live round, for tests.
func current_round() -> Round:
	return _round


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
	_view.my_exchange = _round.exchange_for(0)
	_view.quip = _quip()
	_view.round_over = _view.finished
	_view.rule = level.get("rule", "normal")
	_view.rule_badge = Levels.def().rule_badge(_view.rule)
	_view.rule_text = Levels.def().rule_text(_view.rule)
	if not level.is_empty():
		_view.level = level.level
		_view.level_round = _run.played + 1
		_view.level_rounds = level.rounds
	if before.get("active_seat", -1) != _view.active_seat or before.get("round_id", -1) != _round_id:
		_turn_started = Time.get_ticks_msec()
	if _view.finished:
		_finished_at = Time.get_ticks_msec()
		var order: Array = _view.finish_order
		_previous = Array(_view.next_exchange).duplicate()
		for seat in range(_roster.size()):
			_roster[seat].rounds += 1
		for seat: int in (Teams.winners(order) if _view.teams else [order[0]]):
			_roster[seat].wins += 1
		if _run != null:
			_run.record(order.find(0) + 1, _roster.size())
	var round_id := _round_id
	match_changed.emit()
	if _round == null or round_id != _round_id or _view.finished:
		return
	var seat: int = _view.active_seat
	if seat > 0:
		var speed := _pace()
		var wait: float = THINK_DELAYS[speed] * Bots.pace(_roster[seat].name)
		var last: Dictionary = _view.last_action
		if last.get("kind", "") == "play":
			wait += PLAY_HOLD[speed]
		if last.get("cleared", false):
			wait += CLEAR_PAUSE
		if instant:
			_bot_move.call_deferred(round_id, _view.moves, seat)
		else:
			_after(wait, _bot_move.bind(round_id, _view.moves, seat))


## Bots talk about going out and about the result.
func _quip() -> Dictionary:
	var last: Dictionary = _view.get("last_action", {})
	if _view.finished:
		var loser: int = _view.loser_seat
		if loser > 0:
			return {"seat": loser, "text": Bots.line(_roster[loser].name, "lose")}
		var first: int = _view.finish_order[0]
		if first > 0:
			return {"seat": first, "text": Bots.line(_roster[first].name, "safe")}
		return {}
	if last.get("out", false) and int(last.seat) > 0:
		return {"seat": last.seat, "text": Bots.line(_roster[last.seat].name, "safe")}
	var value: Dictionary = last.get("combo", {})
	if int(last.get("seat", 0)) > 0 and value.get("kind", "") == "bomb" and randf() < 0.7:
		return {"seat": last.seat, "text": "Boom! 💣"}
	return {}


func _bot_move(round_id: int, moves: int, seat: int) -> void:
	if _round == null or _round_id != round_id or _view.moves != moves or _view.active_seat != seat:
		return
	var turn: int = _view.turn
	var skill := _skill()
	var hand := _round.hand_for(seat)
	if _round.phase() == "exchange":
		_round.give(seat, turn, Bot.give_back(hand))
		_publish()
		return
	var counts: Array = []
	for other in range(_roster.size()):
		var size: int = _view.hand_sizes[other]
		if other != seat and size > 0:
			counts.append(size)
	var cards := Bot.decide(hand, _round.trick_combo(), skill, counts)
	cards = boss.decide(_round, seat, cards)
	if _view.teams and not cards.is_empty() and cards.size() < hand.size() and int(Dictionary(_view.trick).get("seat", -1)) == Teams.partner(seat):
		cards = []  # leave your partner's play standing
	var done := false
	if cards.is_empty():
		done = _round.pass_turn(seat, turn)
	else:
		done = _round.play(seat, turn, cards)
	if not done:
		# Never leave a bot stuck: pass if it may, else lead its lowest card.
		done = _round.pass_turn(seat, turn) or _round.play(seat, turn, [hand[0]])
	if done:
		_publish()


func _after(seconds: float, action: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(action)


func _player(seat: int, display_name: String, face: int) -> Dictionary:
	return {"id": seat, "name": display_name, "face": face, "wins": 0, "rounds": 0}
