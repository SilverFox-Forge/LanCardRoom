extends RefCounted
## The lucky wheel: one free spin a day (wheel/last), more for 50 coins. Eight segments.
## The result is decided and paid when the spin starts; the screen only animates it.

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const Xp = preload("res://ui/xp.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
const SPIN_COST := 50
const COUNT := 8
## kind, amount, wheel label, colour, weight (chance out of 100). Index 7 is candy canes
## during the Winter Festival and 30 coins otherwise.
const SEGMENTS := [
	["coins", 20, "20", "#4f8fc0", 24],
	["booster", 1, "Booster", "#7a5cc4", 12],
	["coins", 50, "50", "#3fa37a", 20],
	["xp", 100, "100 XP", "#d98a3a", 14],
	["coins", 100, "100", "#c0504f", 12],
	["pack", 1, "Pack", "#c4569a", 5],
	["coins", 250, "250", "#e0b030", 3],
	["coins", 30, "30", "#5aa0b8", 10],
]


static func segment(index: int) -> Dictionary:
	var entry: Array = SEGMENTS[index]
	var data := {"kind": entry[0], "amount": entry[1], "label": entry[2], "color": Color(entry[3]), "weight": entry[4]}
	if index == 7 and load("res://ui/event.gd").active():
		data.kind = "candy"
		data.amount = 5
		data.label = "5 🍬"
	return data


static func free_available() -> bool:
	return String(SaveData.value("wheel", "last", "")) != Time.get_date_string_from_system()


## Weighted pick of a segment from a roll in 0..1.
static func index_for(roll: float) -> int:
	var total := 0.0
	for entry: Array in SEGMENTS:
		total += float(entry[4])
	var at := roll * total
	for index in range(COUNT):
		at -= float(SEGMENTS[index][4])
		if at < 0.0:
			return index
	return COUNT - 1


## Start a spin: take the free spin or 50 coins, pick and pay the result.
## Returns {index, text} or {} when the spin cannot be paid.
static func spin(roll := -1.0) -> Dictionary:
	if free_available():
		SaveData.store("wheel", "last", Time.get_date_string_from_system())
	elif not Coins.spend(SPIN_COST):
		return {}
	var index := index_for(randf() if roll < 0.0 else roll)
	return {"index": index, "text": _pay(segment(index))}


static func _pay(data: Dictionary) -> String:
	var amount := int(data.amount)
	match String(data.kind):
		"coins":
			Coins.add(amount)
			return "+%d coins" % amount
		"xp":
			Xp.add(amount)
			return "+%d XP" % amount
		"booster":
			var kind: String = Boosters.KINDS.pick_random()
			Boosters.add(kind)
			return "%s booster" % Boosters.gift_text(kind)
		"pack":
			load("res://ui/packs.gd").add_free(1)
			return "+1 mystery pack"
		"candy":
			load("res://ui/event.gd").add_candy(amount)
			return "+%d candy canes" % amount
	return ""
