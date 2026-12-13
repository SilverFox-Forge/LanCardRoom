extends RefCounted
## Bot difficulty for solo Old Maid and Crazy Eights, saved as prefs/bot_difficulty.
## The daily challenge ignores it (see games/old_maid/solo_round.gd) so it is the same for everyone.

const SaveData = preload("res://ui/save_data.gd")
const EASY := 0
const NORMAL := 1
const HARD := 2
const NAMES := ["Easy", "Normal", "Hard"]


static func current() -> int:
	return clampi(int(SaveData.value("prefs", "bot_difficulty", NORMAL)), EASY, HARD)


static func set_current(value: int) -> void:
	SaveData.store("prefs", "bot_difficulty", posmod(value, NAMES.size()))


static func current_name() -> String:
	return NAMES[current()]
