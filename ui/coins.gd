extends RefCounted
## Coins: earned by finishing games, spent in the shop. Saved as coins/balance.
## Every finished round reaches Profile.record_game, which calls reward_round here,
## so all games pay out from one place.

const SaveData = preload("res://ui/save_data.gd")
const ICON := "💰"
## Coins for a finished round by mode: [won or safe, lost].
const PAYOUT := {"solo": [10, 2], "daily": [25, 5], "lan": [8, 3], "eights": [15, 3], "fish": [15, 3], "murlan": [15, 3], "blackjack": [0, 0]}
## Blackjack is played with real coins, so a finished hand pays no extra reward (XP and
## missions still count). Winnings and losses are settled by games/blackjack/bj_wallet.gd.
## A small once-a-day top-up for a player who cannot cover a minimum bet.
const BAILOUT := 100


static func balance() -> int:
	return int(SaveData.value("coins", "balance", 0))


static func add(amount: int) -> void:
	SaveData.store("coins", "balance", maxi(0, balance() + amount))


## Take coins for a purchase. Returns false when there are not enough.
static func spend(amount: int) -> bool:
	if amount < 0 or amount > balance():
		return false
	add(-amount)
	return true


static func text(amount: int) -> String:
	return "%s %d" % [ICON, amount]


## May this player claim today's top-up? Only when the balance cannot cover min_bet.
static func bailout_available(min_bet: int) -> bool:
	return balance() < min_bet and String(SaveData.value("coins", "bailout_day", "")) != Time.get_date_string_from_system()


## Claim the top-up: returns the coins added, or 0 when it is not available (once per local day).
static func claim_bailout(min_bet: int) -> int:
	if not bailout_available(min_bet):
		return 0
	SaveData.store("coins", "bailout_day", Time.get_date_string_from_system())
	add(BAILOUT)
	return BAILOUT


## Pay for one finished round, add weekly league points and show a toast.
## The daily challenge pays its big reward once per day; replays pay like solo.
static func reward_round(mode: String, won: bool) -> int:
	var key := mode
	if mode == "daily":
		var today := Time.get_date_string_from_system()
		if String(SaveData.value("coins", "daily_paid", "")) == today:
			key = "solo"
		else:
			SaveData.store("coins", "daily_paid", today)
	var pay: Array = PAYOUT.get(key, [5, 1])
	var amount: int = pay[0] if won else pay[1]
	add(amount)
	load("res://games/league/league.gd").add_result(won)
	var candy: int = load("res://ui/event.gd").earn(won)
	var extra := "  ·  +%d 🍬" % candy if candy > 0 else ""
	var xp: int = load("res://ui/xp.gd").round_xp(won)
	load("res://ui/xp.gd").add(xp)
	load("res://ui/missions.gd").note_game(mode, won)
	var gain := "+%d %s  ·  " % [amount, ICON] if amount > 0 else ""
	_toast("%s+%d XP  ·  +%d league pts%s" % [gain, xp, 3 if won else 1, extra])
	return amount


static func _toast(message: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var toast := tree.root.get_node_or_null("Toast") if tree != null else null
	if toast != null:
		toast.say(message)
