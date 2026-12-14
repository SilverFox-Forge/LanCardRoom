extends RefCounted
## The level-up popup: a badge, the new level and what it paid. Shown on the main menu
## (and after missions or the wheel) for every level reached since the last time.

const Style = preload("res://ui/style.gd")
const Xp = preload("res://ui/xp.gd")


static func popup(parent: Control, on_closed := Callable()) -> Control:
	var levels := Xp.pending_levels()
	Xp.clear_pending()
	var shade := ColorRect.new()
	shade.name = "LevelUp"
	shade.color = Style.SHADE
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.glow(Style.PANEL, Style.GOLD, 18, Color(0.97, 0.78, 0.48, 0.5), 14))
	panel.custom_minimum_size.x = 340
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	margin.add_child(body)
	body.add_child(_centered(Style.label("Level up!", 28, Style.GOLD)))
	var top_level: int = levels.back() if not levels.is_empty() else Xp.level()
	var badge := Xp.badge(top_level, 96.0)
	var badge_row := CenterContainer.new()
	badge_row.custom_minimum_size.y = 104
	badge_row.add_child(badge)
	body.add_child(badge_row)
	if levels.size() > 3:
		body.add_child(_centered(Style.label("%d levels at once! Latest rewards:" % levels.size(), 14, Style.SOFT_GOLD)))
	for at: int in levels.slice(maxi(0, levels.size() - 3)):
		var head := _centered(Style.label("Level %d" % at, 18, Style.CREAM))
		body.add_child(head)
		for line in Xp.reward_text(Xp.reward_for(at)):
			body.add_child(_centered(Style.label(line, 16, Style.SAFE)))
	var button := Style.button("Great!", func() -> void: pass, true)
	button.custom_minimum_size = Vector2(0, 48)
	body.add_child(button)
	button.pressed.connect(func() -> void:
		shade.queue_free()
		if on_closed.is_valid():
			on_closed.call())
	badge.pivot_offset = badge.size * 0.5
	badge.scale = Vector2(0.2, 0.2)
	var tween := badge.create_tween()
	tween.tween_property(badge, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("unlock")
	button.grab_focus()
	return shade


static func _centered(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
