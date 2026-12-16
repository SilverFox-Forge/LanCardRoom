extends RefCounted
## Limited-time shop offers: three items you do not own yet (back, table, frame, card face or
## title, the same pool as mystery packs) at 30%, 40% and 50% off, new every local day and gone
## at midnight. The picks are made the first time the day's deals are looked at and saved under
## deals/ (day, picks, bought_<slot>, seen), so buying one does not change the others.

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const Packs = preload("res://ui/packs.gd")
const OFFS := [30, 40, 50]


static func _today() -> String:
	return Time.get_date_string_from_system()


## The sale price: price less off percent, rounded to a multiple of 5, at least 5.
static func sale_price(price: int, off: int) -> int:
	return maxi(5, int(round(price * (100 - off) / 100.0 / 5.0)) * 5)


## Today's deals: [{kind, index, id, name, price, off, sale, slot, bought}].
static func today(day := "") -> Array[Dictionary]:
	if day.is_empty():
		day = _today()
	if String(SaveData.value("deals", "day", "")) != day:
		_pick(day)
	var list: Array[Dictionary] = []
	var picks: Array = SaveData.value("deals", "picks", [])
	for slot in range(picks.size()):
		var deal: Dictionary = (picks[slot] as Dictionary).duplicate()
		deal.slot = slot
		deal.sale = sale_price(int(deal.price), int(deal.off))
		deal.bought = String(SaveData.value("deals", "bought_%d" % slot, "")) == day
		list.append(deal)
	return list


static func _pick(day: String) -> void:
	var pool := Packs.pool()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(day)
	var picks: Array = []
	for slot in range(OFFS.size()):
		if pool.is_empty():
			break
		var chosen := rng.randi_range(0, pool.size() - 1)
		var item: Dictionary = pool[chosen].duplicate()
		pool.remove_at(chosen)
		item.off = OFFS[slot]
		item.erase("weight")
		picks.append(item)
	SaveData.store("deals", "picks", picks)
	SaveData.store("deals", "day", day)


## Buy deal number slot. False when it is bought, gone or too dear.
static func buy(slot: int, day := "") -> bool:
	if day.is_empty():
		day = _today()
	var list := today(day)
	if slot < 0 or slot >= list.size() or list[slot].bought:
		return false
	var still_free := Packs.pool().any(func(item: Dictionary) -> bool:
		return item.kind == list[slot].kind and int(item.index) == int(list[slot].index) and String(item.id) == String(list[slot].id))
	if not still_free or not Coins.spend(int(list[slot].sale)):
		return false
	Packs.grant(list[slot])
	SaveData.store("deals", "bought_%d" % slot, day)
	return true


## Are there deals the player has not looked at today (for a red dot on the Shop)?
static func unseen(day := "") -> bool:
	if day.is_empty():
		day = _today()
	return String(SaveData.value("deals", "seen", "")) != day and not today(day).is_empty()


static func mark_seen() -> void:
	SaveData.store("deals", "seen", _today())


## "5h 12m" until the deals change.
static func time_left() -> String:
	var now := Time.get_datetime_dict_from_system()
	var seconds := 86400 - (int(now.hour) * 3600 + int(now.minute) * 60 + int(now.second))
	return "%dh %02dm" % [int(seconds / 3600.0), int((seconds % 3600) / 60.0)]
