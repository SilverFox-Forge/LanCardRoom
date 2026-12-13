extends Control
## Shared Old Maid table for LAN and solo sessions.

signal leave_pressed

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Fan = preload("res://games/old_maid/card_fan.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Fx = preload("res://network/table_fx.gd")
const Style = preload("res://ui/style.gd")
const BOARD = preload("res://games/old_maid/art/sky_table.png")
const RAIL = preload("res://games/old_maid/art/foreground_rail.gdshader")
const Scoreboard = preload("res://network/scoreboard.gd")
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
var _scores := Scoreboard.new()
var _score_overlay := ColorRect.new()
var _scores_button: Button


func _ready() -> void:
	var board := TextureRect.new()
	board.texture = BOARD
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
	_place(clock, Vector2(0.17, 0.055), Vector2(177, 42))

	_scores_button = _button("Scores", _open_scores)
	add_child(_scores_button)
	_place(_scores_button, Vector2(0.72, 0.055), Vector2(92, 42))
	var leave := _button(leave_button_text, func() -> void: leave_pressed.emit())
	add_child(leave)
	_place(leave, Vector2(0.89, 0.055), Vector2(78, 42))

	_score_overlay.color = Style.SHADE
	add_child(_score_overlay)
	_score_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_score_overlay.hide()
	var center := CenterContainer.new()
	_score_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scores.closable = true
	center.add_child(_scores)
	_scores.close_requested.connect(_close_scores)
	resized.connect(_render)


func show_match(view: Dictionary) -> void:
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
	_fx.play(prev, view, points, _point(_pile_anchor()), _point(Vector2(0.53, 0.82)))
	if _score_overlay.visible:
		_refresh_scores()


func _process(_delta: float) -> void:
	if visible and not _view.is_empty():
		_update_timer()


func _update_timer() -> void:
	var times: Vector2i = session.match_clock()
	var heading := "Level %d" % _view.level if _view.has("level") else "Round %d" % _view.round_number
	if _view.has("level") and _view.level_rounds > 1:
		heading += " · %d/%d" % [_view.level_round, _view.level_rounds]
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
	return _view.active_seat == _view.your_seat and _view.loser_seat == Round.NO_SEAT


## Rebuild the table and return each seat's portrait centre in pixels.
func _render() -> Dictionary:
	var points := {}
	if _view.is_empty():
		return points
	for child in _pieces.get_children():
		_pieces.remove_child(child)
		child.queue_free()
	_prompt = null

	var portrait := size.y > size.x
	var your_seat: int = _view.your_seat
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
	_add_personal_hand(portrait, wide_draw)
	if not portrait and size.x / size.y > 1.65 and size.x / size.y < 1.9:
		_add_foreground_rail()
	if can_draw:
		_add_draw_choices(target_position, portrait, wide_draw)
	if _view.loser_seat != Round.NO_SEAT:
		_add_result()
	else:
		_add_narration(crowded, portrait)
	_update_timer()
	return points


func _seat_positions(count: int, portrait: bool) -> Array:
	var own := Vector2(0.145, 0.87 if portrait else 0.80)
	var right := Vector2(0.88, 0.32 if portrait else 0.315)
	var left := Vector2(0.106, 0.32 if portrait else 0.315)
	if count <= 3:
		return [own, right] if count == 2 else [own, right, left]
	if count == 4:
		return [own, right, Vector2(0.386, 0.135), left]

	var seats: Array[Vector2] = [own, right, Vector2(0.69, 0.16), Vector2(0.32, 0.16), left]
	if count == 6:
		seats.insert(1, Vector2(0.86, 0.72))
	return seats


func _add_seat(seat: int, center: Vector2) -> void:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	_pieces.add_child(column)
	_place(column, center, Vector2(116, 86))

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
	var portrait := TextureRect.new()
	portrait.texture = Scoreboard.portrait_texture(seat)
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
			center = Vector2(0.535, 0.147)
		else:
			center.x += 0.13 if seat.x > 0.5 else -0.13
	else:
		var inward := 1.0 if seat.x < 0.5 else -1.0
		center.x += (0.115 if expanded else (0.14 if portrait else 0.10)) * inward
		center.y = minf(seat.y + (0.145 if expanded else 0.075), 0.70)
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
			_lift(back, CardArt.add_back_art(back))
		else:
			CardArt.add_back_art(back)


## Raise a card and outline it so everyone sees which card is about to be drawn.
func _lift(holder: Control, art: Control) -> void:
	var halo := Panel.new()
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.add_theme_stylebox_override("panel", Style.glow(Color(0, 0, 0, 0), Color("#fff6b5"), 9, Color(1.0, 0.75, 0.2, 0.9), 12))
	holder.add_child(halo)
	holder.move_child(halo, 0)
	halo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for item: Control in [halo, art]:
		item.offset_top -= AIM_LIFT
		item.offset_bottom -= AIM_LIFT
	holder.z_index = 1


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
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(79, 110) if portrait else Vector2(119, 118 if wide_draw else 166)
	fan.spacing = 31 if portrait else 63
	fan.sweep = 10
	fan.arc_height = 8
	_pieces.add_child(fan)
	var width := size.x * (0.68 if portrait else 0.66)
	_place(fan, Vector2(0.53, 0.88 if portrait else (0.87 if wide_draw else 0.819)), Vector2(width, 154))
	var aimed: int = _view.get("aim_card", Round.INVALID_CARD)
	for card: int in CardArt.sorted(_view.hand):
		var face := CardArt.face(card, fan.card_size)
		if card == aimed:
			var holder := Control.new()
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(face)
			face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			fan.add_child(holder)
			_lift(holder, face)
		else:
			fan.add_child(face)


func _add_foreground_rail() -> void:
	var rail := TextureRect.new()
	rail.texture = BOARD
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
		back.mouse_entered.connect(func() -> void: back.position.y -= 8)
		back.mouse_exited.connect(cards.queue_sort)


func _choose_card(round_id: int, turn: int, slot: int) -> void:
	session.request_draw(round_id, turn, slot)


## What just happened, and whose move it is now.
func _add_narration(crowded: bool, portrait: bool) -> void:
	var target_name: String = _view.seat_names[_view.target_seat]
	var active_name: String = _view.seat_names[_view.active_seat]
	if _your_turn():
		_prompt_text = "Your turn — tap one of %s's cards" % target_name
	elif _view.target_seat == _view.your_seat:
		_prompt_text = "%s is picking one of your cards…" % active_name
	else:
		_prompt_text = "%s is picking a card from %s…" % [active_name, target_name]

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _trim(Color(0.07, 0.16, 0.29, 0.92), GOLD, 12, 6))
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	panel.add_child(lines)
	if not crowded and not _last_event.is_empty():
		var event := Style.label(_last_event, 15, Color("#bfe3ea"))
		event.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		event.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(event)
	_prompt = Style.label(_prompt_text, 18, GOLD if _your_turn() else Style.CREAM)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_prompt)
	_pieces.add_child(panel)
	var width := minf(size.x * 0.5, 470.0)
	# Grow upward from just above the hand so the card corners stay visible.
	var anchor := Vector2(0.5, 0.48 if portrait else 0.47) if crowded else Vector2(0.5, 0.685)
	_place(panel, anchor, Vector2(width, 0), Vector2(0.5, 0.5 if crowded else 1.0))
	if not crowded:
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if _your_turn():
		panel.pivot_offset = Vector2(width * 0.5, 20)
		var pulse := panel.create_tween().set_loops()
		pulse.tween_property(panel, "scale", Vector2(1.04, 1.04), 0.55)
		pulse.tween_property(panel, "scale", Vector2.ONE, 0.55)


func _add_result() -> void:
	var loser: int = _view.loser_seat
	var text := "You kept the Joker!" if loser == _view.your_seat else "%s kept the Joker — you're safe!" % _view.seat_names[loser]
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
	_refresh_scores()
	_score_overlay.show()
	_scores.focus_close()


func _refresh_scores() -> void:
	var seats: Array = _view.seat_names
	var local_id: int = session.local_player_id()
	_scores.show_players(session.players(), local_id, -1, seats)


func _close_scores() -> void:
	_score_overlay.hide()
	_scores_button.grab_focus()


func _input(event: InputEvent) -> void:
	if _score_overlay.is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_scores()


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
