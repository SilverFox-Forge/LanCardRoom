extends RefCounted
## Old Maid puzzle "Pass the Joker". Both hands are face up. Each turn you take one card of
## your choice from the bot's hand; the bot then takes your LEFTMOST card. Matching ranks
## are discarded at once, a drawn card that does not match goes to the right end of the
## hand. Whoever is empty-handed is safe; empty your hand (the Joker must end up with the
## bot) within N draws. Pure rules, no UI.
## State: {me, bot, draws}. A move is {index} (a card of the bot's hand). Joker is id 52.

const Search = preload("res://games/puzzle/puzzle_search.gd")
const JOKER := 52
const TYPE := "maid"
const TITLE := "Old Maid"
const SELF := "res://games/puzzle/puzzle_maid.gd"
const RULE := "Each turn you take any card from the bot's hand, then the bot takes your leftmost card. A card matching one in the taker's hand (same rank) is discarded as a pair; otherwise it joins on the right."


static func generate(rng: RandomNumberGenerator) -> Dictionary:
	var last := {}
	var mod: Variant = load(SELF)
	for _try in range(150):
		var count := rng.randi_range(4, 6)
		var ranks: Array[int] = []
		while ranks.size() < count:
			var rank := rng.randi_range(0, 12)
			if not ranks.has(rank):
				ranks.append(rank)
		var me: Array = []
		var bot: Array = []
		for rank in ranks:
			var suit := rng.randi_range(0, 3)
			me.append(suit * 13 + rank)
			bot.append(((suit + rng.randi_range(1, 3)) % 4) * 13 + rank)
		_shuffle(me, rng)
		_shuffle(bot, rng)
		var holder: Array = me if rng.randf() < 0.5 else bot
		holder.insert(rng.randi_range(0, holder.size()), JOKER)
		var best := 0
		for limit in range(2, 10):
			var p := _build(me, bot, limit)
			if Search.solve(mod, p, start_state(p)) != null:
				best = limit
				break
		if best < 3:
			continue
		var tight := _build(me, bot, best)
		last = tight
		if greedy_wins(tight, true) or greedy_wins(tight, false):
			continue
		if Search.count(mod, tight, start_state(tight), 6) > 4:
			continue
		return tight
	return last if not last.is_empty() else _build([3, 17, 31, 52], [29, 16, 4, 44], 4)


static func _build(me: Array, bot: Array, limit: int) -> Dictionary:
	return {"type": TYPE, "me": me.duplicate(), "bot": bot.duplicate(), "limit": limit,
		"goal": "Get rid of every card within %d draws (give the bot the Joker)" % limit, "rule": RULE}


static func start_state(p: Dictionary) -> Dictionary:
	return {"me": p.me.duplicate(), "bot": p.bot.duplicate(), "draws": 0}


static func key(s: Dictionary) -> String:
	return "%s|%s|%d" % [s.me, s.bot, s.draws]


static func status(p: Dictionary, s: Dictionary) -> String:
	if s.me.is_empty():
		return "won"
	if s.bot.is_empty() or int(s.draws) >= int(p.limit):
		return "lost"
	return "playing"


static func lost_reason(p: Dictionary, s: Dictionary) -> String:
	if s.bot.is_empty():
		return "The bot got rid of all its cards: you are stuck with the Joker."
	return "Out of draws (%d) with cards still in your hand." % int(p.limit)


static func moves(_p: Dictionary, s: Dictionary) -> Array:
	var out: Array = []
	for index in range(s.bot.size()):
		out.append({"index": index})
	return out


static func apply(_p: Dictionary, s: Dictionary, move: Dictionary) -> Dictionary:
	var next: Dictionary = s.duplicate(true)
	var taken: int = next.bot[int(move.index)]
	next.bot.remove_at(int(move.index))
	next.draws = int(next.draws) + 1
	var log := "You take %s" % name_of(taken)
	log += _take(next.me, taken)
	if next.me.is_empty() or next.bot.is_empty():
		return {"state": next, "log": log + "."}
	var given: int = next.me[0]
	next.me.remove_at(0)
	log += ". The bot takes your %s" % name_of(given)
	log += _take(next.bot, given) + "."
	return {"state": next, "log": log}


## Put a drawn card into hand, or pair it off. Returns the log suffix.
static func _take(hand: Array, card: int) -> String:
	if card != JOKER:
		for held: int in hand:
			if held != JOKER and held % 13 == card % 13:
				hand.erase(held)
				return " (pair, discarded)"
	hand.append(card)
	return ""


static func name_of(card: int) -> String:
	if card == JOKER:
		return "the Joker"
	return ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"][card % 13] + ["♣", "♦", "♥", "♠"][int(card / 13.0)]


static func describe(move: Dictionary, s: Dictionary) -> String:
	return "Take the %s" % name_of(s.bot[int(move.index)])


## A naive player: always the bot's leftmost (or rightmost) card.
static func greedy_wins(p: Dictionary, leftmost: bool) -> bool:
	var s := start_state(p)
	while status(p, s) == "playing":
		s = apply(p, s, {"index": 0 if leftmost else s.bot.size() - 1}).state
	return status(p, s) == "won"


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for index in range(list.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var held: Variant = list[index]
		list[index] = list[other]
		list[other] = held
