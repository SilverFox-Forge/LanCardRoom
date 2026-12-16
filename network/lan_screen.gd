extends Control

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const Table = preload("res://network/lan_table.gd")
const EightsTable = preload("res://games/crazy_eights/eights_table.gd")
const FishTable = preload("res://games/go_fish/fish_table.gd")
const MurlanTable = preload("res://games/murlan/murlan_table.gd")
const BlackjackTable = preload("res://games/blackjack/bj_table.gd")
const Podium = preload("res://network/podium.gd")
const RoomCode = preload("res://network/room_code.gd")
const SaveData = preload("res://ui/save_data.gd")
const Style = preload("res://ui/style.gd")
const Profile = preload("res://ui/profile.gd")
const Discovery = preload("res://network/lan_discovery.gd")
const Lobby = preload("res://network/lobby_parts.gd")
const BotRow = preload("res://network/bot_seats_row.gd")
const WebBridge = preload("res://network/web_bridge.gd")
const PANEL_WIDTH := 540.0

static var open_for_join := false
## Join this address as soon as the screen opens (the web page served by a host).
static var auto_join_address := ""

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
var _eights := EightsTable.new()
var _fish := FishTable.new()
var _murlan := MurlanTable.new()
var _blackjack := BlackjackTable.new()
var _podium := Podium.new()
var _finder := Discovery.new()
var _rooms_box := VBoxContainer.new()
var _searching: Label


func _ready() -> void:
	preload("res://ui/table_zoom.gd").apply(self)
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
	if _name.text.strip_edges().is_empty():
		_name.text = Profile.display_name()
	_form.add_child(_name)
	if open_for_join:
		_form.add_child(_spacer(4))
		if not WebBridge.is_web():
			_build_room_finder()
		_form.add_child(_spacer(4))
		_form.add_child(Style.label("Or type the room code or host address", 16, Color("#bfe3ea")))
		_address.placeholder_text = "e.g. K7QX or 192.168.1.20"
		_address.custom_minimum_size.y = 50
		_address.text = String(SaveData.value("prefs", "address", ""))
		_form.add_child(_address)
		var hint := Style.label("Both are shown on the host's lobby screen. Both devices must be on the same Wi-Fi.", 14, Color("#9fb8c2"))
		if WebBridge.is_web():
			_form.get_child(_form.get_child_count() - 2).text = "Type the room code or host address"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_form.add_child(hint)
	_form.add_child(_spacer(6))
	_submit = Style.button("Join Game" if open_for_join else "Open Room", _submit_room, true)
	_submit.custom_minimum_size.y = 54
	_submit.add_theme_font_size_override("font_size", 20)
	_form.add_child(_submit)
	_name.text_submitted.connect(func(_text: String) -> void: _submit_room())
	_address.text_submitted.connect(func(_text: String) -> void: _submit_room())

	add_child(_finder)
	_finder.rooms_changed.connect(_show_rooms)
	_table.session = LanLobby
	_table.set_as_top_level(true)
	add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table.leave_pressed.connect(_exit_room)
	_eights.session = LanLobby
	_eights.set_as_top_level(true)
	add_child(_eights)
	_eights.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_eights.leave_pressed.connect(_exit_room)
	_eights.hide()
	for extra: Control in [_fish, _murlan, _blackjack]:
		extra.session = LanLobby
		extra.set_as_top_level(true)
		add_child(extra)
		extra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		extra.leave_pressed.connect(_exit_room)
		extra.hide()
	_podium.set_as_top_level(true)
	add_child(_podium)
	_podium.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	LanLobby.night_ended.connect(_show_podium)
	LanLobby.roster_changed.connect(_refresh)
	LanLobby.match_changed.connect(_on_match_changed)
	LanLobby.connection_error.connect(_connected_error)
	LanLobby.joined_room.connect(func() -> void: _show_status(""))
	LanLobby.host_disconnected.connect(_host_left)
	LanLobby.room_notice.connect(_show_status)
	resized.connect(_fit_panel)
	_refresh()
	if not auto_join_address.is_empty():
		_address.text = auto_join_address
		auto_join_address = ""
		_submit_room.call_deferred()
	elif _name.text.is_empty():
		_name.grab_focus()
	elif open_for_join and _address.text.is_empty():
		_address.grab_focus()


func _submit_room() -> void:
	if LanLobby.is_joining():
		return
	SaveData.store("prefs", "name", _name.text.strip_edges())
	var target := _address.text.strip_edges()
	if open_for_join:
		SaveData.store("prefs", "address", target)
		if RoomCode.looks_like_code(target):
			var locals := WebBridge.guess_local_addresses() if WebBridge.is_web() else IP.get_local_addresses()
			target = RoomCode.decode(target, locals)
			if target.is_empty():
				_show_status("That room code doesn't match a room on this network. Check the code or type the address.")
				return
	# A secure https page may not reach ws:// on the LAN, so the web app joins from the host's own page.
	if open_for_join and WebBridge.is_web() and WebBridge.page_host().is_empty() and target.is_valid_ip_address():
		_show_status("Opening the room…")
		WebBridge.open_room(target, _name.text.strip_edges(), Profile.face())
		return
	var message := LanLobby.join_room(target, _name.text) if open_for_join else LanLobby.host_room(_name.text)
	_show_status(message if not message.is_empty() else ("Connecting…" if LanLobby.is_joining() else ""))
	_refresh()


func _refresh() -> void:
	var state := LanLobby.match_view()
	var game: String = state.get("game", "")
	_table.show_match(state if game == "old_maid" else {})
	_eights.show_match(state if game == "eights" else {})
	_fish.show_match(state if game == "fish" else {})
	_murlan.show_match(state if game == "murlan" else {})
	_blackjack.show_match(state if game == "blackjack" else {})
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
	_update_finder(_form.visible and not joining)
	if _form.visible:
		_title.text = "Join a Game" if open_for_join else "Host a Game"
	else:
		_show_lobby()
	_fit_panel.call_deferred()


func _build_room_finder() -> void:
	_form.add_child(Style.label("Rooms on this Wi-Fi", 16, Color("#bfe3ea")))
	_rooms_box.add_theme_constant_override("separation", 8)
	_form.add_child(_rooms_box)
	_searching = Style.label("Looking for rooms", 15, Color("#9fb8c2"))
	_form.add_child(_searching)
	set_process(true)


func _update_finder(wanted: bool) -> void:
	if not open_for_join:
		return
	if wanted:
		_finder.start_browsing()
	else:
		_finder.stop_browsing()
	_show_rooms()


func _show_rooms() -> void:
	if not open_for_join:
		return
	for child in _rooms_box.get_children():
		_rooms_box.remove_child(child)
		child.queue_free()
	var rooms: Array[Dictionary] = []
	if _finder.is_browsing():
		rooms = _finder.rooms()
	for room in rooms:
		_rooms_box.add_child(_room_row(room))
	_searching.visible = rooms.is_empty()
	_fit_panel.call_deferred()


func _room_row(room: Dictionary) -> Button:
	var full: bool = room.players >= room.max
	var detail := "in a game · watch" if room.in_game else ("full · watch" if full else "%d/%d" % [room.players, room.max])
	if not room.open:
		detail = "full"
	var label := "%s's room · %s · %s" % [room.name, room.game, detail]
	var row := Style.button(label, _join_found.bind(String(room.address)))
	row.custom_minimum_size.y = 56
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.clip_text = true
	row.add_theme_font_size_override("font_size", 18)
	row.disabled = not room.open
	return row


func _join_found(address: String) -> void:
	_address.text = address
	_submit_room()


func _process(_delta: float) -> void:
	if _searching != null and _searching.is_visible_in_tree():
		var step := Time.get_ticks_msec() / 400
		_searching.text = "Looking for rooms" + ".".repeat(step % 4)
		_searching.modulate.a = 0.65 + 0.35 * sin(Time.get_ticks_msec() / 500.0)


func _show_lobby() -> void:
	var game := LanLobby.game_id()
	_title.text = "%s Lobby" % LanLobby.game_title(game)
	var roster := LanLobby.players()
	if LanLobby.is_hosting():
		_body.add_child(Lobby.join_card(LanLobby.best_address(), LanLobby.room_code(), LanLobby.host_addresses(), LanLobby.web_url()))
	_body.add_child(Lobby.game_choice(game, LanLobby.is_hosting(), _choose_game))
	var teams: Control = preload("res://network/team_room.gd").room_row(LanLobby)
	if teams != null:
		_body.add_child(teams)
	var watching := roster.filter(func(player: Dictionary) -> bool: return player.get("watching", false)).size()
	var seated := roster.size() - watching
	var heading := "Players  %d / %d" % [seated, LanLobby.MAX_PLAYERS]
	if watching > 0:
		heading += "  ·  %d watching" % watching
	_body.add_child(Style.label(heading, 20))
	var leader := Lobby.leader_line(roster)
	if leader != null:
		_body.add_child(leader)
	var scoreboard := Scoreboard.new()
	_body.add_child(scoreboard)
	for player in roster:
		player.name = BotRow.list_name(player)
		scoreboard.faces.append(int(player.get("face", 0)))
	scoreboard.show_players(roster, LanLobby.local_player_id(), LanLobby.SERVER_ID)
	var bots: Control = BotRow.room_row(LanLobby)
	if bots != null:
		_body.add_child(bots)
	if LanLobby.is_hosting():
		var can_start := seated >= Round.MIN_PLAYERS
		var start := Style.button("Start Round" if can_start else "Waiting for players…", _start_round, true)
		start.custom_minimum_size.y = 54
		start.add_theme_font_size_override("font_size", 20)
		start.disabled = not can_start
		_body.add_child(start)
		if can_start:
			# The lobby can rebuild twice in one frame; only focus a button that is still shown.
			var start_ref: WeakRef = weakref(start)
			(func() -> void:
				var button := start_ref.get_ref() as Button
				if button != null and button.is_inside_tree():
					button.grab_focus()).call_deferred()
		if roster.any(func(player: Dictionary) -> bool: return int(player.get("rounds", 0)) > 0):
			var end_night := Style.button("End the night 🏆", func() -> void: LanLobby.end_night())
			end_night.custom_minimum_size.y = 48
			end_night.tooltip_text = "Show the podium on every device and start a new tally"
			_body.add_child(end_night)
	else:
		_add_text("Waiting for the host to start the round…")


func _choose_game(game: String) -> void:
	if LanLobby.set_game(game):
		Sfx.play("tap")


func _show_podium(podium: Array) -> void:
	var local_name := ""
	for player in LanLobby.players():
		if player.id == LanLobby.local_player_id():
			local_name = player.name
	_podium.present(podium, local_name)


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
