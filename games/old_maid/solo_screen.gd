extends Control

const Solo = preload("res://games/old_maid/solo_round.gd")
const Table = preload("res://network/lan_table.gd")

var _session := Solo.new()
var _table := Table.new()

@onready var _setup: CenterContainer = %Setup
@onready var _bot_count: OptionButton = %BotCount


func _ready() -> void:
	for count in range(1, Solo.BOT_NAMES.size() + 1):
		_bot_count.add_item(str(count), count)
	_bot_count.select(2)
	add_child(_session)
	_table.session = _session
	_table.lobby_button_text = "Setup"
	_table.leave_button_text = "Menu"
	add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table.hide()
	_table.leave_pressed.connect(_open_main_menu)
	_session.match_changed.connect(_refresh)


func _start() -> void:
	_session.play(_bot_count.get_selected_id())


func _refresh() -> void:
	var view := _session.match_view()
	_setup.visible = view.is_empty()
	_table.show_match(view)


func _open_main_menu() -> void:
	get_tree().change_scene_to_file("res://main_menu.tscn")
