extends Control

const PORTRAITS = preload("res://games/old_maid/art/player_portraits.png")
const SUIT_COLORS := ["#216fbf", "#d84d29", "#bd294c", "#168a54"]
const CardFan = preload("res://games/old_maid/card_fan.gd")
const Round = preload("res://games/old_maid/old_maid_round.gd")
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUITS := ["♣", "♦", "♥", "♠"]

const WIDE_SEATS := [
	Vector2(0.11, 0.83), Vector2(0.89, 0.38), Vector2(0.89, 0.69),
	Vector2(0.70, 0.16), Vector2(0.30, 0.16), Vector2(0.11, 0.38),
]
const TALL_SEATS := [
	Vector2(0.19, 0.84), Vector2(0.80, 0.37), Vector2(0.81, 0.72),
	Vector2(0.72, 0.17), Vector2(0.28, 0.17), Vector2(0.19, 0.38),
]
const SEAT_COLORS := ["#ffb761", "#73c7ff", "#ff8db1", "#bcabff", "#7bd6c2", "#f4d87d"]

enum Phase { SETUP, HANDOFF, DRAW, REVEAL, RESULT }

var _round := Round.new()
var _phase := Phase.SETUP

@onready var _summary: Control = %Summary
@onready var _prompt: Label = %Prompt
@onready var _setup: HBoxContainer = %Setup
@onready var _player_count: OptionButton = %PlayerCount
@onready var _draw_slots: Container = %DrawSlots
@onready var _hand: Container = %Hand
@onready var _action: Button = %Action
@onready var _discard_pile: VBoxContainer = %DiscardPile
@onready var _pair_cards: HBoxContainer = %PairCards
@onready var _pair_count: Label = %PairCount


func _ready() -> void:
	for count in range(Round.MIN_PLAYERS, Round.MAX_PLAYERS + 1):
		_player_count.add_item(str(count), count)
	_player_count.select(0)
	_summary.hide()
	resized.connect(_layout_table)
	_layout_table()
	_discard_pile.hide()
	_hide_cards()
	_prompt.text = "Play on one device. Pass it to the next player after each turn."
	_action.text = "Deal Cards"


func _on_action_pressed() -> void:
	match _phase:
		Phase.SETUP, Phase.RESULT:
			_start_round()
		Phase.HANDOFF:
			_show_turn()
		Phase.REVEAL:
			_show_handoff_or_result()


func _start_round() -> void:
	_round.start(_player_count.get_selected_id())
	_setup.hide()
	_summary.show()
	_discard_pile.show()
	_show_handoff_or_result()


func _show_handoff_or_result() -> void:
	_hide_cards()
	var state := _round.public_state()
	_update_seats(state)
	_update_discard_pile(state)
	_action.show()
	if state.loser_seat != Round.NO_SEAT:
		_phase = Phase.RESULT
		_prompt.text = "%s was left with the Joker." % _seat_name(state.loser_seat)
		_action.text = "Rematch"
	else:
		_phase = Phase.HANDOFF
		var player := _seat_name(state.active_seat)
		_prompt.text = "Pass the device to %s." % player
		_action.text = "Show My Hand"


func _show_turn() -> void:
	_phase = Phase.DRAW
	var state := _round.public_state()
	var active: int = state.active_seat
	var target: int = state.target_seat
	var turn: int = state.turn
	_prompt.text = "Draw from %s" % _seat_name(target)
	_action.hide()
	_hand.show()
	_draw_slots.show()
	_update_seats(state)

	for slot in range(state.hand_sizes[target]):
		var back := Button.new()
		back.text = "✦"
		back.tooltip_text = "Draw card %d" % (slot + 1)
		back.custom_minimum_size = _draw_card_size()
		back.add_theme_font_size_override("font_size", 22)
		_style_draw_slot(back)
		back.pressed.connect(_draw_card.bind(active, turn, slot))
		_draw_slots.add_child(back)

	for card in _round.hand_for(active):
		_hand.add_child(_card_face(card))


func _draw_card(seat: int, turn: int, slot: int) -> void:
	if _phase != Phase.DRAW:
		return
	var previous_size := _round.hand_for(seat).size()
	var drawn := _round.draw(seat, turn, slot)
	if drawn == Round.INVALID_CARD:
		return

	_phase = Phase.REVEAL
	_hide_cards()
	var state := _round.public_state()
	_update_seats(state)
	_update_discard_pile(state)
	var paired := _round.hand_for(seat).size() < previous_size
	_prompt.text = "%s drew %s." % [_seat_name(seat), _card_name(drawn)]
	if paired:
		_prompt.text += " A pair was discarded."
	_action.text = "Continue"
	_action.show()


func _hide_cards() -> void:
	_hand.hide()
	_draw_slots.hide()
	for row in [_draw_slots, _hand]:
		for card in row.get_children():
			row.remove_child(card)
			card.queue_free()


func _update_seats(state: Dictionary) -> void:
	for old_seat in _summary.get_children():
		_summary.remove_child(old_seat)
		old_seat.queue_free()

	var hand_sizes: Array[int] = state.hand_sizes
	var first: int = state.active_seat
	if first == Round.NO_SEAT:
		first = state.loser_seat
	for seat in range(hand_sizes.size()):
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var accent := Color(SEAT_COLORS[seat])
		if seat == state.active_seat:
			accent = Color("#ffe080")
		elif seat == state.target_seat or seat == state.loser_seat:
			accent = Color("#91e0ff")
		panel.add_theme_stylebox_override("panel", _surface(Color("#174653"), accent, 12))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		panel.add_child(column)
		var portrait := TextureRect.new()
		var tile := AtlasTexture.new()
		tile.atlas = PORTRAITS
		var tile_size := Vector2(PORTRAITS.get_width() / 3.0, PORTRAITS.get_height() / 2.0)
		var tile_offset := Vector2(seat % 3, floori(seat / 3.0)) * tile_size
		tile.region = Rect2(tile_offset, tile_size)
		tile.filter_clip = true
		portrait.texture = tile
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.custom_minimum_size = Vector2(0, 52)
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(portrait)
		var identity := Label.new()
		identity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		identity.add_theme_color_override("font_color", accent)
		identity.add_theme_font_size_override("font_size", 17)
		identity.text = _seat_name(seat)
		column.add_child(identity)

		var status := Label.new()
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var count: int = hand_sizes[seat]
		if seat == state.loser_seat:
			status.text = "Joker"
		elif count == 0:
			status.text = "Safe"
		elif seat == state.target_seat:
			status.text = "Draw · %d" % count
		else:
			status.text = "%d cards" % count
		column.add_child(status)
		_summary.add_child(panel)
		var relative := posmod(seat - first, hand_sizes.size())
		var target: int = state.target_seat
		if target != Round.NO_SEAT:
			var target_position := posmod(target - first, hand_sizes.size())
			if seat == target:
				relative = 1
			elif relative == 1:
				relative = target_position
		var position: Vector2 = (TALL_SEATS if _is_portrait() else WIDE_SEATS)[relative]
		if count > 0 and seat != state.active_seat and not (_phase == Phase.DRAW and seat == target):
			_add_concealed_hand(count, position)
		panel.anchor_left = position.x
		panel.anchor_right = position.x
		panel.anchor_top = position.y
		panel.anchor_bottom = position.y
		panel.offset_left = -57
		panel.offset_right = 57
		panel.offset_top = -46
		panel.offset_bottom = 46


func _add_concealed_hand(count: int, seat_position: Vector2) -> void:
	var fan := CardFan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(32, 45)
	fan.spacing = 11.0
	fan.sweep = 5.0

	var center := seat_position
	if seat_position.y < 0.2:
		var outward := 1.0 if seat_position.x > 0.5 else -1.0
		if _is_portrait():
			center.y += 0.073
		else:
			center.x -= 0.10 * outward
			center.y += 0.015
	else:
		var direction := 1.0 if seat_position.x < 0.5 else -1.0
		center.x += (0.14 if _is_portrait() else 0.075) * direction
		fan.tilt = 9.0 * direction
		fan.slope = -0.20 * direction

	_summary.add_child(fan)
	_summary.move_child(fan, 0)
	fan.anchor_left = center.x
	fan.anchor_right = center.x
	fan.anchor_top = center.y
	fan.anchor_bottom = center.y
	fan.offset_left = -67.0
	fan.offset_right = 67.0
	fan.offset_top = -46.0
	fan.offset_bottom = 46.0
	for index in range(count):
		var back := Panel.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_theme_stylebox_override("panel", _surface(Color("#183354"), Color("#ffce78"), 6))
		fan.add_child(back)

func _update_discard_pile(state: Dictionary) -> void:
	for old_card in _pair_cards.get_children():
		_pair_cards.remove_child(old_card)
		old_card.queue_free()
	for card: int in state.last_pair:
		var face := _card_face(card)
		face.custom_minimum_size = Vector2(58, 76)
		face.add_theme_font_size_override("font_size", 22)
		_pair_cards.add_child(face)
	_pair_count.text = "Pairs discarded · %d" % state.discarded_pairs


func _style_draw_slot(back: Button) -> void:
	back.add_theme_stylebox_override("normal", _surface(Color("#183354"), Color("#ffce78"), 9))
	back.add_theme_stylebox_override("hover", _surface(Color("#2e739e"), Color("#ffdb9a"), 9))
	back.add_theme_stylebox_override("pressed", _surface(Color("#3892a6"), Color("#ffdb9a"), 9))
	back.add_theme_color_override("font_color", Color("#fff0c9"))
	back.add_theme_color_override("font_hover_color", Color("#ffffff"))


func _surface(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	style.shadow_color = Color(0.02, 0.05, 0.10, 0.65)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 3)
	return style


func _card_face(card: int) -> Label:
	var face := Label.new()
	if card == Round.JOKER:
		face.text = "Joker"
	else:
		face.text = SUITS[int(card / float(Round.RANK_COUNT))]
	var rank := Label.new()
	rank.text = "★" if card == Round.JOKER else RANKS[card % Round.RANK_COUNT]
	rank.position = Vector2(7, 3)
	rank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank.add_theme_font_size_override("font_size", 20)
	rank.add_theme_color_override("font_color", Color("#fff9e9"))
	rank.add_theme_color_override("font_outline_color", Color("#223048"))
	rank.add_theme_constant_override("outline_size", 3)
	face.add_child(rank)
	face.custom_minimum_size = Vector2(78, 100)
	face.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	face.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	face.add_theme_font_size_override("font_size", 30 if card != Round.JOKER else 21)
	var fill := Color("#7446af")
	if card != Round.JOKER:
		fill = Color(SUIT_COLORS[int(card / float(Round.RANK_COUNT))])
	var style := _surface(fill, Color("#fff4cb"), 9)
	style.set_border_width_all(4)
	face.add_theme_stylebox_override("normal", style)
	face.add_theme_color_override("font_color", Color("#fff9e9"))
	face.add_theme_color_override("font_outline_color", fill.darkened(0.4))
	face.add_theme_constant_override("outline_size", 4)
	return face


func _card_name(card: int) -> String:
	if card == Round.JOKER:
		return "Joker"
	return "%s%s" % [RANKS[card % Round.RANK_COUNT], SUITS[int(card / float(Round.RANK_COUNT))]]


func _seat_name(seat: int) -> String:
	return "Player %d" % (seat + 1)


func _is_portrait() -> bool:
	return size.y > size.x


func _draw_card_size() -> Vector2:
	return Vector2(66, 76) if _is_portrait() else Vector2(62, 68)


func _layout_table() -> void:
	var portrait := _is_portrait()
	_prompt.anchor_top = 0.47 if portrait else 0.23
	_prompt.anchor_bottom = _prompt.anchor_top
	var discard_y := 0.40 if portrait else 0.35
	_discard_pile.anchor_left = 0.5
	_discard_pile.anchor_right = 0.5
	_discard_pile.anchor_top = discard_y
	_discard_pile.anchor_bottom = discard_y
	var draw_y := 0.52 if portrait else 0.46
	_draw_slots.anchor_top = draw_y
	_draw_slots.anchor_bottom = draw_y
	_draw_slots.anchor_left = 0.12 if portrait else 0.10
	_draw_slots.anchor_right = 0.88 if portrait else 0.90
	_draw_slots.offset_bottom = 0
	for back: Button in _draw_slots.get_children():
		back.custom_minimum_size = _draw_card_size()
	_hand.anchor_top = 0.84 if portrait else 0.86
	_hand.anchor_bottom = _hand.anchor_top
	_hand.anchor_left = 0.32 if portrait else 0.24
	_hand.anchor_right = 0.91 if portrait else 0.85
	if _phase != Phase.SETUP:
		_update_seats(_round.public_state())


func _open_main_menu() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
