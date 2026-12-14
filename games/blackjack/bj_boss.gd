extends "res://games/journey/boss.gd"
## Blackjack bosses deal the cards instead of sitting at the table (boss_cast.gd, "blackjack").
## - "h17" (Soft 17): the dealer hits soft 17. Set as a table option; announced the first
##   time each hand that it really draws on soft 17.
## - "push22" (Twenty-Two): a dealer total of exactly 22 pushes every hand still standing.
##   Announced when it happens.
## The boss has no seat, so dealer() marks it present and sets the face for its bubble.

const DEALER_SEAT := 99


static func for_level(level: int) -> RefCounted:
	return load("res://games/blackjack/bj_boss.gd").new().setup("blackjack", level)


## Put the boss in the dealer's chair. Inert when the level has no boss.
func dealer(dealer_face: int) -> void:
	if not name.is_empty():
		seat = DEALER_SEAT
		face = dealer_face


## Table options the boss's tricks switch on.
func table_options() -> Dictionary:
	var out := {}
	if has("h17"):
		out.h17 = true
	if has("push22"):
		out.push22 = true
	return out


## Call after each dealer step with the round's last_action.
func after_dealer(last: Dictionary) -> void:
	if last.get("kind", "") == "dealer_hit" and last.get("soft17", false) and ready_to("h17"):
		use("h17", "Soft 17? I hit it! 👑")
	elif last.get("kind", "") == "settle" and last.get("push22", false) and ready_to("push22"):
		use("push22", "Twenty-two! Every bet pushes. 😏")
