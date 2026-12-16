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
## The hidden slot a bot is reaching for (public), or -1. Set by the "aim" action.
var _aim := -1


func min_players() -> int:
	return Round.MIN_PLAYERS


func start(seat_count: int, _first_seat: int) -> bool:
	if not _round.start(seat_count):
		return false
	_finish.clear()
	_aim = -1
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
			_aim = -1
			_track_finish()
			return true
		"arrange":
			# Like solo: nobody rearranges while a bot is reaching into their hand.
			if _aim >= 0 and seat == int(_round.public_state().target_seat):
				return false
			return args.size() <= Round.CARD_COUNT and _round.arrange(seat, args)
		"aim":
			# A bot lifts the card it is about to draw so the table can show it.
			var state := _round.public_state()
			var target: int = state.target_seat
			if args.size() != 1 or seat != state.active_seat or target < 0 or _aim >= 0:
				return false
			if int(args[0]) < 0 or int(args[0]) >= int(state.hand_sizes[target]):
				return false
			_aim = int(args[0])
			return true
	return false


func public_view() -> Dictionary:
	var view := _round.public_state()
	view.finish_order = _finish.duplicate()
	view.aim_slot = _aim
	return view


func seat_view(seat: int) -> Dictionary:
	# Only the player being reached into learns which of their own cards is lifted.
	var aimed := INVALID_CARD
	if _aim >= 0 and seat == int(_round.public_state().target_seat):
		aimed = _round.card_at_slot(_aim)
	return {"hand": _round.hand_for(seat), "drawn_card": _drawn if seat == _drawer else INVALID_CARD, "aim_card": aimed}


func spectator_view() -> Dictionary:
	return {"hand": [], "drawn_card": INVALID_CARD, "aim_card": INVALID_CARD}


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


## Like solo: the bot first reaches for a card (Easy bots think longer), then draws it.
func bot_delay(_seat: int, speed: int, skill: int, pace: float) -> float:
	if _aim >= 0:
		return Solo.DRAW_DELAYS[speed] * pace
	return Solo.AIM_DELAYS[speed] * (1.4 if skill == Difficulty.EASY else 1.0) * pace


## First "aim" at a random hidden slot (the bot knows only the public hand size), then draw it.
func bot_moves(seat: int, _skill: int) -> Array:
	var state := _round.public_state()
	var target: int = state.target_seat
	if seat != state.active_seat or target < 0 or state.hand_sizes[target] <= 0:
		return []
	if _aim >= 0:
		return [["draw", [_aim]]]
	var slot := randi_range(0, state.hand_sizes[target] - 1)
	return [["aim", [slot]], ["draw", [slot]]]


## Like solo: the bot you are about to draw from sometimes rearranges its cards first.
## Returns [target_seat, order] or []. The caller checks that the target is a bot. Easy never
## does; Normal 30%; Hard 55% (85% with the Joker) and then keeps the Joker off the ends.
## It only reads the target's own hand.
func bot_side_move(skill: int) -> Array:
	var state := _round.public_state()
	var target: int = state.target_seat
	if target < 0 or _aim >= 0 or state.active_seat < 0:
		return []
	var cards := _round.hand_for(target)
	if cards.size() < 2:
		return []
	var chance := 0.3
	if skill == Difficulty.EASY:
		chance = 0.0
	elif skill == Difficulty.HARD:
		chance = 0.85 if cards.has(Round.JOKER) else 0.55
	if randf() >= chance:
		return []
	var original := Array(cards).duplicate()
	var order := original.duplicate()
	var hide_joker := skill == Difficulty.HARD and original.has(Round.JOKER) and cards.size() >= 3
	var tries := 0
	while order == original or (hide_joker and tries < 40 and _joker_at_end(order)):
		order.shuffle()
		tries += 1
		if tries > 200:
			return []
	return [target, order]


func _joker_at_end(order: Array) -> bool:
	var spot := order.find(Round.JOKER)
	return spot == 0 or spot == order.size() - 1


## The host's helper for tests and the rejoin check. Never sent to clients.
func card_at_slot(slot: int) -> int:
	return _round.card_at_slot(slot)


## Record the local player's finished round in the profile stats (mode "lan").
static func record_stats(view: Dictionary) -> void:
	var seat: int = view.your_seat
	var safe: bool = seat != int(view.loser_seat)
	var place: int = (view.get("finish_order", []) as Array).find(seat) + 1 if safe else 0
	Profile.record_game("lan", safe, place)
	preload("res://ui/friends.gd").record_view(view, safe)


## Append every seat whose hand is newly empty, so place is finish_order.find(seat) + 1.
func _track_finish() -> void:
	var sizes: Array = _round.public_state().hand_sizes
	for seat in range(sizes.size()):
		if sizes[seat] == 0 and not _finish.has(seat):
			_finish.append(seat)
