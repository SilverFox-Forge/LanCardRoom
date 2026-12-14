extends RefCounted
## How blackjack bots play, bet and talk. Hard plays basic strategy for this table (6 decks,
## dealer stands on soft 17, double after split); Normal plays a simple version; Easy is a bit
## reckless: it hits too often, doubles on a whim and splits most pairs.

const Rules = preload("res://games/blackjack/bj_rules.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const Bots = preload("res://games/old_maid/bots.gd")

## Things bots say at the blackjack table, by moment.
const LINES := {
	"blackjack": ["Blackjack, baby!", "Twenty-one!", "Ace and a face!", "Natural!"],
	"bust": ["Too many!", "Oof, bust.", "Greedy paws…", "Should've stood."],
	"win": ["Pay me!", "Chips, chips, chips!", "Beat the house!", "Lovely hand!"],
	"lose": ["The house wins this one.", "Hmph.", "Next hand is mine.", "Rats!"],
	"double": ["Double down!", "Feeling lucky!", "All in on this one… well, double."],
	"split": ["Split 'em!", "Two hands, twice the fun!"],
	"insure": ["Better safe than sorry.", "I'll take insurance."],
	"rebuy": ["Back with fresh chips!", "One more stack, please!"],
}


## "hit", "stand", "double" or "split" for the bot's hand. legal comes from the round.
static func decide(cards: Array, dealer_up: int, legal: Array, skill: int) -> String:
	var choice := ""
	match skill:
		Difficulty.HARD:
			choice = _basic(cards, dealer_up, legal)
		Difficulty.EASY:
			choice = _reckless(cards, legal)
		_:
			choice = _simple(cards, dealer_up, legal)
	return choice if legal.has(choice) else ("stand" if Rules.value(cards) >= 17 or not legal.has("hit") else "hit")


## Insurance is a poor bet, so only Easy bots sometimes take it.
static func wants_insurance(skill: int) -> bool:
	return skill == Difficulty.EASY and randf() < 0.5


## A bet for chips in hand: Hard bets a steady 5%, Normal 5-10%, Easy up to a fifth.
static func bet(chips: int, min_bet: int, skill: int) -> int:
	var share := 0.05
	match skill:
		Difficulty.EASY:
			share = randf_range(0.05, 0.2)
		Difficulty.NORMAL:
			share = randf_range(0.05, 0.1)
	var amount := int(round(chips * share / 5.0)) * 5
	return clampi(maxi(amount, min_bet), min_bet, mini(chips, 5000))


static func line(bot: String, moment: String) -> String:
	if moment == "win" and randf() < 0.4:
		return Bots.line(bot, "safe")
	if moment == "lose" and randf() < 0.3:
		return Bots.line(bot, "lose")
	var pool: Array = LINES.get(moment, ["…"])
	return pool[randi_range(0, pool.size() - 1)]


static func _up(dealer_up: int) -> int:
	var up := Rules.points(dealer_up)
	return 11 if up == 1 else up


static func _basic(cards: Array, dealer_up: int, legal: Array) -> String:
	var up := _up(dealer_up)
	var can_double := legal.has("double")
	if legal.has("split"):
		var pair := Rules.points(cards[0])
		var split := false
		match pair:
			1, 8:
				split = true
			9:
				split = up in [2, 3, 4, 5, 6, 8, 9]
			7, 2, 3:
				split = up <= 7
			6:
				split = up <= 6
			4:
				split = up in [5, 6]
		if split:
			return "split"
	var info := Rules.total(cards)
	var total: int = info.value
	if info.soft:
		if total >= 20:
			return "stand"
		if total == 19:
			return "double" if up == 6 and can_double else "stand"
		if total == 18:
			if up <= 6:
				return "double" if can_double and up >= 3 else "stand"
			return "stand" if up <= 8 else "hit"
		var low := {17: 3, 16: 4, 15: 4, 14: 5, 13: 5}
		return "double" if can_double and up >= int(low.get(total, 5)) and up <= 6 else "hit"
	if total >= 17:
		return "stand"
	if total >= 13:
		return "stand" if up <= 6 else "hit"
	if total == 12:
		return "stand" if up >= 4 and up <= 6 else "hit"
	if total == 11:
		return "double" if can_double and up <= 10 else "hit"
	if total == 10:
		return "double" if can_double and up <= 9 else "hit"
	if total == 9:
		return "double" if can_double and up >= 3 and up <= 6 else "hit"
	return "hit"


static func _simple(cards: Array, dealer_up: int, legal: Array) -> String:
	var up := _up(dealer_up)
	if legal.has("split") and Rules.points(cards[0]) in [1, 8]:
		return "split"
	var info := Rules.total(cards)
	var total: int = info.value
	if info.soft:
		return "stand" if total >= 18 else "hit"
	if total >= 17:
		return "stand"
	if total >= 12:
		return "stand" if up <= 6 else "hit"
	if legal.has("double") and (total == 11 or (total == 10 and up <= 9)):
		return "double"
	return "hit"


static func _reckless(cards: Array, legal: Array) -> String:
	if legal.has("split") and randf() < 0.5:
		return "split"
	var info := Rules.total(cards)
	var total: int = info.value
	if legal.has("double") and total >= 9 and total <= 11 and randf() < 0.4:
		return "double"
	if info.soft:
		return "stand" if total >= 19 else "hit"
	if total <= 14:
		return "hit"
	if total <= 16:
		return "hit" if randf() < 0.5 else "stand"
	return "hit" if total == 17 and randf() < 0.1 else "stand"
