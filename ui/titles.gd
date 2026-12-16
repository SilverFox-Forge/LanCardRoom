extends RefCounted
## Short titles shown under your name. Some are bought in the shop (saved as shop/title_<id>);
## the rest are earned from levels, achievements, the album and the missions streak, so they
## are worked out from those and need no saving. The one in use is prefs/title.

const SaveData = preload("res://ui/save_data.gd")
const DEFAULT := "rookie"
## [id, name, kind, param, price]. kind: free, shop, level (param = level), ach (achievement id),
## album (page id), missions (streak days) or pass (finish a Garden Pass season).
const LIST := [
	["rookie", "Rookie", "free", "", 0],
	["card_shark", "Card Shark", "shop", "", 400],
	["lucky_fox", "Lucky Fox", "shop", "", 300],
	["night_owl", "Night Owl", "shop", "", 350],
	["high_roller", "High Roller", "shop", "", 500],
	["rising_star", "Rising Star", "level", 10, 0],
	["veteran", "Card Veteran", "level", 20, 0],
	["grand_master", "Grand Master", "level", 30, 0],
	["joker_dodger", "Joker Dodger", "ach", "joker_dodger", 0],
	["murlan_king", "Murlan King", "ach", "murlan_master", 0],
	["fish_whisperer", "Fish Whisperer", "ach", "big_catch", 0],
	["crazy_eight", "Crazy Eight", "ach", "card_shark", 0],
	["collector", "Collector", "album", "backs", 0],
	["gallery_owner", "Gallery Owner", "album", "frames", 0],
	["friend_to_all", "Friend to All", "album", "friends", 0],
	["dedicated", "Dedicated", "missions", 7, 0],
	["garden_champion", "Garden Champion", "pass", 0, 0],
]


static func _entry(id: String) -> Array:
	for entry: Array in LIST:
		if entry[0] == id:
			return entry
	return LIST[0]


static func title_name(id: String) -> String:
	return String(_entry(id)[1])


static func price(id: String) -> int:
	return int(_entry(id)[4])


static func is_shop(id: String) -> bool:
	return _entry(id)[2] == "shop"


## The title earned at exactly this level, or "".
static func level_title(level: int) -> String:
	for entry: Array in LIST:
		if entry[2] == "level" and int(entry[3]) == level:
			return entry[0]
	return ""


static func owns(id: String) -> bool:
	var entry := _entry(id)
	match String(entry[2]):
		"free": return true
		"shop": return bool(SaveData.value("shop", "title_" + id, false))
		"level": return load("res://ui/xp.gd").level() >= int(entry[3])
		"ach": return load("res://ui/achievements.gd").is_unlocked(String(entry[3]))
		"album": return load("res://ui/album.gd").rewarded(String(entry[3]))
		"missions": return load("res://ui/missions.gd").best_streak() >= int(entry[3])
		"pass": return load("res://ui/garden_pass.gd").seasons_done() >= 1
	return false


static func buy_flag(id: String) -> void:
	SaveData.store("shop", "title_" + id, true)


## How to get a title you do not have yet.
static func hint(id: String) -> String:
	var entry := _entry(id)
	match String(entry[2]):
		"shop": return "Buy in the shop"
		"level": return "Reach level %d" % int(entry[3])
		"ach": return "Achievement: %s" % _achievement_name(String(entry[3]))
		"album": return "Finish the %s album page" % String(entry[3])
		"missions": return "Finish every mission %d days in a row" % int(entry[3])
		"pass": return "Reach the last tier of a Garden Pass"
	return ""


static func _achievement_name(ach: String) -> String:
	for entry: Array in load("res://ui/achievements.gd").LIST:
		if entry[0] == ach:
			return entry[1]
	return ach


static func chosen() -> String:
	var pick := String(SaveData.value("prefs", "title", DEFAULT))
	return pick if owns(pick) else DEFAULT


static func choose(id: String) -> void:
	if owns(id):
		SaveData.store("prefs", "title", id)


## The title in use as text, "Rookie" until you pick another.
static func current_text() -> String:
	return title_name(chosen())
