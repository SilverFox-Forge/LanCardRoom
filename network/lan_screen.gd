extends Control

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const Table = preload("res://network/lan_table.gd")
const SaveData = preload("res://ui/save_data.gd")
const Style = preload("res://ui/style.gd")
const PANEL_WIDTH := 540.0

static var open_for_join := false

var _name := LineEdit.new()
var _address := LineEdit.new()
var _title := Label.new()
var _status := Label.new()
var _form := VBoxContainer.new()
var _body := VBoxContainer.new()
var _submit: Button
var _back := Button.new()
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _table := Table.new()


func _ready() -> void:
	_panel.add_theme_stylebox_override("panel", Style.trim(Style.MENU_PANEL, Style.MENU_EDGE, 20, 20))
	add_child(_panel)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 12)
	_panel.add_child(shell)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	shell.add_child(header)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 28)
	header.add_child(_title)
	_back.custom_minimum_size = Vector2(118, 46)
	_back.pressed.connect(_exit_room)
	header.add_child(_back)

	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color("#ffd280"))
	shell.add_child(_status)
	_status.hide()

	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shell.add_child(_scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(content)
	content.add_child(_form)
	content.add_child(_body)
	_form.add_theme_constant_override("separation", 6)
	_body.add_theme_constant_override("separation", 12)

	_form.add_child(Style.label("Your name", 16, Color("#bfe3ea")))
	_name.placeholder_text = "How friends will see you"
	_name.max_length = LanLobby.MAX_NAME_LENGTH
	_name.custom_minimum_size.y = 50
	_name.text = String(SaveData.value("prefs", "name", ""))
	_form.add_child(_name)
	if open_for_join:
		_form.add_child(_spacer(4))
		_form.add_child(Style.label("Host address", 16, Color("#bfe3ea")))
		_address.placeholder_text = "e.g. 192.168.1.20"
		_address.custom_minimum_size.y = 50
		_address.text = String(SaveData.value("prefs", "address", ""))
		_form.add_child(_address)
		var hint := Style.label("Shown on the host's lobby screen. Both devices must be on the same Wi-Fi.", 14, Color("#9fb8c2"))
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_form.add_child(hint)
	_form.add_child(_spacer(6))
	_submit = Style.button("Join Game" if open_for_join else "Open Room", _submit_room, true)
	_submit.custom_minimum_size.y = 54
	_submit.add_theme_font_size_override("font_size", 20)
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
	resized.connect(_fit_panel)
	_refresh()
	if _name.text.is_empty():
		_name.grab_focus()
	elif open_for_join and _address.text.is_empty():
		_address.grab_focus()


func _submit_room() -> void:
	if LanLobby.is_joining():
		return
	SaveData.store("prefs", "name", _name.text.strip_edges())
	if open_for_join:
		SaveData.store("prefs", "address", _address.text.strip_edges())
	var message := LanLobby.join_room(_address.text, _name.text) if open_for_join else LanLobby.host_room(_name.text)
	_show_status(message if not message.is_empty() else ("Connecting…" if LanLobby.is_joining() else ""))
	_refresh()


func _refresh() -> void:
	var state := LanLobby.match_view()
	_table.show_match(state)
	_panel.visible = state.is_empty()
	if not state.is_empty():
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()

	var joining := LanLobby.is_joining()
	_submit.disabled = joining
	_submit.text = "Connecting…" if joining else ("Join Game" if open_for_join else "Open Room")
	_back.text = "Cancel" if joining else ("Leave Room" if LanLobby.local_player_id() != 0 else "Back")
	_form.visible = LanLobby.local_player_id() == 0
	if _form.visible:
		_title.text = "Join a Game" if open_for_join else "Host a Game"
	else:
		_show_lobby()
	_fit_panel.call_deferred()


func _show_lobby() -> void:
	_title.text = "Old Maid Lobby"
	var roster := LanLobby.players()
	if LanLobby.is_hosting():
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.trim(Color("#0b1a2c"), Style.SOFT_GOLD, 12, 12))
		var lines := VBoxContainer.new()
		card.add_child(lines)
		lines.add_child(Style.label("Friends join with this address", 15, Color("#bfe3ea")))
		var addresses := _ranked_addresses(LanLobby.host_addresses())
		var main := Style.label(addresses[0] if not addresses.is_empty() else "This PC's local IPv4 address", 32 if not addresses.is_empty() else 18, Style.GOLD)
		lines.add_child(main)
		if addresses.size() > 1:
			var others := Style.label("Other networks: " + ", ".join(addresses.slice(1)), 14, Color("#9fb8c2"))
			others.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lines.add_child(others)
		_body.add_child(card)
	_body.add_child(Style.label("Players  %d / %d" % [roster.size(), LanLobby.MAX_PLAYERS], 20))
	var scoreboard := Scoreboard.new()
	_body.add_child(scoreboard)
	scoreboard.show_players(roster, LanLobby.local_player_id(), LanLobby.SERVER_ID)
	if LanLobby.is_hosting():
		var can_start := roster.size() >= Round.MIN_PLAYERS
		var start := Style.button("Start Round" if can_start else "Waiting for players…", _start_round, true)
		start.custom_minimum_size.y = 54
		start.add_theme_font_size_override("font_size", 20)
		start.disabled = not can_start
		_body.add_child(start)
		if can_start:
			start.grab_focus.call_deferred()
	else:
		_add_text("Waiting for the host to start the round…")


## Home Wi-Fi ranges first. Link-local addresses never reach other devices, so they are dropped.
func _ranked_addresses(addresses: PackedStringArray) -> Array:
	var ranked := []
	for address in addresses:
		if address.begins_with("169.254."):
			continue
		var octets := address.split(".")
		var second := int(octets[1]) if octets.size() > 1 else 0
		var home := address.begins_with("192.168.") or address.begins_with("10.") \
			or (address.begins_with("172.") and second >= 16 and second <= 31)
		ranked.append([0 if home else 1, address])
	ranked.sort()
	return ranked.map(func(item: Array) -> String: return item[1])


func _fit_panel() -> void:
	var width := minf(PANEL_WIDTH, size.x - 24.0)
	var wanted := _panel.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var content := (_scroll.get_child(0) as Control).get_combined_minimum_size().y
	var height := minf(wanted + content, size.y - 24.0)
	_scroll.custom_minimum_size.y = maxf(60.0, height - wanted)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -width * 0.5
	_panel.offset_right = width * 0.5
	_panel.offset_top = -height * 0.5
	_panel.offset_bottom = height * 0.5


func _spacer(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	return gap


func _add_text(text: String, font_size := 17) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	_body.add_child(label)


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
	_fit_panel.call_deferred()


func _host_left() -> void:
	_exit_room("The host closed the room.")


func _exit_room(notice := "") -> void:
	LanLobby.leave_room()
	get_tree().root.set_meta("lan_room_notice", notice)
	get_tree().change_scene_to_file("res://main_menu.tscn")
