extends Control
## Card timing for the blackjack table. Every card on the table has a key (see key_for); when a
## view brings new keys, plan() queues them DEAL_GAP apart (the deal goes round the table
## twice, then each hit), launch() slides each one from the shoe, and the table keeps a card
## hidden until it has landed (landed()). The dealer's hole card flips in place when revealed
## (flip_start()). A card that only moved (a split) slides from where it was. Works from views
## alone, so LAN guests see the same pacing even when the host sends the dealer's whole turn
## at once. redraw is called whenever something lands, so values and results appear in step.

const CardArt = preload("res://games/old_maid/card_art.gd")
const DEAL_GAP := 0.5
const FLY := 0.35
const FLIP := 0.26

## Called (no arguments) whenever a planned card lands or the queue empties.
var redraw: Callable

var _land := {}
var _flip := {}
var _queue_until := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func key_for(seat: int, hand: int, index: int, card: int) -> String:
	return "s%dh%di%dc%d" % [seat, hand, index, card] if seat >= 0 else "d%dc%d" % [index, card]


## Every card of a view as [key, seat (-1 dealer), hand, index, card] in deal order.
static func cards_of(view: Dictionary) -> Array:
	var list := []
	var seats: Array = view.get("seats", [])
	for seat in range(seats.size()):
		var hands: Array = seats[seat].hands
		for hand in range(hands.size()):
			var cards: Array = hands[hand].cards
			for index in range(cards.size()):
				list.append([key_for(seat, hand, index, cards[index]), seat, hand, index, cards[index]])
	var dealer: Array = view.get("dealer_cards", [])
	for index in range(dealer.size()):
		list.append([key_for(-1, 0, index, dealer[index]), -1, 0, index, dealer[index]])
	# Deal order: card index first (round one, round two, …), seats before the dealer.
	list.sort_custom(func(a: Array, b: Array) -> bool:
		if a[3] != b[3]:
			return a[3] < b[3]
		var seat_a: int = a[1] if a[1] >= 0 else 99
		var seat_b: int = b[1] if b[1] >= 0 else 99
		if seat_a != seat_b:
			return seat_a < seat_b
		return a[2] < b[2])
	return list


func reset() -> void:
	_land.clear()
	_flip.clear()
	_queue_until = 0
	for child in get_children():
		child.queue_free()


## Queue the cards of view that prev did not have. Returns [[key, start_ms, from_key], …]:
## from_key is the old key of a card that just moved (split), or "" for one from the shoe.
func plan(prev: Dictionary, view: Dictionary) -> Array:
	var now := Time.get_ticks_msec()
	var old := {}
	var old_by_card := {}
	if prev.get("hand_no", -1) == view.get("hand_no", -2) and prev.get("round_id", -1) == view.get("round_id", -2):
		for entry: Array in cards_of(prev):
			old[entry[0]] = true
			if entry[1] >= 0:
				old_by_card["%d/%d" % [entry[1], entry[4]]] = entry[0]
	else:
		_land.clear()
		_flip.clear()
	var fresh := cards_of(view)
	var keep := {}
	for entry: Array in fresh:
		keep[entry[0]] = true
	var events := []
	# The next card leaves the shoe DEAL_GAP after the previous one did.
	var start := now if _queue_until <= now else maxi(now, _queue_until - int(FLY * 1000) + int(DEAL_GAP * 1000))
	var end := _queue_until
	for entry: Array in fresh:
		var key: String = entry[0]
		if old.has(key) or _land.has(key):
			continue
		if entry[1] < 0 and entry[3] == 1 and old.has(key_for(-1, 0, 1, -1)):
			# The hole card turns over where it lies.
			_flip[key] = start
			_land[key] = start + int(FLIP * 1000)
		else:
			var from := ""
			var moved := "%d/%d" % [entry[1], entry[4]]
			if entry[1] >= 0 and old_by_card.has(moved) and not keep.has(old_by_card[moved]):
				from = old_by_card[moved]
			_land[key] = start + int(FLY * 1000)
			events.append([key, start, from])
		if _flip.has(key):
			_wake(_flip[key])
		_wake(_land[key])
		end = maxi(end, _land[key])
		start += int(DEAL_GAP * 1000)
	_queue_until = end
	_wake(_queue_until + 30)
	return events


func landed(key: String) -> bool:
	return Time.get_ticks_msec() >= int(_land.get(key, 0))


## When the hole card starts to turn (msec), or -1.
func flip_start(key: String) -> int:
	return int(_flip.get(key, -1))


## True while cards are still on their way.
func busy() -> bool:
	return Time.get_ticks_msec() < _queue_until


## Slide each planned card in. spots maps key -> Rect2 on the table; old_spots holds where
## cards were before; shoe is where new cards come from; hidden keys fly face down.
func launch(events: Array, spots: Dictionary, old_spots: Dictionary, shoe: Vector2, faces: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	for event: Array in events:
		var key: String = event[0]
		if not spots.has(key):
			continue
		var target: Rect2 = spots[key]
		var from: Vector2 = shoe - target.size * 0.5
		if not String(event[2]).is_empty() and old_spots.has(event[2]):
			from = (old_spots[event[2]] as Rect2).position
		var card: int = faces.get(key, -1)
		var piece: Control = CardArt.face(card, target.size) if card >= 0 else CardArt.back(target.size)
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		piece.position = from
		piece.visible = false
		add_child(piece)
		var tween := piece.create_tween()
		tween.tween_interval(maxf(0.0, (int(event[1]) - now) / 1000.0))
		tween.tween_callback(func() -> void:
			piece.visible = true
			_sfx("card"))
		tween.tween_property(piece, "position", target.position, FLY).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_interval(0.05)
		tween.tween_callback(piece.queue_free)


func _wake(at_ms: int) -> void:
	var wait := (at_ms - Time.get_ticks_msec()) / 1000.0
	if wait <= 0.0 or not is_inside_tree():
		return
	get_tree().create_timer(wait).timeout.connect(func() -> void:
		if redraw.is_valid():
			redraw.call())


func _sfx(sound: String, pitch := 1.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(sound, pitch)
