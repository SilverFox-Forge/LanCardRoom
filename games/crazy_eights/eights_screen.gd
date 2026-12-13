extends Control
## Crazy Eights solo: the Eights Road level map (with Quick play), the table, and the level
## result. The journey UI lives in games/journey/journey_host.gd; the table owns the suit picker
## and the quick-play result panel; this screen records the stats.

const Session = preload("res://games/crazy_eights/eights_session.gd")
const Table = preload("res://games/crazy_eights/eights_table.gd")
const Rules = preload("res://games/crazy_eights/eights_round.gd")
const Levels = preload("res://games/crazy_eights/eights_levels.gd")
const Host = preload("res://games/journey/journey_host.gd")
const Themes = preload("res://ui/themes.gd")
const Profile = preload("res://ui/profile.gd")

var _session := Session.new()
var _table := Table.new()
var _host := Host.new()
var _stat_round := -1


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
	if view.is_empty() or view.winner_seat == Rules.NO_SEAT or _stat_round == view.round_id:
		return
	_stat_round = view.round_id
	var place: int = Array(view.finish_order).find(view.your_seat) + 1
	Profile.record_game("eights", view.winner_seat == view.your_seat, place)
	preload("res://ui/friends.gd").record_round(_session.players(), view.winner_seat == view.your_seat)


func _open_main_menu() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
