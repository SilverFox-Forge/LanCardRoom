extends RefCounted
## Table themes. The first is free; one more unlocks every STARS_PER_THEME stars.
## Themes whose art is missing from the build are skipped, like card backs.

const SaveData = preload("res://ui/save_data.gd")
const STARS_PER_THEME := 15
const THEMES := [
	["Sky Garden", "res://games/old_maid/art/sky_table.png"],
	["Night Garden", "res://games/old_maid/art/table_night.png"],
	["Autumn", "res://games/old_maid/art/table_autumn.png"],
	["Winter", "res://games/old_maid/art/table_winter.png"],
]
static var _textures := {}


## Themes whose art is in this build (the default is always there).
static func count() -> int:
	var found := 0
	for entry: Array in THEMES:
		if found > 0 and not ResourceLoader.exists(entry[1]):
			break
		found += 1
	return found


static func theme_name(index: int) -> String:
	return THEMES[clampi(index, 0, THEMES.size() - 1)][0]


static func unlocked() -> int:
	return clampi(1 + floori(SaveData.total_stars() / float(STARS_PER_THEME)), 1, count())


## Stars needed to unlock a theme.
static func stars_needed(index: int) -> int:
	return index * STARS_PER_THEME


static func chosen() -> int:
	return clampi(int(SaveData.value("prefs", "table_theme", 0)), 0, unlocked() - 1)


static func choose(index: int) -> void:
	SaveData.store("prefs", "table_theme", clampi(index, 0, unlocked() - 1))
	load("res://ui/achievements.gd").check_all()


static func has_chosen() -> bool:
	return SaveData.value("prefs", "table_theme", null) != null


## Texture of a theme; the chosen one when index is -1.
static func texture(index := -1) -> Texture2D:
	var at := chosen() if index < 0 else clampi(index, 0, count() - 1)
	if not _textures.has(at):
		_textures[at] = load(THEMES[at][1])
	return _textures[at]
