extends RefCounted
## Crazy Eights puzzle "Empty your hand". Both hands are face up, there is no draw pile and
## the bot follows a fixed rule. Pure rules, no UI.
## Cards are suit * 13 + rank (rank 0 = Ace, rank 7 = the 8), as in the real game.
## State: {hand, bot, top, suit, passes}. A move is {card, suit} or {pass: true}.

const Round = preload("res://games/crazy_eights/eights_round.gd")
const Search = preload("res://games/puzzle/puzzle_search.gd")
const TYPE := "eights"
const TITLE := "Crazy Eights"
const RULE := "No draw pile: a player who cannot play passes (you may pass only then). Bot rule: it plays the first card in its hand order that matches, saving 8s for last; with an 8 it picks its most common suit. Two passes in a row end the game in a loss."
const SUIT_NAMES := ["clubs", "diamonds", "hearts", "spades"]
const SUIT_ICONS := ["♣", "♦", "♥", "♠"]
const SELF := "res://games/puzzle/puzzle_eights.gd"


static func generate(rng: RandomNumberGenerator) -> Dictionary:
	var last := {}
	for _try in range(120):
		var deck: Array[int] = []
		for card in range(Round.CARD_COUNT):
			deck.append(card)
		for index in range(deck.size() - 1, 0, -1):
			var other := rng.randi_range(0, index)
			var held := deck[index]
			deck[index] = deck[other]
			deck[other] = held
		var top := -1
		for card in deck:
			if Round.rank_of(card) != Round.EIGHT:
				top = card
				break
		deck.erase(top)
		var p := {"type": TYPE, "hand": deck.slice(0, 6), "bot": deck.slice(6, 6 + rng.randi_range(5, 6)),
			"top": top, "suit": Round.suit_of(top), "goal": "Empty your hand before the bot does", "rule": RULE}
		var mod: Variant = load(SELF)
		if Search.solve(mod, p, start_state(p)) == null:
			continue
		last = p
		if greedy_wins(p):
			continue
		if Search.count(mod, p, start_state(p), 7) > 6:
			continue
		return p
	return last if not last.is_empty() else _fallback()


static func start_state(p: Dictionary) -> Dictionary:
	return {"hand": p.hand.duplicate(), "bot": p.bot.duplicate(), "top": p.top, "suit": p.suit, "passes": 0}


static func key(s: Dictionary) -> String:
	return "%s|%s|%d|%d|%d" % [s.hand, s.bot, s.top, s.suit, s.passes]


static func status(_p: Dictionary, s: Dictionary) -> String:
	if s.hand.is_empty():
		return "won"
	if s.bot.is_empty() or int(s.passes) >= 2:
		return "lost"
	return "playing"


static func lost_reason(_p: Dictionary, s: Dictionary) -> String:
	return "The bot emptied its hand first." if s.bot.is_empty() else "Nobody could play: stalemate."


static func moves(_p: Dictionary, s: Dictionary) -> Array:
	var out: Array = []
	for card: int in s.hand:
		if not Round.is_playable(card, s.top, s.suit):
			continue
		if Round.rank_of(card) == Round.EIGHT:
			for suit in range(4):
				out.append({"card": card, "suit": suit})
		else:
			out.append({"card": card, "suit": Round.suit_of(card)})
	if out.is_empty():
		out.append({"pass": true})
	return out


static func describe(move: Dictionary) -> String:
	if move.has("pass"):
		return "Pass"
	var text := "%s%s" % [_rank(int(move.card)), SUIT_ICONS[Round.suit_of(int(move.card))]]
	if Round.rank_of(int(move.card)) == Round.EIGHT:
		text += ", then call %s" % SUIT_ICONS[int(move.suit)]
	return text


static func apply(_p: Dictionary, s: Dictionary, move: Dictionary) -> Dictionary:
	var next: Dictionary = s.duplicate(true)
	var log := ""
	if move.has("pass"):
		next.passes = int(next.passes) + 1
		log = "You pass."
	else:
		next.hand.erase(move.card)
		next.top = move.card
		next.suit = move.suit
		next.passes = 0
		log = "You: %s." % describe(move)
	if next.hand.is_empty() or int(next.passes) >= 2:
		return {"state": next, "log": log}
	var card := bot_choice(next.bot, int(next.top), int(next.suit))
	if card < 0:
		next.passes = int(next.passes) + 1
		return {"state": next, "log": log + " The bot cannot play and passes."}
	next.bot.erase(card)
	next.top = card
	next.passes = 0
	next.suit = Round.suit_of(card)
	if Round.rank_of(card) == Round.EIGHT:
		next.suit = common_suit(next.bot, next.suit)
	return {"state": next, "log": log + " Bot: %s%s%s." % [_rank(card), SUIT_ICONS[Round.suit_of(card)],
		(" calls " + SUIT_ICONS[int(next.suit)]) if Round.rank_of(card) == Round.EIGHT else ""]}


## The bot's rule: first matching card in hand order, 8s only when nothing else fits; -1 = pass.
static func bot_choice(bot: Array, top: int, suit: int) -> int:
	var eight := -1
	for card: int in bot:
		if not Round.is_playable(card, top, suit):
			continue
		if Round.rank_of(card) == Round.EIGHT:
			if eight < 0:
				eight = card
		else:
			return card
	return eight


## Most common suit among cards (ties go to the lowest suit); fallback when there are none.
static func common_suit(cards: Array, fallback: int) -> int:
	var counts := [0, 0, 0, 0]
	for card: int in cards:
		counts[Round.suit_of(card)] += 1
	var best := -1
	for suit in range(4):
		if counts[suit] > 0 and (best < 0 or counts[suit] > counts[best]):
			best = suit
	return best if best >= 0 else fallback


## A naive player who follows the bot's own rule. Used to reject easy puzzles.
static func greedy_wins(p: Dictionary) -> bool:
	var s := start_state(p)
	while status(p, s) == "playing":
		var card := bot_choice(s.hand, int(s.top), int(s.suit))
		var move := {"pass": true}
		if card >= 0:
			move = {"card": card, "suit": common_suit(s.hand.filter(func(c: int) -> bool: return c != card), Round.suit_of(card))}
			if Round.rank_of(card) != Round.EIGHT:
				move.suit = Round.suit_of(card)
		s = apply(p, s, move).state
	return status(p, s) == "won"


static func _rank(card: int) -> String:
	return ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"][Round.rank_of(card)]


static func _fallback() -> Dictionary:
	return {"type": TYPE, "hand": [0, 14, 20, 33, 7, 40], "bot": [13, 27, 5, 18, 44], "top": 26, "suit": 2,
		"goal": "Empty your hand before the bot does", "rule": RULE}
