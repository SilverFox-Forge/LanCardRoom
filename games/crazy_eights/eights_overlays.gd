extends Control
## The suit picker for an 8 and the round result panel, over the Crazy Eights table.
## Used the same way by the solo screen and the LAN room.

const Rules = preload("res://games/crazy_eights/eights_round.gd")
const Style = preload("res://ui/style.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const SUITS := ["♣", "♦", "♥", "♠"]
const SUIT_NAMES := ["Clubs", "Diamonds", "Hearts", "Spades"]
const RED := Color("#b32a3f")
const BLACK := Color("#202236")

var _picker := ColorRect.new()
var _result := ColorRect.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for layer: ColorRect in [_picker, _result]:
		layer.color = Style.SHADE
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.hide()


func hide_all() -> void:
	_picker.hide()
	_result.hide()


func result_open() -> bool:
	return _result.visible


## Ask which suit an 8 names. on_suit receives the suit index.
func show_picker(hand: Array, card: int, on_suit: Callable) -> void:
	_clear(_picker)
	var body := _panel(_picker, 16, 0.0)
	_centered(body, Style.label("Choose a suit", 26, Style.CREAM))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var best := _best_suit(hand, card)
	for suit in range(4):
		var button := Button.new()
		button.custom_minimum_size = Vector2(84, 84)
		button.text = SUITS[suit]
		button.tooltip_text = SUIT_NAMES[suit]
		button.add_theme_font_size_override("font_size", 46)
		var ink := RED if suit in [1, 2] else BLACK
		button.add_theme_stylebox_override("normal", Style.trim(Style.CREAM, Style.GOLD if suit == best else Style.SOFT_GOLD, 14, 6))
		button.add_theme_stylebox_override("hover", Style.trim(Color("#ffe6a6"), Color.WHITE, 14, 6))
		button.add_theme_stylebox_override("pressed", Style.trim(Color("#e3a95a"), Color.WHITE, 14, 6))
		button.add_theme_stylebox_override("focus", Style.focus_ring(14))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, ink)
		button.pressed.connect(func() -> void:
			_picker.hide()
			on_suit.call(suit))
		row.add_child(button)
	var cancel := _action("Cancel", func() -> void: _picker.hide())
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(cancel)
	_picker.show()


## The finished round: places, cards left and penalty points. actions is [[text, callable, primary], …].
## Without actions the panel says it is waiting for the host.
func show_result(view: Dictionary, actions: Array) -> void:
	_picker.hide()
	_clear(_result)
	var body := _panel(_result, 14, clampf(size.x - 24.0, 300.0, 560.0))
	body.add_theme_constant_override("separation", 6)
	var winner: int = view.winner_seat
	var title := "You win the round!" if winner == view.your_seat else "%s wins the round" % view.seat_names[winner]
	_centered(body, Style.label(title, 26, Style.CREAM))
	var note := "Lowest penalty wins a blocked round." if view.blocked else "Penalty points for cards left: 8 = 50, K Q J = 10, A = 1, others face value."
	_centered(body, Style.label(note, 13, Color("#bfe3ea")))
	var places: Array = view.finish_order
	for index in range(places.size()):
		_add_row(body, view, places[index], index + 1)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var focus: Button
	for entry: Array in actions:
		var button := _action(entry[0], entry[1], entry[2])
		button.disabled = entry.size() > 3 and entry[3]
		row.add_child(button)
		if entry[2]:
			focus = button
	if actions.size() <= 1:
		var waiting := Style.label("Waiting for the host…", 16, Style.GOLD)
		waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(waiting)
	_result.show()
	var panel := body.get_parent() as Control
	panel.scale = Vector2(0.85, 0.85)
	if focus != null:
		focus.grab_focus()
	await get_tree().process_frame
	if not is_instance_valid(panel):
		return
	panel.pivot_offset = panel.size * 0.5
	panel.create_tween().tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _add_row(body: VBoxContainer, view: Dictionary, seat: int, place: int) -> void:
	var you: bool = seat == view.your_seat
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Color("#22465d") if you else Color("#1a334d"), Style.GOLD if you else Color("#315674"), 10, 3))
	body.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var number := Style.label(str(place), 16, Style.GOLD)
	number.custom_minimum_size.x = 18
	row.add_child(number)
	row.add_child(Scoreboard.round_portrait(view.seat_faces[seat], 24.0))
	var name_label := Style.label("You" if you else view.seat_names[seat], 16)
	name_label.custom_minimum_size.x = 64
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)
	var left: Array = CardArt.sorted(view.revealed_hands[seat])
	var cards := Style.label("  ".join(left.map(func(card: int) -> String: return CardArt.text(card))) if not left.is_empty() else "no cards left", 13, Color("#bfe3ea"))
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(cards)
	var points: int = view.penalties[seat]
	var score := Style.label("+%d" % points if points > 0 else "0", 18, Style.DANGER if points > 0 else Style.SAFE)
	score.custom_minimum_size.x = 44
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(score)


## The suit you hold most of, offered first.
static func _best_suit(hand: Array, played: int) -> int:
	var counts := [0, 0, 0, 0]
	for card: int in hand:
		if card != played:
			counts[Rules.suit_of(card)] += 1
	return counts.find(counts.max())


func _panel(layer: ColorRect, padding: int, width: float) -> VBoxContainer:
	var center := CenterContainer.new()
	layer.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 18, padding))
	panel.custom_minimum_size.x = width
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	return body


func _clear(layer: ColorRect) -> void:
	for child in layer.get_children():
		layer.remove_child(child)
		child.queue_free()


func _centered(body: VBoxContainer, label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)


func _action(text: String, action: Callable, primary := false) -> Button:
	var button := Style.button(text, action, primary)
	button.custom_minimum_size = Vector2(130 if primary else 100, 48)
	return button
