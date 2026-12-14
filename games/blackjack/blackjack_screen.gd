extends Control
## Blackjack solo: the Casino Garden level map (with Quick play), the table, and the level
## result. The journey UI lives in games/journey/journey_host.gd; this screen records every
## finished hand you played in the stats (mode "blackjack": a win is a hand with net profit).

const Session = preload("res://games/blackjack/bj_session.gd")
const Table = preload("res://games/blackjack/bj_table.gd")
const Levels = preload("res://games/blackjack/bj_levels.gd")
const Host = preload("res://games/journey/journey_host.gd")
const Themes = preload("res://ui/themes.gd")
const BlackjackMatch = preload("res://network/matches/blackjack_match.gd")

var _session := Session.new()
var _table := Table.new()
var _host := Host.new()
var _stat_hand := ""


func _ready() -> void:
	preload("res://ui/table_zoom.gd").apply(self)
	$Board.texture = Themes.texture()
	add_child(_session)
	_table.session = _session
	_table.leave_button_text = "Map"
	_table.lobby_button_text = "Map"
	_table.result_menu = func() -> void: _host.open_map()
	add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table.hide()
	_table.leave_pressed.connect(func() -> void: _host.open_map())
	_host.def = Levels.def()
	_host.session = _session
	_host.table = _table
	_host.back_pressed.connect(_open_main_menu)
	add_child(_host)
	_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_session.match_changed.connect(_refresh)


func _refresh() -> void:
	var view := _session.match_view()
	_table.show_match(view)
	_host.refresh(view)
	if view.is_empty() or view.get("phase", "") != "done":
		return
	var key := "%d/%d" % [int(view.round_id), int(view.hand_no)]
	if _stat_hand == key:
		return
	_stat_hand = key
	if BlackjackMatch.record_stats(view):
		var won: bool = int(view.seats[view.your_seat].net) > 0
		preload("res://ui/friends.gd").record_round(_session.players(), won)


func _open_main_menu() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
