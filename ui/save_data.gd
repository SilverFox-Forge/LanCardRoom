extends RefCounted
## Small local save file for preferences and solo level progress.

const PATH := "user://save.cfg"

static var _file: ConfigFile


static func value(section: String, key: String, fallback: Variant = null) -> Variant:
	var file := _load()
	return file.get_value(section, key) if file.has_section_key(section, key) else fallback


static func store(section: String, key: String, data: Variant) -> void:
	_load().set_value(section, key, data)
	_file.save(PATH)


static func stars(level: int) -> int:
	return int(value("levels", str(level), 0))


## Keep the best result for a level. Returns true when it improved.
static func record_stars(level: int, earned: int) -> bool:
	if earned >= 3:
		load("res://ui/missions.gd").note("star3")
	if earned <= stars(level):
		return false
	store("levels", str(level), earned)
	load("res://ui/achievements.gd").check_all()
	return true


## Stars for another game's journey, stored in the same "levels" section as "<game>_<level>"
## (Old Maid keeps its bare level numbers), so total_stars() counts every journey.
static func game_stars(game: String, level: int) -> int:
	return int(value("levels", "%s_%d" % [game, level], 0))


static func record_game_stars(game: String, level: int, earned: int) -> bool:
	if earned >= 3:
		load("res://ui/missions.gd").note("star3")
	if earned <= game_stars(game, level):
		return false
	store("levels", "%s_%d" % [game, level], earned)
	load("res://ui/achievements.gd").check_all()
	return true


## The first level of a game's journey without stars.
static func next_game_level(game: String, level_count: int) -> int:
	for level in range(1, level_count + 1):
		if game_stars(game, level) == 0:
			return level
	return level_count


static func total_stars() -> int:
	var total := 0
	var file := _load()
	if file.has_section("levels"):
		for key in file.get_section_keys("levels"):
			total += int(file.get_value("levels", key, 0))
	return total


## The first level without stars, which is the furthest unlocked level.
static func next_level(level_count: int) -> int:
	for level in range(1, level_count + 1):
		if stars(level) == 0:
			return level
	return level_count


## Forget levels, stats and the daily streak. Name, face and preferences stay.
static func reset_progress() -> void:
	var file := _load()
	for section: String in ["levels", "stats", "daily"]:
		if file.has_section(section):
			file.erase_section(section)
	file.save(PATH)


static func _load() -> ConfigFile:
	if _file == null:
		_file = ConfigFile.new()
		_file.load(PATH)
	return _file
