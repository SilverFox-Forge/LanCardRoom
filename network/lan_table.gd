extends Control
## Shared Old Maid table for LAN and solo sessions.

signal leave_pressed

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Fan = preload("res://games/old_maid/card_fan.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Fx = preload("res://network/table_fx.gd")
const Style = preload("res://ui/style.gd")
const Themes = preload("res://ui/themes.gd")
const RAIL = preload("res://games/old_maid/art/foreground_rail.gdshader")
const Scoreboard = preload("res://network/scoreboard.gd")
const Hud = preload("res://network/table_hud.gd")
const TableHand = preload("res://network/table_hand.gd")
const Extras = preload("res://network/table_extras.gd")
const ScoreOverlay = preload("res://network/score_overlay.gd")
const GOLD := Style.GOLD
const INK := Style.INK
const AIM_LIFT := 20.0

var session: Node
var lobby_button_text := "Lobby"
var leave_button_text := "Leave"
## Solo levels show their own result panel instead of the rematch buttons.
var show_result_actions := true

var _view: Dictionary = {}
var _last_event := ""
var _pieces := Control.new()
var _fx := Fx.new()
var _timer := Label.new()
var _prompt: Label
var _prompt_text := ""
var _score_overlay := ScoreOverlay.new()
var _scores_button: Button
var _points := {}
var _fans := {}
var _reacting := false


func _ready() -> void:
	var board := TextureRect.new()
	board.texture = Themes.texture()
	board.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_pieces.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pieces)
	_pieces.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fx)
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var clock := PanelContainer.new()
	clock.add_theme_stylebox_override("panel", _trim(INK, GOLD, 14))
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer.add_theme_font_size_override("font_size", 16)
	clock.add_child(_timer)
	add_child(clock)
	_place(clock, Vector2(0.19, 0.055), Vector2(230, 42))

	_scores_button = _button("Scores", _open_scores)
	add_child(_scores_button)
	_place(_scores_button, Vector2(0.72, 0.055), Vector2(92, 42))
	var leave := _button(leave_button_text, func() -> void: leave_pressed.emit())
	add_child(leave)
	_place(leave, Vector2(0.89, 0.055), Vector2(78, 42))

	add_child(_score_overlay)
	_score_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
		_score_overlay.hide()
		_fx.play(prev, view, {}, Vector2.ZERO, Vector2.ZERO)
		return
	var event := Fx.describe(prev, view)
	if not event.is_empty():
		_last_event = event
	_update_timer()
	var points := _render()
	var hand := _point(Vector2(0.53, 0.82))
	_fx.play(prev, view, points, _point(_pile_anchor()), hand)
	var move := Fx.shout(prev, view)
	if not view.get("guided", false) or move.get("joker", false):
		Hud.shout(_fx, view, move, points, hand)
	var quip: Dictionary = view.get("quip", {})
	if not quip.is_empty():
		var spot := Hud.bubble_point(view, quip.seat, points, hand)
		get_tree().create_timer(0.9).timeout.connect(_fx.bubble.bind(quip.seat, quip.text, spot, false))
	_wiggle_arranged(prev, view)
	if _score_overlay.visible:
		_score_overlay.refresh(session, _view)
	preload("res://ui/table_celebrate.gd").check(self, view, "maid")


func _process(_delta: float) -> void:
	if visible and not _view.is_empty():
		_update_timer()


func _update_timer() -> void:
	var times: Vector2i = session.match_clock()
	var heading := "Level %d" % _view.level if _view.has("level") else "Round %d" % _view.round_number
	if _view.get("daily", false):
		heading = "Daily"
	if _view.has("level") and _view.level_rounds > 1:
		heading += " · %d/%d" % [_view.level_round, _view.level_rounds]
	if _view.get("rule_badge", "") != "":
		heading += "  " + _view.rule_badge
	var text := "%s  ·  %s" % [heading, _format_time(times.x)]
	if _timer.text != text:
		_timer.text = text
	if _prompt != null and is_instance_valid(_prompt):
		var limit: int = _view.get("turn_limit_ms", 0)
		var suffix := ""
		if limit > 0 and _your_turn():
			suffix = "  ·  %ds" % ceili(maxf(0.0, limit - times.y) / 1000.0)
		if _prompt.text != _prompt_text + suffix:
			_prompt.text = _prompt_text + suffix


func _format_time(milliseconds: int) -> String:
	var seconds := floori(milliseconds / 1000.0)
	return "%d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _your_turn() -> bool:
	return not _watching() and _view.active_seat == _view.your_seat and _view.loser_seat == Round.NO_SEAT


func _watching() -> bool:
	return int(_view.get("your_seat", -1)) < 0


## Rebuild the table and return each seat's portrait centre in pixels.
func _render() -> Dictionary:
	var points := {}
	_fans.clear()
	if _view.is_empty():
		return points
	for child in _pieces.get_children():
		_pieces.remove_child(child)
		child.queue_free()
	_prompt = null

	var portrait := size.y > size.x
	# A watcher has no seat: seat 0 takes the near place and every hand stays face down.
	var watching := _watching()
	var your_seat: int = maxi(0, _view.your_seat)
	var table_seats := _seat_positions(_view.seat_names.size(), portrait)
	var can_draw := _your_turn()
	for offset in range(table_seats.size()):
		var seat: int = (your_seat + offset) % table_seats.size()
		var pos: Vector2 = table_seats[offset]
		points[seat] = _point(pos)
		_add_seat(seat, pos)
		var count: int = _view.hand_sizes[seat]
		if offset > 0 and count > 0 and not (can_draw and seat == _view.target_seat):
			_add_hidden_hand(seat, pos, count, portrait)

	var target_position := Vector2.ZERO
	var wide_draw := false
	if can_draw:
		target_position = table_seats[posmod(_view.target_seat - your_seat, table_seats.size())]
		wide_draw = not portrait and _view.hand_sizes[_view.target_seat] > 8
	var crowded := can_draw and (portrait or wide_draw)
	_add_discard(portrait, wide_draw, crowded)
	if watching:
		_add_watched_hand(portrait)
	else:
		_add_personal_hand(portrait, wide_draw)
	if not portrait and size.x / size.y > 1.65 and size.x / size.y < 1.9:
		_add_foreground_rail()
	if can_draw:
		_add_draw_choices(target_position, portrait, wide_draw)
	if _view.loser_seat != Round.NO_SEAT:
		_add_result()
	else:
		var prompt: Array = Hud.narration(self, _view, _last_event, crowded, portrait) if _view.get("guided", false) else Hud.turn_chip(self, _view)
		_prompt = prompt[0]
		_prompt_text = prompt[1]
		if watching:
			Extras.watch_chip(_pieces, Vector2(0.5, 0.64))
	# Keep seat names readable above any fan of cards.
	for column in _pieces.get_children():
		if column.is_in_group("seat_column"):
			_pieces.move_child(column, -1)
	for seat: int in _view.get("leader_seats", []):
		if points.has(seat):
			Extras.crown(_pieces, points[seat] - Vector2(0, 12), 36.0)
	Extras.reaction_bar(_pieces, session, _seat_positions(_view.seat_names.size(), portrait)[0], _reacting, _toggle_reactions)
	_update_timer()
	_points = points
	return points


func _seat_positions(count: int, portrait: bool) -> Array:
	var own := Vector2(0.145, 0.87 if portrait else 0.80)
	# Side and top seats sit clear of the top bar, so portraits never cover it.
	var right := Vector2(0.88, 0.32 if portrait else 0.35)
	var left := Vector2(0.106, 0.32 if portrait else 0.35)
	if count <= 3:
		return [own, right] if count == 2 else [own, right, left]
	if count == 4:
		return [own, right, Vector2(0.40, 0.215), left]

	var seats: Array[Vector2] = [own, right, Vector2(0.69, 0.215), Vector2(0.32, 0.215), left]
	if count == 6:
		seats.insert(1, Vector2(0.86, 0.72))
	return seats


func _add_seat(seat: int, center: Vector2) -> void:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	_pieces.add_child(column)
	_place(column, center, Vector2(132, 86))
	# Moved above every fan of cards once the table is built.
	column.add_to_group("seat_column")
	var away: bool = Array(_view.get("away_seats", [])).has(seat)
	if away:
		column.modulate = Color(1, 1, 1, 0.45)

	var playing: bool = _view.loser_seat == Round.NO_SEAT
	var is_active: bool = playing and seat == _view.active_seat
	var is_target: bool = playing and seat == _view.target_seat
	var is_loser: bool = seat == _view.loser_seat
	var rim := PanelContainer.new()
	rim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var rim_style := _trim(INK, Style.SOFT_GOLD, 31, 4)
	if is_active:
		rim_style = Style.glow(INK, Color("#fff2b0"), 36, Color(1.0, 0.8, 0.25, 0.95), 14)
		rim_style.set_content_margin_all(4)
	elif is_loser:
		rim_style = Style.glow(INK, Color("#ff9aa8"), 36, Color(0.95, 0.25, 0.35, 0.9), 12)
		rim_style.set_content_margin_all(4)
	elif is_target:
		rim_style.border_color = GOLD
	rim.add_theme_stylebox_override("panel", rim_style)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rim)
	preload("res://ui/seat_dress.gd").seat(rim, 64.0, seat == _view.your_seat)
	var portrait := TextureRect.new()
	var faces: Array = _view.get("seat_faces", [])
	portrait.texture = Scoreboard.portrait_texture(faces[seat] if seat < faces.size() else seat)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(64, 64)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var crop := PanelContainer.new()
	crop.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	var mask := StyleBoxFlat.new()
	mask.bg_color = Color.WHITE
	mask.set_corner_radius_all(32)
	crop.add_theme_stylebox_override("panel", mask)
	crop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.add_child(crop)
	crop.add_child(portrait)
	if is_active:
		var pulse := rim.create_tween().set_loops()
		pulse.tween_property(rim, "modulate", Color(1.15, 1.1, 0.9), 0.45)
		pulse.tween_property(rim, "modulate", Color.WHITE, 0.45)

	var name := Label.new()
	var count: int = _view.hand_sizes[seat]
	var display_name: String = "You" if seat == _view.your_seat else _view.seat_names[seat]
	name.text = "%s · %s" % [display_name, ("Safe" if count == 0 else str(count))]
	if away:
		name.text = "%s · away…" % display_name
	name.tooltip_text = display_name
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var edge := GOLD if is_active or is_target else Style.TEAL_EDGE
	name.add_theme_stylebox_override("normal", _trim(INK, edge, 10, 4))
	if count == 0:
		name.add_theme_color_override("font_color", Style.SAFE)
	column.add_child(name)


func _seat_fan(seat: Vector2, portrait: bool, expanded: bool) -> Container:
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(52, 82) if expanded else Vector2(49, 77)
	fan.spacing = 43 if expanded else 24
	fan.sweep = 8
	fan.arc_height = 3
	var center := seat
	var width := 285.0 if expanded else 190.0
	if seat.y < 0.22:
		if portrait:
			center.y += 0.085
		elif _view.seat_names.size() == 4:
			center = Vector2(0.57, 0.195)
		else:
			center.x += 0.15 if seat.x > 0.5 else -0.15
			center.y -= 0.02
	elif seat.y > 0.6:
		# The near-right seat of a full table fans above its portrait, clear of your hand.
		center = Vector2(seat.x - 0.09, seat.y - 0.16)
		width = 240.0 if expanded else 170.0
	else:
		var inward := 1.0 if seat.x < 0.5 else -1.0
		center.x += (0.115 if expanded else (0.14 if portrait else 0.12)) * inward
		center.y = minf(seat.y + (0.145 if expanded else 0.09), 0.70)
		fan.tilt = -25 * inward
		fan.slope = -0.86 * inward
		fan.sweep = 9
	if portrait:
		width *= 0.82
		fan.card_size *= 0.8
	_pieces.add_child(fan)
	_place(fan, center, Vector2(width, 92))
	return fan


func _add_hidden_hand(seat: int, pos: Vector2, count: int, portrait: bool) -> void:
	var fan := _seat_fan(pos, portrait, false)
	_fans[seat] = fan
	var aimed: int = _view.get("aim_slot", -1) if seat == _view.target_seat else -1
	for index in range(count):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		if seat == _view.loser_seat:
			var joker := CardArt.face(Round.JOKER, fan.card_size)
			back.add_child(joker)
			continue
		if index == aimed:
			TableHand.lift(back, CardArt.add_back_art(back), Color(1.0, 0.75, 0.2, 0.9))
		else:
			CardArt.add_back_art(back)


func _pile_anchor() -> Vector2:
	return Vector2(0.50, 0.39)


func _add_discard(portrait: bool, wide_draw: bool, crowded: bool) -> void:
	var pair := Fan.new()
	pair.card_size = Vector2(60, 86) if portrait else Vector2(72, 100)
	pair.spacing = 45
	pair.sweep = 9
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pieces.add_child(pair)
	_place(pair, Vector2(0.50, 0.35 if wide_draw else (0.395 if portrait else 0.391)), Vector2(156, 108))
	for card: int in _view.last_pair:
		pair.add_child(CardArt.face(card, pair.card_size))
	if not crowded:
		_badge("Pairs: %d" % _view.discarded_pairs, Vector2(0.50, 0.536), 113)


func _add_personal_hand(portrait: bool, wide_draw: bool) -> void:
	var hand := TableHand.new()
	var card_size := Vector2(79, 110) if portrait else (Vector2(100, 110) if wide_draw else Vector2(108, 150))
	hand.setup(session, _view, card_size, 31 if portrait else 63)
	hand.selection_changed.connect(_render)
	_pieces.add_child(hand)
	var full: bool = _view.seat_names.size() == 6
	var width := size.x * (0.68 if portrait else (0.56 if full else 0.66))
	var x := 0.49 if full and not portrait else 0.53
	_place(hand, Vector2(x, 0.88 if portrait else (0.85 if wide_draw else 0.80)), Vector2(width, 150))
	if _view.loser_seat == Round.NO_SEAT and _view.hand.size() > 1:
		var tools := TableHand.tools(session, _view)
		_pieces.add_child(tools)
		_place(tools, Vector2(0.145, 0.665 if not portrait else 0.73), Vector2(156, 40))


func _toggle_reactions() -> void:
	_reacting = not _reacting
	_render()


## A watcher sees the near seat's hand face down where their own hand would be.
func _add_watched_hand(portrait: bool) -> void:
	var count: int = _view.hand_sizes[0]
	if count == 0:
		return
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(60, 92) if portrait else Vector2(72, 108)
	fan.spacing = 28
	fan.sweep = 8
	fan.arc_height = 6
	_pieces.add_child(fan)
	_place(fan, Vector2(0.53, 0.86), Vector2(size.x * 0.5, 120))
	_fans[0] = fan
	for index in range(count):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		if 0 == _view.loser_seat:
			back.add_child(CardArt.face(Round.JOKER, fan.card_size))
		else:
			CardArt.add_back_art(back)


func _show_reaction(seat: int, emoji: String) -> void:
	if _view.is_empty():
		return
	var at := Hud.bubble_point(_view, seat, _points, _point(Vector2(0.53, 0.82)))
	_fx.pop_emoji(emoji, at)


func _show_watcher_reaction(player_name: String, emoji: String) -> void:
	if not _view.is_empty() and visible:
		Extras.watcher_reaction(_fx, size, player_name, emoji)


## A seat that rearranged its cards gives its fan a quick shake.
func _wiggle_arranged(prev: Dictionary, view: Dictionary) -> void:
	var before: Array = prev.get("arranged", [])
	var after: Array = view.get("arranged", [])
	if prev.get("round_id", -1) != view.get("round_id", -2) or before.size() != after.size():
		return
	for seat in range(after.size()):
		if after[seat] != before[seat] and seat != view.your_seat and _fans.has(seat):
			var fan: Control = _fans[seat]
			fan.pivot_offset = fan.size * 0.5
			var shake := fan.create_tween()
			for step in range(5):
				shake.tween_property(fan, "rotation_degrees", 5.0 if step % 2 == 0 else -5.0, 0.07)
			shake.tween_property(fan, "rotation_degrees", 0.0, 0.07)
			Sfx.play("card", 1.4)


func _add_foreground_rail() -> void:
	var rail := TextureRect.new()
	rail.texture = Themes.texture()
	rail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cutout := ShaderMaterial.new()
	cutout.shader = RAIL
	rail.material = cutout
	_pieces.add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _add_draw_choices(target: Vector2, portrait: bool, wide_draw: bool) -> void:
	var count: int = _view.hand_sizes[_view.target_seat]
	var cards: Container
	var card_size: Vector2
	var width := size.x * (0.79 if portrait else 0.93)
	if portrait or wide_draw:
		var flow := HFlowContainer.new()
		flow.alignment = FlowContainer.ALIGNMENT_CENTER
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pieces.add_child(flow)
		_place(flow, Vector2(0.5, 0.55 if portrait else 0.53), Vector2(width, 0), Vector2(0.5, 0))
		cards = flow
		card_size = Vector2(65, 76) if portrait else Vector2(46, 58)
	else:
		cards = _seat_fan(target, false, true)
		card_size = Vector2(52, 82)

	for slot in range(count):
		var back := _button("", _choose_card.bind(_view.round_id, _view.turn, slot))
		back.custom_minimum_size = card_size
		back.tooltip_text = "Draw card %d" % (slot + 1)
		back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var glow := Style.glow(Color("#f8c344"), Color("#fff6b5"), 10, Color(1.0, 0.72, 0.16, 0.8), 9)
		back.add_theme_stylebox_override("normal", glow)
		var hover := glow.duplicate()
		hover.shadow_size = 15
		back.add_theme_stylebox_override("hover", hover)
		back.add_theme_stylebox_override("pressed", hover)
		back.add_theme_stylebox_override("focus", hover)
		cards.add_child(back)
		CardArt.add_back_art(back)
		if int(_view.get("peek_slot", -1)) == slot:
			# Peek booster: this card is face up, for your eyes only.
			var seen := CardArt.face(_view.peek_card, card_size - Vector2(6, 6))
			back.add_child(seen)
			seen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			seen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.mouse_entered.connect(func() -> void: back.position.y -= 8)
		back.mouse_exited.connect(cards.queue_sort)


func _choose_card(round_id: int, turn: int, slot: int) -> void:
	session.request_draw(round_id, turn, slot)


func _add_result() -> void:
	var loser: int = _view.loser_seat
	var text := "You kept the Joker!" if loser == _view.your_seat else "%s kept the Joker — you're safe!" % _view.seat_names[loser]
	if _watching():
		text = "%s kept the Joker. You'll be dealt in next round." % _view.seat_names[loser]
	_badge(text, Vector2(0.5, 0.60), 360)
	if session.is_hosting() and show_result_actions:
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		actions.add_theme_constant_override("separation", 10)
		_pieces.add_child(actions)
		_place(actions, Vector2(0.5, 0.69), Vector2(320, 46))
		var rematch := Style.button("Play Again", func() -> void: session.start_match(), true)
		rematch.custom_minimum_size = Vector2(150, 46)
		rematch.disabled = session.players().size() < Round.MIN_PLAYERS
		actions.add_child(rematch)
		var lobby := _button(lobby_button_text, func() -> void: session.return_to_lobby())
		lobby.custom_minimum_size = Vector2(120, 46)
		actions.add_child(lobby)
	elif not session.is_hosting():
		_badge("Waiting for the host…", Vector2(0.5, 0.67), 220)


func _open_scores() -> void:
	_score_overlay.open(session, _view)


func _badge(text: String, center: Vector2, width: float) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_stylebox_override("normal", _trim(INK, GOLD, 11))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pieces.add_child(label)
	_place(label, center, Vector2(width, 30))


func _button(text: String, action: Callable) -> Button:
	return Style.button(text, action)


func _trim(fill: Color, border: Color, radius: int, padding := 7) -> StyleBoxFlat:
	return Style.trim(fill, border, radius, padding)


func _point(anchor: Vector2) -> Vector2:
	return anchor * size


func _place(control: Control, center: Vector2, extent: Vector2, pivot := Vector2(0.5, 0.5)) -> void:
	control.anchor_left = center.x
	control.anchor_right = center.x
	control.anchor_top = center.y
	control.anchor_bottom = center.y
	control.offset_left = -extent.x * pivot.x
	control.offset_top = -extent.y * pivot.y
	control.offset_right = extent.x * (1.0 - pivot.x)
	control.offset_bottom = extent.y * (1.0 - pivot.y)
