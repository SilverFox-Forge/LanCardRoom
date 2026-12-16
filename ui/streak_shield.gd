extends RefCounted
## Streak shields: one is used automatically when you miss exactly one day, so a streak (the
## login calendar and the daily gift) survives. Saved as shield/count (at most MAX). Earned on
## the login calendar and the Garden Pass, or bought in the shop.

const SaveData = preload("res://ui/save_data.gd")
const MAX := 3
const PRICE := 120


static func count() -> int:
	return clampi(int(SaveData.value("shield", "count", 0)), 0, MAX)


## Add one. False when the stock is full.
static func add() -> bool:
	if count() >= MAX:
		return false
	SaveData.store("shield", "count", count() + 1)
	return true


static func buy() -> bool:
	if count() >= MAX or not load("res://ui/coins.gd").spend(PRICE):
		return false
	return add()


## Was the last visit exactly two days ago (one day missed)? Uses a shield when it was and
## one is left. today is "YYYY-MM-DD". Returns true when the streak is saved.
static func rescue(last: String, today: String) -> bool:
	if last.is_empty() or count() < 1 or days_between(last, today) != 2:
		return false
	SaveData.store("shield", "count", count() - 1)
	return true


static func days_between(from: String, to: String) -> int:
	var a := Time.get_unix_time_from_datetime_string(from + "T12:00:00")
	var b := Time.get_unix_time_from_datetime_string(to + "T12:00:00")
	return roundi((b - a) / 86400.0)
