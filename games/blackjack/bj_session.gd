extends Node
## Offline blackjack with your real coins (ui/coins.gd, settled by bj_wallet.gd from the views;
## the round's stack for you is re-read from the wallet at every hand). You at seat zero, 0-4 bots beside you, and a named dealer. The same
## interface as the other sessions (match_view, match_changed, request_play, players...), so
## bj_table.gd runs on it and on LanLobby alike. request_play(round_id, turn, code, amount)
## takes bj_round.gd's action codes. Bots bet when a hand opens, then think 1-2 s per move
## (x the bot's pace); the dealer moves one step at a time. The hand counter (view.hand_no)
## changes per hand; round_id only changes per table, so the journey shows one banner per level.
## round_over marks a finished journey level (see bj_levels.gd evaluate()).

signal match_changed
signal reaction(seat: int, emoji: String)

const Round = preload("res://games/blackjack/bj_round.gd")
const Rules = preload("res://games/blackjack/bj_rules.gd")
const Bot = preload("res://games/blackjack/bj_bot.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Solo = preload("res://games/old_maid/solo_round.gd")
const Profile = preload("res://ui/profile.gd")
const SaveData = preload("res://ui/save_data.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const Levels = preload("res://games/blackjack/bj_levels.gd")
const Coins = preload("res://ui/coins.gd")
const BjBoss = preload("res://games/blackjack/bj_boss.gd")
const MAX_BOTS := 4
## Quick play table limits (a journey level brings its own).
const QUICK_MIN := 10
const QUICK_MAX := 500
const REACTIONS: Array[String] = ["😂", "😱", "👏", "🃏", "😎", "🙏"]
## Seconds between dealt cards (the table animates at the same gap).
const DEAL_GAP := 0.5
## A bot's think time by speed setting (Relaxed, Normal, Fast), times its pace.
const THINK_DELAYS := [2.0, 1.4, 0.9]
## Pause between dealer steps by speed setting.
const DEALER_DELAYS := [1.1, 0.85, 0.65]

## The journey level being played ({} in quick play).
var level: Dictionary = {}
## The boss dealer of a boss level; inert elsewhere.
var boss: RefCounted = BjBoss.new()

var _round: Round
var _roster: Array[Dictionary] = []
var _dealer := {"name": "Hazel", "face": 2}
var _view: Dictionary = {}
var _round_id := 0
var _round_started := 0
var _turn_started := 0
var _quip: Dictionary = {}
var _last_bet := 0
## Journey stats: hands, chips, streak, blackjacks, min_bet. Decided once the level is.
var _stats: Dictionary = {}
var _verdict: Dictionary = {}
var _counted_hand := -1


static func saved_bots() -> int:
	return clampi(int(SaveData.value("prefs", "blackjack_bots", 2)), 0, MAX_BOTS)


## Quick play: a fresh table with bot_count bots. You play with your wallet; bots get 1000.
func play(bot_count: int) -> bool:
	if bot_count < 0 or bot_count > MAX_BOTS:
		return false
	level = {}
	boss = BjBoss.new()
	var names := Bots.random(bot_count + 1)
	var dealer: String = names.pop_back() if not names.is_empty() else "Hazel"
	_open(names.slice(0, bot_count), dealer, {"min_bet": QUICK_MIN, "max_bet": QUICK_MAX})
	return true


## A Casino Garden level from Levels.def().info(number).
func play_level(config: Dictionary) -> bool:
	level = config.duplicate(true)
	var def: RefCounted = Levels.def()
	var dealer: String = def.dealer_for(level.level)
	boss = BjBoss.for_level(level.level)
	boss.dealer(Bots.face(dealer))
	var options: Dictionary = level.options.duplicate()
	options.merge(boss.table_options(), true)
	_open(def.opponents(level.level, level.bots), dealer, options)
	return true


func _open(names: Array, dealer: String, options: Dictionary) -> void:
	var start := Coins.balance()
	_roster.clear()
	_roster.append(_player(0, "You", Profile.face()))
	for index in range(names.size()):
		_roster.append(_player(index + 1, names[index], Bots.face(names[index])))
	_dealer = {"name": dealer, "face": Bots.face(dealer)}
	var meet := _roster.duplicate(true)
	meet.append(_player(meet.size(), dealer, Bots.face(dealer)))
	preload("res://ui/album.gd").meet(meet)
	var stacks := [start]
	for _bot in names:
		stacks.append(Levels.BOT_CHIPS)
	_round = Round.new()
	_round.rng.randomize()
	_round.setup(_roster.size(), stacks, options)
	_round_id += 1
	_round_started = Time.get_ticks_msec()
	_last_bet = clampi(50 if start >= 500 else _round.min_bet(), _round.min_bet(), _round.table_max())
	_stats = {"hands": 0, "chips": start, "start": start, "streak": 0, "blackjacks": 0, "min_bet": _round.min_bet()}
	_verdict = {}
	_counted_hand = -1
	_view = {}
	_next_hand()


## Journey host: the next hand (it never needs more than that).
func start_match() -> bool:
	if _round == null or _round.is_running() or not _verdict.is_empty():
		return false
	_next_hand()
	return true


## done, stars, place (1 = goal met), detail, as games/journey/journey_host.gd expects.
func level_progress() -> Dictionary:
	if level.is_empty() or _round == null:
		return {}
	var done := not _verdict.is_empty()
	var success: bool = _verdict.get("success", false)
	var chips: int = _round.chips[0]
	var hands: int = _stats.hands
	var profit: int = chips - int(_stats.start)
	var detail := "%d hand%s played · %+d coins · you have %d." % [hands, "" if hands == 1 else "s", profit, chips]
	if done and not success:
		detail += " Out of coins!" if chips < _round.min_bet() else " Goal missed."
	return {"done": done, "stars": int(_verdict.get("stars", 0)), "wins": 1 if success else 0, "played": 1,
		"rounds": 1, "place": 1 if success else 0, "players": _roster.size(), "detail": detail}


## The one action entry point. code: Round.BET (amount), HIT, STAND, DOUBLE, SPLIT, INSURE, DECLINE.
func request_play(round_id: int, turn: int, code: int, amount: int) -> void:
	if _round == null or round_id != _round_id or not _verdict.is_empty():
		return
	var done := false
	match code:
		Round.BET:
			if _round.phase == "done":
				_next_hand()
			done = _round.bet(0, amount)
			if done:
				_last_bet = amount
				_round.deal()
		Round.INSURE, Round.DECLINE:
			done = _round.insure(0, code == Round.INSURE)
		Round.SIT_OUT:
			# Short of coins (or just watching): let the bots play this hand.
			if _round.phase == "done":
				_next_hand()
			done = _round.sit_out(0)
			if done and _round.ready_to_deal():
				_round.deal()
		_:
			if Round.ACTIONS.has(code):
				done = _round.act(0, turn, Round.ACTIONS[code])
	if done:
		_publish()


## Quick play only: the once-a-day top-up (Coins.claim_bailout) when you cannot cover the
## minimum bet. Returns the coins added (0 when not available).
func claim_bailout() -> int:
	if _round == null or not level.is_empty() or _round.phase not in ["betting", "done"]:
		return 0
	var amount := Coins.claim_bailout(_round.min_bet())
	if amount > 0:
		_round.chips[0] = Coins.balance()
		_round.seats[0].out = _round.chips[0] < _round.min_bet() and _round.phase == "betting"
		_publish()
	return amount


func last_bet() -> int:
	return _last_bet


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
	var now := Time.get_ticks_msec()
	return Vector2i(now - _round_started, now - _turn_started)


func _next_hand() -> void:
	# The wallet is the truth: other rewards may have changed it since the last hand.
	_round.chips[0] = Coins.balance()
	_round.begin_hand()
	boss.start_round(_round.hand_no)
	for seat in range(1, _roster.size()):
		if _round.seats[seat].out and level.is_empty():
			# Quick play keeps the table full: a broke bot buys back in.
			_round.add_chips(seat, Levels.BOT_CHIPS)
			_round.seats[seat].out = false
			_quip = {"seat": seat, "text": Bot.line(_roster[seat].name, "rebuy")}
		if not _round.seats[seat].out:
			_round.bet(seat, Bot.bet(_round.chips[seat], _round.min_bet(), _skill()))
	_publish()


func _skill() -> int:
	return Difficulty.current()


func _pace() -> int:
	return Solo.SPEEDS.size() - 1 if level.get("options", {}).get("speed", false) else Solo.speed()


func _publish() -> void:
	var before := _view
	_view = _round.public_state()
	_view.round_id = _round_id
	_view.round_number = _round.hand_no
	_view.seat_names = _roster.map(func(player: Dictionary) -> String: return player.name)
	_view.seat_faces = _roster.map(func(player: Dictionary) -> int: return player.face)
	_view.dealer_name = _dealer.name
	_view.dealer_face = _dealer.face
	_view.your_seat = 0
	_view.running = _round.is_running()
	_view.last_bet = _last_bet
	_view.solo = true
	_view.real_money = true
	_view.bailout_ok = level.is_empty()
	_view.quip = _quip
	_quip = {}
	_view.rule = level.get("rule", "normal")
	_view.rule_badge = Levels.def().rule_badge(_view.rule)
	_view.rule_text = Levels.def().rule_text(_view.rule)
	if before.get("active_seat", -1) != _view.active_seat:
		_turn_started = Time.get_ticks_msec()
	if _round.phase == "done":
		_count_hand()
	_view.round_over = not _verdict.is_empty()
	if not level.is_empty():
		_view.level = level.level
		_view.level_round = 1
		_view.level_rounds = 1
		_view.goal_line = Levels.def().progress_line(level.level, _stats) if _verdict.is_empty() else ""
	match_changed.emit()
	_schedule(before)


## After a finished hand: bot lines and, in a level, the goal check.
func _count_hand() -> void:
	if _counted_hand == _round.hand_no:
		return
	_counted_hand = _round.hand_no
	var talkers := []
	for seat in range(1, _roster.size()):
		var hands: Array = _view.seats[seat].hands
		if hands.is_empty():
			continue
		var results: Array = hands.map(func(hand: Dictionary) -> String: return hand.result)
		var moment := "win" if _round.net(seat) > 0 else ("lose" if _round.net(seat) < 0 else "")
		if results.has("blackjack"):
			moment = "blackjack"
		if not moment.is_empty():
			talkers.append([seat, moment])
	if not talkers.is_empty() and randf() < 0.7:
		var pick: Array = talkers[randi_range(0, talkers.size() - 1)]
		_quip = {"seat": pick[0], "text": Bot.line(_roster[pick[0]].name, pick[1])}
		_view.quip = _quip
		_quip = {}
	if level.is_empty():
		return
	var mine: Array = _view.seats[0].hands
	_stats.hands += 1
	_stats.chips = _round.chips[0]
	var net := _round.net(0)
	if net > 0:
		_stats.streak += 1
	elif net < 0:
		_stats.streak = 0
	for hand: Dictionary in mine:
		if hand.result == "blackjack":
			_stats.blackjacks += 1
	var verdict: Dictionary = Levels.def().evaluate(level.level, _stats)
	if verdict.done:
		_verdict = verdict


## What happens next without you: bot moves, insurance answers, dealer steps.
func _schedule(before: Dictionary) -> void:
	var phase: String = _round.phase
	var hand := _round.hand_no
	var moves := _round.moves
	var wait := _landing_time(before)
	match phase:
		"insurance":
			for seat: int in _round.undecided():
				if seat > 0:
					_after(wait + _think(seat), _bot_insurance.bind(hand, moves, seat))
					return
		"playing":
			var seat := _round.active_seat
			if seat > 0:
				_after(wait + _think(seat), _bot_act.bind(hand, moves, seat))
		"dealer":
			_after(wait + DEALER_DELAYS[_pace()], _dealer_step.bind(hand, moves))


## Seconds until the cards of this update have slid in (the table deals at DEAL_GAP).
func _landing_time(before: Dictionary) -> float:
	var count := 0
	var now := 0
	for seat: Dictionary in _view.seats:
		for hand: Dictionary in seat.hands:
			now += hand.cards.size()
	now += _view.dealer_cards.size()
	if before.get("hand_no", -1) == _view.hand_no:
		for seat: Dictionary in before.seats:
			for hand: Dictionary in seat.hands:
				count += hand.cards.size()
		count += before.dealer_cards.size()
	return maxf(0.0, now - count) * DEAL_GAP + 0.2


func _think(seat: int) -> float:
	return THINK_DELAYS[_pace()] * Bots.pace(_roster[seat].name) * randf_range(0.8, 1.2)


func _still(hand: int, moves: int) -> bool:
	return _round != null and _round.hand_no == hand and _round.moves == moves


func _bot_insurance(hand: int, moves: int, seat: int) -> void:
	if not _still(hand, moves):
		return
	var take := Bot.wants_insurance(_skill())
	if not _round.insure(seat, take):
		_round.insure(seat, false)
	if take:
		_quip = {"seat": seat, "text": Bot.line(_roster[seat].name, "insure")}
	_publish()


func _bot_act(hand: int, moves: int, seat: int) -> void:
	if not _still(hand, moves) or _round.active_seat != seat:
		return
	var cards: Array = _round.seats[seat].hands[_round.active_hand].cards
	var choice := Bot.decide(cards, _round.dealer[0], _round.legal(seat), _skill())
	if not _round.act(seat, _round.moves, choice):
		_round.act(seat, _round.moves, "stand")
	var last: Dictionary = _round.last
	if last.get("kind", "") in ["double", "split", "bust"] and randf() < 0.6:
		_quip = {"seat": seat, "text": Bot.line(_roster[seat].name, last.kind)}
	_publish()


func _dealer_step(hand: int, moves: int) -> void:
	if not _still(hand, moves):
		return
	_round.dealer_step()
	boss.after_dealer(_round.last)
	_publish()


func _after(seconds: float, action: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(action)


func _player(seat: int, display_name: String, face: int) -> Dictionary:
	return {"id": seat, "name": display_name, "face": face, "wins": 0, "rounds": 0}
