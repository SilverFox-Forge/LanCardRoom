extends RefCounted
## Team Murlan on the table and in the result panel: a small coloured team pill by every seat
## portrait, the team headline and the reason it won. Only acts when view.teams is true.

const Style = preload("res://ui/style.gd")
const Teams = preload("res://games/murlan/murlan_teams.gd")


## Pills beside the portraits. points maps seats to their portrait centres.
static func decorate(pieces: Control, view: Dictionary, points: Dictionary) -> void:
	if not view.get("teams", false):
		return
	var you: int = view.get("your_seat", -1)
	for seat in range(Teams.SEATS):
		if not points.has(seat):
			continue
		var team := Teams.team_of(seat)
		var text := "%s %s" % [Teams.ICONS[team], "Partner" if you >= 0 and seat == Teams.partner(you) else Teams.NAMES[team].trim_prefix("Team ")]
		var pill := Style.label(text, 12, Style.INK)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pill.tooltip_text = Teams.NAMES[team]
		pill.add_theme_stylebox_override("normal", Style.trim(Teams.COLORS[team], Color("#fff2b0"), 9, 2))
		pieces.add_child(pill)
		pill.reset_size()
		var at: Vector2 = points[seat]
		pill.position = at + Vector2(-pill.size.x - 26.0, -46.0)


## The result headline in team play: "Team Sun wins! ☀" or "Your team wins! 🏆".
static func title(view: Dictionary) -> String:
	var team: int = view.get("winning_team", -1)
	if team < 0:
		return "Round over"
	var you: int = view.get("your_seat", -1)
	if you >= 0:
		return "Your team wins! 🏆" if Teams.team_of(you) == team else "%s wins %s" % [Teams.NAMES[team], Teams.ICONS[team]]
	return "%s wins %s" % [Teams.NAMES[team], Teams.ICONS[team]]


## One line under the headline: who partnered whom and why the team won.
static func reason(view: Dictionary) -> String:
	var order: Array = view.get("finish_order", [])
	return Teams.reason(order) if not order.is_empty() else ""


static func color(seat: int) -> Color:
	return Teams.COLORS[Teams.team_of(seat)]
