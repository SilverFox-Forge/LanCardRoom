extends "res://games/journey/boss.gd"
## Go Fish boss tricks, used by fish_session.gd at boss levels (see boss_cast.gd).
## - "deep" (Deep Dive): once per round, when the boss goes fishing it catches a second card
##   from the pond (Rules.boss_fish).
## - "double" (Double Cast): once per round, after the boss hears "Go fish!" and the turn would
##   pass, it asks again (Rules.boss_turn).
## A boss with both uses at most one per ask. Each is announced in the boss bubble.

const Rules = preload("res://games/go_fish/fish_round.gd")


static func for_level(level: int) -> RefCounted:
	return load("res://games/go_fish/fish_boss.gd").new().setup("fish", level)


## Call right after seat's ask was applied.
func after_ask(round: Rules, seat_id: int) -> void:
	if seat_id != seat or not round.is_running():
		return
	var entry: Dictionary = round.public_state().last_action
	if not entry.get("fished", false):
		return
	if ready_to("deep") and round.boss_fish(seat_id):
		use("deep", "Deep dive! 🌊 I catch a second card.")
		return
	if ready_to("double") and not entry.get("again", false) and round.boss_turn(seat_id):
		use("double", "Double cast! 🎣 I ask again.")
