extends RefCounted
## Achievements. Unlocked ids are kept in the save under achievements/<id> = date.
## check_all() is called from the central record points (Profile.record_game,
## SaveData.record_stars, Daily.record) so every mode is covered.

const SaveData = preload("res://ui/save_data.gd")
const Profile = preload("res://ui/profile.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const SECTION := "achievements"

## [id, title, description, badge]
const LIST := [
	["first_steps", "First Steps", "Finish level 1 of the Garden Journey.", "👣"],
	["lucky_paws", "Lucky Paws", "Be the first one out in a round.", "🐾"],
	["joker_dodger", "Joker Dodger", "Stay safe in 10 rounds.", "🃏"],
	["star_collector", "Star Collector", "Earn 30 stars.", "⭐"],
	["superstar", "Superstar", "Earn all 3 stars on every level of a world.", "🌟"],
	["boss_buster", "Boss Buster", "Beat a boss level.", "🏰"],
	["summit_king", "Summit King", "Beat level 25.", "👑"],
	["daily_habit", "Daily Habit", "Keep a 3-day daily streak.", "📅"],
	["weekly_ritual", "Weekly Ritual", "Keep a 7-day daily streak.", "🔥"],
	["party_animal", "Party Animal", "Play 5 rounds over the LAN.", "🎉"],
	["social_butterfly", "Social Butterfly", "Send 10 reactions at the table.", "🦋"],
	["card_shark", "Card Shark", "Win 5 rounds of Crazy Eights.", "🦈"],
	["big_catch", "Big Catch", "Win 5 rounds of Go Fish.", "🐟"],
	["murlan_master", "Murlan Master", "Go out first in 5 rounds of Murlan.", "💣"],
	["collector", "Collector", "Unlock every card back.", "🎴"],
	["decorator", "Decorator", "Pick a table theme.", "🎨"],
	["unlucky", "Unlucky", "Be left holding the Joker 10 times.", "🍀"],
	["marathon", "Marathon", "Play 100 rounds in total.", "🏃"],
]


static func count() -> int:
	return LIST.size()


static func is_unlocked(id: String) -> bool:
	return SaveData.value(SECTION, id, null) != null


## Date (YYYY-MM-DD) an achievement was unlocked, or "".
static func unlocked_on(id: String) -> String:
	return String(SaveData.value(SECTION, id, ""))


static func unlocked_count() -> int:
	var total := 0
	for entry: Array in LIST:
		if is_unlocked(entry[0]):
			total += 1
	return total


## Unlock everything newly earned, show a toast for each, and return the new ids.
static func check_all() -> Array[String]:
	var fresh: Array[String] = []
	var date := Time.get_date_string_from_system()
	for entry: Array in LIST:
		var id: String = entry[0]
		if is_unlocked(id) or not _earned(id):
			continue
		SaveData.store(SECTION, id, date)
		fresh.append(id)
		var toast := _toast()
		if toast != null:
			toast.achievement(entry[1], entry[3])
	return fresh


static func _toast() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Toast") if tree != null else null


static func _earned(id: String) -> bool:
	var all := Profile.stats()
	match id:
		"first_steps": return SaveData.stars(1) > 0
		"lucky_paws": return all.first >= 1
		"joker_dodger": return all.safe >= 10
		"star_collector": return SaveData.total_stars() >= 30
		"superstar": return _any_world_perfect()
		"boss_buster": return _boss_beaten()
		"summit_king": return Levels.count() >= 25 and SaveData.stars(25) > 0
		"daily_habit": return _streak() >= 3
		"weekly_ritual": return _streak() >= 7
		"party_animal": return Profile.stats("lan").games >= 5
		"social_butterfly": return Profile.reactions() >= 10
		"card_shark": return Profile.stats("eights").first >= 5
		"big_catch": return Profile.stats("fish").first >= 5
		"murlan_master": return Profile.stats("murlan").first >= 5
		"collector": return CardArt.back_count() > 1 and CardArt.unlocked_backs() >= CardArt.back_count()
		"decorator": return Themes.has_chosen()
		"unlucky": return all.joker >= 10
		"marathon": return all.games >= 100
	return false


static func _streak() -> int:
	return load("res://games/old_maid/daily.gd").streak()


static func _any_world_perfect() -> bool:
	for world in range(ceili(Levels.count() / 5.0)):
		var perfect := true
		for level in range(world * 5 + 1, mini(world * 5 + 5, Levels.count()) + 1):
			if SaveData.stars(level) < 3:
				perfect = false
				break
		if perfect:
			return true
	return false


static func _boss_beaten() -> bool:
	for level in range(1, Levels.count() + 1):
		if Levels.info(level).boss and SaveData.stars(level) > 0:
			return true
	return false
