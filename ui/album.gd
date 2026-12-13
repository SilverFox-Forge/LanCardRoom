extends RefCounted
## The collections album: card backs, tables, avatar frames, bots met and friends.
## Bots you meet are saved as album/met_<bot>; a finished page pays once (album/reward_<page>).

const SaveData = preload("res://ui/save_data.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const Frames = preload("res://ui/frames.gd")
const Friends = preload("res://ui/friends.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Coins = preload("res://ui/coins.gd")
## [id, title, icon, reward coins]
const PAGES := [
	["backs", "Card backs", "🎴", 300],
	["tables", "Tables", "🌄", 300],
	["frames", "Frames", "🖼", 300],
	["bots", "Bots met", "🐾", 300],
	["friends", "Friends", "🤝", 500],
]


static func _key(bot: String) -> String:
	return "met_" + bot.replace(" ", "_")


## Call when a solo game starts with these players (the session's roster).
static func meet(roster: Array) -> void:
	for seat in range(1, roster.size()):
		var bot := String(roster[seat].get("name", ""))
		if Bots.CAST.has(bot) and not is_met(bot):
			SaveData.store("album", _key(bot), true)


static func is_met(bot: String) -> bool:
	return bool(SaveData.value("album", _key(bot), false))


## Entries of a page: {name, owned, hint, index/bot}. Locked ones say how to get them.
static func entries(page: String) -> Array:
	var list := []
	match page:
		"backs":
			for index in range(mini(CardArt.total_backs(), CardArt.EVENT_FROM)):
				var hint := "Earn %d stars" % (index * CardArt.STARS_PER_BACK) if index < CardArt.STAR_BACKS else "Buy in the shop"
				list.append({"name": CardArt.BACK_NAMES[index], "owned": CardArt.owns_back(index), "hint": hint, "index": index})
		"tables":
			for index in range(mini(Themes.count(), Themes.EVENT_FROM)):
				var hint := "Earn %d stars" % Themes.stars_needed(index) if index < Themes.STAR_THEMES else "Buy in the shop"
				list.append({"name": Themes.theme_name(index), "owned": Themes.owns(index), "hint": hint, "index": index})
		"frames":
			for index in range(Frames.count()):
				list.append({"name": Frames.frame_name(index), "owned": Frames.owns(index), "hint": "Buy in the shop", "index": index})
		"bots":
			for bot: String in Bots.available():
				list.append({"name": bot, "owned": is_met(bot), "hint": _where(bot), "bot": bot})
		"friends":
			for bot: String in Bots.available():
				var wins := Friends.wins(bot)
				list.append({"name": bot, "owned": Friends.is_friend(bot), "bot": bot,
					"hint": "Win %d more with %s" % [Friends.WINS_NEEDED - wins, bot] if wins < Friends.WINS_NEEDED else "",
					"wins": wins})
	return list


## Where a bot lives, for the hint on a bot you have not met.
static func _where(bot: String) -> String:
	if bot == Bots.BOSS:
		return "Boss of the last level"
	for world in range(Bots.WORLD_CAST.size()):
		if (Bots.WORLD_CAST[world] as Array).has(bot):
			return "Play world %d" % (world + 1)
	return "Play a solo game"


static func progress(page: String) -> Vector2i:
	var list := entries(page)
	var have := 0
	for entry: Dictionary in list:
		if entry.owned:
			have += 1
	return Vector2i(have, list.size())


static func reward_for(page: String) -> int:
	for entry: Array in PAGES:
		if entry[0] == page:
			return entry[3]
	return 0


static func rewarded(page: String) -> bool:
	return bool(SaveData.value("album", "reward_" + page, false))


## Pay the one-time reward of every finished page. Returns the pages paid now.
static func check_rewards() -> Array[String]:
	var paid: Array[String] = []
	for entry: Array in PAGES:
		var page: String = entry[0]
		var have := progress(page)
		if rewarded(page) or have.y == 0 or have.x < have.y:
			continue
		SaveData.store("album", "reward_" + page, true)
		Coins.add(entry[3])
		paid.append(page)
		var tree := Engine.get_main_loop() as SceneTree
		var toast := tree.root.get_node_or_null("Toast") if tree != null else null
		if toast != null:
			toast.say("%s Album page complete: %s  ·  +%d %s" % [entry[2], entry[1], entry[3], Coins.ICON])
	return paid
