extends RefCounted
## The weekly bot league: you and 8 rivals, new rivals every Monday.
## You score league points for every finished game (win 3, otherwise 1).
## Rivals score from a seed per week, bot and day, so the table moves during the
## week the same way every time it is opened. Saved under league/.

const SaveData = preload("res://ui/save_data.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Profile = preload("res://ui/profile.gd")
const Coins = preload("res://ui/coins.gd")
const RIVALS := 8
const DAY := 86400
## Coins for finishing places 1 to 5 when a week ends.
const REWARDS := [300, 150, 150, 60, 60]


## The Monday that starts the week, as YYYY-MM-DD in local time.
static func week_id() -> String:
	var now := Time.get_datetime_dict_from_system()
	var noon := Time.get_unix_time_from_datetime_string(Time.get_date_string_from_system() + "T12:00:00")
	return Time.get_date_string_from_unix_time(noon - _days_since_monday(now) * DAY)


## Days since Monday 00:00, with the time of day as a fraction.
static func days_into_week() -> float:
	var now := Time.get_datetime_dict_from_system()
	return _days_since_monday(now) + (now.hour * 3600 + now.minute * 60) / float(DAY)


static func days_left() -> int:
	return 7 - floori(days_into_week())


## This week's rivals: {name, face, skill}, picked from a seed every player shares.
static func rivals(week: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("lan-card-room-league-" + week)
	var pool: Array = Bots.available().duplicate()
	var picked := []
	while picked.size() < mini(RIVALS, pool.size()):
		var bot: String = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		picked.append({"name": bot, "face": Bots.face(bot), "skill": rng.randf_range(0.5, 1.5)})
	return picked


static func bot_points(week: String, rival: Dictionary, days: float) -> int:
	var total := 0.0
	for day in range(7):
		if day >= days:
			break
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s-%s-%d" % [week, rival.name, day])
		total += rng.randi_range(2, 14) * float(rival.skill) * clampf(days - day, 0.0, 1.0)
	return roundi(total)


static func your_points(week := "") -> int:
	if week.is_empty():
		week = week_id()
	return int(SaveData.value("league", "points", 0)) if String(SaveData.value("league", "week", "")) == week else 0


## Everyone's points, best first: {name, face, points, you}. You stay above rivals you tie with.
static func standings(week := "", days := -1.0) -> Array:
	if week.is_empty():
		week = week_id()
	if days < 0.0:
		days = days_into_week()
	var rows := []
	for rival: Dictionary in rivals(week):
		rows.append({"name": rival.name, "face": rival.face, "points": bot_points(week, rival, days), "you": false})
	rows.append({"name": Profile.display_name(), "face": Profile.face(), "points": your_points(week), "you": true})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.points > b.points or (a.points == b.points and a.you and not b.you))
	return rows


static func your_rank(rows: Array) -> int:
	for index in range(rows.size()):
		if rows[index].you:
			return index + 1
	return rows.size()


static func add_result(won: bool) -> void:
	roll_over()
	SaveData.store("league", "points", your_points() + (3 if won else 1))


## When a new week has started, settle the old one: its reward waits to be claimed.
static func roll_over() -> void:
	var stored := String(SaveData.value("league", "week", ""))
	var current := week_id()
	if stored == current:
		return
	if not stored.is_empty() and your_points(stored) > 0:
		var rank := your_rank(standings(stored, 7.0))
		var coins: int = REWARDS[rank - 1] if rank <= REWARDS.size() else 0
		SaveData.store("league", "reward_rank", rank)
		SaveData.store("league", "reward_coins", coins)
	SaveData.store("league", "week", current)
	SaveData.store("league", "points", 0)


## The settled week's result, or {} when nothing waits: {rank, coins}.
static func pending() -> Dictionary:
	if int(SaveData.value("league", "reward_rank", 0)) == 0:
		return {}
	return {"rank": int(SaveData.value("league", "reward_rank", 0)), "coins": int(SaveData.value("league", "reward_coins", 0))}


static func claim() -> int:
	var result := pending()
	if result.is_empty():
		return 0
	Coins.add(result.coins)
	SaveData.store("league", "reward_rank", 0)
	SaveData.store("league", "reward_coins", 0)
	return result.coins


static func _days_since_monday(now: Dictionary) -> int:
	return (int(now.weekday) + 6) % 7
