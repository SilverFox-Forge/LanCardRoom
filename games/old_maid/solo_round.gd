extends Node
## Offline session for one human at seat zero and up to five computer opponents.
## Bots first show which card they are reaching for, then draw it, so every move can be followed.

signal match_changed
signal reaction(seat: int, emoji: String)

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const SaveData = preload("res://ui/save_data.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Daily = preload("res://games/old_maid/daily.gd")
const Profile = preload("res://ui/profile.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const MaidBoss = preload("res://games/old_maid/maid_boss.gd")
const BossCast = preload("res://games/journey/boss_cast.gd")
const REACTIONS := ["😂", "😱", "👏", "🃏", "😎", "🙏"]
const MAX_BOTS := 5
const SPEEDS := ["Relaxed", "Normal", "Fast"]
## Seconds a bot thinks before it reaches for a card, then holds that card before drawing.
const AIM_DELAYS := [1.5, 1.0, 0.5]
const DRAW_DELAYS := [1.1, 0.75, 0.35]

var level: Dictionary = {}
## The boss of a boss level (maid_boss.gd); inert elsewhere.
var boss: RefCounted = MaidBoss.new()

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
var _peek_armed := false
var _swap_armed := false
var _undo: Dictionary = {}
## Seeded for the daily challenge, so the deal and the bots' picks match for everyone.
var _rng := RandomNumberGenerator.new()


static func speed() -> int:
	return clampi(int(SaveData.value("prefs", "bot_speed", 1)), 0, SPEEDS.size() - 1)


static func set_speed(value: int) -> void:
	SaveData.store("prefs", "bot_speed", posmod(value, SPEEDS.size()))


## Quick play: a free rematchable table without level goals.
func play(bot_count: int) -> bool:
	level = {}
	boss = MaidBoss.new()
	_rng.randomize()
	return _seat_bots(bot_count, false, Bots.random(bot_count)) and start_match()


## Today's challenge: one round against four bots with a deal shared by everyone.
func play_daily() -> bool:
	level = {"daily": true, "level": 0, "bots": Daily.BOTS, "rounds": Daily.ROUNDS, "turn_limit": 0}
	_level_safe = 0
	_level_played = 0
	boss = MaidBoss.new()
	_rng.seed = Daily.seed_for(Daily.today())
	var pool := Bots.available()
	var names := []
	while names.size() < Daily.BOTS:
		var bot: String = pool[_rng.randi_range(0, pool.size() - 1)]
		if not names.has(bot):
			names.append(bot)
	return _seat_bots(Daily.BOTS, true, names) and start_match()


func play_level(number: int) -> bool:
	_rng.randomize()
	level = Levels.info(number)
	_level_safe = 0
	_level_played = 0
	boss = MaidBoss.for_level(number)
	var names := BossCast.place("old_maid", number, Bots.for_level(number, level.bots))
	return _seat_bots(level.bots, true, names) and boss.seat_in(_roster) and start_match()


func start_match() -> bool:
	if _roster.size() < Round.MIN_PLAYERS:
		return false
	if _round != null and _view.loser_seat == Round.NO_SEAT:
		return false
	_round = Round.new()
	preload("res://ui/album.gd").meet(_roster)
	var deck: Array[int] = []
	if level.get("daily", false):
		deck.assign(range(Round.CARD_COUNT))
		for index in range(deck.size() - 1, 0, -1):
			var other := _rng.randi_range(0, index)
			var card := deck[index]
			deck[index] = deck[other]
			deck[other] = card
	_round.start(_roster.size(), deck)
	_round_id += 1
	_round_number += 1
	boss.start_round(_round_number)
	_round_started = Time.get_ticks_msec()
	_turn_started = _round_started
	_finished_at = 0
	_finish_order.clear()
	_publish_turn(Round.INVALID_CARD)
	return true


func request_draw(round_id: int, turn: int, slot: int) -> void:
	if _round == null or round_id != _round_id or _view.get("swap_offer", false):
		return
	if _peek_armed:
		# With Peek ready, tapping a card looks at it instead of drawing it.
		if turn == _view.turn:
			request_peek(slot)
		return
	_do_draw(turn, slot)


func _do_draw(turn: int, slot: int) -> void:
	var snapshot := _round.snapshot()
	var order := _finish_order.duplicate()
	var target: int = _view.target_seat
	var card := _round.draw(0, turn, slot)
	if card == Round.INVALID_CARD:
		return
	var swap := _swap_armed and boosters_enabled() and Boosters.count("swap") > 0
	_swap_armed = false
	_turn_started = Time.get_ticks_msec()
	if swap:
		var state := _round.public_state()
		var over: bool = state.loser_seat != Round.NO_SEAT
		var bad: bool = over and ((state.loser_seat == 0) != (_rule() == "reverse"))
		if not over or bad:
			_undo = {"round": snapshot, "order": order, "target": target, "card": card}
			if over:
				_put_back()
				return
			_publish_turn(card, true)
			var round_id := _round_id
			var offered: int = _view.turn
			_after(4.0, func() -> void:
				if _round_id == round_id and _view.get("swap_offer", false) and _view.turn == offered:
					resolve_swap(true))
			return
	_publish_turn(card)


func _rule() -> String:
	return String(level.get("rule", "normal"))


## Boosters are for levels only, not quick play or the daily challenge.
func boosters_enabled() -> bool:
	return int(level.get("level", 0)) > 0 and not level.get("daily", false)


func peek_armed() -> bool:
	return _peek_armed


func swap_armed() -> bool:
	return _swap_armed


func toggle_peek() -> void:
	_peek_armed = not _peek_armed and Boosters.count("peek") > 0
	match_changed.emit()


func toggle_swap() -> void:
	_swap_armed = not _swap_armed and Boosters.count("swap") > 0
	match_changed.emit()


## Look at one face-down card of the player you draw from. Returns the card id, or
## INVALID_CARD when not allowed. The card is only put in the local view, for 3 seconds.
func request_peek(slot: int) -> int:
	_peek_armed = false
	if _round == null or not boosters_enabled() or _view.get("swap_offer", false):
		return Round.INVALID_CARD
	if not _still_turn(_round_id, _view.turn, 0):
		return Round.INVALID_CARD
	if slot < 0 or slot >= _view.hand_sizes[_view.target_seat] or not Boosters.spend("peek"):
		match_changed.emit()
		return Round.INVALID_CARD
	var card := _round.card_at_slot(slot)
	_view.peek_slot = slot
	_view.peek_card = card
	match_changed.emit()
	var round_id := _round_id
	var turn: int = _view.turn
	_after(3.0, func() -> void:
		if _round_id == round_id and _view.get("turn", -1) == turn and _view.has("peek_slot"):
			_view.erase("peek_slot")
			_view.erase("peek_card")
			match_changed.emit())
	return card


## Answer the swap offer after a draw: keep the card, or put it back and draw again.
func resolve_swap(keep: bool) -> void:
	if _round == null or not _view.get("swap_offer", false):
		return
	if keep:
		_undo = {}
		_view.swap_offer = false
		match_changed.emit()
		_schedule_turn()
	else:
		_put_back()


## Undo your last draw, tuck the card back into a random place in that hand, spend a Swap.
func _put_back() -> void:
	var card: int = _undo.card
	var target: int = _undo.target
	_round.restore(_undo.round)
	_finish_order.assign(_undo.order)
	_undo = {}
	var cards: Array = _round.hand_for(target)
	var original := cards.find(card)
	cards.erase(card)
	var spot := randi_range(0, cards.size())
	if cards.size() > 0 and spot == original:
		spot = (spot + 1) % (cards.size() + 1)
	cards.insert(spot, card)
	_round.arrange(target, cards)
	Boosters.spend("swap")
	_turn_started = Time.get_ticks_msec()
	_publish_turn(Round.INVALID_CARD, false, true)


## Put your hand in a new order. Not while a bot is already reaching into it.
func request_arrange(round_id: int, order: Array) -> void:
	if _round == null or round_id != _round_id or _rule() == "no_shuffle":
		return
	if _view.target_seat == 0 and _view.aim_slot >= 0:
		return
	if _round.arrange(0, order):
		_refresh_hands()


func send_reaction(emoji: String) -> void:
	if not REACTIONS.has(emoji) or _round == null:
		return
	reaction.emit(0, emoji)
	# A bot sometimes answers.
	if _roster.size() > 1 and randf() < 0.6:
		var seat := randi_range(1, _roster.size() - 1)
		var answer: String = REACTIONS[randi_range(0, REACTIONS.size() - 1)]
		_after(randf_range(0.6, 1.4), func() -> void:
			if _round != null:
				reaction.emit(seat, answer))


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
		stars = Levels.round_stars(_last_place, _roster.size(), _rule())
	var done := _level_played >= rounds or losses > rounds - 2
	return {"done": done, "stars": stars if done else 0, "safe": _level_safe,
		"played": _level_played, "rounds": rounds, "place": _last_place}


func _seat_bots(bot_count: int, fresh: bool, names: Array) -> bool:
	var playing: bool = _round != null and _view.get("loser_seat", Round.NO_SEAT) == Round.NO_SEAT
	if playing or bot_count < 1 or bot_count > MAX_BOTS or names.size() < bot_count:
		return false
	if fresh or _roster.size() != bot_count + 1:
		_roster.clear()
		_roster.append(_player(0, "You", Profile.face()))
		for index in range(bot_count):
			_roster.append(_player(index + 1, names[index], Bots.face(names[index])))
		_round_number = 0
	return true


func _publish_turn(drawn_card: int, offer := false, swapped := false) -> void:
	_peek_armed = false
	_swap_armed = false
	var before: Dictionary = _view
	_view = _round.public_state()
	_view.round_id = _round_id
	_view.round_number = _round_number
	_view.seat_names = _roster.map(func(player: Dictionary) -> String: return player.name)
	_view.seat_faces = _roster.map(func(player: Dictionary) -> int: return player.face)
	_view.your_seat = 0
	_view.hand = _round.hand_for(0)
	_view.drawn_card = drawn_card
	_view.aim_slot = -1
	_view.aim_card = Round.INVALID_CARD
	_view.turn_limit_ms = int(level.get("turn_limit", 0)) * 1000
	_view.guided = int(level.get("level", 0)) == 1
	_view.rule = _rule()
	_view.rule_badge = Levels.rule_badge(_rule())
	_view.rule_text = Levels.rule_text(_rule())
	_view.no_arrange = _rule() == "no_shuffle"
	_view.swap_offer = offer
	_view.swapped = swapped
	var newly_safe := []
	for seat in range(_view.hand_sizes.size()):
		if _view.hand_sizes[seat] == 0 and not _finish_order.has(seat):
			_finish_order.append(seat)
			newly_safe.append(seat)
	_view.finish_order = _finish_order.duplicate()
	_view.quip = _pick_quip(before, newly_safe)
	if level.get("daily", false):
		_view.daily = true
	elif not level.is_empty():
		_view.level = level.level
		_view.level_round = _level_played + 1
		_view.level_rounds = level.rounds

	var loser: int = _view.loser_seat
	if loser != Round.NO_SEAT:
		_finished_at = Time.get_ticks_msec()
		_record_result(loser)

	var round_id := _round_id
	match_changed.emit()
	if _round == null or round_id != _round_id or loser != Round.NO_SEAT or offer:
		return
	_schedule_turn()


## Start whatever should happen next: a bot reaching, or your turn limit.
func _schedule_turn() -> void:
	var turn: int = _view.turn
	var seat: int = _view.active_seat
	var round_id := _round_id
	if seat == 0 and _view.target_seat > 0 and _wants_shuffle(_view.target_seat):
		# The bot you draw from sometimes shuffles its cards first, like a real player.
		_after(0.5, _bot_shuffle.bind(round_id, turn, _view.target_seat))
	if seat > 0:
		_after(AIM_DELAYS[_pace_index()] * Bots.pace(_roster[seat].name) * _think_scale(), _aim_bot.bind(round_id, turn, seat))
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
		if Levels.round_won(loser == 0, _rule()):
			_level_safe += 1


## Update hands and arrangement counters without starting a new turn.
func _refresh_hands() -> void:
	var state := _round.public_state()
	_view.hand = _round.hand_for(0)
	_view.hand_sizes = state.hand_sizes
	_view.arranged = state.arranged
	_view.quip = {}
	match_changed.emit()


func _bot_shuffle(round_id: int, turn: int, seat: int) -> void:
	if not _still_turn(round_id, turn, 0):
		return
	var cards := _round.hand_for(seat)
	if cards.size() < 2 or _rule() == "no_shuffle":
		return
	_view.erase("peek_slot")
	_view.erase("peek_card")
	# A real copy: Array(cards) shares the same list, so it could never differ.
	var original := Array(cards).duplicate()
	var order := original.duplicate()
	var hide_joker := difficulty() == Difficulty.HARD and original.has(Round.JOKER) and cards.size() >= 3
	var tries := 0
	while order == original or (hide_joker and _joker_exposed(order) and tries < 40):
		order.shuffle()
		tries += 1
	if _round.arrange(seat, order):
		_refresh_hands()


## The bot level in force. The daily challenge is always Normal so it is the same for everyone.
func difficulty() -> int:
	return Difficulty.NORMAL if level.get("daily", false) else Difficulty.current()


## Chance that the bot you are about to draw from rearranges its hand first.
## Normal: 30%. Easy never does. Hard does it more often, most of all when it holds the
## Joker. A bot only ever looks at its own hand here, never at anyone else's.
func _wants_shuffle(seat: int) -> bool:
	if _rule() == "no_shuffle":
		return false
	if boss.storm(seat, _round.hand_for(seat).size()):
		return true
	match difficulty():
		Difficulty.EASY:
			return false
		Difficulty.HARD:
			return randf() < (0.85 if _round.hand_for(seat).has(Round.JOKER) else 0.55)
	return randf() < 0.3


## Easy bots take longer to think.
func _think_scale() -> float:
	return 1.4 if difficulty() == Difficulty.EASY else 1.0


## The Joker is in an obvious spot when it sits at either end of the hand.
func _joker_exposed(order: Array) -> bool:
	var spot := order.find(Round.JOKER)
	return spot == 0 or spot == order.size() - 1


## A bot's line for what just happened, using public events only.
func _pick_quip(before: Dictionary, newly_safe: Array) -> Dictionary:
	if before.is_empty() or before.get("round_id", -1) != _round_id:
		return {}
	var loser: int = _view.loser_seat
	if loser != Round.NO_SEAT:
		if loser > 0:
			return {"seat": loser, "text": Bots.line(_roster[loser].name, "lose")}
		var teaser := randi_range(1, _roster.size() - 1)
		return {"seat": teaser, "text": Bots.line(_roster[teaser].name, "tease")}
	for seat: int in newly_safe:
		if seat > 0:
			return {"seat": seat, "text": Bots.line(_roster[seat].name, "safe")}
	var drawer: int = before.get("active_seat", Round.NO_SEAT)
	if drawer > 0 and _view.discarded_pairs > before.discarded_pairs and randf() < 0.35:
		return {"seat": drawer, "text": Bots.line(_roster[drawer].name, "pair")}
	return {}


func _after(seconds: float, action: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(action)


## Speed levels make every bot play at the Fast pace.
func _pace_index() -> int:
	return SPEEDS.size() - 1 if _rule() == "speed" else speed()


func _still_turn(round_id: int, turn: int, seat: int) -> bool:
	return _round != null and _round_id == round_id and _view.turn == turn and _view.active_seat == seat


func _aim_bot(round_id: int, turn: int, seat: int) -> void:
	if not _still_turn(round_id, turn, seat):
		return
	# Bots choose a slot using only the public hand size.
	var slot: int = boss.peek(seat, _view.target_seat, _rng.randi_range(0, _view.hand_sizes[_view.target_seat] - 1), _round, _rng)
	_view.aim_slot = slot
	# You may see which of your own cards a bot is reaching for.
	_view.aim_card = _round.card_at_slot(slot) if _view.target_seat == 0 else Round.INVALID_CARD
	_view.quip = {}
	match_changed.emit()
	_after(DRAW_DELAYS[_pace_index()] * Bots.pace(_roster[seat].name), _play_bot_turn.bind(round_id, turn, seat, slot))


func _play_bot_turn(round_id: int, turn: int, seat: int, slot: int) -> void:
	if not _still_turn(round_id, turn, seat):
		return
	if _round.draw(seat, turn, slot) != Round.INVALID_CARD:
		_turn_started = Time.get_ticks_msec()
		_publish_turn(Round.INVALID_CARD)


## When a level has a time limit, a random card is drawn for you when time runs out.
func _draw_for_you(round_id: int, turn: int) -> void:
	if _still_turn(round_id, turn, 0):
		_peek_armed = false
		_do_draw(turn, randi_range(0, _view.hand_sizes[_view.target_seat] - 1))


func _player(seat: int, display_name: String, face: int) -> Dictionary:
	return {"id": seat, "name": display_name, "face": face, "safe_rounds": 0, "joker_rounds": 0}
