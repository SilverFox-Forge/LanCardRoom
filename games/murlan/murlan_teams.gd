extends RefCounted
## Team Murlan (2 vs 2), pure rules shared by the round, the LAN match, the solo session and
## the table. Exactly four seats; partners sit opposite: seats 0 + 2 are Team Sun, 1 + 3 are
## Team Moon (team = seat % 2).
##
## Who wins: the common Albanian team rule. The team whose player goes out FIRST wins, as long
## as that player's partner is not left last (the Murlan). If the partner is the Murlan, the
## other team wins instead. So:
## - both partners out first and second: their team wins at once (the round stops there);
## - first out + partner second-to-last: that team wins;
## - first out + partner last: the other team wins.
## The round ends as soon as one team has both players out, or when one player is left.
## Partners may not bomb each other's play. The exchange before the next round is between the
## winning team's first-out player (receives the best card) and the losing team's last player.
## Night points: +2 for each player of the winning team.

const NAMES := ["Team Sun", "Team Moon"]
const COLORS := [Color("#f2b45a"), Color("#6fc3e8")]
const ICONS := ["☀", "🌙"]
const SEATS := 4
const POINTS := 2


static func team_of(seat: int) -> int:
	return posmod(seat, 2)


static func partner(seat: int) -> int:
	return (seat + 2) % SEATS


static func members(team: int) -> Array[int]:
	var seats: Array[int] = [team, team + 2]
	return seats


## Both players of a team are out (order lists the seats already out, in order).
static func team_out(out_order: Array) -> bool:
	for team in range(2):
		if out_order.has(team) and out_order.has(team + 2):
			return true
	return false


## The winning team for a complete finishing order (first out first, the Murlan last).
static func winning_team(order: Array) -> int:
	if order.size() < 2:
		return -1
	var first: int = order[0]
	if order[-1] == partner(first):
		return 1 - team_of(first)
	return team_of(first)


## [winner seat, loser seat] for the exchange before the next round.
static func exchange_pair(order: Array) -> Array:
	var team := winning_team(order)
	var winner := -1
	var loser := -1
	for seat: int in order:
		if team_of(seat) == team and winner < 0:
			winner = seat
		if team_of(seat) != team:
			loser = seat
	return [winner, loser]


static func night_points(order: Array) -> Array[int]:
	var team := winning_team(order)
	var points: Array[int] = []
	for seat in range(SEATS):
		points.append(POINTS if team_of(seat) == team else 0)
	return points


static func winners(order: Array) -> Array[int]:
	var team := winning_team(order)
	var none: Array[int] = []
	return members(team) if team >= 0 else none


## Why the team won, for the result panel.
static func reason(order: Array) -> String:
	var first: int = order[0]
	if winning_team(order) != team_of(first):
		return "%s went out first, but their partner was left last." % NAMES[team_of(first)]
	if order.size() >= 2 and order[1] == partner(first):
		return "Both partners went out first. A clean sweep!"
	return "First out, and the partner was not left last."
