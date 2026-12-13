extends Control
## Flying cards, sounds and speech bubbles for the Murlan table. Works from consecutive
## public views (plus your own exchange), so watchers and LAN guests see the same story:
## each play flies face up from the player's seat to the middle, a pass shows a "Pass"
## bubble, and a cleared trick slides off toward its player before the next lead.

const Rules = preload("res://games/murlan/murlan_rules.gd")
const Cards = preload("res://games/murlan/murlan_cards.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const FLY_TIME := 0.42
const CLEAR_DELAY := 0.5
const CLEAR_TIME := 0.9

## The table's bubble layer (network/table_fx.gd).
var fx: Control
## seat -> Vector2 where that seat's bubble sits.
var bubble_at: Callable


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func name_of(view: Dictionary, seat: int) -> String:
	return "You" if seat == view.get("your_seat", -1) else String(view.seat_names[seat])


## Where the cards of trick play index (from the end) are laid: centre, offset by spread.
static func trick_layout(count: int, card: Vector2, max_width: float) -> Array[Vector2]:
	var step := minf(card.x * 0.55, (max_width - card.x) / maxf(1.0, count - 1.0))
	var width := card.x + step * (count - 1)
	var spots: Array[Vector2] = []
	for index in range(count):
		spots.append(Vector2(-width * 0.5 + index * step + card.x * 0.5, 0))
	return spots


## points maps seats, "hand" and "centre" to pixels. trick_card is the size of a card on
## the table.
func animate_move(prev: Dictionary, view: Dictionary, points: Dictionary, trick_card: Vector2, max_width: float) -> void:
	var entry: Dictionary = view.get("last_action", {})
	var seat := int(entry.get("seat", -1))
	var you: int = view.your_seat
	match String(entry.get("kind", "")):
		"play":
			var cards: Array = entry.cards
			var from := _seat_point(view, seat, points)
			var spots := trick_layout(cards.size(), trick_card, max_width)
			for index in range(cards.size()):
				var flyer := Cards.face(cards[index], trick_card)
				fly(flyer, from, points.centre + spots[index], index * 0.05, true)
			_later(0.05, _sfx.bind("card", 1.0))
			var value: Dictionary = entry.combo
			var bomb: bool = value.kind == "bomb"
			fx.bubble(seat, ("💣 " if bomb else "") + Rules.describe(value), bubble_at.call(seat), bomb)
			if bomb:
				_later(FLY_TIME, func() -> void:
					_sfx("joker", 1.6)
					_buzz(60))
			if entry.out:
				_later(FLY_TIME + 0.5, func() -> void:
					fx.bubble(seat, "Out! %s place 🎉" % ["1st", "2nd", "3rd", "4th"][int(entry.place) - 1], bubble_at.call(seat), true)
					_sfx("safe"))
		"pass":
			fx.bubble(seat, "Pass", bubble_at.call(seat), false)
			_sfx("tap", 0.7)
			if entry.get("cleared", false):
				_clear_trick(prev, view, points, trick_card, max_width)
		"exchange":
			_animate_exchange(view, points, false)
	if you >= 0 and not view.finished and view.active_seat == you and prev.get("active_seat", -1) != you:
		_later(0.6 + (CLEAR_DELAY if entry.get("cleared", false) else 0.0), func() -> void:
			_sfx("turn")
			_buzz(30))
	if view.finished:
		var order: Array = view.finish_order
		var lost: bool = you >= 0 and order[-1] == you
		_later(1.4, _sfx.bind("joker" if lost else "win"))
	var quip: Dictionary = view.get("quip", {})
	if not quip.is_empty():
		_later(1.6, func() -> void: fx.bubble("quip_%d" % int(quip.seat), quip.text, bubble_at.call(quip.seat) + Vector2(0, -34), false))


## Everyone passed: the trick slides off toward its player and fades, then the new lead.
func _clear_trick(prev: Dictionary, view: Dictionary, points: Dictionary, trick_card: Vector2, max_width: float) -> void:
	var trick: Dictionary = prev.get("trick", {})
	if trick.is_empty():
		return
	var cards: Array = trick.cards
	var spots := trick_layout(cards.size(), trick_card, max_width)
	var owner: int = trick.seat
	var toward := _seat_point(view, owner, points)
	for index in range(cards.size()):
		var card := Cards.face(cards[index], trick_card)
		add_child(card)
		card.pivot_offset = card.size * 0.5
		card.position = points.centre + spots[index] - card.size * 0.5
		var tween := card.create_tween()
		tween.tween_interval(CLEAR_DELAY)
		tween.set_parallel(true)
		tween.tween_property(card, "position", card.position.lerp(toward - card.size * 0.5, 0.45), CLEAR_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tween.tween_property(card, "modulate:a", 0.0, CLEAR_TIME)
		tween.tween_property(card, "scale", Vector2(0.7, 0.7), CLEAR_TIME)
		tween.set_parallel(false)
		tween.tween_callback(card.queue_free)
	var leader: int = view.active_seat if not view.finished else -1
	_later(CLEAR_DELAY, func() -> void:
		var text := "Everyone passed"
		if leader >= 0:
			text += " · %s lead%s" % [name_of(view, leader), "" if leader == view.your_seat else "s"]
		fx.bubble("centre", text, points.centre + Vector2(0, 20), true))


## The deal: backs fly from the middle to every seat; then the exchange, if there is one.
func deal(view: Dictionary, points: Dictionary, card_size: Vector2) -> void:
	for child in get_children():
		child.queue_free()
	var count: int = view.seat_names.size()
	for lap in range(3):
		for seat in range(count):
			var delay := (lap * count + seat) * 0.05
			fly(CardArt.back(card_size * 0.8), points.centre, _seat_point(view, seat, points), delay, true)
			_later(delay + 0.2, _sfx.bind("card", randf_range(1.0, 1.3)))
	if not Dictionary(view.get("exchange", {})).is_empty():
		_later(1.0, _animate_exchange.bind(view, points, true))
	elif view.your_seat >= 0 and view.active_seat == view.your_seat:
		_later(1.2, _sfx.bind("turn"))


## taken: the Murlan's best card going to the winner (at the deal). Otherwise the winner's
## card going back. Faces only for the two players involved.
func _animate_exchange(view: Dictionary, points: Dictionary, taken: bool) -> void:
	var swap: Dictionary = view.exchange
	var mine: Dictionary = view.get("my_exchange", {})
	var from: int = swap.loser if taken else swap.winner
	var to: int = swap.winner if taken else swap.loser
	var card := int(mine.get("taken" if taken else "given", -1))
	var size := Vector2(56, 80)
	var flyer: Control = Cards.face(card, size) if card >= 0 else CardArt.back(size)
	fly(flyer, _seat_point(view, from, points), _seat_point(view, to, points), 0.0, true)
	_sfx("card", 0.9)
	fx.bubble("centre", "%s gave a card to %s" % [name_of(view, from), name_of(view, to).replace("You", "you")], points.centre + Vector2(0, -70), true)
	if not taken and view.your_seat == to and card >= 0:
		_later(FLY_TIME, func() -> void: fx.bubble(to, "Got %s back" % Cards.name_of(card), bubble_at.call(to), true))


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
	tween.tween_property(card, "rotation_degrees", randf_range(-8.0, 8.0), FLY_TIME)
	tween.set_parallel(false)
	if fade:
		tween.tween_property(card, "modulate:a", 0.0, 0.15)
	tween.tween_callback(card.queue_free)


func _seat_point(view: Dictionary, seat: int, points: Dictionary) -> Vector2:
	var hand: Vector2 = points.get("hand", size * Vector2(0.5, 0.85))
	return hand if seat == view.your_seat else points.get(seat, hand)


func _later(seconds: float, action: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(action)


func _buzz(milliseconds: int) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.buzz(milliseconds)


func _sfx(sound: String, pitch := 1.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(sound, pitch)
