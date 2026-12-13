extends "res://games/journey/boss.gd"
## Old Maid boss tricks, used by solo_round.gd at boss levels (see games/journey/boss_cast.gd).
## - "shuffle" (Shuffle Storm): twice per round, the boss reshuffles its hand right before you
##   draw from it. It sits at seat 1, the hand you draw from.
## - "peek" (Sneak Peek): once per round, when the boss reaches into your hand it looks at that
##   card; if it is the Joker it takes a different card. It sits at the last seat, which draws
##   from you. Both are announced in the boss bubble as they happen.

const Round = preload("res://games/old_maid/old_maid_round.gd")


static func for_level(level: int) -> RefCounted:
	return load("res://games/old_maid/maid_boss.gd").new().setup("old_maid", level)


## Should the boss shuffle before you draw from target? Fires at most twice per round.
func storm(target: int, hand_size: int) -> bool:
	if target != seat or hand_size < 2 or not ready_to("shuffle", 2):
		return false
	# Spread the two storms over the round; always storm when few cards are left.
	if hand_size > 3 and randf() < 0.4:
		return false
	use("shuffle", "Shuffle storm! 🔀 Find the Joker now!" if used.get("shuffle", 0) == 0 else "One more shuffle! 🔀")
	return true


## The slot the boss really draws when it reaches into your hand at slot.
func peek(drawer: int, target: int, slot: int, round: Round, rng: RandomNumberGenerator) -> int:
	if drawer != seat or target != 0 or not ready_to("peek"):
		return slot
	var size: int = round.public_state().hand_sizes[0]
	if round.card_at_slot(slot) == Round.JOKER and size > 1:
		var other := rng.randi_range(0, size - 2)
		use("peek", "I peeked at your hand 👀 …that's the Joker. No thanks!")
		return other if other < slot else other + 1
	use("peek", "I peeked at your hand 👀 Looks safe to me!")
	return slot
