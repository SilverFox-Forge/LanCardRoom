extends MarginContainer

const Round = preload("res://games/old_maid/old_maid_round.gd")

const Table = preload("res://network/lan_table.gd")

static var open_for_join := false

var _name := LineEdit.new()
var _address := LineEdit.new()
var _title := Label.new()
var _status := Label.new()
var _form := VBoxContainer.new()
var _body := VBoxContainer.new()
var _submit := Button.new()
var _back := Button.new()
var _shell := VBoxContainer.new()
var _table := Table.new()


func _ready() -> void:
	var shell := _shell
	shell.add_theme_constant_override("separation", 12)
	add_child(shell)
	var header := HBoxContainer.new()
	shell.add_child(header)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 31)
	header.add_child(_title)
	_back.text = "Main Menu"
	_back.custom_minimum_size = Vector2(115, 48)
	_back.pressed.connect(_exit_room)
	header.add_child(_back)

	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color("#ffd280"))
	shell.add_child(_status)
	_status.hide()

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shell.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	content.add_child(_form)
	content.add_child(_body)
	_form.add_theme_constant_override("separation", 10)
	_body.add_theme_constant_override("separation", 12)
	_name.placeholder_text = "Display name"
	_name.max_length = LanLobby.MAX_NAME_LENGTH
	_name.custom_minimum_size.y = 48
	_form.add_child(_name)
	_address.placeholder_text = "Host IPv4 address"
	_address.custom_minimum_size.y = 48
	_address.visible = open_for_join
	_form.add_child(_address)
	_submit.text = "Join Game" if open_for_join else "Host Game"
	_submit.custom_minimum_size.y = 48
	_submit.pressed.connect(_submit_room)
	_form.add_child(_submit)
	_name.text_submitted.connect(func(_text: String) -> void: _submit_room())
	_address.text_submitted.connect(func(_text: String) -> void: _submit_room())

	_table.session = LanLobby
	_table.set_as_top_level(true)
	add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table.leave_pressed.connect(_exit_room)
	LanLobby.roster_changed.connect(_refresh)
	LanLobby.match_changed.connect(_on_match_changed)
	LanLobby.connection_error.connect(_connected_error)
	LanLobby.joined_room.connect(func() -> void: _show_status(""))
	LanLobby.host_disconnected.connect(_host_left)
	LanLobby.room_notice.connect(_show_status)
	_refresh()


func _submit_room() -> void:
	if LanLobby.is_joining():
		return
	var message := LanLobby.join_room(_address.text, _name.text) if open_for_join else LanLobby.host_room(_name.text)
	_show_status(message if not message.is_empty() else ("Connecting…" if LanLobby.is_joining() else ""))
	_refresh()


func _refresh() -> void:
	var state := LanLobby.match_view()
	_table.show_match(state)
	_shell.visible = state.is_empty()
	if not state.is_empty():
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()

	var joining := LanLobby.is_joining()
	_submit.disabled = joining
	_back.text = "Cancel" if joining else ("Leave Room" if LanLobby.local_player_id() != 0 else "Main Menu")
	_form.visible = LanLobby.local_player_id() == 0
	if _form.visible:
		_title.text = "Join Old Maid" if open_for_join else "Host Old Maid"
		return

	_show_lobby()

func _show_lobby() -> void:
	_title.text = "Old Maid Lobby"
	var roster := LanLobby.players()
	if LanLobby.is_hosting():
		var addresses := LanLobby.host_addresses()
		_add_text("Join at %s" % (", ".join(addresses) if not addresses.is_empty() else "this PC’s local IPv4 address"), 20)
	_add_text("Players · %d / %d" % [roster.size(), LanLobby.MAX_PLAYERS], 24)
	for player in roster:
		var suffix := " · Host" if player.id == LanLobby.SERVER_ID else ""
		if player.id == LanLobby.local_player_id():
			suffix += " · You"
		_add_text("%s%s · Safe %d  |  Joker %d" % [player.name, suffix, player.safe_rounds, player.joker_rounds])
	if LanLobby.is_hosting():
		var start := _add_button(_body, "Start Round", _start_round)
		start.disabled = roster.size() < Round.MIN_PLAYERS
	else:
		_add_text("Waiting for the host to start.")


func _add_text(text: String, font_size := 17) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	_body.add_child(label)


func _add_button(parent: Container, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 48
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _start_round() -> void:
	LanLobby.start_match()


func _on_match_changed() -> void:
	_show_status("")
	_refresh()


func _connected_error(message: String) -> void:
	_show_status(message)
	_refresh()


func _show_status(message: String) -> void:
	_status.text = message
	_status.visible = not message.is_empty()


func _host_left() -> void:
	_exit_room("The host closed the room.")


func _exit_room(notice := "") -> void:
	LanLobby.leave_room()
	get_tree().root.set_meta("lan_room_notice", notice)
	get_tree().change_scene_to_file("res://main_menu.tscn")
