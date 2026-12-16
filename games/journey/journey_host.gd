extends Control
## Everything a game screen needs on top of its table to run a journey: the level map (shown
## while no match is on), the rule banner at the start of a round, and the level result panel
## with stars, Retry, Next Level and Map. The screen creates it with `def` (a journey_def.gd),
## `session` (needs play, play_level(config), level_progress, return_to_lobby, start_match and `level`)
## and `table` (needs level_mode), then calls refresh(view) from the session's match_changed.
## Views from the session carry round_over, rule_text, level, level_round and level_rounds.

signal back_pressed
signal map_opened

const JourneyMap = preload("res://games/journey/journey_map.gd")
const Style = preload("res://ui/style.gd")
const SaveData = preload("res://ui/save_data.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
## Time to look at the finished table before the level result appears.
const RESULT_PAUSE := 1.8

var def: RefCounted
var session: Node
var table: Control

var _map: Control
var _result := ColorRect.new()
var _banner := Label.new()
var _chip := Label.new()
var _shown_round := -1
var _banner_round := -1
var _improved := false
var _unlocked := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map = JourneyMap.new()
	_map.def = def
	_map.name = "LevelMap"
	add_child(_map)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.level_chosen.connect(play_level)
	_map.quick_play.connect(quick_play)
	_map.back_pressed.connect(func() -> void: back_pressed.emit())

	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_chip.add_theme_font_size_override("font_size", 15)
	_chip.add_theme_color_override("font_color", Style.CREAM)
	_chip.add_theme_stylebox_override("normal", Style.trim(Color("#1d3a5c"), Style.TEAL_EDGE, 12, 5))
	add_child(_chip)
	# Under the table clock, top left.
	_chip.offset_left = 20
	_chip.offset_right = 300
	_chip.offset_top = 72
	_chip.offset_bottom = 104
	_chip.hide()

	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.add_theme_font_size_override("font_size", 19)
	_banner.add_theme_color_override("font_color", Style.CREAM)
	_banner.add_theme_stylebox_override("normal", Style.trim(Color(0.07, 0.15, 0.27, 0.95), Style.GOLD, 14, 8))
	add_child(_banner)
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.5
	_banner.anchor_bottom = 0.5
	_banner.offset_left = -230
	_banner.offset_right = 230
	_banner.offset_top = -40
	_banner.offset_bottom = 40
	_banner.hide()

	# The boss bubble: intro line and every trick as it fires (boss levels only).
	var boss_note: Control = preload("res://games/journey/boss_note.gd").new()
	boss_note.set("session", session)
	boss_note.set("table", table)
	add_child(boss_note)
	boss_note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_result.color = Style.SHADE
	add_child(_result)
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.hide()


func play_level(level: int) -> void:
	# Some journeys cost something to enter (Blackjack needs coins in your wallet).
	if def.has_method("entry_problem"):
		var problem: String = def.entry_problem(level)
		if not problem.is_empty():
			var toast := get_node_or_null("/root/Toast")
			if toast != null:
				toast.say(problem)
			return
	_result.hide()
	table.level_mode = true
	session.play_level(def.info(level))


func quick_play(bots: int) -> void:
	_result.hide()
	table.level_mode = false
	SaveData.store("prefs", def.bots_pref, bots)
	session.play(bots)


func open_map() -> void:
	_result.hide()
	_chip.hide()
	session.return_to_lobby()
	_map.refresh()
	_map.show()
	map_opened.emit()


## Call with the session's current view whenever it changes.
func refresh(view: Dictionary) -> void:
	_map.visible = view.is_empty()
	if view.is_empty():
		_result.hide()
		_chip.hide()
		return
	var level: Dictionary = session.level
	_chip.visible = not level.is_empty()
	if not level.is_empty():
		var badge: String = view.get("rule_badge", "")
		var round_text: String = "  ·  Round %d/%d" % [view.level_round, view.level_rounds] if level.rounds > 1 else ""
		_chip.text = "Level %d%s%s" % [level.level, round_text, ("  ·  " + badge) if not badge.is_empty() else ""]
	if not level.is_empty() and _banner_round != view.round_id:
		_banner_round = view.round_id
		_show_banner(_banner_text(view, level))
	if level.is_empty() or not view.get("round_over", false) or _shown_round == view.round_id:
		return
	_shown_round = view.round_id
	# Save at once, so leaving before the result panel appears keeps the stars.
	var progress: Dictionary = session.level_progress()
	var backs_before := CardArt.unlocked_backs()
	_improved = progress.done and progress.stars > 0 and def.record_stars(level.level, progress.stars)
	var backs_after := CardArt.unlocked_backs()
	_unlocked = CardArt.BACK_NAMES[backs_after - 1] if backs_after > backs_before else ""
	var round_id: int = view.round_id
	get_tree().create_timer(RESULT_PAUSE).timeout.connect(func() -> void:
		if session.match_view().get("round_id", -1) == round_id and not session.level.is_empty():
			_show_result())


func _banner_text(view: Dictionary, level: Dictionary) -> String:
	var head := "%sLevel %d" % ["♛ Boss · " if level.boss else "", level.level]
	if level.rounds > 1:
		head += " · Round %d of %d" % [view.level_round, level.rounds]
	var rule: String = view.get("rule_text", "")
	return "%s\n%s" % [head, rule] if not rule.is_empty() else "%s\n%s" % [head, def.goal_text(level)]


func _show_banner(text: String) -> void:
	_banner.text = text
	_banner.modulate = Color.WHITE
	_banner.show()
	var fade := _banner.create_tween()
	fade.tween_interval(2.8)
	fade.tween_property(_banner, "modulate:a", 0.0, 0.5)
	fade.tween_callback(_banner.hide)


func _show_result() -> void:
	for child in _result.get_children():
		child.queue_free()
	var progress: Dictionary = session.level_progress()
	var level: int = session.level.level
	var center := CenterContainer.new()
	_result.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 18, 20))
	panel.custom_minimum_size.x = 440
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)

	var won: bool = progress.place == 1
	var title := ""
	if not progress.done:
		title = "Round %d of %d — %s" % [progress.played, progress.rounds, "Won!" if won else "Lost"]
	elif progress.stars > 0:
		title = "Level %d complete!" % level
	else:
		title = "Level %d failed" % level
	_centered(body, Style.label(title, 27, Style.CREAM))
	if progress.done:
		_add_stars(body, progress.stars)
	_centered(body, Style.label(progress.detail, 17, Color("#bfe3ea")))
	if _improved:
		_centered(body, Style.label("New best!", 17, Style.SAFE))
	if progress.done and progress.stars > 0 and level >= def.count():
		_centered(body, Style.label("♛ Journey complete!", 19, Style.GOLD))
	if not _unlocked.is_empty():
		_centered(body, Style.label("🎁 New card back: %s! Pick it in Settings." % _unlocked, 16, Style.SAFE))

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	body.add_child(actions)
	var primary: Button
	if not progress.done:
		actions.add_child(_action("Quit Level", open_map))
		primary = _action("Next Round", _next_round, true)
	else:
		actions.add_child(_action("Map", open_map))
		actions.add_child(_action("Retry", play_level.bind(level)))
		if progress.stars > 0 and level < def.count():
			primary = _action("Next Level", play_level.bind(level + 1), true)
	if primary != null:
		actions.add_child(primary)
		primary.grab_focus()
	_result.show()
	panel.scale = Vector2(0.85, 0.85)
	await get_tree().process_frame
	panel.pivot_offset = panel.size * 0.5
	panel.create_tween().tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _next_round() -> void:
	_result.hide()
	session.start_match()


func _add_stars(body: VBoxContainer, stars: int) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	for index in range(3):
		var star := Style.label("★", 54, Style.GOLD if index < stars else Color("#3b4b5c"))
		star.pivot_offset = Vector2(20, 34)
		row.add_child(star)
		if index < stars:
			star.scale = Vector2.ZERO
			var pop := star.create_tween()
			pop.tween_interval(0.25 + index * 0.22)
			pop.tween_callback(Sfx.play.bind("star", 1.0 + index * 0.12))
			pop.tween_property(star, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _centered(body: VBoxContainer, label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)


func _action(text: String, action: Callable, primary := false) -> Button:
	var button := Style.button(text, action, primary)
	button.custom_minimum_size = Vector2(130 if primary else 100, 48)
	return button
