extends Control
## Explains each move: animates dealt, drawn and paired cards and describes the move in words.
## Works only from consecutive public views, so it needs nothing extra from the host.

const Round = preload("res://games/old_maid/old_maid_round.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")

const Style = preload("res://ui/style.gd")

const BACK_SIZE := Vector2(46, 68)
const FACE_SIZE := Vector2(60, 86)
const BUBBLE_TIME := 2.4

var _bubbles := {}
## Optional: func(seat: int, box: Vector2, avoid: Array) -> Rect2 that puts a seat's bubble
## where there is room (ui/table_layout.gd bubble_for_seat). An empty rect keeps `at`.
var placer: Callable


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


## A short line for a speech bubble beside the player who just drew:
## {seat, text, good}. Empty when nothing was played.
static func shout(prev: Dictionary, view: Dictionary) -> Dictionary:
	if view.is_empty() or prev.is_empty() or prev.round_id != view.round_id or not _was_draw(prev, view):
		return {}
	var you: int = view.your_seat
	var drawer: int = prev.active_seat
	var victim: int = prev.target_seat
	var paired: bool = view.discarded_pairs > prev.discarded_pairs
	var pair_name := CardArt.rank_name(view.last_pair[0]) if paired and not view.last_pair.is_empty() else ""
	var text := "Pair of %s!" % pair_name if paired else "No pair"
	if victim == you and drawer != you:
		var taken := _taken_card(prev.hand, view.hand)
		if taken != Round.INVALID_CARD:
			text = "Took your %s%s" % [CardArt.text(taken), " — pair!" if paired else ""]
	if prev.hand_sizes[drawer] > 0 and view.hand_sizes[drawer] == 0:
		text = "Safe!"
	# Only the two players involved ever learn that the Joker moved.
	var joker := false
	if drawer == you and view.drawn_card == Round.JOKER:
		text = "Uh oh… the Joker!"
		joker = true
	elif victim == you and _taken_card(prev.hand, view.hand) == Round.JOKER:
		text = "Phew! Took the Joker"
		joker = true
	return {"seat": drawer, "victim": victim, "text": text, "good": paired, "joker": joker,
		"victim_safe": prev.hand_sizes[victim] > 0 and view.hand_sizes[victim] == 0}


## Show a small fading speech bubble above a point. One bubble per key at a time.
func bubble(key: Variant, text: String, at: Vector2, good: bool) -> void:
	if _bubbles.has(key) and is_instance_valid(_bubbles[key]):
		_bubbles[key].queue_free()
	var label := Style.label(text, 15, Style.GOLD if good else Style.CREAM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_stylebox_override("normal", Style.trim(Color(0.07, 0.16, 0.29, 0.94), Style.GOLD if good else Style.TEAL_EDGE, 12, 6))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	_bubbles[key] = label
	label.reset_size()
	var width := label.size.x
	label.position = Vector2(clampf(at.x - width * 0.5, 6.0, maxf(6.0, size.x - width - 6.0)), maxf(4.0, at.y - label.size.y))
	label.pivot_offset = Vector2(width * 0.5, label.size.y)
	var spot := _placed(key, label)
	if spot.has_area():
		label.position = spot.position
		label.pivot_offset = spot.size * 0.5
	label.scale = Vector2(0.6, 0.6)
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(BUBBLE_TIME)
	tween.set_parallel(true)
	# chain(): start the fade after the pause, not alongside it.
	tween.chain().tween_property(label, "modulate:a", 0.0, 0.35)
	tween.tween_property(label, "position:y", label.position.y - 10.0, 0.35)
	tween.set_parallel(false)
	tween.tween_callback(label.queue_free)


## The free spot for this bubble next to its seat, or an empty rect. Keys are seat numbers or
## "name_<seat>" for a second line from the same seat.
func _placed(key: Variant, label: Control) -> Rect2:
	if not placer.is_valid():
		return Rect2()
	var seat := -1
	if key is int:
		seat = key
	elif key is String and String(key).get_slice_count("_") > 1 and String(key).get_slice("_", 1).is_valid_int():
		seat = int(String(key).get_slice("_", 1))
	if seat < 0:
		return Rect2()
	var avoid: Array = []
	for other: Variant in _bubbles.values():
		if is_instance_valid(other) and other != label and not other.is_queued_for_deletion():
			avoid.append(Rect2(other.position, other.size))
	return placer.call(seat, label.size, avoid)


## A big emoji that pops up and floats away, for reactions.
func pop_emoji(emoji: String, at: Vector2) -> void:
	var label := Label.new()
	label.text = emoji
	label.add_theme_font_size_override("font_size", 44)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.reset_size()
	label.position = at - label.size * 0.5
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2(0.3, 0.3)
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2(1.2, 1.2), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.1)
	tween.tween_interval(1.0)
	tween.set_parallel(true)
	tween.chain().tween_property(label, "position:y", label.position.y - 40.0, 0.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.5)
	tween.set_parallel(false)
	tween.tween_callback(label.queue_free)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play("tap", 1.5)


## Animate the change. points maps each seat to its portrait centre in local pixels.
func play(prev: Dictionary, view: Dictionary, points: Dictionary, pile: Vector2, hand: Vector2) -> void:
	if view.is_empty():
		_clear()
		return
	if prev.is_empty() or prev.round_id != view.round_id:
		_clear()
		_deal(points, pile)
		var sfx := get_node_or_null("/root/Sfx")
		if sfx != null and view.active_seat == view.your_seat and view.your_seat >= 0:
			get_tree().create_timer(1.0).timeout.connect(sfx.play.bind("turn"))
		return
	_sound(prev, view)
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


func _sound(prev: Dictionary, view: Dictionary) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx == null:
		return
	if _was_draw(prev, view):
		sfx.play("card", randf_range(0.9, 1.15))
		if prev.active_seat == view.your_seat and view.drawn_card == Round.JOKER:
			get_tree().create_timer(0.5).timeout.connect(sfx.play.bind("joker", 1.4))
			sfx.buzz(120)
		if view.discarded_pairs > prev.discarded_pairs:
			get_tree().create_timer(0.6).timeout.connect(sfx.play.bind("pair"))
		var you: int = view.your_seat
		if you >= 0 and prev.hand_sizes[you] > 0 and view.hand_sizes[you] == 0:
			get_tree().create_timer(0.9).timeout.connect(sfx.play.bind("safe"))
	if prev.loser_seat == Round.NO_SEAT and view.loser_seat != Round.NO_SEAT:
		var lost: bool = view.loser_seat == view.your_seat
		get_tree().create_timer(1.1).timeout.connect(sfx.play.bind("joker" if lost else "win"))
		sfx.buzz(220 if lost else 40)
	elif view.your_seat >= 0 and view.active_seat == view.your_seat and view.loser_seat == Round.NO_SEAT and prev.active_seat != view.your_seat:
		get_tree().create_timer(0.7).timeout.connect(sfx.play.bind("turn"))
		sfx.buzz(25)


func _deal(points: Dictionary, pile: Vector2) -> void:
	for lap in range(6):
		get_tree().create_timer(lap * 0.09).timeout.connect(_deal_sound)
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


func _deal_sound() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play("card", randf_range(1.0, 1.3))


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
