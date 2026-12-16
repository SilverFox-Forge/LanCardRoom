extends Control
## The login calendar page: 28 days in a grid, today's reward with a Claim button, and your
## streak shields. See ui/login_calendar.gd.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")
const Frame = preload("res://ui/page_frame.gd")
const Calendar = preload("res://ui/login_calendar.gd")
const Shield = preload("res://ui/streak_shield.gd")
const BACK := "res://ui/rewards_screen.tscn"

var _body: VBoxContainer
var _coins: Label


func _ready() -> void:
	var frame := Frame.build(self, "Login calendar", func() -> void: get_tree().change_scene_to_file(BACK))
	_body = frame.body
	_coins = frame.coins
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	var next := Calendar.next_day()
	var ready := Calendar.available()
	var box := Frame.section(_body, "Day %d" % next, "Come back every day. Miss a day and the calendar starts over, unless a streak shield saves it.")
	box.add_child(Style.label("Today: " + Calendar.reward_text(Calendar.reward_for(next)), 18, Style.CREAM))
	var claim := Style.button("Claim today's reward" if ready else "✓ Claimed today", _claim, true)
	claim.disabled = not ready
	claim.custom_minimum_size = Vector2(0, 50)
	box.add_child(claim)
	box.add_child(Style.label("🔥 Streak shields: %d / %d" % [Shield.count(), Shield.MAX], 16, Style.GOLD))
	var grid_box := Frame.section(_body, "28 days")
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid_box.add_child(grid)
	var done := Calendar.day() if not ready else Calendar.day()
	for day in range(1, Calendar.DAYS + 1):
		grid.add_child(_cell(day, done, next, ready))


func _cell(day: int, done: int, next: int, ready: bool) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var claimed := day <= done and not (ready and day == next)
	var is_next := ready and day == next
	var edge := Style.SAFE if claimed else (Style.GOLD if is_next else Style.TEAL_EDGE)
	panel.add_theme_stylebox_override("panel", Style.trim(Color(0.05, 0.1, 0.18, 0.9), edge, 10, 6))
	var big := Calendar.reward_for(day)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	panel.add_child(box)
	var number := Style.label(str(day), 13, Style.SOFT_GOLD)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(number)
	var icon := "✓" if claimed else ("🎁" if day % 7 == 0 else "💰")
	var mark := Style.label(icon, 20)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(mark)
	var coin := Style.label(str(int(big.coins)), 12, Style.CREAM)
	coin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(coin)
	panel.tooltip_text = Calendar.reward_text(big)
	return panel


func _claim() -> void:
	var result := Calendar.claim()
	if result.is_empty():
		return
	Sfx.play("unlock")
	var text := "Day %d: %s" % [int(result.day), Calendar.reward_text(result.reward)]
	if result.saved:
		text += "\n🔥 A streak shield saved your calendar!"
	elif result.reset:
		text += "\nThe calendar started over."
	Toast.say(text)
	_build()
