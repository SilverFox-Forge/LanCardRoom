extends RefCounted
## Mystery packs: 250 coins for a random cosmetic you do not own yet (shop-only back, table,
## avatar frame, card face or title), weighted towards the cheaper ones. When you own
## everything a pack pays coins back. Free packs (levels, wheel, mission streak) are kept
## as packs/free and opened the same way.

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const Frames = preload("res://ui/frames.gd")
const CardFaces = preload("res://ui/card_faces.gd")
const Titles = preload("res://ui/titles.gd")
const Prices = preload("res://ui/shop_prices.gd")
const PRICE := 250
const REFUND := 150
const ART := "res://assets/shop2/mystery_pack.png"


static func free_count() -> int:
	return maxi(0, int(SaveData.value("packs", "free", 0)))


static func add_free(amount := 1) -> void:
	SaveData.store("packs", "free", free_count() + amount)


## Everything a pack could give right now: [{kind, index, id, name, price, weight}].
static func pool() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for index in CardArt.shop_indices():
		if index >= CardArt.STAR_BACKS and not CardArt.owns_back(index):
			list.append(_item("back", index, "", CardArt.BACK_NAMES[index] + " back", Prices.back(index)))
	for index in Themes.shop_indices():
		if index >= Themes.STAR_THEMES and not Themes.owns(index):
			list.append(_item("table", index, "", Themes.theme_name(index) + " table", Prices.theme(index)))
	for index in range(Frames.count()):
		if not Frames.owns(index):
			list.append(_item("frame", index, "", Frames.frame_name(index) + " frame", Frames.price(index)))
	for index in range(1, CardFaces.count()):
		if not CardFaces.owns(index):
			list.append(_item("face", index, "", CardFaces.style_name(index) + " cards", CardFaces.price(index)))
	for entry: Array in Titles.LIST:
		if entry[2] == "shop" and not Titles.owns(entry[0]):
			list.append(_item("title", 0, entry[0], "Title: " + entry[1], Titles.price(entry[0])))
	return list


static func _item(kind: String, index: int, id: String, item_name: String, price: int) -> Dictionary:
	return {"kind": kind, "index": index, "id": id, "name": item_name, "price": price, "weight": 1000.0 / maxf(1.0, price)}


## Pick one item from a pool with a roll in 0..1, by weight. {} for an empty pool.
static func pick(items: Array[Dictionary], roll: float) -> Dictionary:
	var total := 0.0
	for item in items:
		total += item.weight
	var at := roll * total
	for item in items:
		at -= item.weight
		if at < 0.0:
			return item
	return items.back() if not items.is_empty() else {}


static func grant(item: Dictionary) -> void:
	match String(item.kind):
		"back": SaveData.store("shop", "back_%d" % int(item.index), true)
		"table": SaveData.store("shop", "theme_%d" % int(item.index), true)
		"frame": SaveData.store("shop", "frame_%d" % int(item.index), true)
		"face": SaveData.store("shop", "face_%d" % int(item.index), true)
		"title": Titles.buy_flag(String(item.id))
	load("res://ui/album.gd").check_rewards()
	load("res://ui/achievements.gd").check_all()


## Open a pack, paying with a free pack when use_free is set and one is left, else 250 coins.
## Returns the item (plus "coins" when it was a refund) or {} when it cannot be paid.
static func open(use_free: bool) -> Dictionary:
	if use_free and free_count() > 0:
		SaveData.store("packs", "free", free_count() - 1)
	elif not Coins.spend(PRICE):
		return {}
	var items := pool()
	if items.is_empty():
		Coins.add(REFUND)
		return {"kind": "coins", "name": "%d coins" % REFUND, "coins": REFUND, "price": REFUND}
	var item := pick(items, randf())
	grant(item)
	return item
