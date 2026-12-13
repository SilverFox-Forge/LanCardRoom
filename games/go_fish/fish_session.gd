extends Node
## Offline Go Fish session: you at seat zero against 1-5 bots. The same interface as
## games/crazy_eights/eights_session.gd, so the table works with it and with LanLobby.
## A bot first thinks, then asks out loud (view.asking, shown as a bubble), then the
## answer is applied. Bots remember the public ask log (fish_bot.gd).

signal match_changed
signal reaction(seat: int, emoji: String)

const Rules = preload("res://games/go_fish/fish_round.gd")
const Bot = preload("res://games/go_fish/fish_bot.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Solo = preload("res://games/old_maid/solo_round.gd")
const Profile = preload("res://ui/profile.gd")
const SaveData = preload("res://ui/save_data.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const Levels = preload("res://games/go_fish/fish_levels.gd")
const JourneyRun = preload("res://games/journey/journey_run.gd")
const FishBoss = preload("res://games/go_fish/fish_boss.gd")
const MAX_BOTS := 5
const REACTIONS: Array[String] = ["😂", "😱", "👏", "🃏", "😎", "🙏"]
## Seconds a bot thinks, then how long its question hangs before the answer, by speed setting.
## Pause before a bot asks, after the last answer was shown. Long enough to read what happened.
const THINK_DELAYS := [2.8, 2.0, 1.2]
const ASK_DELAYS := [2.0, 1.5, 0.9]
## How often a bot remembers each clue from the ask log, by bot difficulty (Easy, Normal, Hard).
const RECALL := [0.35, 0.8, 1.0]

## The journey level being played ({} in quick play), see fish_levels.gd.
var level: Dictionary = {}
## The boss of a boss level (fish_boss.gd); inert elsewhere.
var boss: RefCounted = FishBoss.new()

var _round: Rules
var _run: RefCounted
var _memory := Bot.new()
var _roster: Array[Dictionary] = []
var _view: Dictionary = {}
var _round_id := 0
var _round_number := 0
var _round_started := 0
var _turn_started := 0
var _finished_at := 0
var _recorded := true


static func saved_bots() -> int:
	return clampi(int(SaveData.value("prefs", "fish_bots", 3)), 1, MAX_BOTS)


static func save_bots(count: int) -> void:
	SaveData.store("prefs", "fish_bots", clampi(count, 1, MAX_BOTS))


## Seat you and bot_count bots at a fresh table and deal.
func play(bot_count: int) -> bool:
	if _running() or bot_count < 1 or bot_count > MAX_BOTS:
		return false
	level = {}
	boss = FishBoss.new()
	_run = null
	return _seat(bot_count, Bots.random(bot_count)) and start_match()


## Start a journey level from its config, Levels.def().info(number): bots, rounds, rule, options.
func play_level(config: Dictionary) -> bool:
	if _running():
		return false
	level = config.duplicate(true)
	_run = JourneyRun.new(Levels.def(), level)
	boss = FishBoss.for_level(level.level)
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


## Your place by books: a shared win is first; the fewest books is last.
func _place_of(seat: int) -> int:
	if _view.winner_seats.has(seat):
		return 1
	var counts: Array = _view.book_counts
	var ahead := counts.filter(func(count: int) -> bool: return count > counts[seat]).size()
	return _roster.size() if counts[seat] == counts.min() else ahead + 1


func _detail(progress: Dictionary) -> String:
	var books: int = _view.book_counts[0]
	var text := "You made %d book%s." % [books, "" if books == 1 else "s"]
	if progress.place == 1:
		text += " You win!"
	if progress.rounds > 1:
		text += " Rounds won: %d of %d." % [progress.wins, progress.played]
	return text


func _options() -> Dictionary:
	return level.get("options", {})


## Memory strength: Hard levels force the best recall.
func _recall() -> float:
	return RECALL[Difficulty.HARD if _options().get("hard", false) else Difficulty.current()]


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
	_memory.reset()
	_memory.observe(_round.public_state().last_action)
	_round_id += 1
	_round_number += 1
	boss.start_round(_round_number)
	_round_started = Time.get_ticks_msec()
	_turn_started = _round_started
	_finished_at = 0
	_recorded = false
	_view = {}
	_publish()
	return true


## Ask target for every card of rank. Only on your turn, for a rank you hold.
func request_ask(round_id: int, turn: int, target: int, rank: int) -> void:
	if _ours(round_id) and _round.ask(0, turn, target, rank):
		_memory.observe(_round.public_state().last_action)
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
	_view.ranks = _round.askable_ranks(0)
	_view.targets = _round.targets(0)
	_view.drawn_card = _round.drawn_card_for(0)
	_view.asking = {}
	_view.quip = _book_quip()
	_view.round_over = _view.finished
	_view.rule = level.get("rule", "normal")
	_view.rule_badge = Levels.def().rule_badge(_view.rule)
	_view.rule_text = Levels.def().rule_text(_view.rule)
	if not level.is_empty():
		_view.level = level.level
		_view.level_round = _run.played + (0 if _recorded else 1)
		_view.level_rounds = level.rounds
	if before.get("active_seat", -1) != _view.active_seat or before.get("round_id", -1) != _round_id:
		_turn_started = Time.get_ticks_msec()
	if _view.finished:
		_finished_at = Time.get_ticks_msec()
		if not _recorded:
			_recorded = true
			for seat in range(_roster.size()):
				_roster[seat].rounds += 1
			for seat: int in _view.winner_seats:
				_roster[seat].wins += 1
			if _run != null:
				_run.record(_place_of(0), _roster.size())
			var bot_winners: Array = _view.winner_seats.filter(func(seat: int) -> bool: return seat > 0)
			if not bot_winners.is_empty():
				var seat: int = bot_winners[0]
				_view.quip = {"seat": seat, "text": Bots.line(_roster[seat].name, "safe")}
	var round_id := _round_id
	match_changed.emit()
	if _round == null or round_id != _round_id or _view.finished:
		return
	var seat: int = _view.active_seat
	if seat > 0:
		var think: float = THINK_DELAYS[_pace()] * Bots.pace(_roster[seat].name)
		_after(think, _bot_think.bind(round_id, _view.moves, seat))


## A bot that just laid down a book sometimes says so.
func _book_quip() -> Dictionary:
	var last: Dictionary = _view.get("last_action", {})
	for pair: Array in last.get("books", []):
		var seat: int = pair[0]
		if seat > 0 and randf() < 0.5:
			return {"seat": seat, "text": Bots.line(_roster[seat].name, "pair")}
	return {}


func _bot_think(round_id: int, moves: int, seat: int) -> void:
	if not _still(round_id, moves, seat):
		return
	var choice := Bot.decide(_memory, seat, _round.hand_for(seat), _round.targets(seat), _recall())
	_view.asking = {"seat": seat, "target": choice.target, "rank": choice.rank}
	_view.quip = {}
	match_changed.emit()
	_after(ASK_DELAYS[_pace()] * Bots.pace(_roster[seat].name), _bot_act.bind(round_id, moves, seat, choice))


func _bot_act(round_id: int, moves: int, seat: int, choice: Dictionary) -> void:
	if not _still(round_id, moves, seat):
		return
	var turn: int = _view.turn
	var done := _round.ask(seat, turn, choice.target, choice.rank)
	if not done:
		# Never leave a bot stuck: ask the first open seat for its first rank.
		var targets := _round.targets(seat)
		var ranks := _round.askable_ranks(seat)
		done = not targets.is_empty() and not ranks.is_empty() and _round.ask(seat, turn, targets[0], ranks[0])
	if done:
		boss.after_ask(_round, seat)
		_memory.observe(_round.public_state().last_action)
		_publish()


func _still(round_id: int, moves: int, seat: int) -> bool:
	return _round != null and _round_id == round_id and _view.moves == moves and _view.active_seat == seat


func _after(seconds: float, action: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(action)


func _player(seat: int, display_name: String, face: int) -> Dictionary:
	return {"id": seat, "name": display_name, "face": face, "wins": 0, "rounds": 0}
