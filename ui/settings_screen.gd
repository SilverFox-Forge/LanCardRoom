extends Control
## Settings: profile, card back, sound, bot speed, stats and progress reset.

const Profile = preload("res://ui/profile.gd")
const Style = preload("res://ui/style.gd")
const SaveData = preload("res://ui/save_data.gd")
const AvatarPicker = preload("res://ui/avatar_picker.gd")
const Sections = preload("res://ui/settings_sections.gd")
const Themes = preload("res://ui/themes.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Solo = preload("res://games/old_maid/solo_round.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const MENU := "res://main_menu.tscn"
const TouchScroll = preload("res://ui/touch_scroll.gd")
const MODES := [["All", ""], ["Solo", "solo"], ["Daily", "daily"], ["LAN", "lan"], ["Eights", "eights"], ["Fish", "fish"], ["Murlan", "murlan"]]
const STAT_ROWS := [["Games played", "games"], ["Times safe", "safe"], ["Kept the Joker", "joker"], ["First out", "first"]]

var _body := VBoxContainer.new()
var _name: LineEdit
var _backs := HBoxContainer.new()
var _stats := GridContainer.new()
var _themes := HBoxContainer.new()
var _badges := VBoxContainer.new()
var _mode := ""
var _tabs: Array[Button] = []
var _dialog := ColorRect.new()


func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.07, 0.13, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 8)
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 14
	frame.offset_right = -14
	frame.offset_top = 10
	frame.offset_bottom = -10
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	frame.add_child(top)
	var back := Style.button("‹ Back", _back)
	back.custom_minimum_size = Vector2(110, 46)
	top.add_child(back)
	var title := Style.label("Settings", 28)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	TouchScroll.attach(scroll)
	var center := HBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var pad_left := Control.new()
	pad_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(pad_left)
	_body.custom_minimum_size.x = clampf(size.x - 28.0, 280.0, 640.0)
	_body.add_theme_constant_override("separation", 12)
	center.add_child(_body)
	var pad_right := Control.new()
	pad_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(pad_right)

	_build_profile()
	_build_card_backs()
	_build_themes()
	_build_options()
	_build_stats()
	_build_achievements()
	_build_reset()
	_build_dialog()


func _section(heading: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.SOFT_GOLD, 16, 14))
	_body.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(Style.label(heading, 20, Style.GOLD))
	return box


func _build_profile() -> void:
	var box := _section("Profile")
	_name = Style.field("Your name", 18)
	_name.text = Profile.display_name()
	_name.text_changed.connect(func(text: String) -> void:
		if not text.strip_edges().is_empty():
			Profile.set_display_name(text))
	_name.text_submitted.connect(func(_text: String) -> void: _name.release_focus())
	_name.focus_exited.connect(func() -> void: _name.text = Profile.display_name())
	box.add_child(_name)
	var picker := AvatarPicker.new()
	picker.setup(Profile.face(), 52.0)
	picker.picked.connect(func(face: int) -> void:
		Profile.set_face(face)
		_tap())
	box.add_child(picker)


func _build_card_backs() -> void:
	var box := _section("Card back")
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 148
	box.add_child(scroll)
	TouchScroll.attach(scroll, false)
	_backs.add_theme_constant_override("separation", 12)
	scroll.add_child(_backs)
	_fill_backs()
	box.add_child(Style.label("Earn %d stars in the Garden Journey to unlock each new back, or buy one in the Shop." % CardArt.STARS_PER_BACK, 13, Style.SOFT_GOLD))


func _fill_backs() -> void:
	for child in _backs.get_children():
		child.queue_free()
	var chosen := CardArt.chosen_back()
	for index in range(CardArt.total_backs()):
		var open := CardArt.owns_back(index)
		var item := VBoxContainer.new()
		item.add_theme_constant_override("separation", 3)
		_backs.add_child(item)
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(80, 112)
		item.add_child(slot)
		if index == chosen:
			var ring := Panel.new()
			ring.add_theme_stylebox_override("panel", Style.glow(Color(0, 0, 0, 0), Style.GOLD, 8, Style.GOLD, 8))
			ring.position = Vector2(6, 6)
			ring.size = Vector2(68, 100)
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(ring)
		var card := CardArt.back(Vector2(64, 96), index)
		card.position = Vector2(8, 8)
		card.modulate = Color.WHITE if open else Color(0.45, 0.45, 0.5)
		slot.add_child(card)
		if not open:
			var need := Style.label("🔒\n%s" % CardArt.lock_text(index), 14, Style.CREAM)
			need.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			need.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			need.position = Vector2(8, 8)
			need.size = Vector2(64, 96)
			need.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(need)
		var tap := Button.new()
		tap.flat = true
		tap.disabled = not open
		tap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tap.add_theme_stylebox_override("focus", Style.focus_ring(10))
		tap.pressed.connect(_choose_back.bind(index))
		slot.add_child(tap)
		var caption := Style.label(CardArt.BACK_NAMES[index] if index < CardArt.BACK_NAMES.size() else "Back %d" % (index + 1), 13, Style.CREAM if open else Style.SOFT_GOLD)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.add_child(caption)


func _choose_back(index: int) -> void:
	SaveData.store("prefs", "card_back", index)
	_tap()
	_fill_backs()


func _build_themes() -> void:
	var box := _section("Table theme")
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 128
	box.add_child(scroll)
	TouchScroll.attach(scroll, false)
	_themes.add_theme_constant_override("separation", 10)
	scroll.add_child(_themes)
	Sections.fill_themes(_themes, _choose_theme)
	box.add_child(Style.label("Earn %d stars in the Garden Journey to unlock each new table." % Themes.STARS_PER_THEME, 13, Style.SOFT_GOLD))


func _choose_theme(index: int) -> void:
	Themes.choose(index)
	_tap()
	Sections.fill_themes(_themes, _choose_theme)
	Sections.fill_achievements(_badges, _body.custom_minimum_size.x)


func _build_achievements() -> void:
	var box := _section("Achievements")
	box.add_child(_badges)
	Sections.fill_achievements(_badges, _body.custom_minimum_size.x)


func _build_options() -> void:
	var box := _section("Sound and play")
	box.add_child(_toggle_row("Sound", Sfx.sound_on(), func(on: bool) -> void: Sfx.set_sound(on)))
	box.add_child(_toggle_row("Vibration", Sfx.vibration_on(), func(on: bool) -> void: Sfx.set_vibration(on)))
	box.add_child(_toggle_row("Music", Music.is_on(), func(on: bool) -> void: Music.set_on(on)))
	box.add_child(_volume_row())
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Style.label("Bot speed", 18)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var speed := Style.button(Solo.SPEEDS[Solo.speed()], Callable())
	speed.custom_minimum_size = Vector2(140, 46)
	speed.pressed.connect(func() -> void:
		Solo.set_speed(Solo.speed() + 1)
		speed.text = Solo.SPEEDS[Solo.speed()]
		_tap())
	row.add_child(speed)
	var skill_row := HBoxContainer.new()
	box.add_child(skill_row)
	var skill_label := Style.label("Bot difficulty", 18)
	skill_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skill_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skill_label.tooltip_text = "Old Maid and Crazy Eights. The daily challenge is always Normal."
	skill_row.add_child(skill_label)
	var skill := Style.button(Difficulty.current_name(), Callable())
	skill.custom_minimum_size = Vector2(140, 46)
	skill.pressed.connect(func() -> void:
		Difficulty.set_current(Difficulty.current() + 1)
		skill.text = Difficulty.current_name()
		_tap())
	skill_row.add_child(skill)


func _volume_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Style.label("Music volume", 18)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = Music.volume()
	slider.custom_minimum_size = Vector2(140, 46)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(value: float) -> void: Music.set_volume(value))
	row.add_child(slider)
	return row


func _toggle_row(text: String, on: bool, apply: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Style.label(text, 18)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var button := Style.button("", Callable())
	button.toggle_mode = true
	button.button_pressed = on
	button.text = "On" if on else "Off"
	button.custom_minimum_size = Vector2(140, 46)
	var on_style := Style.trim(Color("#286981"), Style.GOLD, 10)
	button.add_theme_stylebox_override("pressed", on_style)
	button.add_theme_stylebox_override("hover_pressed", on_style)
	button.toggled.connect(func(pressed: bool) -> void:
		button.text = "On" if pressed else "Off"
		apply.call(pressed)
		_tap())
	row.add_child(button)
	return row


func _build_stats() -> void:
	var box := _section("Stats")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	var group := ButtonGroup.new()
	for entry: Array in MODES:
		var tab := Style.button(entry[0], Callable())
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = entry[1] == _mode
		tab.custom_minimum_size = Vector2(0, 44)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(func() -> void:
			_mode = entry[1]
			_fill_stats())
		var on_style := Style.trim(Color("#286981"), Style.GOLD, 10)
		tab.add_theme_stylebox_override("pressed", on_style)
		tab.add_theme_stylebox_override("hover_pressed", on_style)
		tabs.add_child(tab)
		_tabs.append(tab)
	_stats.columns = 2
	_stats.add_theme_constant_override("h_separation", 16)
	box.add_child(_stats)
	_fill_stats()


func _fill_stats() -> void:
	for child in _stats.get_children():
		child.free()
	var data := Profile.stats(_mode)
	for row: Array in STAT_ROWS:
		var name_label := Style.label(row[0], 17)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stats.add_child(name_label)
		var value := Style.label(str(data[row[1]]), 17, Style.GOLD)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_stats.add_child(value)
	var games: int = data.games
	var percent := Style.label("Safe rate", 17)
	percent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats.add_child(percent)
	var rate := Style.label("%d%%" % roundi(100.0 * int(data.safe) / games) if games > 0 else "–", 17, Style.SAFE)
	rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats.add_child(rate)


func _build_reset() -> void:
	var box := _section("Progress")
	var note := Style.label("Clears Garden Journey levels, stats and the daily streak. Your name, face and settings stay.", 14, Style.CREAM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	var reset := Style.danger_button("Reset progress", func() -> void: _dialog.show())
	reset.custom_minimum_size = Vector2(0, 48)
	box.add_child(reset)


func _build_dialog() -> void:
	_dialog.color = Color(0.015, 0.06, 0.12, 0.75)
	_dialog.hide()
	add_child(_dialog)
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_dialog.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.DANGER, 18, 18))
	panel.custom_minimum_size.x = minf(380.0, maxf(260.0, size.x - 40.0))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var heading := Style.label("Reset progress?", 24)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	var text := Style.label("Levels, stars, stats and daily streak will be erased. This cannot be undone.", 16, Style.CREAM)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)
	var cancel := Style.button("Cancel", _dialog.hide)
	cancel.custom_minimum_size = Vector2(120, 48)
	actions.add_child(cancel)
	var confirm := Style.danger_button("Erase", _do_reset)
	confirm.custom_minimum_size = Vector2(120, 48)
	actions.add_child(confirm)


func _do_reset() -> void:
	SaveData.reset_progress()
	_dialog.hide()
	_fill_stats()
	_fill_backs()
	Sections.fill_themes(_themes, _choose_theme)


func _tap() -> void:
	Sfx.play("tap")
	Sfx.buzz(15)


func _back() -> void:
	get_tree().change_scene_to_file(MENU)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _dialog.visible:
			_dialog.hide()
		else:
			_back()
