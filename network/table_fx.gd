extends Control
## Explains each move: animates dealt, drawn and paired cards and describes the move in words.
## Works only from consecutive public views, so it needs nothing extra from the host.

const Round = preload("res://games/old_maid/old_maid_round.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")

const BACK_SIZE := Vector2(46, 68)
const FACE_SIZE := Vector2(60, 86)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Describe what changed between two views, or return an empty string when nothing was played.
static func describe(prev: Dictionary, view: Dictionary) -> String:
	if view.is_empty():
		return ""
	if prev.is_empty() or prev.round_id != view.round_id:
		return "Cards dealt. Every pair was set aside — %d so far." % view.discarded_pairs
	if not _was_draw(prev, view):
		return ""
	var you: int = view.your_seat
	var drawer: int = prev.active_seat
	var victim: int = prev.target_seat
	var paired: bool = view.discarded_pairs > prev.discarded_pairs
	var pair_name := CardArt.rank_name(view.last_pair[0]) if paired and not view.last_pair.is_empty() else ""
	var text := ""
	if drawer == you:
		var card: int = view.drawn_card
		text = "You drew %s from %s" % [CardArt.text(card) if card != Round.INVALID_CARD else "a card", _name(view, victim)]
		text += " — a pair of %s!" % pair_name if paired else "."
	elif victim == you:
		var taken := _taken_card(prev.hand, view.hand)
		text = "%s took your %s" % [_name(view, drawer), CardArt.text(taken) if taken != Round.INVALID_CARD else "card"]
		text += " and made a pair of %s." % pair_name if paired else "."
	else:
		text = "%s drew from %s" % [_name(view, drawer), _name(view, victim)]
		text += " — a pair of %s." % pair_name if paired else ". No pair."
	for seat: int in [drawer, victim]:
		if prev.hand_sizes[seat] > 0 and view.hand_sizes[seat] == 0:
			text += " %s safe!" % ("You are" if seat == you else _name(view, seat) + " is")
	return text


## Animate the change. points maps each seat to its portrait centre in local pixels.
func play(prev: Dictionary, view: Dictionary, points: Dictionary, pile: Vector2, hand: Vector2) -> void:
	if view.is_empty():
		_clear()
		return
	if prev.is_empty() or prev.round_id != view.round_id:
		_clear()
		_deal(points, pile)
		return
	if not _was_draw(prev, view):
		return
	var drawer: int = prev.active_seat
	var victim: int = prev.target_seat
	var you: int = view.your_seat
	var start: Vector2 = hand if victim == you else points.get(victim, pile)
	var finish: Vector2 = hand if drawer == you else points.get(drawer, pile)
	var card: Control
	if drawer == you and view.drawn_card != Round.INVALID_CARD:
		card = CardArt.face(view.drawn_card, FACE_SIZE)
	elif victim == you:
		var taken := _taken_card(prev.hand, view.hand)
		card = CardArt.face(taken, FACE_SIZE) if taken != Round.INVALID_CARD else CardArt.back(BACK_SIZE)
	else:
		card = CardArt.back(BACK_SIZE)
	_fly(card, start, finish, 0.0, 0.55, true)
	if view.discarded_pairs > prev.discarded_pairs:
		for index in range(view.last_pair.size()):
			var piece := CardArt.face(view.last_pair[index], FACE_SIZE)
			_fly(piece, finish, pile + Vector2(index * 24 - 12, 0), 0.6 + index * 0.08, 0.5, true)


func _deal(points: Dictionary, pile: Vector2) -> void:
	var seats := points.keys()
	for lap in range(3):
		for index in range(seats.size()):
			var delay := (lap * seats.size() + index) * 0.045
			_fly(CardArt.back(BACK_SIZE), pile, points[seats[index]], delay, 0.38, true)


func _fly(card: Control, from: Vector2, to: Vector2, delay: float, duration: float, fade: bool) -> void:
	add_child(card)
	card.pivot_offset = card.size * 0.5
	card.position = from - card.size * 0.5
	card.modulate.a = 0.0 if delay > 0.0 else 1.0
	card.scale = Vector2(0.9, 0.9)
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
		tween.tween_property(card, "modulate:a", 1.0, 0.05)
	tween.set_parallel(true)
	tween.tween_property(card, "position", to - card.size * 0.5, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(card, "scale", Vector2.ONE, duration * 0.5)
	tween.tween_property(card, "rotation_degrees", randf_range(-12.0, 12.0), duration)
	tween.set_parallel(false)
	if fade:
		tween.tween_property(card, "modulate:a", 0.0, 0.18)
	tween.tween_callback(card.queue_free)


func _clear() -> void:
	for child in get_children():
		child.queue_free()


static func _was_draw(prev: Dictionary, view: Dictionary) -> bool:
	if prev.active_seat == Round.NO_SEAT:
		return false
	return prev.turn != view.turn or prev.loser_seat != view.loser_seat


static func _taken_card(before: Array, after: Array) -> int:
	for card: int in before:
		if not after.has(card):
			return card
	return Round.INVALID_CARD


static func _name(view: Dictionary, seat: int) -> String:
	return "You" if seat == view.your_seat else view.seat_names[seat]
