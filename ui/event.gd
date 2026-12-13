extends RefCounted
## The Winter Festival: a limited-time event with candy canes (the event currency).
## Active from START to END each year (local date). To test any time of year set
## prefs/event_force to true (SaveData.store("prefs", "event_force", true)).
## Candy canes are saved as event/candy. Rewards are bought on the event screen and saved
## in the "shop" section like shop items, so they stay owned after the event ends.

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
## [month, day], both inclusive. END may be in January (the event wraps over New Year).
const START := [12, 1]
const END := [1, 6]
const ICON := "res://assets/event/event_coin.png"
const SNOWFLAKE := "res://assets/event/snowflake.png"
const HAT := "res://assets/event/santa_hat.png"
const GIFT := "res://assets/event/gift.png"
const TABLE := "res://assets/event/table_christmas.png"
const CANDY_WIN := 3
const CANDY_PLAY := 1
const CANDY_CHEST := 2
const COIN_REWARD := 300
const LOCK_TEXT := "Winter Festival"
## Rewards in track order. kind: theme, back, hat or coins. index is the Themes or CardArt
## index of the item; save is the key in the "shop" section that marks it as owned.
const REWARDS := [
	{"name": "Christmas table", "cost": 8, "kind": "theme", "index": 8, "save": "theme_8"},
	{"name": "Gingerbread back", "cost": 15, "kind": "back", "index": 12, "save": "back_12"},
	{"name": "Snowman back", "cost": 25, "kind": "back", "index": 13, "save": "back_13"},
	{"name": "Santa hat", "cost": 35, "kind": "hat", "index": 0, "save": "event_hat"},
	{"name": "300 coins", "cost": 50, "kind": "coins", "index": 0, "save": ""},
]
static var _textures := {}


static func _stamp(month: int, day: int) -> int:
	return month * 100 + day


## Is the festival on now?
static func active() -> bool:
	if bool(SaveData.value("prefs", "event_force", false)):
		return true
	var today := Time.get_date_dict_from_system()
	var now := _stamp(int(today.month), int(today.day))
	var first := _stamp(START[0], START[1])
	var last := _stamp(END[0], END[1])
	return (now >= first and now <= last) if first <= last else (now >= first or now <= last)


## Whole days left including today (0 when the event is not on).
static func days_left() -> int:
	if not active():
		return 0
	var today := Time.get_date_dict_from_system()
	var year := int(today.year)
	if _stamp(int(today.month), int(today.day)) > _stamp(END[0], END[1]):
		year += 1
	var end_date := {"year": year, "month": END[0], "day": END[1], "hour": 23, "minute": 59, "second": 59}
	var seconds := Time.get_unix_time_from_datetime_dict(end_date) - Time.get_unix_time_from_datetime_dict(today)
	return maxi(1, ceili(seconds / 86400.0))


static func end_text() -> String:
	var names := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d" % [names[int(END[0]) - 1], END[1]]


static func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path)
	return _textures[path]


static func candy() -> int:
	return int(SaveData.value("event", "candy", 0))


static func add_candy(amount: int) -> void:
	SaveData.store("event", "candy", maxi(0, candy() + amount))


## Candy canes for one finished game. Returns what was paid (0 outside the event).
static func earn(won: bool) -> int:
	if not active():
		return 0
	var amount := CANDY_WIN if won else CANDY_PLAY
	add_candy(amount)
	return amount


## Candy canes the daily gift adds during the event.
static func chest_bonus() -> int:
	if not active():
		return 0
	add_candy(CANDY_CHEST)
	return CANDY_CHEST


static func owned(reward: Dictionary) -> bool:
	if reward.kind == "coins":
		return bool(SaveData.value("event", _coin_key(), false))
	return bool(SaveData.value("shop", reward.save, false))


static func _coin_key() -> String:
	var today := Time.get_date_dict_from_system()
	var year := int(today.year) - (1 if int(today.month) <= int(END[0]) and int(END[0]) < int(START[0]) else 0)
	return "coins_%d" % year


## Spend candy canes on reward number index. False when it is owned, over or too dear.
static func buy(index: int) -> bool:
	var reward: Dictionary = REWARDS[index]
	if not active() or owned(reward) or candy() < int(reward.cost):
		return false
	add_candy(-int(reward.cost))
	if reward.kind == "coins":
		SaveData.store("event", _coin_key(), true)
		Coins.add(COIN_REWARD)
	else:
		SaveData.store("shop", reward.save, true)
		if reward.kind == "hat":
			SaveData.store("prefs", "hat_on", true)
	return true


## The next reward you do not own yet, or -1.
static func next_reward() -> int:
	for index in range(REWARDS.size()):
		if not owned(REWARDS[index]):
			return index
	return -1


static func hat_owned() -> bool:
	return bool(SaveData.value("shop", "event_hat", false))


static func hat_on() -> bool:
	return hat_owned() and bool(SaveData.value("prefs", "hat_on", true))


static func set_hat(on: bool) -> void:
	SaveData.store("prefs", "hat_on", on)


## Draw the Santa hat on top of a round portrait made by Scoreboard.round_portrait(face, d).
static func add_hat(portrait: Control, diameter: float) -> void:
	var holder := Control.new()
	holder.name = "HatHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(holder)
	var hat := TextureRect.new()
	hat.name = "Hat"
	hat.texture = texture(HAT)
	hat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hat.size = Vector2(diameter, diameter) * 0.78
	hat.position = Vector2(diameter * 0.22, -diameter * 0.5)
	holder.add_child(hat)
