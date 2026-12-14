extends RefCounted
## Card faces and backs shared by the table and its animations.

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Style = preload("res://ui/style.gd")
const SaveData = preload("res://ui/save_data.gd")
const CardFaces = preload("res://ui/card_faces.gd")
## Card back designs. Back 1 is free; one more unlocks every STARS_PER_BACK stars.
const BACKS := [
	"res://games/old_maid/art/clover_back.png",
	"res://games/old_maid/art/back_2.png",
	"res://games/old_maid/art/back_3.png",
	"res://games/old_maid/art/back_4.png",
	"res://games/old_maid/art/back_5.png",
	"res://games/old_maid/art/back_6.png",
	"res://assets/shop/back_dragon.png",
	"res://assets/shop/back_koi.png",
	"res://assets/shop/back_sunflower.png",
	"res://assets/shop/back_star.png",
	"res://assets/shop/back_cherry.png",
	"res://assets/shop/back_diamond.png",
	"res://assets/event/back_christmas.png",
	"res://assets/event/back_snowman.png",
	"res://assets/shop2/back_fox.png",
	"res://assets/shop2/back_owl.png",
	"res://assets/shop2/back_galaxy.png",
	"res://assets/shop2/back_lion.png",
	"res://assets/shop2/back_rainbow.png",
	"res://assets/shop2/back_mushroom.png",
]
const BACK_NAMES := ["Clover", "Acorn", "Blossom", "Toadstool", "Moonlight", "Crown",
	"Dragon", "Koi", "Sunflower", "Star", "Cherry", "Diamond", "Gingerbread", "Snowman",
	"Fox", "Owl", "Galaxy", "Lion", "Rainbow", "Mushroom"]
const STARS_PER_BACK := 10
## Only the first STAR_BACKS backs unlock with stars; the rest are shop-only.
const STAR_BACKS := 6
## Backs from this index on come from the Winter Festival (ui/event.gd): never sold in the shop.
const EVENT_FROM := 12
const EVENT_COUNT := 2
static var _back_textures := {}
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const RANK_NAMES := ["Aces", "2s", "3s", "4s", "5s", "6s", "7s", "8s", "9s", "10s", "Jacks", "Queens", "Kings"]
const SUITS := ["♣", "♦", "♥", "♠"]


static func face(card: int, dimensions: Vector2) -> Label:
	return face_styled(card, dimensions, CardFaces.chosen())


## A face in a given card face style (ui/card_faces.gd), for the shop previews.
static func face_styled(card: int, dimensions: Vector2, style: int) -> Label:
	var colors := CardFaces.palette(style)
	var item := Label.new()
	item.custom_minimum_size = dimensions
	item.size = dimensions
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_stylebox_override("normal", Style.trim(colors.fill, colors.border, 9, 3))
	var ink: Color = colors.joker if card == Round.JOKER else colors.ink[int(card / 13.0)]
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


static func back(dimensions: Vector2, design := -1) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = dimensions
	holder.size = dimensions
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_back_art(holder, design)
	return holder


## Backs whose art is in this build, shop-only ones included.
static func total_backs() -> int:
	var count := 0
	for path: String in BACKS:
		if not ResourceLoader.exists(path):
			break
		count += 1
	return count


static func is_event(index: int) -> bool:
	return index >= EVENT_FROM and index < EVENT_FROM + EVENT_COUNT


## Backs shown in the shop and album: every back in this build except the event ones.
static func shop_indices() -> Array[int]:
	var list: Array[int] = []
	for index in range(total_backs()):
		if not is_event(index):
			list.append(index)
	return list


## Backs that stars can unlock (the shop-only ones are not counted).
static func back_count() -> int:
	return mini(total_backs(), STAR_BACKS)


static func unlocked_backs() -> int:
	return clampi(1 + floori(SaveData.total_stars() / float(STARS_PER_BACK)), 1, back_count())


## What a locked back needs: stars for the first STAR_BACKS, otherwise the shop.
static func lock_text(index: int) -> String:
	if is_event(index):
		return "Winter Festival"
	return "★ %d" % (index * STARS_PER_BACK) if index < STAR_BACKS else "Shop"


## A back is yours when stars unlocked it or you bought it in the shop.
static func owns_back(index: int) -> bool:
	if index < 0 or index >= total_backs():
		return false
	return index < unlocked_backs() or bool(SaveData.value("shop", "back_%d" % index, false))


## The player's chosen back (prefs/card_back), if they own it.
static func chosen_back() -> int:
	var pick := int(SaveData.value("prefs", "card_back", 0))
	return pick if owns_back(pick) else 0


static func back_texture(design := -1) -> Texture2D:
	var index := chosen_back() if design < 0 else clampi(design, 0, total_backs() - 1)
	if not _back_textures.has(index):
		_back_textures[index] = load(BACKS[index])
	return _back_textures[index]


static func add_back_art(parent: Control, design := -1) -> TextureRect:
	var art := TextureRect.new()
	art.texture = back_texture(design)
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


## Rank order, but the Joker keeps its place, so sorting never shows where it is.
static func sorted_keep_joker(hand: Array) -> Array:
	var spot := hand.find(Round.JOKER)
	var cards := sorted(hand.filter(func(card: int) -> bool: return card != Round.JOKER))
	if spot >= 0:
		cards.insert(spot, Round.JOKER)
	return cards


## Rank order with the Joker last.
static func sorted(hand: Array) -> Array:
	var cards := hand.duplicate()
	cards.sort_custom(func(a: int, b: int) -> bool:
		var key_a := 99 if a == Round.JOKER else (a % 13) * 4 + int(a / 13.0)
		var key_b := 99 if b == Round.JOKER else (b % 13) * 4 + int(b / 13.0)
		return key_a < key_b)
	return cards
