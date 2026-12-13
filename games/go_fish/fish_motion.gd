extends Control
## Flying cards, sounds and speech bubbles for the Go Fish table. Works from consecutive
## public views only (plus your own hand), so watchers and LAN guests see the same story:
## "Koko: Do you have any 7s, Pip?", then "Go fish! 🐟" or the cards changing hands.

const Rules = preload("res://games/go_fish/fish_round.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const FLY_TIME := 0.36
const ANSWER_DELAY := 0.6
const FISH_DELAY := 1.0
const BOOK_DELAY := 1.45

## The table's bubble layer (network/table_fx.gd).
var fx: Control
## seat -> Vector2 where that seat's bubble sits (the table decides, so top seats talk downward).
var bubble_at: Callable


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## What the asker says out loud.
static func question(view: Dictionary, seat: int, target: int, rank: int) -> String:
	var asker: String = "You" if seat == view.your_seat else view.seat_names[seat]
	var ranks: String = CardArt.RANK_NAMES[rank]
	if target == view.your_seat:
		return "%s: Do you have any %s?" % [asker, ranks]
	return "%s: Do you have any %s, %s?" % [asker, ranks, view.seat_names[target]]


## One short line for the ask log under the pond.
static func describe(view: Dictionary, entry: Dictionary) -> String:
	if entry.get("kind", "") != "ask":
		return ""
	var asker: String = "You" if entry.seat == view.your_seat else view.seat_names[entry.seat]
	var target: String = "you" if entry.target == view.your_seat else view.seat_names[entry.target]
	var text := "%s asked %s for %s · " % [asker, target, CardArt.RANK_NAMES[entry.rank]]
	if entry.got > 0:
		text += "got %d" % entry.got
	elif entry.lucky:
		text += "Go fish… and caught one!"
	else:
		text += "Go fish!" if entry.fished else "Go fish! (the pond is empty)"
	return text


## The bot is about to ask: its question appears before the answer arrives.
func show_question(view: Dictionary) -> void:
	var asking: Dictionary = view.get("asking", {})
	if asking.is_empty():
		return
	fx.bubble(asking.seat, question(view, asking.seat, asking.target, asking.rank), bubble_at.call(asking.seat), false)
	_sfx("tap", 1.2)


## Bubbles, sounds and flying cards for the latest ask. points maps seats, "hand", "pond"
## and "books_<seat>" to pixels.
func animate_move(prev: Dictionary, view: Dictionary, points: Dictionary, card_size: Vector2) -> void:
	var entry: Dictionary = view.last_action
	if entry.get("kind", "") == "ask":
		_animate_ask(prev, view, entry, points, card_size)
	var you: int = view.your_seat
	if you >= 0 and not view.finished and prev.get("active_seat", -1) != view.active_seat and view.active_seat == you:
		_later(BOOK_DELAY, func() -> void:
			_sfx("turn")
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null:
				sfx.buzz(30))
	if view.finished:
		var won: bool = Array(view.winner_seats).has(you)
		_later(BOOK_DELAY + 0.3, _sfx.bind("win" if won or you < 0 else "joker"))
	var quip: Dictionary = view.get("quip", {})
	if not quip.is_empty():
		_later(BOOK_DELAY + 0.5, func() -> void: fx.bubble(quip.seat, quip.text, bubble_at.call(quip.seat), false))


func _animate_ask(prev: Dictionary, view: Dictionary, entry: Dictionary, points: Dictionary, card_size: Vector2) -> void:
	var seat: int = entry.seat
	var target: int = entry.target
	var rank: int = entry.rank
	var you: int = view.your_seat
	var asker_at := _seat_point(view, seat, points)
	var target_at := _seat_point(view, target, points)
	fx.bubble(seat, question(view, seat, target, rank), bubble_at.call(seat), false)
	_sfx("tap", 1.2)
	var got: int = entry.got
	if got > 0:
		_later(ANSWER_DELAY, func() -> void:
			fx.bubble(target, "Here you go… %d" % got if got > 1 else "Here you go…", bubble_at.call(target), false)
			_sfx("card", 0.9))
		var cards := _given_cards(prev, view, entry)
		for index in range(got):
			var flyer := CardArt.face(cards[index], card_size * 0.8) if index < cards.size() else CardArt.back(card_size * 0.8)
			fly(flyer, target_at, asker_at, ANSWER_DELAY + index * 0.08)
	else:
		_later(ANSWER_DELAY, func() -> void:
			fx.bubble(target, "Go fish! 🐟", bubble_at.call(target), true)
			_sfx("tap", 0.7))
	if entry.fished:
		var drawn: int = view.get("drawn_card", -1)
		var face_up: bool = seat == you and drawn >= 0
		var lucky: bool = entry.lucky
		var flyer := CardArt.face(drawn, card_size * 0.8) if face_up else CardArt.back(card_size * 0.8)
		fly(flyer, points.pond, asker_at, FISH_DELAY)
		_later(FISH_DELAY, _sfx.bind("card", 0.8))
		if lucky:
			_later(FISH_DELAY + FLY_TIME, func() -> void:
				fx.bubble(seat, "Lucky catch! %s again" % ("Your turn" if seat == you else "Their turn"), bubble_at.call(seat), true)
				_sfx("star"))
	for pair: Array in entry.books:
		var holder: int = pair[0]
		var book_rank: int = pair[1]
		var from := _seat_point(view, holder, points)
		var to: Vector2 = points.get("books_%d" % holder, from)
		_later(BOOK_DELAY, func() -> void:
			fx.bubble("book_%d" % holder, "Book of %s!" % CardArt.RANK_NAMES[book_rank], bubble_at.call(holder) + Vector2(0, -34), true)
			_sfx("pair"))
		for suit in range(4):
			fly(CardArt.face(suit * 13 + book_rank, card_size * 0.6), from, to, BOOK_DELAY + suit * 0.07, true)
	for refilled: int in entry.get("refills", []):
		fly(CardArt.back(card_size * 0.7), points.pond, _seat_point(view, refilled, points), BOOK_DELAY + 0.4)


## The cards that changed hands, when you were the asker or the one asked. Others see backs.
static func _given_cards(prev: Dictionary, view: Dictionary, entry: Dictionary) -> Array:
	var rank: int = entry.rank
	var before: Array = prev.get("hand", [])
	if entry.target == view.your_seat:
		return before.filter(func(card: int) -> bool: return Rules.rank_of(card) == rank)
	if entry.seat != view.your_seat:
		return []
	var mine: Array = before.filter(func(card: int) -> bool: return Rules.rank_of(card) == rank)
	var given := []
	for suit in range(4):
		var card := suit * 13 + rank
		if not mine.has(card) and (Array(view.hand).has(card) or _booked(entry, view.your_seat, rank)):
			given.append(card)
	return given


static func _booked(entry: Dictionary, seat: int, rank: int) -> bool:
	return entry.books.any(func(pair: Array) -> bool: return pair[0] == seat and pair[1] == rank)


## Three quick laps of backs from the pond to every seat.
func deal(view: Dictionary, points: Dictionary, card_size: Vector2) -> void:
	for child in get_children():
		child.queue_free()
	var pond: Vector2 = points.pond
	var count: int = view.seat_names.size()
	for lap in range(3):
		for seat in range(count):
			var delay := (lap * count + seat) * 0.05
			fly(CardArt.back(card_size * 0.8), pond, _seat_point(view, seat, points), delay, true)
			_later(delay + 0.2, _sfx.bind("card", randf_range(1.0, 1.3)))
	if view.your_seat >= 0 and view.active_seat == view.your_seat:
		_later(1.2, _sfx.bind("turn"))


func fly(card: Control, from: Vector2, to: Vector2, delay: float, fade := false) -> void:
	add_child(card)
	card.pivot_offset = card.size * 0.5
	card.position = from - card.size * 0.5
	card.modulate.a = 0.0 if delay > 0.0 else 1.0
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
		tween.tween_property(card, "modulate:a", 1.0, 0.04)
	tween.set_parallel(true)
	tween.tween_property(card, "position", to - card.size * 0.5, FLY_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(card, "rotation_degrees", randf_range(-10.0, 10.0), FLY_TIME)
	tween.set_parallel(false)
	if fade:
		tween.tween_property(card, "modulate:a", 0.0, 0.15)
	tween.tween_callback(card.queue_free)


func _seat_point(view: Dictionary, seat: int, points: Dictionary) -> Vector2:
	var hand: Vector2 = points.get("hand", size * Vector2(0.5, 0.85))
	return hand if seat == view.your_seat else points.get(seat, hand)


func _later(seconds: float, action: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(action)


func _sfx(sound: String, pitch := 1.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(sound, pitch)
