extends Control
## Winding path of solo levels. Each level unlocks when the previous one earns a star.

signal level_chosen(level: int)
signal quick_play(bots: int)
signal back_pressed
signal daily_chosen

const Levels = preload("res://games/old_maid/levels.gd")
const Solo = preload("res://games/old_maid/solo_round.gd")
const SaveData = preload("res://ui/save_data.gd")
const Style = preload("res://ui/style.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const Daily = preload("res://games/old_maid/daily.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const STEP := 132.0
const NODE := 74.0
const LOCKED := Color("#4b5a68")

var _scroll := ScrollContainer.new()
var _path := Control.new()
var _stars_label: Label
var _speed: Button
var _skill: Button
var _bots := 3
var _bots_label: Label
var _card := ColorRect.new()
var _daily: Button
var _gift: Label


func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.07, 0.13, 0.35)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 14
	top.offset_right = -14
	top.offset_top = 12
	top.offset_bottom = 58
	var back := Style.button("Menu", func() -> void: back_pressed.emit())
	back.custom_minimum_size = Vector2(88, 44)
	top.add_child(back)
	var title := Style.label("Garden Journey", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", Color("#0b1a2c"))
	title.add_theme_constant_override("outline_size", 6)
	top.add_child(title)
	_stars_label = Style.label("", 18, Style.GOLD)
	var stars_box := PanelContainer.new()
	stars_box.add_theme_stylebox_override("panel", Style.trim(Style.INK, Style.GOLD, 12, 9))
	stars_box.add_child(_stars_label)
	top.add_child(stars_box)
	_speed = Style.button("", _cycle_speed)
	_speed.custom_minimum_size = Vector2(150, 44)
	_speed.tooltip_text = "How quickly the bots take their turns"
	top.add_child(_speed)
	_skill = Style.button("", _cycle_skill)
	_skill.custom_minimum_size = Vector2(110, 44)
	_skill.tooltip_text = "Bot difficulty (the daily challenge is always Normal)"
	top.add_child(_skill)
	var sound := Style.button("", func() -> void: pass)
	sound.custom_minimum_size = Vector2(52, 44)
	sound.tooltip_text = "Sound and vibration"
	sound.text = "🔊" if Sfx.sound_on() else "🔇"
	sound.pressed.connect(func() -> void:
		Sfx.set_sound(not Sfx.sound_on())
		sound.text = "🔊" if Sfx.sound_on() else "🔇"
		Sfx.play("tap"))
	top.add_child(sound)

	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.offset_top = 64
	_scroll.offset_bottom = -70
	_path.draw.connect(_draw_path)
	_scroll.add_child(_path)
	_add_quick_play()

	_card.color = Style.SHADE
	add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.hide()
	resized.connect(refresh)
	refresh()


func refresh() -> void:
	_stars_label.text = "★ %d / %d" % [SaveData.total_stars(), Levels.count() * 3]
	_speed.text = "Bots: %s" % Solo.SPEEDS[Solo.speed()]
	_skill.text = "🎯 %s" % Difficulty.current_name()
	_refresh_extras()
	for child in _path.get_children():
		child.queue_free()
	var height := maxf(_scroll.size.y, 200.0)
	_path.custom_minimum_size = Vector2(Levels.count() * STEP + STEP, height)
	var current := SaveData.next_level(Levels.count())
	for level in range(1, Levels.count() + 1):
		_add_node(level, _node_center(level, height), level == current)
	for world in range(Levels.WORLDS.size()):
		var world_sign := Style.label(Levels.WORLDS[world], 17, Style.CREAM)
		world_sign.add_theme_color_override("font_outline_color", Color("#0b1a2c"))
		world_sign.add_theme_constant_override("outline_size", 5)
		world_sign.position = Vector2(STEP * 0.55 + world * 5 * STEP, 6)
		_path.add_child(world_sign)
	_path.queue_redraw()
	_scroll_to.call_deferred(current)


func _node_center(level: int, height: float) -> Vector2:
	var wave := sin(level * 1.15) * (height * 0.17)
	return Vector2(STEP * 0.5 + (level - 1) * STEP + 30, height * 0.56 + wave)


func _draw_path() -> void:
	var height := _path.custom_minimum_size.y
	for level in range(1, Levels.count()):
		var from := _node_center(level, height)
		var to := _node_center(level + 1, height)
		var done := SaveData.stars(level) > 0
		var color := Color(1.0, 0.86, 0.55, 0.95) if done else Color(1, 1, 1, 0.45)
		var dots := 9
		for step in range(1, dots):
			_path.draw_circle(from.lerp(to, step / float(dots)), 4.5 if done else 3.5, color)


func _add_node(level: int, center: Vector2, current: bool) -> void:
	var info := Levels.info(level)
	var open := Levels.is_unlocked(level)
	var earned := SaveData.stars(level)
	var final: bool = level == Levels.count()
	var diameter := NODE * (1.4 if final else (1.18 if info.boss else 1.0))
	var button := Button.new()
	button.text = str(level) if open else "🔒"
	button.disabled = not open
	button.focus_mode = Control.FOCUS_ALL if open else Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(diameter, diameter)
	button.size = Vector2(diameter, diameter)
	button.position = center - Vector2(diameter, diameter) * 0.5
	button.pivot_offset = Vector2(diameter, diameter) * 0.5
	button.add_theme_font_size_override("font_size", 28 if open else 22)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var fill := Color("#fac97d") if open else LOCKED
	if earned > 0:
		fill = Color("#7fd0a4")
	if info.boss and open:
		fill = Color("#f08aa0") if earned == 0 else fill
	var edge := Color("#fff3c4") if open else Color("#7f8c97")
	var halo := Color(1, 0.85, 0.4, 0.9) if current else Color(0, 0, 0, 0.35)
	var halo_size := 16 if current else 5
	if final and open:
		edge = Color("#ffd447")
		halo = Color(1.0, 0.7, 0.15, 0.95)
		halo_size = 26
	var radius := int(diameter / 2)
	button.add_theme_stylebox_override("normal", Style.glow(fill, edge, radius, halo, halo_size))
	button.add_theme_stylebox_override("hover", Style.glow(fill.lightened(0.15), Color.WHITE, radius, Color(1, 0.9, 0.5, 0.9), 14))
	button.add_theme_stylebox_override("pressed", Style.glow(fill.darkened(0.1), Color.WHITE, radius, Color(1, 0.9, 0.5, 0.9), 10))
	button.add_theme_stylebox_override("disabled", Style.glow(fill, edge, radius, Color(0, 0, 0, 0.3), 4))
	button.add_theme_stylebox_override("focus", Style.glow(Color(0, 0, 0, 0), Color.WHITE, radius, Color(0, 0, 0, 0), 0))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("#1a2630"))
	button.add_theme_color_override("font_disabled_color", Color("#c9d3da"))
	button.pressed.connect(_show_card.bind(level))
	_path.add_child(button)
	if current:
		var bounce := button.create_tween().set_loops()
		bounce.tween_property(button, "scale", Vector2(1.08, 1.08), 0.6).set_trans(Tween.TRANS_SINE)
		bounce.tween_property(button, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
		var you := Scoreboard.round_portrait(0, 44)
		you.position = center + Vector2(-25 if not final else -75, -diameter * 0.5 - 56)
		_path.add_child(you)

	if final:
		var crown := Style.label("♛", 40, Style.GOLD)
		crown.add_theme_color_override("font_outline_color", Color("#7a2a10"))
		crown.add_theme_constant_override("outline_size", 6)
		crown.size = Vector2(60, 50)
		crown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		crown.position = center + Vector2(-30, -diameter * 0.5 - 40)
		_path.add_child(crown)
		var shine := crown.create_tween().set_loops()
		shine.tween_property(crown, "modulate", Color(1.4, 1.3, 0.9), 0.8).set_trans(Tween.TRANS_SINE)
		shine.tween_property(crown, "modulate", Color.WHITE, 0.8).set_trans(Tween.TRANS_SINE)

	var caption := Style.label(_stars_text(earned) if open else "", 18, Style.GOLD)
	if info.boss:
		caption.text = ("♛ " + caption.text) if open else "♛"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_color_override("font_outline_color", Color("#0b1a2c"))
	caption.add_theme_constant_override("outline_size", 5)
	caption.size = Vector2(110, 24)
	caption.position = center + Vector2(-55, diameter * 0.5 + 2)
	_path.add_child(caption)


func _stars_text(earned: int) -> String:
	return "★".repeat(earned) + "☆".repeat(3 - earned)


func _scroll_to(level: int) -> void:
	_scroll.scroll_horizontal = int(maxf(0.0, (level - 1) * STEP - _scroll.size.x * 0.4))


func _add_quick_play() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.trim(Color(0.07, 0.15, 0.27, 0.95), Style.SOFT_GOLD, 14, 8))
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left = -210
	bar.offset_right = 210
	bar.offset_top = -66
	bar.offset_bottom = -10
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)
	row.add_child(Style.label("Quick play", 17, Style.GOLD))
	var fewer := Style.button("−", _change_bots.bind(-1))
	fewer.custom_minimum_size = Vector2(44, 44)
	fewer.tooltip_text = "Fewer bots"
	row.add_child(fewer)
	_bots_label = Style.label("", 17)
	_bots_label.custom_minimum_size.x = 70
	_bots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_bots_label)
	var more := Style.button("+", _change_bots.bind(1))
	more.custom_minimum_size = Vector2(44, 44)
	more.tooltip_text = "More bots"
	row.add_child(more)
	var deal := Style.button("Deal", func() -> void: quick_play.emit(_bots), true)
	deal.custom_minimum_size = Vector2(96, 44)
	row.add_child(deal)
	_change_bots(0)

	_daily = Style.button("", func() -> void: daily_chosen.emit(), true)
	_daily.custom_minimum_size = Vector2(170, 44)
	_daily.tooltip_text = "One deal a day, the same for everyone"
	add_child(_daily)
	_daily.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_daily.offset_left = 12
	_daily.offset_right = 182
	_daily.offset_top = -60
	_daily.offset_bottom = -16
	_daily.pivot_offset = Vector2(85, 22)

	_gift = Style.label("", 15, Style.CREAM)
	_gift.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gift.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gift.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gift.add_theme_stylebox_override("normal", Style.trim(Color(0.07, 0.15, 0.27, 0.95), Style.SOFT_GOLD, 12, 6))
	_gift.tooltip_text = "Stars unlock new card backs"
	add_child(_gift)
	_gift.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_gift.offset_left = -182
	_gift.offset_right = -12
	_gift.offset_top = -62
	_gift.offset_bottom = -14


func _refresh_extras() -> void:
	var done := Daily.played_today()
	_daily.text = "Daily ✓  · 🔥%d" % Daily.streak() if done else "📅 Daily challenge"
	if not done and not _daily.has_meta("pulsing"):
		_daily.set_meta("pulsing", true)
		var pulse := _daily.create_tween().set_loops()
		pulse.tween_property(_daily, "scale", Vector2(1.05, 1.05), 0.6).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(_daily, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
	var unlocked := CardArt.unlocked_backs()
	if unlocked >= CardArt.back_count():
		_gift.text = "🎁 Every card back unlocked!"
	else:
		_gift.text = "🎁 ★ %d → %s card back" % [unlocked * CardArt.STARS_PER_BACK, CardArt.BACK_NAMES[unlocked]]


func _change_bots(delta: int) -> void:
	_bots = clampi(_bots + delta, 1, Solo.MAX_BOTS)
	_bots_label.text = "%d bot%s" % [_bots, "" if _bots == 1 else "s"]


func _cycle_speed() -> void:
	Solo.set_speed(Solo.speed() + 1)
	_speed.text = "Bots: %s" % Solo.SPEEDS[Solo.speed()]


func _cycle_skill() -> void:
	Difficulty.set_current(Difficulty.current() + 1)
	_skill.text = "🎯 %s" % Difficulty.current_name()


func _show_card(level: int) -> void:
	for child in _card.get_children():
		child.queue_free()
	var info := Levels.info(level)
	var center := CenterContainer.new()
	_card.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 18, 18))
	panel.custom_minimum_size.x = 380
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	panel.add_child(body)
	var heading := Style.label("%sLevel %d" % ["♛ Boss · " if info.boss else "", level], 28)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(heading)
	var world := Style.label(info.world, 15, Color("#9fc6d1"))
	world.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(world)

	var faces := HBoxContainer.new()
	faces.alignment = BoxContainer.ALIGNMENT_CENTER
	faces.add_theme_constant_override("separation", 6)
	body.add_child(faces)
	var opponents := preload("res://games/journey/boss_cast.gd").place("old_maid", level, Bots.for_level(level, info.bots))
	for bot: String in opponents:
		var face := Scoreboard.round_portrait(Bots.face(bot), 42)
		face.tooltip_text = bot
		faces.add_child(face)
	var versus := Style.label("vs %s" % ", ".join(opponents), 15, Style.CREAM)
	versus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(versus)
	preload("res://games/journey/boss_note.gd").add_card_lines(body, "old_maid", level)

	if info.rule != "normal":
		var badge := Style.label("%s  —  %s" % [Levels.rule_badge(info.rule), Levels.rule_text(info.rule).split(": ")[1]], 16, Color("#bfe3ea"))
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		badge.add_theme_stylebox_override("normal", Style.trim(Color("#1d3a5c"), Style.TEAL_EDGE, 10, 6))
		body.add_child(badge)
	var goal := Style.label(Levels.goal_text(info), 18, Style.GOLD)
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(goal)
	if info.turn_limit > 0:
		var limit := Style.label("⏱ %d seconds per draw — a random card is drawn when time runs out." % info.turn_limit, 15, Style.DANGER)
		limit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		limit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(limit)
	for rule: Array in Levels.star_rules(info):
		var line := Style.label("%s  %s" % [_stars_text(rule[0]), rule[1]], 15, Style.CREAM)
		body.add_child(line)
	var best := SaveData.stars(level)
	if best > 0:
		body.add_child(Style.label("Best: %s" % _stars_text(best), 15, Style.SAFE))

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	body.add_child(actions)
	var close := Style.button("Close", _card.hide)
	close.custom_minimum_size = Vector2(110, 48)
	actions.add_child(close)
	var play := Style.button("Play", func() -> void:
		_card.hide()
		level_chosen.emit(level), true)
	play.custom_minimum_size = Vector2(150, 48)
	actions.add_child(play)
	_card.show()
	play.grab_focus()
	# Shrink the card to fit short landscape phones.
	await get_tree().process_frame
	var room := size.y - 16.0
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2.ONE * minf(1.0, room / maxf(1.0, panel.size.y))


func _input(event: InputEvent) -> void:
	if _card.is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_card.hide()
