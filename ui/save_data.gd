extends RefCounted
## Small local save file for preferences and solo level progress.

const PATH := "user://save.cfg"

static var _file: ConfigFile


static func value(section: String, key: String, fallback: Variant = null) -> Variant:
	return _load().get_value(section, key, fallback)


static func store(section: String, key: String, data: Variant) -> void:
	_load().set_value(section, key, data)
	_file.save(PATH)


static func stars(level: int) -> int:
	return int(value("levels", str(level), 0))


## Keep the best result for a level. Returns true when it improved.
static func record_stars(level: int, earned: int) -> bool:
	if earned <= stars(level):
		return false
	store("levels", str(level), earned)
	return true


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


static func _load() -> ConfigFile:
	if _file == null:
		_file = ConfigFile.new()
		_file.load(PATH)
	return _file
