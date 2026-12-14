extends Control
## Solo play: the level map, the shared table, and the level result panel.

const Solo = preload("res://games/old_maid/solo_round.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const LevelMap = preload("res://games/old_maid/level_map.gd")
const Table = preload("res://network/lan_table.gd")
const Round = preload("res://games/old_maid/old_maid_round.gd")
const SaveData = preload("res://ui/save_data.gd")
const Style = preload("res://ui/style.gd")
const Daily = preload("res://games/old_maid/daily.gd")
const Profile = preload("res://ui/profile.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
## Time to look at the finished table before the level result appears.
const RESULT_PAUSE := 1.8

var _session := Solo.new()
var _table := Table.new()
var _map := LevelMap.new()
var _result := ColorRect.new()
var _shown_round := -1
var _improved := false
var _unlocked := ""
var _stat_round := -1
var _gifts: Array[String] = []
var _banner_round := -1
var _banner := Label.new()
## Set before opening this scene to start today's challenge straight away.
static var start_daily := false


func _ready() -> void:
	preload("res://ui/table_zoom.gd").apply(self)
	add_child(_session)
	_map.name = "LevelMap"
	add_child(_map)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.level_chosen.connect(_play_level)
	_map.quick_play.connect(_quick_play)
	_map.daily_chosen.connect(_play_daily)
	_map.back_pressed.connect(_open_main_menu)

	_table.session = _session
	_table.lobby_button_text = "Map"
	_table.leave_button_text = "Map"
	add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table.hide()
	_table.leave_pressed.connect(_open_map)
	_session.match_changed.connect(_refresh)
	var boosters := Boosters.new()
	boosters.session = _session
	boosters.name = "Boosters"
	add_child(boosters)
	boosters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.add_theme_font_size_override("font_size", 19)
	_banner.add_theme_color_override("font_color", Style.CREAM)
	_banner.add_theme_stylebox_override("normal", Style.trim(Color(0.07, 0.15, 0.27, 0.95), Style.GOLD, 14, 8))
	add_child(_banner)
	# Over the open felt above your hand.
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.6
	_banner.anchor_bottom = 0.6
	_banner.offset_left = -210
	_banner.offset_right = 210
	_banner.offset_top = -26
	_banner.offset_bottom = 26
	_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner.hide()

	# The boss bubble: intro line and every trick as it fires (boss levels only).
	var boss_note: Control = preload("res://games/journey/boss_note.gd").new()
	boss_note.set("session", _session)
	boss_note.set("table", _table)
	add_child(boss_note)
	boss_note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_result.color = Style.SHADE
	add_child(_result)
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.hide()
	if start_daily:
		start_daily = false
		_play_daily.call_deferred()


func _play_daily() -> void:
	_result.hide()
	_table.show_result_actions = false
	_session.play_daily()


func _play_level(level: int) -> void:
	_result.hide()
	_table.show_result_actions = false
	_session.play_level(level)


func _quick_play(bots: int) -> void:
	_result.hide()
	_table.show_result_actions = true
	_session.play(bots)


func _refresh() -> void:
	var view := _session.match_view()
	_map.visible = view.is_empty()
	_table.show_match(view)
	if not view.is_empty() and view.get("rule_text", "") != "" and _banner_round != view.round_id:
		_banner_round = view.round_id
		_show_banner(view.rule_text)
	if view.is_empty() or view.loser_seat == Round.NO_SEAT:
		return
	if _stat_round != view.round_id:
		_stat_round = view.round_id
		var safe: bool = view.loser_seat != view.your_seat
		var mode := "daily" if view.get("daily", false) else "solo"
		Profile.record_game(mode, safe, Array(view.finish_order).find(view.your_seat) + 1 if safe else 0)
		preload("res://ui/friends.gd").record_round(_session.players(), safe)
	if _session.level.is_empty():
		return
	if _shown_round == view.round_id:
		return
	_shown_round = view.round_id
	# Save at once, so leaving before the result panel appears keeps the stars.
	var progress := _session.level_progress()
	var backs_before := CardArt.unlocked_backs()
	_gifts.clear()
	if _session.level.get("daily", false):
		var first_win: bool = Daily.stars_on(Daily.today()) == 0 and progress.stars > 0
		_improved = progress.done and Daily.record(progress.stars) and progress.stars > 0
		if first_win and progress.done:
			_give("peek")
	else:
		var before := SaveData.stars(_session.level.level)
		_improved = progress.done and progress.stars > 0 and SaveData.record_stars(_session.level.level, progress.stars)
		if _improved and progress.stars >= 3 and before < 3:
			_give("peek")
		if _improved and before == 0 and _session.level.boss:
			_give("swap")
	var backs_after := CardArt.unlocked_backs()
	_unlocked = CardArt.BACK_NAMES[backs_after - 1] if backs_after > backs_before else ""
	var round_id: int = view.round_id
	get_tree().create_timer(RESULT_PAUSE).timeout.connect(func() -> void:
		if _session.match_view().get("round_id", -1) == round_id:
			_show_result())


func _show_result() -> void:
	for child in _result.get_children():
		child.queue_free()
	var progress := _session.level_progress()
	var level: int = _session.level.level
	var daily: bool = _session.level.get("daily", false)
	var view := _session.match_view()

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

	var safe: bool = Levels.round_won(view.loser_seat == view.your_seat, _session.level.get("rule", "normal"))
	var reverse: bool = _session.level.get("rule", "normal") == "reverse"
	var title := ""
	if daily:
		title = "Daily challenge done!" if progress.stars > 0 else "Daily challenge failed"
	elif not progress.done:
		title = "Round %d of %d — %s" % [progress.played, progress.rounds, ("Win!" if reverse else "Safe!") if safe else ("Lost the Joker" if reverse else "You kept the Joker")]
	elif progress.stars > 0:
		title = "Level %d complete!" % level
	else:
		title = "Level %d failed" % level
	_centered(body, Style.label(title, 27, Style.CREAM))
	if progress.done:
		_add_stars(body, progress.stars)
	_centered(body, Style.label(_result_detail(progress, view), 17, Color("#bfe3ea")))
	if _improved:
		_centered(body, Style.label("New best!", 17, Style.SAFE))
	if daily:
		_centered(body, Style.label("Streak: %d day%s 🔥" % [Daily.streak(), "" if Daily.streak() == 1 else "s"], 17, Style.GOLD))
	if not _unlocked.is_empty():
		_add_unlock(body)
	if not _gifts.is_empty():
		_centered(body, Style.label("🎁 " + ", ".join(_gifts) + " booster!", 17, Style.SAFE))

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	body.add_child(actions)
	var primary: Button
	if daily:
		actions.add_child(_action("Map", _open_map))
		primary = _action("Try Again", _play_daily, true)
	elif not progress.done:
		actions.add_child(_action("Quit Level", _open_map))
		primary = _action("Next Round", _next_round, true)
	else:
		actions.add_child(_action("Map", _open_map))
		actions.add_child(_action("Retry", _play_level.bind(level)))
		if progress.stars > 0 and level < Levels.count():
			primary = _action("Next Level", _play_level.bind(level + 1), true)
	if primary != null:
		actions.add_child(primary)
		primary.grab_focus()
	_result.show()
	panel.scale = Vector2(0.85, 0.85)
	await get_tree().process_frame
	panel.pivot_offset = panel.size * 0.5
	panel.create_tween().tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A gift for crossing a star milestone: the newly unlocked card back.
func _add_unlock(body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var back := CardArt.back(Vector2(44, 62), CardArt.unlocked_backs() - 1)
	back.custom_minimum_size = Vector2(44, 62)
	row.add_child(back)
	var text := Style.label("🎁 New card back: %s!\nPick it in Settings." % _unlocked, 16, Style.SAFE)
	row.add_child(text)
	back.pivot_offset = Vector2(22, 31)
	back.rotation_degrees = -12.0
	var wiggle := back.create_tween().set_loops(3)
	wiggle.tween_property(back, "rotation_degrees", 12.0, 0.25)
	wiggle.tween_property(back, "rotation_degrees", -12.0, 0.25)
	get_tree().create_timer(1.0).timeout.connect(Sfx.play.bind("unlock"))


func _give(kind: String) -> void:
	Boosters.add(kind)
	_gifts.append(Boosters.gift_text(kind))


func _show_banner(text: String) -> void:
	_banner.text = text
	_banner.modulate = Color.WHITE
	_banner.show()
	var fade := _banner.create_tween()
	fade.tween_interval(2.6)
	fade.tween_property(_banner, "modulate:a", 0.0, 0.5)
	fade.tween_callback(_banner.hide)


func _result_detail(progress: Dictionary, view: Dictionary) -> String:
	var loser_name: String = view.seat_names[view.loser_seat]
	var reverse: bool = _session.level.get("rule", "normal") == "reverse"
	if progress.rounds > 1:
		return "%s in %d of %d rounds so far." % ["Joker" if reverse else "Safe", progress.safe, progress.played]
	if reverse:
		if progress.place <= 0:
			return "You ended with the Joker. It's a win here!"
		return "%s ended with the Joker. Hold on to it next time!" % loser_name
	if progress.place <= 0:
		return "You were left holding the Joker. Try again!"
	var places := ["first", "second", "third", "fourth", "fifth"]
	return "You got rid of your cards %s. %s kept the Joker." % [places[progress.place - 1], loser_name]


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


func _next_round() -> void:
	_result.hide()
	_session.start_match()


func _open_map() -> void:
	_result.hide()
	_session.return_to_lobby()
	_map.refresh()
	_map.show()


func _open_main_menu() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
