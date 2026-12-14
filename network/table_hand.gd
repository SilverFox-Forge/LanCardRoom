extends Control
## Your own fan of cards. The order is real: the next player draws by position,
## so you can hide the Joker anywhere. Tap a card, then tap where it should go.

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Fan = preload("res://games/old_maid/card_fan.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Style = preload("res://ui/style.gd")
const LIFT := 20.0

## A card was picked or put down, so the table should redraw.
signal selection_changed

## The picked card survives table rebuilds while the hand stays the same.
static var _selected_card := Round.INVALID_CARD

var _session: Node
var _view: Dictionary
var _fan := Fan.new()


func setup(session: Node, view: Dictionary, card_size: Vector2, spacing: float) -> void:
	_session = session
	_view = view
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fan.card_size = card_size
	_fan.spacing = spacing
	_fan.sweep = 10
	_fan.arc_height = 8
	_fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fan)
	_fan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hand: Array = view.hand
	if not hand.has(_selected_card) or not _can_arrange():
		_selected_card = Round.INVALID_CARD
	var aimed: int = view.get("aim_card", Round.INVALID_CARD)
	var drawn: int = view.get("drawn_card", Round.INVALID_CARD)
	for index in range(hand.size()):
		var card: int = hand[index]
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_STOP if _can_arrange() else Control.MOUSE_FILTER_IGNORE
		holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var face := CardArt.face(card, card_size)
		holder.add_child(face)
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fan.add_child(holder)
		holder.gui_input.connect(_on_card_input.bind(index))
		if card == aimed:
			lift(holder, face, Color(1.0, 0.75, 0.2, 0.9))
		elif card == _selected_card:
			lift(holder, face, Color(0.45, 0.9, 1.0, 0.9))
		elif card == drawn:
			preload("res://ui/card_flip.gd").reveal(face, "%d/%d" % [view.get("round_id", 0), card])
			var shine := face.create_tween()
			face.modulate = Color(1.25, 1.2, 0.85)
			shine.tween_property(face, "modulate", Color.WHITE, 1.2)
		if card == Round.JOKER and card == drawn:
			holder.pivot_offset = card_size * 0.5
			var wobble := holder.create_tween()
			for step in range(4):
				wobble.tween_property(face, "rotation_degrees", 7.0 if step % 2 == 0 else -7.0, 0.09)
			wobble.tween_property(face, "rotation_degrees", 0.0, 0.09)


## Buttons that shuffle the hand or sort it while keeping the Joker in place.
## Stacked, for the corner right of your hand.
static func tools(session: Node, view: Dictionary) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var hand: Array = view.hand
	var enabled := hand.size() > 1 and _arrangeable(view)
	row.visible = not view.get("no_arrange", false)
	var shuffle := Style.button("Shuffle", func() -> void:
		var order := hand.duplicate()
		while order == hand:
			order.shuffle()
		_send(session, view, order))
	shuffle.tooltip_text = "Mix your cards so nobody can guess where the Joker is"
	var sort := Style.button("Sort", func() -> void:
		_send(session, view, CardArt.sorted_keep_joker(hand)))
	sort.tooltip_text = "Sort by rank. The Joker stays where it is"
	for button: Button in [shuffle, sort]:
		button.custom_minimum_size = Vector2(84, 44)
		button.disabled = not enabled
		button.add_theme_font_size_override("font_size", 15)
		row.add_child(button)
	sort.disabled = sort.disabled or CardArt.sorted_keep_joker(hand) == hand
	return row


## Raise a card with a coloured halo.
static func lift(holder: Control, art: Control, color: Color) -> void:
	var halo := Panel.new()
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.add_theme_stylebox_override("panel", Style.glow(Color(0, 0, 0, 0), color.lightened(0.5), 9, color, 12))
	holder.add_child(halo)
	holder.move_child(halo, 0)
	halo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for item: Control in [halo, art]:
		item.offset_top -= LIFT
		item.offset_bottom -= LIFT
	holder.z_index = 1


func _can_arrange() -> bool:
	return _arrangeable(_view)


static func _arrangeable(view: Dictionary) -> bool:
	if view.get("no_arrange", false):
		return false
	if view.get("loser_seat", Round.NO_SEAT) != Round.NO_SEAT:
		return false
	return not (view.target_seat == view.your_seat and int(view.get("aim_slot", -1)) >= 0)


static func _send(session: Node, view: Dictionary, order: Array) -> void:
	_selected_card = Round.INVALID_CARD
	var sfx := Engine.get_main_loop().root.get_node_or_null("Sfx") as Node
	if sfx != null:
		sfx.play("card", 1.2)
	if session.has_method("request_arrange"):
		session.request_arrange(view.round_id, order)


func _on_card_input(event: InputEvent, index: int) -> void:
	var tapped: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if not tapped:
		return
	accept_event()
	var hand: Array = _view.hand
	var card: int = hand[index]
	if _selected_card == Round.INVALID_CARD or _selected_card == card:
		_selected_card = card if _selected_card == Round.INVALID_CARD else Round.INVALID_CARD
		var sfx := get_node_or_null("/root/Sfx")
		if sfx != null:
			sfx.play("tap")
		selection_changed.emit.call_deferred()
		return
	var order := hand.duplicate()
	order.erase(_selected_card)
	order.insert(index, _selected_card)
	_send(_session, _view, order)
