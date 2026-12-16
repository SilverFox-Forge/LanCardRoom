extends RefCounted
## A gift chest once per calendar day when the main menu opens.
## Saved under chest/: last (date opened) and streak (days in a row).

const Style = preload("res://ui/style.gd")
const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
const STREAK_BONUS := 10
const MAX_BONUS := 50


static func available() -> bool:
	return String(SaveData.value("chest", "last", "")) != _today()


## Days in a row the chest was opened, counting today once opened.
static func streak() -> int:
	return int(SaveData.value("chest", "streak", 0))


## Open today's chest and store the reward. Returns {"coins", "booster", "streak"}.
static func claim() -> Dictionary:
	if not available():
		return {}
	var last := String(SaveData.value("chest", "last", ""))
	# A streak shield saves the streak after exactly one missed day.
	var run := streak() + 1 if last == _yesterday() or load("res://ui/streak_shield.gd").rescue(last, _today()) else 1
	SaveData.store("chest", "last", _today())
	SaveData.store("chest", "streak", run)
	var reward := {"coins": randi_range(20, 60) + mini(STREAK_BONUS * (run - 1), MAX_BONUS), "booster": "", "streak": run}
	if randf() < 0.2:
		reward.booster = Boosters.KINDS.pick_random()
		Boosters.add(reward.booster)
	Coins.add(reward.coins)
	reward.candy = load("res://ui/event.gd").chest_bonus()
	return reward


## A dimmed popup with a chest to tap. on_closed runs after Collect.
static func popup(parent: Control, on_closed := Callable()) -> Control:
	var shade := ColorRect.new()
	shade.name = "DailyChest"
	shade.color = Style.SHADE
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 18, 20))
	panel.custom_minimum_size.x = 360
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	body.add_child(_centered(Style.label("Daily gift", 26)))
	var chest := _centered(Style.label("🎁", 72))
	body.add_child(chest)
	var info := _centered(Style.label("Tap to open!", 17, Style.SOFT_GOLD))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(info)
	var button := Style.button("Open", func() -> void: pass, true)
	button.custom_minimum_size = Vector2(0, 50)
	body.add_child(button)
	button.pressed.connect(func() -> void:
		if button.text == "Collect":
			shade.queue_free()
			if on_closed.is_valid():
				on_closed.call()
			return
		button.disabled = true
		chest.pivot_offset = chest.size * 0.5
		var shake := chest.create_tween()
		for step in range(6):
			shake.tween_property(chest, "rotation_degrees", 12.0 if step % 2 == 0 else -12.0, 0.08)
		shake.tween_property(chest, "rotation_degrees", 0.0, 0.08)
		shake.tween_callback(func() -> void:
			var reward := claim()
			chest.text = "✨💰✨"
			var lines := ["+%d coins" % int(reward.get("coins", 0))]
			if String(reward.get("booster", "")) != "":
				lines.append(Boosters.gift_text(reward.booster) + " booster")
			if int(reward.get("candy", 0)) > 0:
				lines.append("+%d 🍬 candy canes" % int(reward.candy))
			lines.append("Day %d in a row 🔥" % int(reward.get("streak", 1)))
			info.text = "\n".join(lines)
			info.add_theme_color_override("font_color", Style.SAFE)
			Sfx.play("unlock")
			button.text = "Collect"
			button.disabled = false
			button.grab_focus())
		)
	button.grab_focus()
	return shade


static func _centered(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


static func _today() -> String:
	return Time.get_date_string_from_system()


static func _yesterday() -> String:
	var unix := Time.get_unix_time_from_datetime_string(_today() + "T12:00:00") - 86400
	return Time.get_date_string_from_unix_time(unix)
