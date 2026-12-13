extends Control
## Murlan solo: the Murlan Mountains level map (with Quick play), the table, and the level
## result. The journey UI lives in games/journey/journey_host.gd; the table owns the quick-play
## result panel; this screen records the stats (mode "murlan") once per finished round.

const Session = preload("res://games/murlan/murlan_session.gd")
const Table = preload("res://games/murlan/murlan_table.gd")
const Levels = preload("res://games/murlan/murlan_levels.gd")
const Host = preload("res://games/journey/journey_host.gd")
const Themes = preload("res://ui/themes.gd")
const MurlanMatch = preload("res://network/matches/murlan_match.gd")

var _session := Session.new()
var _table := Table.new()
var _host := Host.new()
var _stat_round := -1
var _teams_button: Button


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
	_add_teams_button()


func _refresh() -> void:
	var view := _session.match_view()
	_table.show_match(view)
	_host.refresh(view)
	if view.is_empty() or not view.finished or _stat_round == view.round_id:
		return
	_stat_round = view.round_id
	MurlanMatch.record_stats(view)
	preload("res://ui/friends.gd").record_round(_session.players(), (view.get("finish_order", []) as Array).find(view.your_seat) == 0)


## Quick play option above the map's Quick play bar: Team Murlan with 3 bots (you + the bot opposite).
func _add_teams_button() -> void:
	_teams_button = preload("res://ui/style.gd").button("", _toggle_teams)
	_teams_button.custom_minimum_size = Vector2(250, 44)
	_teams_button.tooltip_text = "With 3 bots: you and the bot opposite play as a team"
	add_child(_teams_button)
	_teams_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_teams_button.offset_left = -125
	_teams_button.offset_right = 125
	_teams_button.offset_top = -120
	_teams_button.offset_bottom = -76
	_toggle_teams(false)


## Only on the map, and not over an open level card.
func _process(_delta: float) -> void:
	var map: Node = _host.get_node_or_null("LevelMap")
	var card: Control = map.get("_card") if map != null else null
	_teams_button.visible = not _table.visible and map != null and map.visible and (card == null or not card.visible)


func _toggle_teams(flip := true) -> void:
	const SaveData = preload("res://ui/save_data.gd")
	var on := bool(SaveData.value("prefs", "murlan_teams", false)) != flip
	SaveData.store("prefs", "murlan_teams", on)
	_teams_button.text = "👥 Teams 2 vs 2 (3 bots): %s" % ("ON" if on else "off")


func _open_main_menu() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
