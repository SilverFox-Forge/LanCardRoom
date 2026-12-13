extends RefCounted
## Team Murlan in the LAN room: the host's "Teams" switch and the lobby line that shows it.
## The switch lives on the host's own roster entry (roster[0].teams), so it reaches every
## guest with the normal roster update and needs nothing new in lan_lobby.gd. It only counts
## when the game is Murlan and four people take the seats (partners: seats 1 + 3 vs 2 + 4).

const Style = preload("res://ui/style.gd")
const Teams = preload("res://games/murlan/murlan_teams.gd")


## Will the next Murlan round be played in teams?
static func enabled(lobby: Node) -> bool:
	if lobby == null or lobby.call("game_id") != "murlan":
		return false
	var roster: Array = lobby.call("players")
	return roster.size() >= Teams.SEATS and bool(roster[0].get("teams", false))


## Host only, in the lobby.
static func set_enabled(lobby: Node, on: bool) -> bool:
	if lobby == null or not lobby.call("is_hosting") or lobby.get("_game") != null:
		return false
	var roster: Array = lobby.get("_roster")
	if roster.is_empty():
		return false
	roster[0].teams = on
	lobby.call("_publish_roster")
	return true


## The lobby row: a switch for the host, a line for guests. null when it does not apply.
static func room_row(lobby: Node) -> Control:
	if lobby.call("game_id") != "murlan":
		return null
	var roster: Array = lobby.call("players")
	var on: bool = not roster.is_empty() and bool(roster[0].get("teams", false))
	var ready: bool = roster.size() >= Teams.SEATS
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	if lobby.call("is_hosting"):
		var text := "Teams 2 vs 2: %s" % ("ON ✓" if on else "off")
		var button := Style.button(text, func() -> void: set_enabled(lobby, not on), on and ready)
		button.custom_minimum_size.y = 48
		button.disabled = not ready
		button.tooltip_text = "Partners sit opposite and win together"
		box.add_child(button)
	if not ready:
		if lobby.call("is_hosting"):
			box.add_child(Style.label("Teams need 4 players.", 14, Color("#9fb8c2")))
		return box
	if not on:
		return box if lobby.call("is_hosting") else null
	var names := []
	for seat in range(Teams.SEATS):
		names.append(String(roster[seat].name))
	for team in range(2):
		var line := Style.label("%s %s: %s + %s" % [Teams.ICONS[team], Teams.NAMES[team], names[team], names[team + 2]], 16, Teams.COLORS[team])
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		box.add_child(line)
	box.add_child(Style.label("First out wins for the team, unless the partner is left last.", 13, Color("#bfe3ea")))
	return box
