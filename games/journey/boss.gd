extends RefCounted
## A journey boss at the table: which seat it holds, which tricks it may use, how often each
## fired this round, and the latest thing it said. A plain instance (no boss) does nothing,
## so sessions can always call it. Each game extends this with its tricks (*_boss.gd).
## The screen shows `note` in a bubble (games/journey/boss_note.gd) whenever note_id changes.

const BossCast = preload("res://games/journey/boss_cast.gd")

var game := ""
var name := ""
var tricks: Array = []
var seat := -1
var face := 0
## Uses of each trick this round.
var used := {}
## Times each trick fired since this boss was made (tests read it).
var fired := {}
var note := ""
var note_id := 0


## The boss for a journey level of game, or an inert boss when the level has none.
func setup(game_id: String, level: int) -> RefCounted:
	var info := BossCast.boss(game_id, level)
	game = game_id
	if not info.is_empty():
		name = info.name
		tricks = info.tricks
	return self


func active() -> bool:
	return not tricks.is_empty() and seat > 0


func has(trick: String) -> bool:
	return seat > 0 and tricks.has(trick)


## Find the boss in the seated roster ([{name, face}...]).
func seat_in(roster: Array) -> bool:
	seat = -1
	for index in range(1, roster.size()):
		if roster[index].name == name and not name.is_empty():
			seat = index
			face = int(roster[index].get("face", 0))
	return true


## Call at every deal. The first round of a level opens with the boss's intro line.
func start_round(round_number: int) -> void:
	used.clear()
	if active() and round_number <= 1:
		say(BossCast.intro(game, name))


## May trick fire once more this round (limit uses per round)?
func ready_to(trick: String, limit := 1) -> bool:
	return has(trick) and int(used.get(trick, 0)) < limit


func use(trick: String, line: String) -> void:
	used[trick] = int(used.get(trick, 0)) + 1
	fired[trick] = int(fired.get(trick, 0)) + 1
	say(line)


func say(line: String) -> void:
	note = "%s: %s" % [name, line]
	note_id += 1
