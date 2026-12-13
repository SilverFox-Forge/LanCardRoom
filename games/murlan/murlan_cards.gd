extends RefCounted
## Card faces for Murlan: CardArt's faces for the 52 cards, plus a black Joker (52) and a
## red Joker (53) drawn in the same style.

const CardArt = preload("res://games/old_maid/card_art.gd")
const Rules = preload("res://games/murlan/murlan_rules.gd")
const Style = preload("res://ui/style.gd")
const BLACK_INK := Color("#202236")
const RED_INK := Color("#9c2236")


static func face(card: int, dimensions: Vector2) -> Label:
	if not Rules.is_joker(card):
		return CardArt.face(card, dimensions)
	var item := CardArt.face(52, dimensions)  # CardArt's Joker layout
	var ink := RED_INK if card == Rules.RED_JOKER else BLACK_INK
	item.add_theme_color_override("font_color", ink)
	item.text = "★"
	if card == Rules.RED_JOKER:
		item.add_theme_stylebox_override("normal", Style.trim(Color("#ffe9c2"), Color("#e0574f"), 9, 3))
	var corner := item.get_child(0) as Label
	corner.text = "J\nO\nK\nE\nR" if dimensions.y >= 100 else "JK"
	corner.add_theme_color_override("font_color", ink)
	corner.add_theme_font_size_override("font_size", 11 if dimensions.y >= 100 else 12)
	corner.add_theme_constant_override("line_spacing", -6)
	return item


static func name_of(card: int) -> String:
	if card == Rules.BLACK_JOKER:
		return "black Joker"
	if card == Rules.RED_JOKER:
		return "red Joker"
	return CardArt.text(card)


## "7♣ 7♥" for a few cards.
static func names(cards: Array) -> String:
	return " ".join(cards.map(func(card: int) -> String: return name_of(card)))
