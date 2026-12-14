extends RefCounted
## Card face styles, drawn in code by CardArt.face(). Style 0 (Classic) is free; the others
## are bought in the shop (shop/face_N). The one in use is prefs/card_face.

const SaveData = preload("res://ui/save_data.gd")
## name, price, card fill, border, [ink of clubs, diamonds, hearts, spades], joker ink.
const STYLES := [
	{"name": "Classic", "price": 0, "fill": "#fff2d2", "border": "#f7c67b",
		"ink": ["#202236", "#9c2236", "#9c2236", "#202236"], "joker": "#9c2236"},
	{"name": "Midnight", "price": 400, "fill": "#1b2347", "border": "#8e9be0",
		"ink": ["#e8ecff", "#ff9bb0", "#ff9bb0", "#e8ecff"], "joker": "#ffd479"},
	{"name": "Pastel", "price": 300, "fill": "#fff6f8", "border": "#e9b8cc",
		"ink": ["#4f9a7a", "#e58a68", "#df5f80", "#6a70ad"], "joker": "#b36bd6"},
	{"name": "Bold", "price": 500, "fill": "#ffffff", "border": "#1c1c1c",
		"ink": ["#0a7d2c", "#0b4fd6", "#d90f1f", "#000000"], "joker": "#d90f1f"},
]


static func count() -> int:
	return STYLES.size()


static func style_name(index: int) -> String:
	return STYLES[clampi(index, 0, STYLES.size() - 1)].name


static func price(index: int) -> int:
	return int(STYLES[clampi(index, 0, STYLES.size() - 1)].price)


static func owns(index: int) -> bool:
	if index == 0:
		return true
	return index > 0 and index < STYLES.size() and bool(SaveData.value("shop", "face_%d" % index, false))


static func chosen() -> int:
	var pick := int(SaveData.value("prefs", "card_face", 0))
	return pick if owns(pick) else 0


static func choose(index: int) -> void:
	if owns(index):
		SaveData.store("prefs", "card_face", index)


## Colours of a style: {fill, border, ink (Array of 4 Colors by suit), joker}.
static func palette(index: int) -> Dictionary:
	var style: Dictionary = STYLES[clampi(index, 0, STYLES.size() - 1)]
	var ink: Array[Color] = []
	for code: String in style.ink:
		ink.append(Color(code))
	return {"fill": Color(style.fill), "border": Color(style.border), "ink": ink, "joker": Color(style.joker)}
