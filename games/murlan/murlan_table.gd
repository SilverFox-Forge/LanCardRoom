extends Control
## The Murlan table: seats with face-down fans, card counts and "Pass" tags around the sky
## board, the play to beat in the middle with who played it, and your hand along the bottom
## sorted by rank with the Jokers on the right. Tap cards to select them; the line above the
## hand says whether the selection is a legal play ("Pair of 9s ✓"), and Play / Pass sit at
## the lower right. During the card exchange the winner picks one card and presses Give.
## It works from the session's views only and calls session.request_play(round_id, turn,
## mask, mode) and request_pass(round_id, turn), so the solo session (murlan_session.gd) and
## the LAN room (LanLobby) drive it the same way. A LAN watcher (your_seat -1) sees no cards.

signal leave_pressed

const Rules = preload("res://games/murlan/murlan_rules.gd")
const Cards = preload("res://games/murlan/murlan_cards.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Fan = preload("res://games/old_maid/card_fan.gd")
const Style = preload("res://ui/style.gd")
const Themes = preload("res://ui/themes.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const Fx = preload("res://network/table_fx.gd")
const Hud = preload("res://network/table_hud.gd")
const Extras = preload("res://network/table_extras.gd")
const ScoreOverlay = preload("res://network/score_overlay.gd")
const Motion = preload("res://games/murlan/murlan_motion.gd")
const Overlays = preload("res://games/murlan/murlan_overlays.gd")
const RESULT_PAUSE := 2.4
const OWN_SEAT := Vector2(0.075, 0.8)
const CENTRE := Vector2(0.5, 0.44)
const ACTION_WIDTH := 150.0
## Opponent seat positions (left to right, clockwise from you) by opponent count.
const OPPONENTS := {
	1: [Vector2(0.5, 0.2)],
	2: [Vector2(0.2, 0.24), Vector2(0.8, 0.24)],
	3: [Vector2(0.085, 0.42), Vector2(0.5, 0.2), Vector2(0.915, 0.42)],
}
const PLACES := ["1st", "2nd", "3rd", "4th"]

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
var _seat_spots := {}
var _card := Vector2(70, 100)
var _trick_box: Control
var _seen_round := -1
var _seen_moves := -1
var _result_round := -1
var _reacting := false
var _selected: Array[int] = []


func _ready() -> void:
	var board := TextureRect.new()
	board.texture = Themes.texture()
	board.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_motion.fx = _fx
	_motion.bubble_at = _bubble_point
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
	var new_round: bool = view.round_id != _seen_round
	var moved: bool = not new_round and view.moves != _seen_moves
	_seen_round = view.round_id
	_seen_moves = view.moves
	if new_round:
		_selected.clear()
		_overlays.hide_all()
	var hand: Array = view.get("hand", [])
	_selected.assign(_selected.filter(func(card: int) -> bool: return hand.has(card)))
	_render()
	if new_round:
		_motion.deal(view, _points, _card)
	elif moved:
		_motion.animate_move(prev, view, _points, _trick_card(), _trick_width())
		if String(Dictionary(view.last_action).get("kind", "")) == "play" and _trick_box != null:
			_trick_box.modulate.a = 0.0
			_trick_box.create_tween().tween_property(_trick_box, "modulate:a", 1.0, 0.12).set_delay(Motion.FLY_TIME)
	if _score_overlay.visible:
		_score_overlay.refresh(session, _view)
	preload("res://ui/table_celebrate.gd").check(self, view, "murlan")
	if view.finished and _result_round != view.round_id:
		_result_round = view.round_id
		get_tree().create_timer(RESULT_PAUSE).timeout.connect(_show_result.bind(view.round_id))


func _process(_delta: float) -> void:
	if visible and not _view.is_empty():
		var times: Vector2i = session.match_clock()
		var seconds := floori(times.x / 1000.0)
		var text := "Round %d  ·  %d:%02d" % [_view.round_number, floori(seconds / 60.0), seconds % 60]
		if _clock.text != text:
			_clock.text = text


func _watching() -> bool:
	return int(_view.get("your_seat", -1)) < 0


func _your_turn() -> bool:
	return not _watching() and not _view.get("finished", false) and _view.active_seat == _view.your_seat


func _giving() -> bool:
	return _your_turn() and _view.phase == "exchange"


func _render() -> void:
	if _view.is_empty():
		return
	for child in _pieces.get_children():
		_pieces.remove_child(child)
		child.queue_free()
	_trick_box = null
	var small := size.y < 500.0
	var height := clampf(size.y * 0.2, 80.0, 120.0)
	_card = Vector2(height * 0.7, height)
	_points.clear()
	_seat_spots.clear()
	_points.centre = _point(CENTRE)
	var count: int = _view.seat_names.size()
	var spots: Array = OPPONENTS[count - 1]
	var near := maxi(0, _view.your_seat)
	_add_centre()
	_add_seat(near, OWN_SEAT, small)
	for index in range(spots.size()):
		var seat := (near + 1 + index) % count
		_add_fan(seat, spots[index], small)
		_add_seat(seat, spots[index], small)
	if _watching():
		_add_watched_hand(near, small)
		if not _view.finished:
			Extras.watch_chip(_pieces, Vector2(0.5, 0.75))
	else:
		_add_hand()
		_add_actions()
	_add_turn_chip()
	for seat: int in _view.get("leader_seats", []):
		if _points.has(seat):
			Extras.crown(_pieces, _points[seat] - Vector2(0, 14), 32.0)
	preload("res://games/murlan/murlan_team_ui.gd").decorate(_pieces, _view, _points)
	Extras.reaction_bar(_pieces, session, OWN_SEAT, _reacting, _toggle_reactions, Vector2(54, -64))
	_points[near] = _point(OWN_SEAT)


func _add_seat(seat: int, pos: Vector2, small: bool) -> void:
	var playing: bool = not _view.finished
	var active: bool = playing and seat == _view.active_seat
	var away: bool = Array(_view.get("away_seats", [])).has(seat)
	var you: bool = seat == _view.your_seat
	var cards: int = _view.hand_sizes[seat]
	var place: int = Array(_view.out_order).find(seat)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	if away or (playing and cards == 0):
		column.modulate = Color(1, 1, 1, 0.55)
	var diameter := 54.0 if small else 64.0
	var rim := Scoreboard.round_portrait(_view.seat_faces[seat], diameter)
	rim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var owner := int(Dictionary(_view.trick).get("seat", -1)) == seat
	if active or owner:
		var color := Color(1.0, 0.8, 0.25, 0.95) if active else Color(0.45, 0.85, 1.0, 0.8)
		var glow := Style.glow(Style.INK, Color("#fff2b0"), 40, color, 14 if active else 8)
		glow.set_content_margin_all(4)
		rim.add_theme_stylebox_override("panel", glow)
	if active:
		var pulse := rim.create_tween().set_loops()
		pulse.tween_property(rim, "modulate", Color(1.15, 1.1, 0.9), 0.45)
		pulse.tween_property(rim, "modulate", Color.WHITE, 0.45)
	column.add_child(rim)
	preload("res://ui/seat_dress.gd").seat(rim, diameter, you)
	var who: String = "You" if you else _view.seat_names[seat]
	var tag := Label.new()
	tag.text = "%s · %d" % [who, cards]
	if cards == 0 and place >= 0:
		tag.text = "%s · %s" % [who, PLACES[place]]
	if away:
		tag.text = "%s · away…" % who
	tag.tooltip_text = "%s: %d card%s" % [who, cards, "" if cards == 1 else "s"]
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag.add_theme_font_size_override("font_size", 14)
	tag.add_theme_stylebox_override("normal", Style.trim(Style.INK, Style.GOLD if active else Style.TEAL_EDGE, 10, 3))
	column.add_child(tag)
	_pieces.add_child(column)
	_place(column, pos, Vector2(140, diameter + 34.0))
	_points[seat] = _point(pos)
	_seat_spots[seat] = pos
	var badge := ""
	var good := false
	if playing and Array(_view.passed).has(seat):
		badge = "Pass"
	elif playing and cards > 0 and cards <= 2:
		badge = "%d left!" % cards
		good = true
	if not badge.is_empty():
		var pill := Style.label(badge, 13, Style.INK if good else Style.CREAM)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override("normal", Style.trim(Style.GOLD if good else Color(0.3, 0.33, 0.4, 0.92), Color("#fff2b0") if good else Style.TEAL_EDGE, 10, 2))
		_pieces.add_child(pill)
		pill.reset_size()
		pill.position = _point(pos) + Vector2(diameter * 0.5 - 4.0, -diameter * 0.5 - 2.0)


## An opponent's hand as a small face-down fan beside their portrait, toward the table centre.
func _add_fan(seat: int, pos: Vector2, small: bool) -> void:
	var count: int = _view.hand_sizes[seat]
	if count == 0:
		return
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(28, 41) if small else Vector2(34, 49)
	fan.spacing = 6 if small else 7
	fan.sweep = 10
	fan.arc_height = 3
	var inward := 1.0 if pos.x <= 0.5 else -1.0
	var width := minf(fan.card_size.x + (count - 1) * fan.spacing + 12.0, 110.0 if small else 130.0)
	fan.tilt = 6.0 * inward
	_pieces.add_child(fan)
	var reach := (27.0 if small else 32.0) + 12.0 + width * 0.5
	var center := _point(pos) + Vector2(reach * inward, 10.0)
	fan.position = center - Vector2(width, fan.card_size.y + 12.0) * 0.5
	fan.size = Vector2(width, fan.card_size.y + 12.0)
	for index in range(count):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		CardArt.add_back_art(back)


func _trick_card() -> Vector2:
	return _card * 0.9


func _trick_width() -> float:
	return minf(size.x * 0.5, 560.0)


## The middle: the exchange notice, the play to beat (and the one under it), or who leads.
func _add_centre() -> void:
	var centre: Vector2 = _points.centre
	if _view.phase == "exchange":
		var notice := Overlays.exchange_panel(_view, _card)
		_pieces.add_child(notice)
		notice.reset_size()
		notice.position = centre - notice.size * 0.5
		return
	var trick: Dictionary = _view.trick
	var caption := ""
	if trick.is_empty():
		if _view.finished:
			return
		var leader: int = _view.active_seat
		caption = "Your lead · play any combination" if leader == _view.your_seat else "%s leads" % _view.seat_names[leader]
	else:
		var plays: Array = _view.trick_plays
		if plays.size() >= 2:
			_add_trick_cards(plays[-2].cards, centre + Vector2(-26, -30), 0.72, 0.5)
		_trick_box = _add_trick_cards(trick.cards, centre, 1.0, 1.0)
		caption = "%s · %s" % [Motion.name_of(_view, trick.seat), trick.label]
	var line := Style.label(caption, 15, Style.CREAM)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_stylebox_override("normal", Style.trim(Color(0.04, 0.1, 0.2, 0.78), Style.TEAL_EDGE, 10, 4))
	_pieces.add_child(line)
	var below := 0.0 if trick.is_empty() else _trick_card().y * 0.5 + 18.0
	_place(line, CENTRE + Vector2(0, below / size.y), Vector2(minf(size.x * 0.45, 380.0), 28))


func _add_trick_cards(cards: Array, at: Vector2, scale_by: float, alpha: float) -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = alpha
	_pieces.add_child(box)
	var card := _trick_card() * scale_by
	var spots := Motion.trick_layout(cards.size(), card, _trick_width())
	for index in range(cards.size()):
		var face := Cards.face(cards[index], card)
		face.position = at + spots[index] - card * 0.5
		face.rotation_degrees = (index - (cards.size() - 1) * 0.5) * 1.5
		box.add_child(face)
	return box


## Your hand in one overlapping row. Tap a card to select it; selected cards rise.
func _add_hand() -> void:
	var hand: Array = _view.hand
	var lift := _card.y * 0.22
	var left := size.x * 0.15
	var right := size.x - ACTION_WIDTH - 10.0
	var avail := right - left
	var count := hand.size()
	var step := _card.x + 4.0
	if count > 1:
		step = clampf((avail - _card.x) / (count - 1), 16.0, _card.x + 4.0)
	var width := _card.x + step * maxf(0.0, count - 1.0)
	var start := left + (avail - width) * 0.5
	var top := size.y - 6.0 - _card.y - lift
	for index in range(count):
		var card: int = hand[index]
		var chosen := _selected.has(card)
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.flat = true
		button.tooltip_text = Cards.name_of(card)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button.position = Vector2(start + index * step, top + (0.0 if chosen else lift))
		button.size = _card
		button.pressed.connect(_tapped_card.bind(card))
		_pieces.add_child(button)
		if chosen:
			var glow := Panel.new()
			glow.add_theme_stylebox_override("panel", Style.glow(Style.CREAM, Style.GOLD, 9, Color(0.45, 0.85, 1.0, 0.95), 12))
			glow.size = _card
			glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.add_child(glow)
		button.add_child(Cards.face(card, _card))
	_points.hand = Vector2(start + width * 0.5, top + lift + _card.y * 0.5)
	_points.hand_top = top


## The hint above your hand and the Play / Pass (or Give) buttons at the lower right.
func _add_actions() -> void:
	if _view.finished or _view.hand.is_empty():
		return
	var verdict := _verdict()
	var hint := Style.label(verdict.text, 15, Style.INK if verdict.ok else Style.CREAM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := Style.SAFE if verdict.ok else Color(0.07, 0.16, 0.29, 0.92)
	if verdict.get("bad", false):
		fill = Style.DANGER_FILL
	hint.add_theme_stylebox_override("normal", Style.trim(fill, Color("#fff2b0") if verdict.ok else Style.TEAL_EDGE, 12, 4))
	_pieces.add_child(hint)
	var hint_width := minf(size.x * 0.5, 420.0)
	var hand_x: float = _points.hand.x
	hint.position = Vector2(hand_x - hint_width * 0.5, float(_points.hand_top) - 34.0)
	hint.size = Vector2(hint_width, 30)
	if not _your_turn():
		return
	var x := size.x - ACTION_WIDTH * 0.5 - 6.0
	var main := Style.button("Give" if _giving() else "Play", _submit, true)
	main.add_theme_font_size_override("font_size", 20)
	main.disabled = not verdict.ok
	_pieces.add_child(main)
	main.size = Vector2(ACTION_WIDTH - 16.0, 52)
	main.position = Vector2(x - main.size.x * 0.5, size.y - 128.0)
	if _giving():
		return
	var pass_button := Style.button("Pass", _pass)
	pass_button.add_theme_font_size_override("font_size", 18)
	pass_button.disabled = Dictionary(_view.trick).is_empty()
	pass_button.tooltip_text = "You lead: play anything" if pass_button.disabled else "Let the play stand"
	_pieces.add_child(pass_button)
	pass_button.size = Vector2(ACTION_WIDTH - 16.0, 48)
	pass_button.position = Vector2(x - pass_button.size.x * 0.5, size.y - 66.0)


## {text, ok, bad}: what the current selection would do.
func _verdict() -> Dictionary:
	var trick: Dictionary = _view.trick
	var table: Dictionary = trick.get("combo", {})
	if _view.phase == "exchange":
		if not _giving():
			return {"text": "Card exchange…", "ok": false}
		if _selected.size() == 1:
			return {"text": "Give %s back ✓" % Cards.name_of(_selected[0]), "ok": true}
		return {"text": "Tap one card to give back", "ok": false, "bad": _selected.size() > 1}
	if _selected.is_empty():
		if not _your_turn():
			return {"text": "Waiting for %s…" % _view.seat_names[_view.active_seat], "ok": false}
		if table.is_empty():
			return {"text": "Your lead · tap cards to select a combination", "ok": false}
		return {"text": "Beat %s with %s, or Pass" % [trick.label, Rules.needed(table)], "ok": false}
	var value := Rules.classify(_selected)
	if value.is_empty():
		return {"text": "Not a valid play", "ok": false, "bad": true}
	var label := Rules.describe(value)
	if not Rules.beats(value, table):
		var why := "too low" if value.kind == table.kind and value.size == table.size else "needs %s" % Rules.needed(table)
		return {"text": "%s · %s" % [label, why], "ok": false, "bad": true}
	if not _your_turn():
		return {"text": "%s · wait for your turn" % label, "ok": false}
	return {"text": label + " ✓", "ok": true}


func _tapped_card(card: int) -> void:
	_sfx("tap")
	if _selected.has(card):
		_selected.erase(card)
	elif _giving():
		_selected.assign([card])
	else:
		_selected.append(card)
	_render()


func _submit() -> void:
	if not _verdict().ok:
		return
	var mask := Rules.to_mask(_selected)
	var mode := 1 if _giving() else 0
	_selected.clear()
	session.request_play(_view.round_id, _view.turn, mask, mode)


func _pass() -> void:
	if not _your_turn() or Dictionary(_view.trick).is_empty():
		return
	_selected.clear()
	session.request_pass(_view.round_id, _view.turn)


## A watcher sees the near seat's cards face down where a player's own hand would be.
func _add_watched_hand(seat: int, small: bool) -> void:
	var count: int = _view.hand_sizes[seat]
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(40, 58) if small else Vector2(56, 80)
	fan.spacing = 18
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
	_points.hand_top = size.y - extent.y - 6.0


func _show_result(round_id: int) -> void:
	if level_mode:
		return
	if _view.get("round_id", -1) != round_id or not _view.finished:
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
		actions.append(["Play Again", again, true, session.players().size() < 2])
	_overlays.show_result(_view, actions)


func _add_turn_chip() -> void:
	if _view.finished:
		return
	var yours := _your_turn()
	var active: int = _view.active_seat
	var text := ""
	if _view.phase == "exchange":
		text = "Give one card back to %s" % _view.seat_names[_view.exchange.loser] if yours else "Exchange · %s gives a card back" % _view.seat_names[active]
	elif yours:
		var trick: Dictionary = _view.trick
		text = "Your lead · play anything" if trick.is_empty() else "Your turn · beat %s or pass" % trick.label
	else:
		text = "%s is thinking…" % _view.seat_names[active]
	var chip := Style.label(text, 16, Style.INK if yours else Style.CREAM)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("normal", Style.trim(Style.GOLD if yours else Color(0.07, 0.16, 0.29, 0.92), Color("#fff2b0") if yours else Style.TEAL_EDGE, 14, 6))
	_pieces.add_child(chip)
	var width := clampf(size.x * 0.4, 220.0, 400.0)
	_place(chip, Vector2(0.47, 0.055), Vector2(width, 40))
	if yours:
		chip.pivot_offset = Vector2(width * 0.5, 20)
		var pulse := chip.create_tween().set_loops()
		pulse.tween_property(chip, "scale", Vector2(1.04, 1.04), 0.55)
		pulse.tween_property(chip, "scale", Vector2.ONE, 0.55)


## Where a seat's speech bubble sits: above your hand, below seats in the top row (so it never
## covers the top bar), and above everyone else's portrait.
func _bubble_point(seat: Variant) -> Vector2:
	if not (seat is int) or seat == _view.get("your_seat", -1) or not _points.has(seat):
		var hand: Vector2 = _points.get("hand", _point(Vector2(0.5, 0.85)))
		return Vector2(hand.x, float(_points.get("hand_top", hand.y - 60.0)) - 40.0)
	var at: Vector2 = _points[seat]
	var spot: Vector2 = _seat_spots.get(seat, Vector2(0.5, 0.5))
	if spot.y < 0.3:
		return at + Vector2(0, 92)
	return at + Hud.BUBBLE_LIFT - Vector2(0, 8)


func _toggle_reactions() -> void:
	_reacting = not _reacting
	_render()


func _show_reaction(seat: int, emoji: String) -> void:
	if _view.is_empty() or not visible:
		return
	_fx.pop_emoji(emoji, _bubble_point(seat) + Vector2(0, -20))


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
