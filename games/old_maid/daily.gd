extends RefCounted
## The daily challenge: one deal per calendar day, the same for every player.
## Saved under daily/: last (date of the last finished challenge), streak, and
## stars_<date> (best stars on that day).

const SaveData = preload("res://ui/save_data.gd")
const BOTS := 4
const ROUNDS := 1


## Today's date as YYYY-MM-DD in local time.
static func today() -> String:
	return Time.get_date_string_from_system()


## A seed every player shares for the given date.
static func seed_for(date: String) -> int:
	return hash("lan-card-room-daily-" + date)


static func stars_on(date: String) -> int:
	return int(SaveData.value("daily", "stars_" + date, 0))


static func played_today() -> bool:
	return String(SaveData.value("daily", "last", "")) == today()


## Days in a row with a finished challenge, counting today or yesterday.
static func streak() -> int:
	var last := String(SaveData.value("daily", "last", ""))
	if last != today() and last != _yesterday():
		return 0
	return int(SaveData.value("daily", "streak", 0))


## The longest streak ever kept (at least the current one).
static func best_streak() -> int:
	return maxi(int(SaveData.value("daily", "best", 0)), streak())


## Record a finished challenge. Returns true when today's best improved.
static func record(stars: int) -> bool:
	var date := today()
	var last := String(SaveData.value("daily", "last", ""))
	if last != date:
		var run := streak() + 1 if last == _yesterday() else 1
		SaveData.store("daily", "streak", run)
		SaveData.store("daily", "best", maxi(run, best_streak()))
		SaveData.store("daily", "last", date)
	var improved := stars > stars_on(date)
	if improved:
		SaveData.store("daily", "stars_" + date, stars)
	load("res://ui/achievements.gd").check_all()
	return improved


static func _yesterday() -> String:
	var unix := Time.get_unix_time_from_datetime_string(today() + "T12:00:00") - 86400
	return Time.get_date_string_from_unix_time(unix)
