extends RefCounted
## Card faces and backs shared by the table and its animations.

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Style = preload("res://ui/style.gd")
const CARD_BACK = preload("res://games/old_maid/art/clover_back.png")
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const RANK_NAMES := ["Aces", "2s", "3s", "4s", "5s", "6s", "7s", "8s", "9s", "10s", "Jacks", "Queens", "Kings"]
const SUITS := ["♣", "♦", "♥", "♠"]


static func face(card: int, dimensions: Vector2) -> Label:
	var item := Label.new()
	item.custom_minimum_size = dimensions
	item.size = dimensions
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_stylebox_override("normal", Style.trim(Color("#fff2d2"), Style.GOLD, 9, 3))
	var ink := Color("#9c2236") if card == Round.JOKER or int(card / 13.0) in [1, 2] else Color("#202236")
	item.add_theme_color_override("font_color", ink)
	item.add_theme_font_size_override("font_size", 35 if dimensions.x > 70 else 24)
	item.text = "✦" if card == Round.JOKER else SUITS[int(card / 13.0)]
	var corner := Label.new()
	corner.text = "★" if card == Round.JOKER else text(card).insert(text(card).length() - 1, "\n")
	corner.position = Vector2(7, 3)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_theme_font_size_override("font_size", 16 if dimensions.x > 40 else 12)
	corner.add_theme_constant_override("line_spacing", -4)
	corner.add_theme_color_override("font_color", ink)
	item.add_child(corner)
	return item


static func back(dimensions: Vector2) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = dimensions
	holder.size = dimensions
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_back_art(holder)
	return holder


static func add_back_art(parent: Control) -> TextureRect:
	var art := TextureRect.new()
	art.texture = CARD_BACK
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, -2)
	return art


static func text(card: int) -> String:
	return "Joker" if card == Round.JOKER else "%s%s" % [RANKS[card % 13], SUITS[int(card / 13.0)]]


static func rank_name(card: int) -> String:
	return "Jokers" if card == Round.JOKER else RANK_NAMES[card % 13]


## Rank order with the Joker last, so a hand reads left to right.
static func sorted(hand: Array) -> Array:
	var cards := hand.duplicate()
	cards.sort_custom(func(a: int, b: int) -> bool:
		var key_a := 99 if a == Round.JOKER else (a % 13) * 4 + int(a / 13.0)
		var key_b := 99 if b == Round.JOKER else (b % 13) * 4 + int(b / 13.0)
		return key_a < key_b)
	return cards
