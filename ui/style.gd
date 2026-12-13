extends RefCounted
## Shared colours and style boxes for the sky-garden look.

const GOLD := Color("#f7c67b")
const INK := Color("#122848")
const CREAM := Color("#fff3d3")
const SOFT_GOLD := Color("#d2a867")
const TEAL_EDGE := Color("#467d92")
const SAFE := Color("#b1f3c3")
const DANGER := Color("#ffbcc5")
const DANGER_FILL := Color("#4a1f2e")
const SHADE := Color(0.015, 0.06, 0.12, 0.73)
const PANEL := Color("#11253f")
const MENU_PANEL := Color(0.059, 0.126, 0.224, 0.97)
const MENU_EDGE := Color(0.89, 0.68, 0.41)


static func trim(fill: Color, border: Color, radius: int, padding := 7) -> StyleBoxFlat:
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


static func glow(fill: Color, border: Color, radius: int, glow_color: Color, glow_size := 10) -> StyleBoxFlat:
	var style := trim(fill, border, radius, 0)
	style.shadow_color = glow_color
	style.shadow_size = glow_size
	style.shadow_offset = Vector2.ZERO
	return style


## A table button in the dark ink style. primary uses the gold call-to-action look from the menu.
static func button(text: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	if primary:
		button.add_theme_stylebox_override("normal", trim(Color("#fac97d"), Color("#ffe6a6"), 12, 9))
		button.add_theme_stylebox_override("hover", trim(Color("#ffe0a1"), Color("#fff0c4"), 12, 9))
		button.add_theme_stylebox_override("pressed", trim(Color("#e3a95a"), Color("#ffd98c"), 12, 9))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, Color("#1a2630"))
	else:
		button.add_theme_stylebox_override("normal", trim(INK, GOLD, 10))
		button.add_theme_stylebox_override("hover", trim(Color("#286981"), Color("#fff2c1"), 10))
		button.add_theme_stylebox_override("pressed", trim(Color("#17365a"), Color("#ffffff"), 10))
		button.add_theme_color_override("font_color", CREAM)
	button.add_theme_stylebox_override("focus", focus_ring(12))
	if action.is_valid():
		button.pressed.connect(action)
	return button


## A soft cream outline for keyboard focus that follows rounded corners.
static func focus_ring(radius: int) -> StyleBoxFlat:
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color(1.0, 0.95, 0.8, 0.85)
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(radius + 3)
	ring.set_expand_margin_all(3)
	return ring


static func label(text: String, font_size := 18, color := CREAM) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	return item


## A destructive action button: dark red with a soft pink outline.
static func danger_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_stylebox_override("normal", trim(DANGER_FILL, DANGER, 10))
	button.add_theme_stylebox_override("hover", trim(DANGER_FILL.lightened(0.15), CREAM, 10))
	button.add_theme_stylebox_override("pressed", trim(DANGER_FILL.darkened(0.2), CREAM, 10))
	button.add_theme_stylebox_override("focus", focus_ring(12))
	button.add_theme_color_override("font_color", DANGER)
	button.pressed.connect(action)
	return button


## A single-line text field in the ink style.
static func field(placeholder: String, max_length: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.max_length = max_length
	edit.custom_minimum_size = Vector2(0, 46)
	edit.add_theme_stylebox_override("normal", trim(INK, TEAL_EDGE, 10, 10))
	edit.add_theme_stylebox_override("focus", trim(INK, GOLD, 10, 10))
	edit.add_theme_color_override("font_color", CREAM)
	edit.add_theme_color_override("font_placeholder_color", SOFT_GOLD.darkened(0.2))
	edit.add_theme_color_override("caret_color", GOLD)
	return edit
