extends RefCounted
## Progress through one journey level, shared by the Crazy Eights and Go Fish sessions: rounds
## played, rounds won and the stars so far. Boss levels are best of several rounds.

var def: RefCounted
var level: Dictionary = {}
var played := 0
var wins := 0
var place := 0
var players := 0


func _init(journey: RefCounted, level_info: Dictionary) -> void:
	def = journey
	level = level_info


## Count a finished round. place is your 1-based place (1 = winner or shared win).
func record(finishing_place: int, player_count: int) -> void:
	played += 1
	place = finishing_place
	players = player_count
	if finishing_place == 1:
		wins += 1


## done: the level is decided (all rounds played, or a boss can no longer be cleared).
## stars: 0 until done, and 0 when failed.
func progress() -> Dictionary:
	var rounds: int = level.rounds
	var stars := 0
	var done := false
	if rounds > 1:
		var losses := played - wins
		done = played >= rounds or losses > 1
		stars = def.boss_stars(wins, rounds) if done else 0
	else:
		done = played >= 1
		stars = def.round_stars(place, players) if done else 0
	return {"done": done, "stars": stars, "wins": wins, "played": played, "rounds": rounds,
		"place": place, "players": players}
