extends Control

signal leave_pressed

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Fan = preload("res://games/old_maid/card_fan.gd")
const BOARD = preload("res://games/old_maid/art/sky_table.png")
const RAIL = preload("res://games/old_maid/art/foreground_rail.gdshader")
const CARD_BACK = preload("res://games/old_maid/art/clover_back.png")
const PORTRAITS = preload("res://games/old_maid/art/player_portraits.png")
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUITS := ["♣", "♦", "♥", "♠"]
const GOLD := Color("#f7c67b")
const INK := Color("#122848")

var session: Node
var lobby_button_text := "Lobby"
var leave_button_text := "Leave"

var _view: Dictionary = {}
var _pieces := Control.new()
var _timer := Label.new()
var _scores := AcceptDialog.new()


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

	var clock := PanelContainer.new()
	clock.add_theme_stylebox_override("panel", _trim(INK, GOLD, 14))
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer.add_theme_font_size_override("font_size", 16)
	clock.add_child(_timer)
	add_child(clock)
	_place(clock, Vector2(0.17, 0.055), Vector2(177, 42))

	var scores_button := _button("Scores", _open_scores)
	add_child(scores_button)
	_place(scores_button, Vector2(0.72, 0.055), Vector2(92, 42))
	var leave := _button(leave_button_text, func() -> void: leave_pressed.emit())
	add_child(leave)
	_place(leave, Vector2(0.89, 0.055), Vector2(78, 42))

	_scores.title = "Room Scoreboard"
	_scores.ok_button_text = "Back to Table"
	add_child(_scores)
	resized.connect(_render)


func show_match(view: Dictionary) -> void:
	_view = view
	visible = not view.is_empty()
	if not visible:
		_scores.hide()
		return
	_update_timer()
	_render()


func _process(_delta: float) -> void:
	if visible and not _view.is_empty():
		_update_timer()


func _update_timer() -> void:
	var times: Vector2i = session.match_clock()
	var text := "Round %d  %s" % [_view.round_number, _format_time(times.x)]
	if _view.loser_seat == Round.NO_SEAT:
		text += "  ·  %s" % _format_time(times.y)
	if _timer.text != text:
		_timer.text = text


func _format_time(milliseconds: int) -> String:
	var seconds := floori(milliseconds / 1000.0)
	return "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _render() -> void:
	if _view.is_empty():
		return
	for child in _pieces.get_children():
		_pieces.remove_child(child)
		child.queue_free()

	var portrait := size.y > size.x
	var your_seat: int = _view.your_seat
	var table_seats := _seat_positions(_view.seat_names.size(), portrait)
	var can_draw: bool = _view.active_seat == your_seat
	for offset in range(table_seats.size()):
		var seat: int = (your_seat + offset) % table_seats.size()
		var pos: Vector2 = table_seats[offset]
		_add_seat(seat, pos)
		var count: int = _view.hand_sizes[seat]
		if offset > 0 and count > 0 and not (can_draw and seat == _view.target_seat):
			_add_hidden_hand(pos, count, portrait)

	var target_position := Vector2.ZERO
	var wide_draw := false
	if can_draw:
		target_position = table_seats[posmod(_view.target_seat - your_seat, table_seats.size())]
		wide_draw = not portrait and _view.hand_sizes[_view.target_seat] > 8
	_add_discard(portrait, wide_draw)
	_add_personal_hand(portrait, wide_draw)
	if not portrait and size.x / size.y > 1.65 and size.x / size.y < 1.9:
		_add_foreground_rail()
	if can_draw:
		_add_draw_choices(target_position, portrait, wide_draw)
	elif _view.loser_seat == Round.NO_SEAT:
		_badge("%s is drawing" % _view.seat_names[_view.active_seat], Vector2(0.5, 0.60 if portrait else 0.62), 210)
	if _view.drawn_card != Round.INVALID_CARD:
		_badge("You drew %s" % _card_text(_view.drawn_card), Vector2(0.5, 0.73), 165)
	if _view.loser_seat != Round.NO_SEAT:
		_add_result()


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
	_place(column, center, Vector2(110, 86))

	var is_draw_target: bool = seat == _view.target_seat and _view.active_seat == _view.your_seat
	var highlighted: bool = is_draw_target or seat == _view.loser_seat
	var rim := PanelContainer.new()
	rim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rim.add_theme_stylebox_override("panel", _trim(INK, GOLD if highlighted else Color("#d2a867"), 31, 4))
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rim)
	var texture := AtlasTexture.new()
	texture.atlas = PORTRAITS
	var tile := Vector2(PORTRAITS.get_width() / 3.0, PORTRAITS.get_height() / 2.0)
	texture.region = Rect2(Vector2(seat % 3, floori(seat / 3.0)) * tile, tile)
	texture.filter_clip = true
	var portrait := TextureRect.new()
	portrait.texture = texture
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

	var name := Label.new()
	var count: int = _view.hand_sizes[seat]
	var display_name: String = "You" if seat == _view.your_seat else _view.seat_names[seat]
	if is_draw_target and size.x >= size.y:
		name.text = "Draw: %s" % display_name
	else:
		name.text = "%s · %s" % [display_name, ("Safe" if count == 0 else str(count))]
	name.tooltip_text = display_name
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.add_theme_stylebox_override("normal", _trim(INK, GOLD if highlighted else Color("#467d92"), 10, 4))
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


func _add_hidden_hand(seat: Vector2, count: int, portrait: bool) -> void:
	var fan := _seat_fan(seat, portrait, false)
	for index in range(count):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		_add_back_art(back)


func _add_back_art(parent: Control) -> void:
	var art := TextureRect.new()
	art.texture = CARD_BACK
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, -2)

func _add_discard(portrait: bool, wide_draw: bool) -> void:
	var pair := Fan.new()
	pair.card_size = Vector2(60, 86) if portrait else Vector2(72, 100)
	pair.spacing = 45
	pair.sweep = 9
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pieces.add_child(pair)
	_place(pair, Vector2(0.50, 0.35 if wide_draw else (0.395 if portrait else 0.391)), Vector2(156, 108))
	for card: int in _view.last_pair:
		pair.add_child(_face(card, pair.card_size))
	_badge("Pairs: %d" % _view.discarded_pairs, Vector2(0.50, 0.48 if portrait or wide_draw else 0.536), 113)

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
	for card: int in _view.hand:
		fan.add_child(_face(card, fan.card_size))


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
	var caption := "Draw from %s" % _view.seat_names[_view.target_seat]
	if portrait or wide_draw:
		var flow := HFlowContainer.new()
		flow.alignment = FlowContainer.ALIGNMENT_CENTER
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pieces.add_child(flow)
		_place(flow, Vector2(0.5, 0.55 if portrait else 0.53), Vector2(width, 0), Vector2(0.5, 0))
		if portrait:
			_badge(caption, Vector2(0.5, 0.52), 194)
		cards = flow
		card_size = Vector2(65, 76) if portrait else Vector2(46, 58)
	else:
		cards = _seat_fan(target, false, true)
		card_size = Vector2(52, 82)

	for slot in range(count):
		var back := _button("", _choose_card.bind(_view.round_id, _view.turn, slot))
		back.custom_minimum_size = card_size
		back.tooltip_text = "Draw card %d" % (slot + 1)
		var glow := _trim(Color("#f8c344"), Color("#fff6b5"), 10, 0)
		glow.shadow_color = Color(1.0, 0.72, 0.16, 0.8)
		glow.shadow_size = 9
		glow.shadow_offset = Vector2.ZERO
		back.add_theme_stylebox_override("normal", glow)
		var hover := glow.duplicate()
		hover.shadow_size = 13
		back.add_theme_stylebox_override("hover", hover)
		back.add_theme_stylebox_override("pressed", hover)
		cards.add_child(back)
		_add_back_art(back)

func _choose_card(round_id: int, turn: int, slot: int) -> void:
	session.request_draw(round_id, turn, slot)


func _add_result() -> void:
	_badge("%s kept the Joker" % _view.seat_names[_view.loser_seat], Vector2(0.5, 0.60), 272)
	if session.is_hosting():
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		_pieces.add_child(actions)
		_place(actions, Vector2(0.5, 0.69), Vector2(300, 44))
		var rematch := _button("Rematch", func() -> void: session.start_match())
		rematch.disabled = session.players().size() < Round.MIN_PLAYERS
		actions.add_child(rematch)
		actions.add_child(_button(lobby_button_text, func() -> void: session.return_to_lobby()))


func _open_scores() -> void:
	var lines := PackedStringArray(["Player  ·  Safe  /  Joker"])
	for item in session.players():
		lines.append("%s  ·  %d / %d" % [item.name, item.safe_rounds, item.joker_rounds])
	_scores.dialog_text = "\n".join(lines)
	_scores.popup_centered(Vector2i(290, 145))


func _face(card: int, dimensions: Vector2) -> Label:
	var face := Label.new()
	face.custom_minimum_size = dimensions
	face.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	face.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_theme_stylebox_override("normal", _trim(Color("#fff2d2"), GOLD, 9, 3))
	var ink := Color("#9c2236") if card == Round.JOKER or int(card / 13.0) in [1, 2] else Color("#202236")
	face.add_theme_color_override("font_color", ink)
	face.add_theme_font_size_override("font_size", 35 if dimensions.x > 70 else 24)
	face.text = "✦" if card == Round.JOKER else SUITS[int(card / 13.0)]
	var corner := Label.new()
	corner.text = "★" if card == Round.JOKER else _card_text(card).insert(_card_text(card).length() - 1, "\n")
	corner.position = Vector2(7, 3)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_theme_font_size_override("font_size", 16)
	corner.add_theme_constant_override("line_spacing", -4)
	corner.add_theme_color_override("font_color", ink)
	face.add_child(corner)
	return face


func _card_text(card: int) -> String:
	return "Joker" if card == Round.JOKER else "%s%s" % [RANKS[card % 13], SUITS[int(card / 13.0)]]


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
	var button := Button.new()
	button.text = text
	button.add_theme_stylebox_override("normal", _trim(INK, GOLD, 10))
	button.add_theme_stylebox_override("hover", _trim(Color("#286981"), Color("#fff2c1"), 10))
	button.add_theme_stylebox_override("pressed", _trim(Color("#17365a"), Color("#ffffff"), 10))
	button.add_theme_color_override("font_color", Color("#fff3d3"))
	button.pressed.connect(action)
	return button


func _trim(fill: Color, border: Color, radius: int, padding := 7) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	style.shadow_color = Color(0.05, 0.12, 0.18, 0.45)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 3)
	return style


func _place(control: Control, center: Vector2, extent: Vector2, pivot := Vector2(0.5, 0.5)) -> void:
	control.anchor_left = center.x
	control.anchor_right = center.x
	control.anchor_top = center.y
	control.anchor_bottom = center.y
	control.offset_left = -extent.x * pivot.x
	control.offset_top = -extent.y * pivot.y
	control.offset_right = extent.x * (1.0 - pivot.x)
	control.offset_bottom = extent.y * (1.0 - pivot.y)
