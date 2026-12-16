extends RefCounted
## Bot friendships. Every solo round you win (or finish safe) counts a win against each
## bot at the table (friends/wins_<bot>). At WINS_NEEDED wins the bot becomes your friend:
## it cheers for you (Bots.line "cheer") and appears on the album's Friends page.
## No preload of bots.gd here: bots.gd preloads this file.

const SaveData = preload("res://ui/save_data.gd")
const WINS_NEEDED := 5


static func _key(bot: String) -> String:
	return "wins_" + bot.replace(" ", "_")


static func wins(bot: String) -> int:
	return int(SaveData.value("friends", _key(bot), 0))


static func is_friend(bot: String) -> bool:
	return wins(bot) >= WINS_NEEDED


## Count one round for each bot in roster (the session's players(), seat 0 is you).
## Only a win counts. Returns the names of bots that just became friends.
static func record_round(roster: Array, won: bool) -> Array[String]:
	var made: Array[String] = []
	if not won:
		return made
	var cast: Dictionary = load("res://games/old_maid/bots.gd").CAST
	for seat in range(1, roster.size()):
		var bot := String(roster[seat].get("name", ""))
		if not cast.has(bot):
			continue
		var total := wins(bot) + 1
		SaveData.store("friends", _key(bot), total)
		if total == WINS_NEEDED:
			made.append(bot)
			_toast("%s is now your friend! 🤝" % bot)
	if not made.is_empty():
		load("res://ui/album.gd").check_rewards()
	return made


## The same from a table view (solo or LAN): every other seat named like a bot counts. A person
## who happens to carry a bot's name counts too, which is harmless. Safe for views without names.
static func record_view(view: Dictionary, won: bool) -> Array[String]:
	var names: Array = view.get("seat_names", [])
	var mine: int = view.get("your_seat", -1)
	var roster := [{"name": "You"}]
	for seat in range(names.size()):
		if seat != mine:
			roster.append({"name": String(names[seat])})
	return record_round(roster, won)


## Number of bots that are your friends.
static func friend_count() -> int:
	var total := 0
	var file: ConfigFile = SaveData._load()
	if file.has_section("friends"):
		for key in file.get_section_keys("friends"):
			if key.begins_with("wins_") and int(file.get_value("friends", key, 0)) >= WINS_NEEDED:
				total += 1
	return total


static func _toast(message: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var toast := tree.root.get_node_or_null("Toast") if tree != null else null
	if toast != null:
		toast.say(message)
