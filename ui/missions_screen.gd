extends Control
## The missions page: today's three missions with progress and Claim buttons, the mission
## chest and the 7-day streak.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")
const Frame = preload("res://ui/page_frame.gd")
const Missions = preload("res://ui/missions.gd")
const Xp = preload("res://ui/xp.gd")
const BACK := "res://ui/rewards_screen.tscn"
const CHEST_ART := "res://assets/shop2/mission_chest.png"

var _body: VBoxContainer
var _coins: Label


func _ready() -> void:
	var frame := Frame.build(self, "Daily missions", func() -> void: get_tree().change_scene_to_file(BACK))
	_body = frame.body
	_coins = frame.coins
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	var box := Frame.section(_body, "Today", "New missions every day. Claim each one, then open the chest.")
	for mission in Missions.today_list():
		box.add_child(_row(mission))
	_build_chest()
	_build_streak()


func _row(mission: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var border := Style.SAFE if mission.claimed else Style.TEAL_EDGE
	panel.add_theme_stylebox_override("panel", Style.trim(Color(0.05, 0.1, 0.18, 0.9), border, 12, 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	row.add_child(info)
	var title := Style.label(mission.text, 17)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(title)
	var bar := ProgressBar.new()
	bar.max_value = mission.target
	bar.value = mission.progress
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	bar.add_theme_stylebox_override("background", Style.trim(Color("#0b1626"), Style.TEAL_EDGE, 6, 0))
	bar.add_theme_stylebox_override("fill", Style.trim(Style.GOLD, Style.GOLD, 6, 0))
	info.add_child(bar)
	info.add_child(Style.label("%d / %d    %s  +%d XP" % [mission.progress, mission.target, Coins.text(int(mission.coins)), int(mission.xp)], 13, Style.SOFT_GOLD))
	var button: Button
	if mission.claimed:
		button = Style.button("✓ Claimed", Callable())
		button.disabled = true
	else:
		button = Style.button("Claim", _claim.bind(int(mission.index)), true)
		button.disabled = not mission.done
	button.custom_minimum_size = Vector2(110, 46)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(button)
	return panel


func _build_chest() -> void:
	var box := Frame.section(_body, "Mission chest", "Claim all three missions to open it.")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var art: Control
	if ResourceLoader.exists(CHEST_ART):
		var picture := TextureRect.new()
		picture.texture = load(CHEST_ART)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = Vector2(84, 84)
		art = picture
	else:
		art = Style.label("🎁", 56)
	if not Missions.chest_ready() and not Missions.chest_opened():
		art.modulate = Color(0.6, 0.6, 0.7)
	row.add_child(art)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	info.add_child(Style.label("%s  +%d XP" % [Coins.text(Missions.CHEST_COINS), Missions.CHEST_XP], 18, Style.GOLD))
	var button: Button
	if Missions.chest_opened():
		button = Style.button("✓ Opened today", Callable())
		button.disabled = true
	else:
		button = Style.button("Open chest", _open_chest, true)
		button.disabled = not Missions.chest_ready()
	button.custom_minimum_size = Vector2(0, 46)
	info.add_child(button)


func _build_streak() -> void:
	var run := Missions.streak_now()
	var box := Frame.section(_body, "7 days of missions", "Open the chest %d days in a row for %s and a free mystery pack." % [Missions.STREAK_DAYS, Coins.text(Missions.STREAK_COINS)])
	var dots := HBoxContainer.new()
	dots.add_theme_constant_override("separation", 8)
	box.add_child(dots)
	var filled := run % Missions.STREAK_DAYS if run % Missions.STREAK_DAYS != 0 or run == 0 else Missions.STREAK_DAYS
	for day in range(Missions.STREAK_DAYS):
		var dot := Style.label("●" if day < filled else "○", 26, Style.GOLD if day < filled else Style.TEAL_EDGE)
		dots.add_child(dot)
	box.add_child(Style.label("Streak: %d day%s" % [run, "" if run == 1 else "s"], 15, Style.CREAM))


func _claim(index: int) -> void:
	var reward := Missions.claim(index)
	if reward.is_empty():
		return
	Sfx.play("unlock")
	_build()
	Xp.popup_if_pending(self)


func _open_chest() -> void:
	var reward := Missions.claim_chest()
	if reward.is_empty():
		return
	Sfx.play("unlock")
	var text := "+%d coins  ·  +%d XP" % [int(reward.coins), int(reward.xp)]
	if int(reward.bonus) > 0:
		text += "\n7-day streak: +%d coins and a mystery pack!" % int(reward.bonus)
	Toast.say(text)
	_build()
	Xp.popup_if_pending(self)
