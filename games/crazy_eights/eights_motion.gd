extends Control
## Flying cards, sounds and move bubbles for the Crazy Eights table. Works from consecutive
## public views only, so watchers and LAN guests see the same motion as the solo player.

const Rules = preload("res://games/crazy_eights/eights_round.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Hud = preload("res://network/table_hud.gd")
const SUITS := ["♣", "♦", "♥", "♠"]
const FLY_TIME := 0.34

## The table's bubble layer (network/table_fx.gd).
var fx: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Sounds, a flying card and a bubble for the latest move. points maps seats, "hand",
## "draw_pile" and "discard" to pixels.
func animate_move(prev: Dictionary, view: Dictionary, points: Dictionary, card_size: Vector2) -> void:
	var action: Dictionary = view.last_action
	var seat: int = action.get("seat", -1)
	var you: int = view.your_seat
	var hand: Vector2 = points.get("hand", size * Vector2(0.5, 0.85))
	var origin: Vector2 = hand if seat == you else points.get(seat, hand)
	var spot := Hud.bubble_point(view, seat, points, hand)
	match action.get("kind", ""):
		"play":
			var card: int = action.card
			fly(CardArt.face(card, card_size), origin, points.discard, 0.0)
			var eight := Rules.rank_of(card) == Rules.EIGHT
			_sfx("pair" if eight else "card", 1.0 if eight else randf_range(0.95, 1.2))
			if eight:
				fx.bubble(seat, "Eight! %s" % SUITS[action.suit], spot, true)
			elif view.hand_sizes[seat] == 1:
				fx.bubble(seat, "Last card!", spot, true)
			if action.has("skipped"):
				fx.bubble(action.skipped, "Skipped!", Hud.bubble_point(view, action.skipped, points, hand), true)
			elif Rules.rank_of(card) == Rules.TWO and view.get("pending_draw", 0) > 0:
				fx.bubble(seat, "Draw %d!" % view.pending_draw, spot, true)
			if view.winner_seat == Rules.NO_SEAT and view.hand_sizes[seat] == 1 and eight:
				fx.bubble("last_%d" % seat, "Last card!", spot + Vector2(0, -38), true)
		"draw":
			var face_up: bool = seat == you and view.drawn_card >= 0
			var flyer := CardArt.face(view.drawn_card, card_size) if face_up else CardArt.back(card_size)
			fly(flyer, points.draw_pile, origin, 0.0)
			_sfx("card", 0.8)
			if action.get("forced", false):
				fx.bubble(seat, "+%d cards" % action.count, spot, false)
		"pass":
			fx.bubble(seat, "Pass", spot, false)
			_sfx("tap", 0.8)
	if you >= 0 and prev.get("active_seat", -1) != view.active_seat and view.active_seat == you:
		get_tree().create_timer(FLY_TIME + 0.1).timeout.connect(func() -> void:
			_sfx("turn")
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null:
				sfx.buzz(30))
	if view.winner_seat != Rules.NO_SEAT:
		var mine: bool = view.winner_seat == you
		get_tree().create_timer(FLY_TIME + 0.2).timeout.connect(_sfx.bind("win" if mine or you < 0 else "joker"))
	var quip: Dictionary = view.get("quip", {})
	if not quip.is_empty():
		get_tree().create_timer(0.9).timeout.connect(fx.bubble.bind(quip.seat, quip.text, Hud.bubble_point(view, quip.seat, points, hand), false))


## Three quick laps of backs from the draw pile to every seat.
func deal(view: Dictionary, points: Dictionary, card_size: Vector2) -> void:
	for child in get_children():
		child.queue_free()
	var pile: Vector2 = points.draw_pile
	var hand: Vector2 = points.get("hand", pile)
	var count: int = view.seat_names.size()
	for lap in range(3):
		for seat in range(count):
			var to: Vector2 = hand if seat == view.your_seat else points.get(seat, pile)
			var delay := (lap * count + seat) * 0.05
			fly(CardArt.back(card_size * 0.8), pile, to, delay, true)
			get_tree().create_timer(delay + 0.2).timeout.connect(_sfx.bind("card", randf_range(1.0, 1.3)))
	if view.your_seat >= 0 and view.active_seat == view.your_seat:
		get_tree().create_timer(1.2).timeout.connect(_sfx.bind("turn"))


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


func _sfx(sound: String, pitch := 1.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(sound, pitch)
