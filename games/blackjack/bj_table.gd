extends Control
## The blackjack table: the dealer and the shoe along the top, every seat in a row below with
## its cards, value, bet chips and portrait, you in the middle, and the bottom bar
## (bj_controls.gd) for betting, insurance and Hit/Stand/Double/Split. It works from the
## session's views only and calls session.request_play(round_id, turn, code, amount), so the
## solo session (bj_session.gd) and the LAN room (LanLobby) drive it the same way. Cards slide in
## one by one (bj_motion.gd); values, results and chips update as they land. A LAN watcher
## (your_seat -1) only looks.

signal leave_pressed

const Rules = preload("res://games/blackjack/bj_rules.gd")
const Round = preload("res://games/blackjack/bj_round.gd")
const Controls = preload("res://games/blackjack/bj_controls.gd")
const Motion = preload("res://games/blackjack/bj_motion.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Style = preload("res://ui/style.gd")
const Themes = preload("res://ui/themes.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const Fx = preload("res://network/table_fx.gd")
const Extras = preload("res://network/table_extras.gd")
const SeatDress = preload("res://ui/seat_dress.gd")
const CardFlip = preload("res://ui/card_flip.gd")
const Wallet = preload("res://games/blackjack/bj_wallet.gd")
const Coins = preload("res://ui/coins.gd")
const DEALER := Vector2(0.5, 0.2)
const SHOE := Vector2(0.84, 0.19)
const CARDS_Y := 0.5
const PORTRAIT_Y := 0.765
const GOAL_LINE := Vector2(0.5, 0.335)
const SAY := {"hit": "Hit me!", "stand": "I'll stand.", "double": "Double down!", "split": "Split!", "bust": "Bust!", "insure": "Insurance, please."}
const RESULT_TEXT := {"blackjack": "Blackjack!", "win": "Win", "push": "Push", "lose": "Lose", "bust": "Bust"}

var session: Node
var leave_button_text := "Leave"
var lobby_button_text := "Lobby"
var result_menu := Callable()
## True in a journey level (the screen shows the level result).
var level_mode := false

var _view: Dictionary = {}
var _pieces := Control.new()
var _motion := Motion.new()
var _fx := Fx.new()
var _clock := Label.new()
var _card := Vector2(66, 94)
var _spots := {}
var _faces := {}
var _points := {}
var _bet := 0
var _last_bet := 0
var _bet_hand := ""
var _sent := ""
var _reacting := false
var _cued := ""
var _settled := ""
## Your real coins settle through this from every view (see bj_wallet.gd).
var _wallet := Wallet.new()
## Coins already in the wallet whose arrival the counter has not shown yet (until the cards land).
var _held := 0
var _counter: Label


func _ready() -> void:
	var board := TextureRect.new()
	board.texture = Themes.texture()
	board.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var felt := Panel.new()
	felt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	felt.add_theme_stylebox_override("panel", Style.trim(Color(0.05, 0.28, 0.2, 0.35), Color(0.97, 0.78, 0.48, 0.35), 220, 0))
	add_child(felt)
	felt.anchor_left = 0.06
	felt.anchor_right = 0.94
	felt.anchor_top = 0.1
	felt.anchor_bottom = 0.9
	_motion.redraw = _render
	add_child(_pieces)
	_pieces.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for layer: Control in [_motion, _fx]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.add_theme_font_size_override("font_size", 15)
	_clock.add_theme_stylebox_override("normal", Style.trim(Style.INK, Style.GOLD, 14, 6))
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clock)
	Extras.place(_clock, Vector2(0.13, 0.055), Vector2(190, 38))
	var leave := Style.button(leave_button_text, func() -> void: leave_pressed.emit())
	add_child(leave)
	Extras.place(leave, Vector2(0.93, 0.055), Vector2(84, 44))
	resized.connect(_render)


func show_match(view: Dictionary) -> void:
	if session != null and session.has_signal("reaction") and not session.reaction.is_connected(_show_reaction):
		session.reaction.connect(_show_reaction)
	var prev := _view
	_view = view
	visible = not view.is_empty()
	if not visible:
		_motion.reset()
		_wallet.cancel()
		_held = 0
		return
	if view.get("real_money", false):
		var moved := _wallet.sync(view)
		_held += int(moved.credit)
	var hand_key := _hand_key()
	if hand_key != _bet_hand and view.get("phase", "") in ["betting", "done"]:
		_bet_hand = hand_key
		var wanted: int = view.get("last_bet", _last_bet)
		_bet = clampi(maxi(wanted, int(view.get("min_bet", Round.MIN_BET))), 0, _cap())
	var old_spots := _spots.duplicate()
	var events := _motion.plan(prev, view)
	_render()
	_motion.launch(events, _spots, old_spots, _point(SHOE), _faces)
	_talk(prev, view)


func _process(_delta: float) -> void:
	if not visible or _view.is_empty():
		return
	var text := "Hand %d  ·  Shoe %d" % [int(_view.get("round_number", 1)), int(_view.get("shoe_left", 0))]
	if _clock.text != text:
		_clock.text = text


func _hand_key() -> String:
	return "%d/%d" % [int(_view.get("round_id", 0)), int(_view.get("hand_no", 0))]


## Your coins (real money) or, without it, your seat's table chips.
func _wallet_coins() -> int:
	if bool(_view.get("real_money", false)):
		return Coins.balance()
	return int(_mine().get("chips", 0))


## The most you may bet: the table maximum and what you own.
func _cap() -> int:
	return mini(int(_view.get("max_bet", Round.MAX_BET)), _wallet_coins())


func _you() -> int:
	return int(_view.get("your_seat", -1))


func _mine() -> Dictionary:
	var seats: Array = _view.get("seats", [])
	var you := _you()
	return seats[you] if you >= 0 and you < seats.size() else {}


## Results are shown once every card of the finished hand has landed.
func _results_shown() -> bool:
	return _view.get("phase", "") == "done" and not _motion.busy()


func _render() -> void:
	if _view.is_empty() or not is_inside_tree():
		return
	for child in _pieces.get_children():
		_pieces.remove_child(child)
		child.queue_free()
	_spots.clear()
	_faces.clear()
	_points.clear()
	var height := clampf(size.y * 0.16, 64.0, 104.0)
	_card = Vector2(height * 0.7, height)
	_add_shoe()
	_add_dealer()
	var seats: Array = _view.seats
	var count := seats.size()
	var you := maxi(_you(), 0)
	var middle := int(count / 2.0)
	var spacing := minf(0.19, 0.86 / maxf(1.0, count))
	for slot in range(count):
		var seat := posmod(you - middle + slot, count)
		var x := 0.5 + (slot - (count - 1) * 0.5) * spacing
		_add_seat(seat, x, spacing)
	_add_goal_line()
	_add_turn_chip()
	_add_bar()
	_add_chip_counter()
	for seat: int in _view.get("leader_seats", []):
		if _points.has(seat):
			Extras.crown(_pieces, _points[seat], 26.0)
	if _you() >= 0:
		Extras.reaction_bar(_pieces, session, Vector2(0.5, PORTRAIT_Y), _reacting, _toggle_reactions, Vector2(-92, -6))
	_after_render()


func _add_shoe() -> void:
	var small := _card * 0.8
	for index in range(3):
		var back := CardArt.back(small)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.position = _point(SHOE) - small * 0.5 + Vector2(index * 3.0, -index * 3.0)
		back.rotation_degrees = -6.0
		_pieces.add_child(back)
	var left: int = _view.get("shoe_left", 0)
	var total: int = maxi(1, int(_view.get("shoe_size", 1)))
	var caption := _badge("Shoe · %d%%" % int(round(left * 100.0 / total)), 13, Style.CREAM, Style.TEAL_EDGE)
	caption.tooltip_text = "Cards left in the shoe. It is reshuffled once three quarters are dealt."
	_pieces.add_child(caption)
	Extras.place(caption, SHOE + Vector2(0, (small.y * 0.5 + 16.0) / size.y), Vector2(104, 24))


func _add_dealer() -> void:
	var cards: Array = _view.get("dealer_cards", [])
	var step := _card.x * 0.42
	var width := _card.x + maxf(0.0, cards.size() - 1.0) * step
	var center := _point(DEALER)
	var left := center.x - width * 0.5
	var landed := []
	for index in range(cards.size()):
		var card: int = cards[index]
		var key := Motion.key_for(-1, 0, index, card)
		var rect := Rect2(Vector2(left + index * step, center.y - _card.y * 0.5), _card)
		_spots[key] = rect
		_faces[key] = card
		var flip := _motion.flip_start(key)
		var now := Time.get_ticks_msec()
		var waiting_flip := flip >= 0 and now < flip
		if not _motion.landed(key) and flip < 0:
			continue
		var piece: Control = CardArt.back(_card) if card < 0 or waiting_flip else CardArt.face(card, _card)
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		piece.position = rect.position
		_pieces.add_child(piece)
		if flip >= 0 and not waiting_flip and now < flip + int(Motion.FLIP * 1000):
			CardFlip.reveal(piece, "%s/%s" % [_hand_key(), key], 0.0)
		if _motion.landed(key):
			landed.append(card)
	var portrait_at := Vector2(left - 62.0, center.y - 6.0)
	var rim := Scoreboard.round_portrait(int(_view.get("dealer_face", 2)), 58.0)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _view.get("phase", "") == "dealer":
		rim.add_theme_stylebox_override("panel", Style.glow(Style.INK, Color("#fff2b0"), 40, Color(1.0, 0.8, 0.25, 0.95), 12))
	_pieces.add_child(rim)
	rim.reset_size()
	rim.position = portrait_at - rim.size * 0.5
	var tag := _badge("Dealer %s" % _view.get("dealer_name", ""), 14, Style.CREAM, Style.GOLD)
	_pieces.add_child(tag)
	tag.reset_size()
	tag.position = portrait_at + Vector2(-tag.size.x * 0.5, rim.size.y * 0.5 + 2.0)
	_points.dealer = portrait_at
	if landed.is_empty():
		return
	var shown := landed.filter(func(card: int) -> bool: return card >= 0)
	var text := Rules.describe(shown) if _view.get("hole_shown", false) else "%d" % Rules.value(shown)
	var bust := Rules.value(shown) > 21
	var value := _badge(text, 16, Style.INK if not bust else Style.CREAM, Color("#fff2b0"), Style.GOLD if not bust else Style.DANGER_FILL)
	_pieces.add_child(value)
	value.reset_size()
	value.position = Vector2(left + width + 10.0, center.y - value.size.y * 0.5)


func _add_seat(seat: int, x: float, spacing: float) -> void:
	var info: Dictionary = _view.seats[seat]
	var you := seat == _you()
	var hands: Array = info.hands
	var playing: bool = _view.phase == "playing"
	var active: bool = playing and seat == int(_view.active_seat)
	var center_x := x * size.x
	var cards_y := CARDS_Y * size.y
	var step := _card.x * (0.36 if hands.size() < 2 else 0.3)
	var reach := spacing * size.x * 0.5 - 4.0
	for which in range(hands.size()):
		var hand: Dictionary = hands[which]
		var cards: Array = hand.cards
		var width := _card.x + maxf(0.0, cards.size() - 1.0) * step
		var pile_x := center_x
		if hands.size() > 1:
			pile_x = center_x + (-1.0 if which == 0 else 1.0) * minf(reach * 0.5, _card.x * 0.9)
		var left := pile_x - width * 0.5
		var focus: bool = active and which == int(_view.active_hand) and not _motion.busy()
		if focus:
			var glow := Panel.new()
			glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			glow.add_theme_stylebox_override("panel", Style.glow(Color(0, 0, 0, 0), Color("#fff2b0"), 10, Color(1.0, 0.8, 0.25, 0.9), 14))
			glow.position = Vector2(left - 5.0, cards_y - _card.y * 0.5 - 5.0 - (cards.size() - 1) * 3.0)
			glow.size = Vector2(width + 10.0, _card.y + 10.0 + (cards.size() - 1) * 3.0)
			_pieces.add_child(glow)
		var landed := []
		for index in range(cards.size()):
			var key := Motion.key_for(seat, which, index, cards[index])
			var rect := Rect2(Vector2(left + index * step, cards_y - _card.y * 0.5 - index * 3.0), _card)
			_spots[key] = rect
			_faces[key] = cards[index]
			if not _motion.landed(key):
				continue
			landed.append(cards[index])
			var face := CardArt.face(cards[index], _card)
			face.position = rect.position
			if hands.size() > 1 and not focus and playing and seat == int(_view.active_seat):
				face.modulate = Color(0.8, 0.8, 0.8)
			_pieces.add_child(face)
		_add_hand_badge(hand, landed, Vector2(pile_x, cards_y - _card.y * 0.5 - (cards.size() - 1) * 3.0 - 16.0))
	_add_stake(info, you, Vector2(center_x, cards_y + _card.y * 0.5 + 24.0))
	_add_portrait(seat, info, you, active, Vector2(center_x, PORTRAIT_Y * size.y))


## The hand's value above its cards, or its result once the hand is settled.
func _add_hand_badge(hand: Dictionary, landed: Array, at: Vector2) -> void:
	if landed.is_empty():
		return
	var text := Rules.describe(landed, hand.split)
	var ink := Style.INK
	var fill := Color("#fff2b0")
	if _results_shown() and not String(hand.result).is_empty():
		var gain: int = int(hand.paid) - int(hand.bet)
		text = RESULT_TEXT.get(hand.result, "")
		if gain != 0:
			text += "  %s%d" % ["+" if gain > 0 else "-", absi(gain)]
		match hand.result:
			"win", "blackjack":
				fill = Style.SAFE
			"push":
				fill = Color("#cfe3ee")
			_:
				fill = Style.DANGER_FILL
				ink = Style.CREAM
	elif Rules.value(landed) > 21:
		fill = Style.DANGER_FILL
		ink = Style.CREAM
	elif hand.doubled:
		text += " · ×2"
	var badge := _badge(text, 15, ink, Style.GOLD, fill)
	_pieces.add_child(badge)
	badge.reset_size()
	badge.position = at - badge.size * 0.5


## The bet in front of a seat as a chip, plus insurance when bought.
func _add_stake(info: Dictionary, you: bool, at: Vector2) -> void:
	var amount := 0
	for hand: Dictionary in info.hands:
		amount += int(hand.bet)
	if info.hands.is_empty():
		amount = info.bet
	var pending := false
	if amount == 0 and you and _view.phase in ["betting", "done"] and _bet > 0 and not _view.get("round_over", false):
		amount = _bet
		pending = true
	if amount <= 0:
		return
	var chip := Controls.chip(amount, 38.0)
	chip.position = at - chip.size * 0.5
	chip.tooltip_text = "Bet %d" % amount
	if pending:
		chip.modulate = Color(1, 1, 1, 0.55)
	_pieces.add_child(chip)
	if int(info.insurance) > 0:
		var cover := Controls.chip(int(info.insurance), 28.0)
		cover.position = at + Vector2(24.0, -14.0)
		cover.tooltip_text = "Insurance %d" % int(info.insurance)
		_pieces.add_child(cover)
		var ins := Style.label("ins.", 11, Style.CREAM)
		ins.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ins.position = at + Vector2(54.0, -8.0)
		_pieces.add_child(ins)


func _add_portrait(seat: int, info: Dictionary, you: bool, active: bool, at: Vector2) -> void:
	var diameter := 50.0
	var rim := Scoreboard.round_portrait(_view.seat_faces[seat], diameter)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if active:
		rim.add_theme_stylebox_override("panel", Style.glow(Style.INK, Color("#fff2b0"), 40, Color(1.0, 0.8, 0.25, 0.95), 12))
		var pulse := rim.create_tween().set_loops()
		pulse.tween_property(rim, "modulate", Color(1.15, 1.1, 0.9), 0.45)
		pulse.tween_property(rim, "modulate", Color.WHITE, 0.45)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	rim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(rim)
	if Array(_view.get("away_seats", [])).has(seat) or info.out:
		column.modulate = Color(1, 1, 1, 0.5)
	SeatDress.seat(rim, diameter, you)
	var who: String = "You" if you else _view.seat_names[seat]
	var text := "%s · %s" % [who, _seat_note(info, you)]
	var edge := Style.GOLD if active else Style.TEAL_EDGE
	var tag := _badge(text, 14, Style.CREAM, edge)
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(tag)
	_pieces.add_child(column)
	Extras.place(column, Vector2(at.x / size.x, at.y / size.y + 0.03), Vector2(150, diameter + 60.0))
	_points[seat] = at


## What the name tag says after the name. Your own coins are shown in the counter; on LAN the
## others' stacks are virtual, so only the result of the hand shows.
func _seat_note(info: Dictionary, you: bool) -> String:
	if _view.get("hide_chips", false) or (you and _view.get("real_money", false)):
		if info.out:
			return "sitting out"
		if _view.get("phase", "") == "done" and not info.hands.is_empty():
			return "%+d" % int(info.net)
		return "playing" if not info.hands.is_empty() else "ready"
	return "out of coins" if info.out else str(info.chips)


func _add_goal_line() -> void:
	var text: String = _view.get("goal_line", "")
	if text.is_empty():
		return
	var line := _badge(text, 15, Color("#d9eef3"), Color(0, 0, 0, 0), Color(0.04, 0.1, 0.2, 0.75))
	_pieces.add_child(line)
	Extras.place(line, GOAL_LINE, Vector2(minf(size.x * 0.5, 440.0), 28))


func _add_turn_chip() -> void:
	var phase: String = _view.get("phase", "")
	var you := _you()
	var yours := false
	var text := ""
	match phase:
		"betting":
			yours = you >= 0 and int(_mine().get("bet", 0)) == 0 and not _mine().get("out", false)
			text = "Place your bet" if yours else "Bets, please…"
		"insurance":
			yours = you >= 0 and not _mine().get("decided", true)
			text = "Insurance?" if yours else "Insurance is offered…"
		"playing":
			var active: int = _view.active_seat
			yours = active == you
			text = "Your turn" if yours else "%s is thinking…" % _view.seat_names[active]
		"dealer":
			text = "Dealer %s plays" % _view.get("dealer_name", "")
		"done":
			text = "Hand over" if not _motion.busy() else "Dealer %s plays" % _view.get("dealer_name", "")
	if _motion.busy() and phase in ["betting", "playing", "insurance"] and _view.get("last_action", {}).get("kind", "") == "deal":
		text = "Dealing…"
		yours = false
	var chip := _badge(text, 16, Style.INK if yours else Style.CREAM, Color("#fff2b0") if yours else Style.TEAL_EDGE, Style.GOLD if yours else Color(0.07, 0.16, 0.29, 0.92))
	_pieces.add_child(chip)
	var width := clampf(size.x * 0.3, 220.0, 340.0)
	Extras.place(chip, Vector2(0.5, 0.055), Vector2(width, 40))


func _add_bar() -> void:
	var host: bool = session != null and session.is_hosting()
	var on := {
		"add_chip": _add_chip, "clear": _clear_bet, "deal": _deal, "bailout": _bailout, "sit_out": _sit_out,
		"insure": _insure, "act": _act, "next_hand": _next_hand, "lobby": _lobby,
	}
	var mine := _mine().duplicate(true)
	var view := _view
	if bool(_view.get("real_money", false)):
		# Your wallet decides what you can afford, whatever the host's virtual stack says.
		mine.chips = Coins.balance()
		view = _view.duplicate()
		var legal: Array = []
		var hands: Array = mine.get("hands", [])
		var stake := 0
		if int(_view.get("active_hand", 0)) < hands.size():
			stake = int(hands[int(_view.active_hand)].bet)
		for action: String in _view.get("legal", []):
			if action in ["double", "split"] and Coins.balance() < stake:
				continue
			legal.append(action)
		view.legal = legal
	var bar := Controls.bar(view, mine, _bet, _motion.busy() or _sent == _sent_key(), host, on)
	if bar == null:
		return
	_pieces.add_child(bar)
	bar.reset_size()
	bar.position = Vector2((size.x - bar.size.x) * 0.5, size.y - bar.size.y - 6.0)


## Your coins, large, at the bottom left. Winnings appear once the cards have landed.
func _add_chip_counter() -> void:
	if _you() < 0:
		return
	var real: bool = _view.get("real_money", false)
	var shown := maxi(0, Coins.balance() - _held) if real else int(_mine().get("chips", 0))
	var counter := _badge("%s  %d" % [Coins.ICON, shown] if real else "Chips  %d" % shown, 19, Style.GOLD, Style.GOLD, Color(0.07, 0.15, 0.27, 0.95))
	counter.tooltip_text = "Your coins. Blackjack uses your real coins: what you win you keep, what you lose is gone." if real else "Your table chips"
	_counter = counter
	_pieces.add_child(counter)
	counter.reset_size()
	counter.position = Vector2(14.0, size.y - counter.size.y - 12.0)


## Sounds and the celebration once the cards have landed.
func _after_render() -> void:
	var key := _hand_key()
	var you := _you()
	if _view.phase == "playing" and int(_view.active_seat) == you and you >= 0 and not _motion.busy():
		var cue := "%s/%d" % [key, int(_view.moves)]
		if _cued != cue and int(_view.active_hand) == 0 and _view.get("last_action", {}).get("seat", -1) != you:
			_cued = cue
			_sfx("turn")
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null:
				sfx.buzz(30)
	if not _results_shown():
		preload("res://ui/table_celebrate.gd").check(self, {"finished": false}, "fish")
		return
	if _settled == key:
		return
	_settled = key
	var mine := _mine()
	if you < 0 or mine.get("hands", []).is_empty():
		return
	var net: int = mine.net
	var natural: bool = Array(mine.hands).any(func(hand: Dictionary) -> bool: return hand.result == "blackjack")
	var all_push: bool = Array(mine.hands).all(func(hand: Dictionary) -> bool: return hand.result == "push")
	_sfx("safe" if natural else ("win" if net > 0 else ("joker" if net < 0 else ("pair" if all_push else "tap"))))
	_settle_coins(net, all_push, natural)
	var outcome := {"finished": true, "winner_seats": [you] if net > 0 else [], "your_seat": you if net != 0 else -1}
	preload("res://ui/table_celebrate.gd").check(self, outcome, "fish")
	if bool(_view.get("dealer_blackjack", false)):
		_fx.bubble("dealer", "Dealer has blackjack!", _points.get("dealer", _point(DEALER)) + Vector2(0, 70), false)
	elif Rules.value(Array(_view.dealer_cards)) > 21:
		_fx.bubble("dealer", "Dealer busts!", _points.get("dealer", _point(DEALER)) + Vector2(0, 70), true)


## Wins and losses with real coins: coins fly to your counter (win) or away to the house
## (loss), the counter pulses and shows the new total, and a push gets its own small cheer.
func _settle_coins(net: int, all_push: bool, natural: bool) -> void:
	if not bool(_view.get("real_money", false)):
		return
	_held = 0
	var counter_at := Vector2(86.0, size.y - 34.0)
	var house_at := _point(DEALER)
	if _counter != null and is_instance_valid(_counter):
		_counter.text = "%s  %d" % [Coins.ICON, Coins.balance()]
		counter_at = _counter.global_position - global_position + _counter.size * 0.5
		_pulse(_counter, Color("#8dff9d") if net > 0 else (Color("#ff8a8a") if net < 0 else Color("#fff2b0")))
	if net > 0:
		_fly_coins(net, house_at, counter_at, natural)
		_float_text("+%d" % net, counter_at + Vector2(0, -44), Color("#8dff9d"))
	elif net < 0:
		_fly_coins(-net, counter_at, house_at)
		_float_text("%d" % net, counter_at + Vector2(0, -44), Color("#ff8a8a"))
	elif all_push:
		var stake := Wallet.stake_of(_mine())
		_fly_coins(stake, _point(Vector2(0.5, 0.55)), counter_at)
		_float_text("Push · bet returned", _point(Vector2(0.5, 0.56)), Color("#fff2b0"))
		_sparkle(_point(Vector2(0.5, 0.56)))


## A stream of coin emoji from one point to another. amount decides how many (4 to 14).
func _fly_coins(amount: int, from: Vector2, to := Vector2.ZERO, big := false) -> void:
	if to == Vector2.ZERO:
		to = Vector2(86.0, size.y - 34.0)
	var low: int = maxi(1, int(_view.get("min_bet", 10)))
	var count := clampi(3 + int(amount / float(low)), 4, 14) + (4 if big else 0)
	for index in range(count):
		var coin := Style.label(Coins.ICON, 28)
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.position = from + Vector2(randf_range(-40.0, 40.0), randf_range(-20.0, 20.0))
		coin.modulate.a = 0.0
		add_child(coin)
		var tween := coin.create_tween()
		tween.tween_interval(index * 0.07)
		tween.tween_property(coin, "modulate:a", 1.0, 0.06)
		tween.tween_property(coin, "position", to - Vector2(14.0, 18.0) + Vector2(randf_range(-10.0, 10.0), randf_range(-6.0, 6.0)), 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(coin, "scale", Vector2(0.6, 0.6), 0.75)
		tween.tween_property(coin, "modulate:a", 0.0, 0.12)
		if index % 3 == 0:
			tween.tween_callback(_sfx.bind("coin", 1.0 + index * 0.04))
		tween.tween_callback(coin.queue_free)


func _float_text(text: String, at: Vector2, color: Color) -> void:
	var label := Style.label(text, 26, color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 6)
	label.position = at - Vector2(60, 0)
	add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", at.y - 60.0, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5).set_delay(1.0)
	tween.tween_callback(label.queue_free)


## The counter swells and flashes a colour once when the coins arrive.
func _pulse(node: Control, color: Color) -> void:
	node.pivot_offset = node.size * 0.5
	var tween := node.create_tween()
	tween.tween_interval(0.7)
	tween.tween_property(node, "modulate", color, 0.1)
	tween.parallel().tween_property(node, "scale", Vector2(1.25, 1.25), 0.12)
	tween.tween_property(node, "scale", Vector2.ONE, 0.2)
	tween.parallel().tween_property(node, "modulate", Color.WHITE, 0.4)


## A few sparkles rising from a point (the small push celebration).
func _sparkle(at: Vector2) -> void:
	for index in range(8):
		var star := Style.label("✨", 22)
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star.position = at + Vector2(randf_range(-70.0, 70.0), randf_range(-10.0, 20.0))
		star.modulate.a = 0.0
		add_child(star)
		var tween := star.create_tween()
		tween.tween_interval(index * 0.06)
		tween.tween_property(star, "modulate:a", 1.0, 0.1)
		tween.tween_property(star, "position:y", star.position.y - 70.0, 0.9)
		tween.parallel().tween_property(star, "modulate:a", 0.0, 0.9).set_delay(0.2)
		tween.tween_callback(star.queue_free)


## Speech bubbles: what another player just did, a bot's quip, a reshuffle.
func _talk(prev: Dictionary, view: Dictionary) -> void:
	var last: Dictionary = view.get("last_action", {})
	var changed: bool = prev.get("moves", -1) != view.get("moves", -1) or prev.get("hand_no", -1) != view.get("hand_no", -1)
	if changed and SAY.has(last.get("kind", "")) and int(last.get("seat", -1)) != _you() and _points.has(int(last.get("seat", -1))):
		var seat: int = last.seat
		_fx.bubble(seat, SAY[last.kind], _bubble_point(seat), last.kind != "bust")
	var quip: Dictionary = view.get("quip", {})
	if not quip.is_empty() and quip != prev.get("quip", {}) and _points.has(int(quip.seat)):
		var delay := 0.4 + (0.0 if not _motion.busy() else 1.2)
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if visible:
				_fx.bubble("quip", quip.text, _bubble_point(int(quip.seat)) - Vector2(0, 36), false))
	if view.get("reshuffled", false) and prev.get("hand_no", -1) != view.get("hand_no", -1):
		_fx.bubble("shoe", "Fresh shoe, reshuffled!", _point(SHOE) + Vector2(0, 90), true)


func _bubble_point(seat: int) -> Vector2:
	var at: Vector2 = _points.get(seat, _point(Vector2(0.5, 0.8)))
	return at - Vector2(0, 36)


func _sent_key() -> String:
	return "%s/%d" % [_hand_key(), int(_view.get("moves", 0))]


func _add_chip(amount: int) -> void:
	_bet = mini(_bet + amount, _cap())
	_render()


func _clear_bet() -> void:
	_sfx("tap", 0.8)
	_bet = 0
	_render()


func _deal() -> void:
	_send(Round.BET, _bet)
	_last_bet = _bet


## The once-a-day top-up for a player who cannot cover the minimum bet.
func _bailout() -> void:
	var amount := 0
	if session != null and session.has_method("claim_bailout"):
		amount = session.claim_bailout()
	else:
		amount = Coins.claim_bailout(int(_view.get("min_bet", Round.MIN_BET)))
	if amount > 0:
		_sfx("coin")
		_fly_coins(amount, Vector2(size.x * 0.5, size.y * 0.8))
		_bet = clampi(maxi(_last_bet, int(_view.get("min_bet", Round.MIN_BET))), 0, _cap())
	_render()


## Sit this hand out (not enough coins): the others play on.
func _sit_out() -> void:
	_send(Round.SIT_OUT, 0)


func _insure(take: bool) -> void:
	_send(Round.INSURE if take else Round.DECLINE, 0)


func _act(code: int) -> void:
	_send(code, 0)


func _send(code: int, amount: int) -> void:
	if session == null or _sent == _sent_key():
		return
	_sent = _sent_key()
	_sfx("tap")
	session.request_play(int(_view.round_id), int(_view.get("turn", 0)), code, amount)
	if _sent == _sent_key():
		# Nothing changed yet (LAN round trip, or a refused move): keep the bar locked briefly.
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			_sent = ""
			_render())
	_render()


func _next_hand() -> void:
	if session != null:
		session.start_match()


func _lobby() -> void:
	if result_menu.is_valid():
		result_menu.call()
	elif session != null:
		session.return_to_lobby()


func _toggle_reactions() -> void:
	_reacting = not _reacting
	_render()


func _show_reaction(seat: int, emoji: String) -> void:
	if not _view.is_empty() and visible:
		_fx.pop_emoji(emoji, _bubble_point(seat) + Vector2(0, -20))


func _badge(text: String, font_size: int, ink: Color, edge: Color, fill := Style.INK) -> Label:
	var label := Style.label(text, font_size, ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_stylebox_override("normal", Style.trim(fill, edge, 10, 4))
	return label


func _sfx(sound: String, pitch := 1.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(sound, pitch)


func _point(anchor: Vector2) -> Vector2:
	return anchor * size
