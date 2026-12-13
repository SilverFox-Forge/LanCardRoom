extends Control
## The Crazy Eights table: seats with face-down fans around the sky board, draw and discard
## piles in the middle with the suit in force, and your hand along the bottom. It works from
## the session's views only and calls the session's request_* actions, so the solo session
## (eights_session.gd) and the LAN room (LanLobby) drive it the same way. A LAN watcher
## (your_seat -1) sees every hand face down.

signal leave_pressed

const Rules = preload("res://games/crazy_eights/eights_round.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Fan = preload("res://games/old_maid/card_fan.gd")
const Style = preload("res://ui/style.gd")
const Themes = preload("res://ui/themes.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const Fx = preload("res://network/table_fx.gd")
const Hud = preload("res://network/table_hud.gd")
const Extras = preload("res://network/table_extras.gd")
const ScoreOverlay = preload("res://network/score_overlay.gd")
const Motion = preload("res://games/crazy_eights/eights_motion.gd")
const Overlays = preload("res://games/crazy_eights/eights_overlays.gd")
const SUITS := Overlays.SUITS
const SUIT_NAMES := Overlays.SUIT_NAMES
const RED := Overlays.RED
const BLACK := Overlays.BLACK
const FLY_TIME := Motion.FLY_TIME
const RESULT_PAUSE := 1.5
const OWN_SEAT := Vector2(0.075, 0.82)
## Opponent seat positions (left to right, clockwise from you) by opponent count.
const OPPONENTS := {
	1: [Vector2(0.5, 0.22)],
	2: [Vector2(0.2, 0.26), Vector2(0.8, 0.26)],
	3: [Vector2(0.1, 0.36), Vector2(0.5, 0.21), Vector2(0.9, 0.36)],
	4: [Vector2(0.075, 0.47), Vector2(0.3, 0.21), Vector2(0.7, 0.21), Vector2(0.925, 0.47)],
	5: [Vector2(0.075, 0.5), Vector2(0.21, 0.22), Vector2(0.5, 0.2), Vector2(0.79, 0.22), Vector2(0.925, 0.5)],
}

var session: Node
var leave_button_text := "Leave"
## The secondary button on the result panel. Solo says "Menu" and sets result_menu.
var lobby_button_text := "Lobby"
## Called by the secondary result button. Without it the session returns to its lobby.
var result_menu := Callable()
## True in a journey level: the screen shows its own result panel with stars.
var level_mode := false

var _view: Dictionary = {}
var _pieces := Control.new()
var _motion := Motion.new()
var _fx := Fx.new()
var _overlays := Overlays.new()
var _score_overlay := ScoreOverlay.new()
var _clock := Label.new()
var _scores_button: Button
var _points := {}
var _card := Vector2(60, 86)
var _hand_scroll: ScrollContainer
var _scroll_value := 0
var _seen_round := -1
var _seen_moves := -1
var _shown_top := -1
var _pop_badge := false
var _result_round := -1
var _reacting := false


func _ready() -> void:
	var board := TextureRect.new()
	board.texture = Themes.texture()
	board.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_motion.fx = _fx
	for layer: Control in [_pieces, _motion, _fx]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.add_theme_font_size_override("font_size", 15)
	_clock.add_theme_stylebox_override("normal", Style.trim(Style.INK, Style.GOLD, 14, 6))
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clock)
	_place(_clock, Vector2(0.14, 0.055), Vector2(160, 38))
	_scores_button = Style.button("Scores", func() -> void: _score_overlay.open(session, _view))
	add_child(_scores_button)
	_place(_scores_button, Vector2(0.8, 0.055), Vector2(92, 44))
	var leave := Style.button(leave_button_text, func() -> void: leave_pressed.emit())
	add_child(leave)
	_place(leave, Vector2(0.93, 0.055), Vector2(84, 44))
	for layer: Control in [_overlays, _score_overlay]:
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_score_overlay.return_focus = _scores_button
	resized.connect(_render)


func show_match(view: Dictionary) -> void:
	if session != null and session.has_signal("reaction") and not session.reaction.is_connected(_show_reaction):
		session.reaction.connect(_show_reaction)
	if session != null and session.has_signal("watcher_reaction") and not session.watcher_reaction.is_connected(_show_watcher_reaction):
		session.watcher_reaction.connect(_show_watcher_reaction)
	var prev := _view
	_view = view
	visible = not view.is_empty()
	if not visible:
		_seen_round = -1
		_overlays.hide_all()
		_score_overlay.hide()
		return
	_shown_top = view.top_card
	var new_round: bool = view.round_id != _seen_round
	var moved: bool = not new_round and view.moves != _seen_moves
	if prev.get("round_id", -1) == view.round_id:
		_shown_top = prev.top_card if moved and view.last_action.get("kind", "") == "play" else view.top_card
	_pop_badge = moved and view.last_action.get("kind", "") == "play" and Rules.rank_of(view.last_action.card) == Rules.EIGHT
	_seen_round = view.round_id
	_seen_moves = view.moves
	if new_round:
		_overlays.hide_all()
	_render()
	if new_round:
		_motion.deal(view, _points, _card)
	elif moved:
		_motion.animate_move(prev, view, _points, _card)
		if _shown_top != view.top_card:
			get_tree().create_timer(FLY_TIME).timeout.connect(_land.bind(view.round_id, view.moves))
	if _score_overlay.visible:
		_score_overlay.refresh(session, _view)
	preload("res://ui/table_celebrate.gd").check(self, view, "eights")
	if view.winner_seat != Rules.NO_SEAT and _result_round != view.round_id:
		_result_round = view.round_id
		get_tree().create_timer(RESULT_PAUSE).timeout.connect(_show_result.bind(view.round_id))


func _process(_delta: float) -> void:
	if visible and not _view.is_empty():
		var times: Vector2i = session.match_clock()
		var seconds := floori(times.x / 1000.0)
		var text := "Round %d  ·  %d:%02d" % [_view.round_number, floori(seconds / 60.0), seconds % 60]
		if _clock.text != text:
			_clock.text = text


func _land(round_id: int, moves: int) -> void:
	if _view.get("round_id", -1) == round_id and _view.moves == moves:
		_shown_top = _view.top_card
		_render()


func _watching() -> bool:
	return int(_view.get("your_seat", -1)) < 0


func _your_turn() -> bool:
	return not _watching() and _view.winner_seat == Rules.NO_SEAT and _view.active_seat == _view.your_seat


func _render() -> void:
	if _view.is_empty():
		return
	if _hand_scroll != null and is_instance_valid(_hand_scroll):
		_scroll_value = _hand_scroll.scroll_horizontal
	for child in _pieces.get_children():
		_pieces.remove_child(child)
		child.queue_free()
	_hand_scroll = null
	var small := size.y < 500.0
	var height := clampf(size.y * 0.22, 80.0, 128.0)
	_card = Vector2(height * 0.7, height)
	_points.clear()
	var count: int = _view.seat_names.size()
	var spots: Array = OPPONENTS[count - 1]
	var near := maxi(0, _view.your_seat)
	_add_seat(near, OWN_SEAT, small)
	for index in range(spots.size()):
		var seat := (near + 1 + index) % count
		_add_seat(seat, spots[index], small)
		_add_fan(seat, spots[index], small)
	_add_piles()
	_add_aim()
	if _watching():
		_add_watched_hand(near, small)
		if _view.winner_seat == Rules.NO_SEAT:
			Extras.watch_chip(_pieces, Vector2(0.5, 0.75))
	else:
		_add_hand()
	_add_turn_chip()
	if _your_turn() and _view.can_pass:
		var pass_button := Style.button("Pass", _pass, true)
		pass_button.add_theme_font_size_override("font_size", 18)
		_pieces.add_child(pass_button)
		_place(pass_button, Vector2(0.87, 0.63), Vector2(110, 48))
	for seat: int in _view.get("leader_seats", []):
		if _points.has(seat):
			Extras.crown(_pieces, _points[seat] - Vector2(0, 14), 32.0)
	Extras.reaction_bar(_pieces, session, OWN_SEAT, _reacting, _toggle_reactions, Vector2(54, -64))
	_points[near] = _point(OWN_SEAT)


func _add_seat(seat: int, pos: Vector2, small: bool) -> void:
	var playing: bool = _view.winner_seat == Rules.NO_SEAT
	var active: bool = playing and seat == _view.active_seat
	var won: bool = seat == _view.winner_seat
	var away: bool = Array(_view.get("away_seats", [])).has(seat)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	if away:
		column.modulate = Color(1, 1, 1, 0.45)
	_pieces.add_child(column)
	var diameter := 54.0 if small else 64.0
	_place(column, pos, Vector2(140, diameter + 34.0))
	var rim := Scoreboard.round_portrait(_view.seat_faces[seat], diameter)
	rim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if active or won:
		var glow := Style.glow(Style.INK, Color("#fff2b0"), 40, Color(1.0, 0.8, 0.25, 0.95), 14)
		glow.set_content_margin_all(4)
		rim.add_theme_stylebox_override("panel", glow)
	if active:
		var pulse := rim.create_tween().set_loops()
		pulse.tween_property(rim, "modulate", Color(1.15, 1.1, 0.9), 0.45)
		pulse.tween_property(rim, "modulate", Color.WHITE, 0.45)
	column.add_child(rim)
	preload("res://ui/seat_dress.gd").seat(rim, diameter, seat == _view.your_seat)
	var cards: int = _view.hand_sizes[seat]
	var who: String = "You" if seat == _view.your_seat else _view.seat_names[seat]
	var tag := Label.new()
	tag.text = "%s · %s" % [who, "Out!" if cards == 0 else str(cards)]
	if away:
		tag.text = "%s · away…" % who
	tag.tooltip_text = who
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag.add_theme_font_size_override("font_size", 14)
	if cards == 1:
		tag.add_theme_color_override("font_color", Style.GOLD)
	elif cards == 0:
		tag.add_theme_color_override("font_color", Style.SAFE)
	tag.add_theme_stylebox_override("normal", Style.trim(Style.INK, Style.GOLD if active else Style.TEAL_EDGE, 10, 3))
	column.add_child(tag)
	_points[seat] = _point(pos)


## An opponent's hand as a small face-down fan beside their portrait, toward the table centre.
func _add_fan(seat: int, pos: Vector2, small: bool) -> void:
	var count: int = _view.hand_sizes[seat]
	if count == 0:
		return
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(28, 41) if small else Vector2(36, 52)
	fan.spacing = 9 if small else 11
	fan.sweep = 10
	fan.arc_height = 3
	var inward := 1.0 if pos.x <= 0.5 else -1.0
	var width := minf(fan.card_size.x + (count - 1) * fan.spacing + 12.0, 120.0 if small else 150.0)
	fan.tilt = 6.0 * inward
	_pieces.add_child(fan)
	var reach := (27.0 if small else 32.0) + 10.0 + width * 0.5
	var center := _point(pos) + Vector2(reach * inward, -12.0)
	fan.position = center - Vector2(width, fan.card_size.y + 12.0) * 0.5
	fan.size = Vector2(width, fan.card_size.y + 12.0)
	for index in range(count):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		CardArt.add_back_art(back)


func _add_piles() -> void:
	var drawing: bool = _view.can_draw and _your_turn()
	var aim_draw: bool = _view.aim_draw
	var pile := Button.new()
	pile.flat = true
	pile.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		pile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	pile.disabled = not drawing
	pile.tooltip_text = "Draw a card"
	pile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if drawing else Control.CURSOR_ARROW
	pile.pressed.connect(_draw)
	_pieces.add_child(pile)
	var pile_size := _card + Vector2(20, 34)
	_place(pile, Vector2(0.40, 0.47), pile_size)
	if _view.draw_count > 0 or _view.discard_count > 1:
		var layers := mini(3, maxi(1, int(_view.draw_count / 6.0) + 1))
		for layer in range(layers):
			var top_layer := layer == layers - 1
			var back: Control
			if top_layer and (drawing or aim_draw):
				# Glow behind the back art, like Old Maid's draw choices.
				back = Panel.new()
				back.size = _card
				back.mouse_filter = Control.MOUSE_FILTER_IGNORE
				back.add_theme_stylebox_override("panel", Style.glow(Color("#f8c344"), Color("#fff6b5"), 10, Color(1.0, 0.72, 0.16, 0.85), 12))
				CardArt.add_back_art(back)
			else:
				back = CardArt.back(_card)
			back.position = Vector2(10 + layer * 3, 4 + layer * -2 + 6)
			pile.add_child(back)
			if top_layer and aim_draw:
				back.position.y -= 12.0
			elif top_layer and drawing and _view.legal.is_empty():
				var bob := back.create_tween().set_loops()
				bob.tween_property(back, "position:y", back.position.y - 8.0, 0.45)
				bob.tween_property(back, "position:y", back.position.y, 0.45)
	else:
		var empty := Panel.new()
		empty.add_theme_stylebox_override("panel", Style.trim(Color(0, 0, 0, 0.2), Style.SOFT_GOLD, 9, 0))
		empty.size = _card
		empty.position = Vector2(10, 10)
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pile.add_child(empty)
	var count := Style.label("%d" % _view.draw_count, 14, Style.CREAM)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.size = Vector2(pile_size.x, 22)
	count.position = Vector2(0, pile_size.y - 24)
	pile.add_child(count)

	var top: int = _shown_top
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pieces.add_child(holder)
	_place(holder, Vector2(0.55, 0.47), _card + Vector2(20, 20))
	var under := CardArt.back(_card)
	under.position = Vector2(14, 8)
	under.rotation_degrees = 8.0
	holder.add_child(under)
	var face := CardArt.face(top, _card)
	face.position = Vector2(10, 10)
	face.rotation_degrees = float(top % 5 - 2) * 2.0
	holder.add_child(face)
	_add_badge()
	_points.draw_pile = _point(Vector2(0.40, 0.47))
	_points.discard = _point(Vector2(0.55, 0.47))


## A bot's chosen card, shown face up beside it for a moment before it is played.
func _add_aim() -> void:
	var seat: int = _view.active_seat
	if _view.aim_card < 0 or seat == _view.your_seat or not _points.has(seat):
		return
	var toward: Vector2 = (_point(Vector2(0.5, 0.47)) - _points[seat]).normalized()
	var spot: Vector2 = _points[seat] + toward * (_card.y * 1.2)
	var size_here := _card * 0.85
	var glow := Panel.new()
	glow.add_theme_stylebox_override("panel", Style.glow(Style.CREAM, Style.GOLD, 9, Color(1.0, 0.8, 0.25, 0.95), 14))
	glow.size = size_here
	glow.position = spot - size_here * 0.5
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pieces.add_child(glow)
	var face := CardArt.face(_view.aim_card, size_here)
	face.position = spot - size_here * 0.5
	_pieces.add_child(face)


## The suit in force, large, so an 8's choice can't be missed.
func _add_badge() -> void:
	var suit: int = _view.current_suit
	var changed: bool = Rules.rank_of(_view.top_card) == Rules.EIGHT
	var small := size.y < 500.0
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", Style.glow(Style.CREAM, Style.GOLD, 16, Color(1.0, 0.8, 0.25, 0.85 if changed else 0.3), 16 if changed else 6))
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", -4)
	badge.add_child(column)
	var caption := Style.label("SUIT", 12, Style.INK)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	var glyph := Style.label(SUITS[suit], 46 if small else 66, RED if suit in [1, 2] else BLACK)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(glyph)
	var name := Style.label(SUIT_NAMES[suit], 12, Style.INK)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(name)
	var extent := Vector2(88, 104) if small else Vector2(116, 140)
	_pieces.add_child(badge)
	_place(badge, Vector2(0.70, 0.47), extent)
	if _pop_badge:
		_pop_badge = false
		badge.pivot_offset = extent * 0.5
		badge.scale = Vector2(0.4, 0.4)
		badge.create_tween().tween_property(badge, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(FLY_TIME)


func _add_hand() -> void:
	var hand: Array = CardArt.sorted(_view.hand)
	var legal: Array = _view.legal if _your_turn() else []
	var lift := _card.y * 0.22
	var avail := size.x * 0.80
	var count := hand.size()
	var spacing := clampf((avail - _card.x) / maxf(1.0, count - 1.0), 44.0, _card.x + 6.0)
	var content := _card.x + (count - 1) * spacing
	var width := minf(avail, content + 30.0)
	_hand_scroll = ScrollContainer.new()
	_hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if content + 30.0 > avail else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pieces.add_child(_hand_scroll)
	var extent := Vector2(width, _card.y + lift + 18.0)
	_hand_scroll.anchor_left = 0.0
	_hand_scroll.anchor_right = 0.0
	_hand_scroll.anchor_top = 1.0
	_hand_scroll.anchor_bottom = 1.0
	var left := size.x * 0.16 + (avail - width) * 0.5
	_hand_scroll.offset_left = left
	_hand_scroll.offset_right = left + extent.x
	_hand_scroll.offset_bottom = -4.0
	_hand_scroll.offset_top = -4.0 - extent.y
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(spacing - _card.x))
	_hand_scroll.add_child(row)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(6, 0)
	row.add_child(pad)
	for card: int in hand:
		var playable := legal.has(card)
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.flat = true
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button.custom_minimum_size = Vector2(_card.x, _card.y + lift + 8.0)
		button.pressed.connect(_tapped.bind(card))
		row.add_child(button)
		var top_y := 8.0 if playable else lift + 8.0
		if playable:
			var glow := Panel.new()
			glow.add_theme_stylebox_override("panel", Style.glow(Style.CREAM, Style.GOLD, 9, Color(1.0, 0.85, 0.3, 0.9), 12))
			glow.size = _card
			glow.position = Vector2(0, top_y)
			glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.add_child(glow)
		var face := CardArt.face(card, _card)
		face.position = Vector2(0, top_y)
		if card == _view.get("drawn_card", -1):
			preload("res://ui/card_flip.gd").reveal(face, "%d/%d" % [_view.round_id, card])
		if not playable:
			face.modulate = Color(0.58, 0.6, 0.7)
		button.add_child(face)
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(6, 0)
	row.add_child(tail)
	_points.hand = Vector2(size.x * 0.565, size.y - extent.y * 0.5)
	var saved := _scroll_value
	_hand_scroll.set_deferred("scroll_horizontal", saved)


## A watcher sees the near seat's cards face down where a player's own hand would be.
func _add_watched_hand(seat: int, small: bool) -> void:
	var count: int = _view.hand_sizes[seat]
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(40, 58) if small else Vector2(56, 80)
	fan.spacing = 22
	fan.sweep = 8
	fan.arc_height = 4
	_pieces.add_child(fan)
	var extent := Vector2(size.x * 0.5, fan.card_size.y + 16.0)
	_place(fan, Vector2(0.53, 1.0 - (extent.y * 0.5 + 6.0) / size.y), extent)
	for index in range(count):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		CardArt.add_back_art(back)
	_points.hand = _point(Vector2(0.53, 0.9))


func _tapped(card: int) -> void:
	if not _your_turn():
		return
	if Array(_view.legal).has(card):
		_play(card)
	else:
		_sfx("tap", 0.7)
		_fx.bubble("hint", _hint_for(card), _points.hand + Hud.HAND_LIFT, false)


func _play(card: int) -> void:
	var round_id: int = _view.round_id
	var turn: int = _view.turn
	if Rules.rank_of(card) == Rules.EIGHT:
		_overlays.show_picker(_view.hand, card, func(suit: int) -> void:
			session.request_play(round_id, turn, card, suit))
	else:
		session.request_play(round_id, turn, card, Rules.suit_of(card))


func _draw() -> void:
	if _your_turn():
		session.request_draw(_view.round_id, _view.turn)


func _pass() -> void:
	if _your_turn():
		session.request_pass(_view.round_id, _view.turn)


func _hint_for(_card_id: int) -> String:
	if _view.get("pending_draw", 0) > 0:
		return "Play a 2 to pass it on, or draw %d cards" % _view.pending_draw
	if _view.has_drawn:
		return "Only the card you drew can be played"
	return "Match %s or %s, or play an 8" % [SUITS[_view.current_suit], CardArt.RANKS[Rules.rank_of(_view.top_card)]]


func _show_result(round_id: int) -> void:
	if level_mode:
		return
	if _view.get("round_id", -1) != round_id or _view.winner_seat == Rules.NO_SEAT:
		return
	var actions := []
	if session.is_hosting():
		var menu := result_menu if result_menu.is_valid() else func() -> void: session.return_to_lobby()
		actions.append([lobby_button_text, menu, false])
	actions.append(["Scores", func() -> void: _score_overlay.open(session, _view), false])
	if session.is_hosting():
		var again := func() -> void:
			_overlays.hide_all()
			session.start_match()
		actions.append(["Play Again", again, true, session.players().size() < Rules.MIN_PLAYERS])
	_overlays.show_result(_view, actions)


func _add_turn_chip() -> void:
	if _view.winner_seat != Rules.NO_SEAT:
		return
	var yours := _your_turn()
	var text := ""
	if yours:
		if _view.has_drawn:
			text = "Play the card you drew, or pass" if not _view.legal.is_empty() else "Nothing to play · pass"
		elif _view.legal.is_empty():
			text = "No match · draw a card" if _view.can_draw else "No match · pass"
		else:
			text = "Your turn · match or draw"
	else:
		text = "%s's turn" % _view.seat_names[_view.active_seat]
	var chip := Style.label(text, 16, Style.INK if yours else Style.CREAM)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("normal", Style.trim(Style.GOLD if yours else Color(0.07, 0.16, 0.29, 0.92), Color("#fff2b0") if yours else Style.TEAL_EDGE, 14, 6))
	_pieces.add_child(chip)
	var width := clampf(size.x * 0.34, 220.0, 360.0)
	_place(chip, Vector2(0.47, 0.055), Vector2(width, 40))
	if yours:
		chip.pivot_offset = Vector2(width * 0.5, 20)
		var pulse := chip.create_tween().set_loops()
		pulse.tween_property(chip, "scale", Vector2(1.05, 1.05), 0.55)
		pulse.tween_property(chip, "scale", Vector2.ONE, 0.55)


func _toggle_reactions() -> void:
	_reacting = not _reacting
	_render()


func _show_reaction(seat: int, emoji: String) -> void:
	if _view.is_empty() or not visible:
		return
	var hand: Vector2 = _points.get("hand", _point(Vector2(0.5, 0.85)))
	_fx.pop_emoji(emoji, Hud.bubble_point(_view, seat, _points, hand))


func _show_watcher_reaction(player_name: String, emoji: String) -> void:
	if not _view.is_empty() and visible:
		Extras.watcher_reaction(_fx, size, player_name, emoji)


func _sfx(sound: String, pitch := 1.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(sound, pitch)


func _point(anchor: Vector2) -> Vector2:
	return anchor * size


func _place(control: Control, center: Vector2, extent: Vector2) -> void:
	Extras.place(control, center, extent)
