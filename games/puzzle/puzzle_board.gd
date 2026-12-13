extends RefCounted
## Small widgets for the puzzle screen: card faces, tappable card buttons, panels.

const Style = preload("res://ui/style.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const MurlanCards = preload("res://games/murlan/murlan_cards.gd")
const LIFT := 14.0
const HAND := Vector2(58, 84)
const SMALL := Vector2(42, 60)


static func face(type: String, card: int, size: Vector2) -> Control:
	return MurlanCards.face(card, size) if type == "murlan" else CardArt.face(card, size)


## A card the player can tap. lifted cards stand a little higher (selected or hinted).
static func card_button(art: Control, lifted: bool, on_tap: Callable) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.flat = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.custom_minimum_size = art.custom_minimum_size + Vector2(0, LIFT)
	button.add_child(art)
	art.position = Vector2(0, 0 if lifted else LIFT)
	if lifted:
		art.add_theme_stylebox_override("normal", Style.glow(Color("#fff2d2"), Style.GOLD, 9, Style.GOLD, 6))
	button.pressed.connect(on_tap)
	return button


## A row of cards, centred. taps: Callable(index) or invalid for a read-only row.
static func row(type: String, cards: Array, size: Vector2, lifted: Array, on_tap: Callable) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 4)
	for index in range(cards.size()):
		var card: int = cards[index]
		var art := face(type, card, size)
		if on_tap.is_valid():
			line.add_child(card_button(art, lifted.has(card), on_tap.bind(index)))
		else:
			var holder := Control.new()
			holder.custom_minimum_size = size
			holder.add_child(art)
			line.add_child(holder)
	return line


static func panel(fill := Style.MENU_PANEL, border := Style.SOFT_GOLD) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Style.trim(fill, border, 14, 8))
	return box


static func wrapped(text: String, size: int, color: Color) -> Label:
	var item := Style.label(text, size, color)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return item


static func tool_button(text: String, action: Callable, width := 120.0, primary := false) -> Button:
	var button := Style.button(text, action, primary)
	button.custom_minimum_size = Vector2(width, 46)
	return button
