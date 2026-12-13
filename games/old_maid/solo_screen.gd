extends Control
## Solo play: the level map, the shared table, and the level result panel.

const Solo = preload("res://games/old_maid/solo_round.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const LevelMap = preload("res://games/old_maid/level_map.gd")
const Table = preload("res://network/lan_table.gd")
const Round = preload("res://games/old_maid/old_maid_round.gd")
const SaveData = preload("res://ui/save_data.gd")
const Style = preload("res://ui/style.gd")
## Time to look at the finished table before the level result appears.
const RESULT_PAUSE := 1.8

var _session := Solo.new()
var _table := Table.new()
var _map := LevelMap.new()
var _result := ColorRect.new()
var _shown_round := -1
var _improved := false


func _ready() -> void:
	add_child(_session)
	_map.name = "LevelMap"
	add_child(_map)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.level_chosen.connect(_play_level)
	_map.quick_play.connect(_quick_play)
	_map.back_pressed.connect(_open_main_menu)

	_table.session = _session
	_table.lobby_button_text = "Map"
	_table.leave_button_text = "Map"
	add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table.hide()
	_table.leave_pressed.connect(_open_map)
	_session.match_changed.connect(_refresh)

	_result.color = Style.SHADE
	add_child(_result)
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.hide()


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
	if view.is_empty() or _session.level.is_empty() or view.loser_seat == Round.NO_SEAT:
		return
	if _shown_round == view.round_id:
		return
	_shown_round = view.round_id
	# Save at once, so leaving before the result panel appears keeps the stars.
	var progress := _session.level_progress()
	_improved = progress.done and progress.stars > 0 and SaveData.record_stars(_session.level.level, progress.stars)
	var round_id: int = view.round_id
	get_tree().create_timer(RESULT_PAUSE).timeout.connect(func() -> void:
		if _session.match_view().get("round_id", -1) == round_id:
			_show_result())


func _show_result() -> void:
	for child in _result.get_children():
		child.queue_free()
	var progress := _session.level_progress()
	var level: int = _session.level.level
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

	var safe: bool = view.loser_seat != view.your_seat
	var title := ""
	if not progress.done:
		title = "Round %d of %d — %s" % [progress.played, progress.rounds, "Safe!" if safe else "You kept the Joker"]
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

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	body.add_child(actions)
	var primary: Button
	if not progress.done:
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


func _result_detail(progress: Dictionary, view: Dictionary) -> String:
	var loser_name: String = view.seat_names[view.loser_seat]
	if progress.rounds > 1:
		return "Safe in %d of %d rounds so far." % [progress.safe, progress.played]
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
