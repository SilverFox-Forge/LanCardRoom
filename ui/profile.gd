extends RefCounted
## The player's profile and lifetime stats, kept in the save file.
## prefs/name, prefs/face (portrait index), stats/<mode>_<key>.

const SaveData = preload("res://ui/save_data.gd")
const DEFAULT_FACE := 0
const STAT_KEYS := ["games", "safe", "joker", "first"]
const MODES := ["solo", "daily", "lan", "eights", "fish", "murlan", "blackjack"]


## True once the welcome screen has been completed. The LAN screen may have
## saved a name earlier, so the chosen avatar is what marks a finished welcome.
static func exists() -> bool:
	return not display_name().is_empty() and SaveData.value("prefs", "face", null) != null


static func display_name() -> String:
	return String(SaveData.value("prefs", "name", "")).strip_edges()


static func set_display_name(value: String) -> void:
	SaveData.store("prefs", "name", value.strip_edges().left(18))


static func face() -> int:
	return int(SaveData.value("prefs", "face", DEFAULT_FACE))


static func set_face(value: int) -> void:
	SaveData.store("prefs", "face", value)


## Record one finished round. mode is "solo", "daily" or "lan".
## place is 1 for first out; it is 0 when unknown or when you kept the Joker.
static func record_game(mode: String, safe: bool, place: int) -> void:
	_add(mode, "games")
	_add(mode, "safe" if safe else "joker")
	if safe and place == 1:
		_add(mode, "first")
	load("res://ui/coins.gd").reward_round(mode, safe)
	_check_achievements()


## Count one reaction sent at a table (for the Social Butterfly achievement).
static func count_reaction() -> void:
	load("res://ui/missions.gd").note("reaction")
	SaveData.store("stats", "reactions", reactions() + 1)
	_check_achievements()


static func reactions() -> int:
	return int(SaveData.value("stats", "reactions", 0))


## {games, safe, joker, first} for one mode, or summed over all modes when mode is "".
static func stats(mode := "") -> Dictionary:
	var totals := {}
	for key: String in STAT_KEYS:
		totals[key] = 0
		for each: String in (MODES if mode.is_empty() else [mode]):
			totals[key] += int(SaveData.value("stats", "%s_%s" % [each, key], 0))
	return totals


## Like stats(), summed over several modes (Old Maid is ["solo", "daily", "lan"]).
static func stats_of(modes: Array) -> Dictionary:
	var totals := {}
	for key: String in STAT_KEYS:
		totals[key] = 0
		for each: String in modes:
			totals[key] += int(SaveData.value("stats", "%s_%s" % [each, key], 0))
	return totals


static func _add(mode: String, key: String) -> void:
	var stat := "%s_%s" % [mode, key]
	SaveData.store("stats", stat, int(SaveData.value("stats", stat, 0)) + 1)


static func _check_achievements() -> void:
	load("res://ui/achievements.gd").check_all()
