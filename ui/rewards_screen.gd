extends Control
## The rewards hub: Missions, Lucky wheel, Daily gift and League in one place, each with a
## small summary and a red dot when something is waiting.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")
const Frame = preload("res://ui/page_frame.gd")
const Missions = preload("res://ui/missions.gd")
const LuckyWheel = preload("res://ui/lucky_wheel.gd")
const DailyChest = preload("res://ui/daily_chest.gd")
const League = preload("res://games/league/league.gd")
const Xp = preload("res://ui/xp.gd")
const Calendar = preload("res://ui/login_calendar.gd")
const Pass = preload("res://ui/garden_pass.gd")
const Parts = preload("res://ui/menu_parts.gd")
const MENU := "res://main_menu.tscn"

var _body: VBoxContainer
var _coins: Label


## True when any reward is waiting (for the red dot on the menu tile).
static func anything_waiting() -> bool:
	return Missions.claimable() > 0 or LuckyWheel.free_available() or DailyChest.available() \
		or int(League.pending().get("coins", 0)) > 0 or Calendar.available() or Pass.claimable() > 0


func _ready() -> void:
	var frame := Frame.build(self, "Rewards", func() -> void: get_tree().change_scene_to_file(MENU))
	_body = frame.body
	_coins = frame.coins
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	var box := Frame.section(_body, "Come back every day")
	var calendar_ready := Calendar.available()
	box.add_child(_entry("☀", "Login calendar", "Day %d reward ready!" % Calendar.next_day() if calendar_ready else "Claimed today · day %d of %d" % [Calendar.day(), Calendar.DAYS],
		calendar_ready, "res://ui/calendar_screen.tscn"))
	var pass_ready := Pass.claimable() > 0
	box.add_child(_entry("✨", "Garden Pass", "%d reward%s to claim!" % [Pass.claimable(), "" if Pass.claimable() == 1 else "s"] if pass_ready else "Tier %d of %d" % [Pass.tier(), Pass.TIERS],
		pass_ready, "res://ui/pass_screen.tscn"))
	var done := 0
	for mission in Missions.today_list():
		if mission.claimed:
			done += 1
	var missions_sub := "%d of %d done today" % [done, Missions.COUNT]
	if Missions.claimable() > 0:
		missions_sub = "%d reward%s to claim!" % [Missions.claimable(), "" if Missions.claimable() == 1 else "s"]
	box.add_child(_entry("📋", "Missions", missions_sub, Missions.claimable() > 0, "res://ui/missions_screen.tscn"))
	box.add_child(_entry("🎡", "Lucky wheel", "Free spin ready!" if LuckyWheel.free_available() else "Spin again for %d coins" % LuckyWheel.SPIN_COST,
		LuckyWheel.free_available(), "res://ui/wheel_screen.tscn"))
	var gift := DailyChest.available()
	box.add_child(_entry("🎁", "Daily gift", "Ready to open!" if gift else "Opened today · streak %d" % DailyChest.streak(), gift, ""))
	var prize := int(League.pending().get("coins", 0)) > 0
	box.add_child(_entry("🏆", "League", "Prize waiting!" if prize else "Rank #%d this week" % League.your_rank(League.standings()), prize,
		"res://games/league/league_screen.tscn"))


func _entry(icon: String, title: String, sub: String, dot: bool, scene: String) -> Button:
	var tile := Parts.tile(icon, title, sub, _open.bind(scene), dot)
	tile.custom_minimum_size = Vector2(0, 70)
	Parts.set_dot(tile, dot)
	return tile


func _open(scene: String) -> void:
	if scene.is_empty():
		DailyChest.popup(self, func() -> void:
			_build()
			Xp.popup_if_pending(self))
	else:
		get_tree().change_scene_to_file(scene)
