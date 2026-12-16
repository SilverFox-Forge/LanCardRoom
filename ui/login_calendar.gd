extends RefCounted
## The login calendar: a 28-day cycle with a reward for each day, claimed once per local day.
## Rewards grow over the cycle; days 7, 14, 21 and 28 are the big ones (booster, free mystery
## pack, streak shield). Miss a day and the cycle starts over, unless a streak shield saves it
## (ui/streak_shield.gd, used automatically when exactly one day was missed). After day 28 the
## calendar starts again at day 1. Saved under calendar/: day (days claimed in this cycle),
## last (date of the last claim) and total (claims ever).

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const Shield = preload("res://ui/streak_shield.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
const DAYS := 28


## What day n (1-28) gives: {coins, booster, packs, shield}.
static func reward_for(day: int) -> Dictionary:
	var reward := {"coins": 20 + 5 * day, "booster": "", "packs": 0, "shield": 0}
	match day:
		7:
			reward.booster = "peek"
			reward.coins = 100
		14:
			reward.packs = 1
			reward.coins = 150
		21:
			reward.booster = "swap"
			reward.shield = 1
			reward.coins = 200
		28:
			reward.packs = 1
			reward.shield = 1
			reward.coins = 400
	return reward


static func reward_text(reward: Dictionary) -> String:
	var parts: Array[String] = ["%d coins" % int(reward.coins)]
	if reward.booster != "":
		parts.append(Boosters.gift_text(reward.booster))
	if int(reward.packs) > 0:
		parts.append("%d free pack" % int(reward.packs))
	if int(reward.shield) > 0:
		parts.append("%d streak shield" % int(reward.shield))
	return " + ".join(parts)


## Days claimed in the cycle as it stands today: 0 if the run was broken.
static func day(today := "") -> int:
	if today.is_empty():
		today = Time.get_date_string_from_system()
	var last := String(SaveData.value("calendar", "last", ""))
	var claimed := int(SaveData.value("calendar", "day", 0))
	if last.is_empty() or claimed <= 0:
		return 0
	var gap := Shield.days_between(last, today)
	if gap <= 1:
		return claimed
	if gap == 2 and Shield.count() > 0:
		return claimed  # a shield will save it on the next claim
	return 0


static func available(today := "") -> bool:
	if today.is_empty():
		today = Time.get_date_string_from_system()
	return String(SaveData.value("calendar", "last", "")) != today


## Today's day number (1-28) if claimed now.
static func next_day(today := "") -> int:
	return (day(today) % DAYS) + 1


static func total_claims() -> int:
	return int(SaveData.value("calendar", "total", 0))


## Claim today. Returns {day, reward, saved (a shield was used), reset} or {} when already claimed.
static func claim(today := "") -> Dictionary:
	if today.is_empty():
		today = Time.get_date_string_from_system()
	if not available(today):
		return {}
	var last := String(SaveData.value("calendar", "last", ""))
	var claimed := int(SaveData.value("calendar", "day", 0))
	var saved := false
	var run := 0
	if not last.is_empty() and claimed > 0:
		var gap := Shield.days_between(last, today)
		if gap <= 1:
			run = claimed
		elif Shield.rescue(last, today):
			run = claimed
			saved = true
	var number := (run % DAYS) + 1
	var reward := reward_for(number)
	SaveData.store("calendar", "day", number)
	SaveData.store("calendar", "last", today)
	SaveData.store("calendar", "total", total_claims() + 1)
	Coins.add(int(reward.coins))
	if reward.booster != "":
		Boosters.add(reward.booster)
	if int(reward.packs) > 0:
		load("res://ui/packs.gd").add_free(int(reward.packs))
	if int(reward.shield) > 0:
		Shield.add()
	return {"day": number, "reward": reward, "saved": saved, "reset": run == 0 and claimed > 0}
