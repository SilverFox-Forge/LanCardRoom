extends RefCounted
## The Garden Pass: a free seasonal reward track fed by XP. A season is one calendar month
## (key "YYYY-MM"). Every XP point you earn (ui/xp.gd add()) also fills the pass; each of the
## 20 tiers needs 100 pass XP. Tier rewards are free and claimed by hand, and unclaimed
## rewards stay until the season ends. Finishing the last tier makes the season "complete"
## (title "Garden Champion", see ui/titles.gd). Saved under pass/: xp_<season>, claimed_<season>
## (the highest tier claimed) and done (seasons completed).

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const Shield = preload("res://ui/streak_shield.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
const TIERS := 20
const XP_PER_TIER := 100
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]


static func season(today := "") -> String:
	if today.is_empty():
		today = Time.get_date_string_from_system()
	return today.substr(0, 7)


static func season_name(today := "") -> String:
	var key := season(today)
	return "%s Garden Pass" % MONTHS[clampi(int(key.substr(5, 2)) - 1, 0, 11)]


static func xp(today := "") -> int:
	return int(SaveData.value("pass", "xp_" + season(today), 0))


static func add_xp(amount: int, today := "") -> void:
	if amount > 0:
		SaveData.store("pass", "xp_" + season(today), xp(today) + amount)


## Tiers reached (0-20).
static func tier(today := "") -> int:
	return mini(TIERS, int(xp(today) / float(XP_PER_TIER)))


static func claimed(today := "") -> int:
	return int(SaveData.value("pass", "claimed_" + season(today), 0))


## Tiers reached but not yet claimed.
static func claimable(today := "") -> int:
	return maxi(0, tier(today) - claimed(today))


static func seasons_done() -> int:
	return int(SaveData.value("pass", "done", 0))


## What a tier gives: {coins, booster, packs, shield}.
static func reward_for(at: int) -> Dictionary:
	var reward := {"coins": 30 + 6 * at, "booster": "", "packs": 0, "shield": 0}
	if at % 5 == 0:
		match floori(at / 5.0):
			1:
				reward.booster = "peek"
			2:
				reward.shield = 1
			3:
				reward.booster = "swap"
			4:
				reward.packs = 1
				reward.coins = 300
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


## Claim every tier reached so far. Returns the tiers paid (in order).
static func claim_all(today := "") -> Array[int]:
	var paid: Array[int] = []
	var key := season(today)
	var from := claimed(today)
	for at in range(from + 1, tier(today) + 1):
		var reward := reward_for(at)
		Coins.add(int(reward.coins))
		if reward.booster != "":
			Boosters.add(reward.booster)
		if int(reward.packs) > 0:
			load("res://ui/packs.gd").add_free(int(reward.packs))
		if int(reward.shield) > 0:
			Shield.add()
		paid.append(at)
		SaveData.store("pass", "claimed_" + key, at)
		if at == TIERS:
			SaveData.store("pass", "done", seasons_done() + 1)
	return paid
