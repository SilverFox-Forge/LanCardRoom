extends Control
## Crazy Eights solo: the bot-count picker and the table. The table owns the suit picker and
## the result panel; this screen records the stats.

const Session = preload("res://games/crazy_eights/eights_session.gd")
const Table = preload("res://games/crazy_eights/eights_table.gd")
const Rules = preload("res://games/crazy_eights/eights_round.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const Style = preload("res://ui/style.gd")
const Themes = preload("res://ui/themes.gd")
const Profile = preload("res://ui/profile.gd")

var _session := Session.new()
var _table := Table.new()
var _setup := Control.new()
var _bots := 3
var _bots_label: Label
var _stat_round := -1


func _ready() -> void:
	$Board.texture = Themes.texture()
	add_child(_session)
	_bots = Session.saved_bots()
	_build_setup()
	_table.session = _session
	_table.leave_button_text = "Leave"
	_table.lobby_button_text = "Menu"
	_table.result_menu = _open_main_menu
	add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table.hide()
	_table.leave_pressed.connect(_leave)
	_session.match_changed.connect(_refresh)


func _build_setup() -> void:
	add_child(_setup)
	_setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_setup.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 18, 18))
	panel.custom_minimum_size.x = 400
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	_centered(body, Style.label("Crazy Eights", 30, Style.CREAM))
	var rules := Style.label("Match the suit or rank of the top card, or play an 8 and name a suit. First to empty their hand wins.", 15, Color("#bfe3ea"))
	_centered(body, rules)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var fewer := Style.button("−", _change_bots.bind(-1))
	fewer.custom_minimum_size = Vector2(48, 48)
	row.add_child(fewer)
	_bots_label = Style.label("", 18)
	_bots_label.custom_minimum_size.x = 90
	_bots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_bots_label)
	var more := Style.button("+", _change_bots.bind(1))
	more.custom_minimum_size = Vector2(48, 48)
	row.add_child(more)
	var skill := Style.button("🎯 Bots: %s" % Difficulty.current_name(), Callable())
	skill.custom_minimum_size = Vector2(190, 44)
	skill.pressed.connect(func() -> void:
		Difficulty.set_current(Difficulty.current() + 1)
		skill.text = "🎯 Bots: %s" % Difficulty.current_name())
	skill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(skill)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	body.add_child(actions)
	actions.add_child(_action("Back", _open_main_menu))
	var deal := _action("Deal", _deal, true)
	actions.add_child(deal)
	deal.grab_focus()
	_change_bots(0)


func _change_bots(delta: int) -> void:
	_bots = clampi(_bots + delta, 1, Session.MAX_BOTS)
	_bots_label.text = "%d bot%s" % [_bots, "" if _bots == 1 else "s"]


func _deal() -> void:
	Session.save_bots(_bots)
	_session.play(_bots)


func _refresh() -> void:
	var view := _session.match_view()
	_setup.visible = view.is_empty()
	_table.show_match(view)
	if view.is_empty() or view.winner_seat == Rules.NO_SEAT or _stat_round == view.round_id:
		return
	_stat_round = view.round_id
	var place: int = Array(view.finish_order).find(view.your_seat) + 1
	Profile.record_game("eights", view.winner_seat == view.your_seat, place)


func _leave() -> void:
	_session.return_to_lobby()


func _centered(body: VBoxContainer, label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)


func _action(text: String, action: Callable, primary := false) -> Button:
	var button := Style.button(text, action, primary)
	button.custom_minimum_size = Vector2(130 if primary else 100, 48)
	return button


func _open_main_menu() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
