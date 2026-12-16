extends RefCounted
## The host's lobby row for bots (network/lan_bots.gd): "Add friend bot", the choices, and a
## remove button for each seated bot. Guests get nothing here; they see bots in the player list.

const Style = preload("res://ui/style.gd")
const LanBots = preload("res://network/lan_bots.gd")
const Friends = preload("res://ui/friends.gd")
const FRIEND_MARK := "🤝"

## The choices stay open while the lobby rebuilds.
static var _open := false


## The name as the lobby list shows it: "🤝 Pip" for a friend bot, "Pip · Bot" otherwise.
static func list_name(player: Dictionary) -> String:
	if LanBots.is_friend_bot(player):
		return "%s %s" % [FRIEND_MARK, player.name]
	if LanBots.is_bot(player):
		return "%s · Bot" % player.name
	return String(player.name)


## null for guests, and for a host with no bots and no free seat.
static func room_row(lobby: Node) -> Control:
	if not lobby.is_hosting() or lobby.get("_game") != null:
		return null
	var seated: Array = lobby.players().filter(func(player: Dictionary) -> bool: return LanBots.is_bot(player))
	var can_add := LanBots.can_add(lobby)
	if seated.is_empty() and not can_add:
		return null
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	if not seated.is_empty():
		var bots_row := HFlowContainer.new()
		bots_row.add_theme_constant_override("h_separation", 8)
		bots_row.add_theme_constant_override("v_separation", 6)
		box.add_child(bots_row)
		for player: Dictionary in seated:
			var remove := Style.button("✕ " + list_name(player), func() -> void: LanBots.remove(lobby, int(player.id)))
			remove.custom_minimum_size.y = 44
			remove.tooltip_text = "Take %s out of the room" % player.name
			bots_row.add_child(remove)
	if not can_add:
		return box
	var flip := func() -> void:
		_open = not _open
		lobby.roster_changed.emit()
	var toggle := Style.button(("▾ " if _open else "+ ") + "Add friend bot", flip, _open)
	toggle.custom_minimum_size.y = 48
	toggle.tooltip_text = "Fill an empty seat with a bot. It plays on this device."
	box.add_child(toggle)
	if not _open:
		return box
	if not LanBots.has_friends():
		var hint := Style.label("Win %d games against a bot to make it a friend. Until then, pick a bot from the classic cast." % Friends.WINS_NEEDED, 14, Color("#9fb8c2"))
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for pick: Dictionary in LanBots.choices(lobby):
		var bot_name := String(pick.name)
		var text := ("%s %s" % [FRIEND_MARK, bot_name]) if pick.friend else ("%s · Bot" % bot_name)
		var seat_bot := func() -> void:
			if LanBots.add(lobby, bot_name):
				Sfx.play("tap")
		var button := Style.button(text, seat_bot, pick.friend)
		button.custom_minimum_size.y = 46
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		grid.add_child(button)
	return box
