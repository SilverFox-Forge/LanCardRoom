extends RefCounted
## Murlan cards and combinations: pure, static, no state. Used by the round, the bots and
## the table's selection hint.
##
## Cards: 0-51 are suit * 13 + rank (suits clubs, diamonds, hearts, spades; rank 0 = Ace),
## as in CardArt. 52 is the black Joker and 53 the red Joker.
## Power, low to high: 3 4 5 6 7 8 9 10 J Q K A 2, black Joker, red Joker (0-14).
## Combinations: single, pair, triple, run (5+ consecutive powers from 3 up to A; no 2s or
## Jokers), bomb (four of a kind, or both Jokers: the top bomb).
## A play beats the table when it is the same kind and size with a higher power (a run by
## its top card), or when it is a bomb and the table is not a bomb or is a lower bomb.

## Journey rule: "all" (classic), "none" (no bombs at all) or "jokers" (only both Jokers).
## Set by the solo session for a level and reset to "all" afterwards; classify() obeys it, so the
## round, the bots and the table hints all agree.
static var bombs := "all"

const BLACK_JOKER := 52
const RED_JOKER := 53
const DECK_SIZE := 54
## The 3 of spades: suit 3 * 13 + rank index 2. Its holder leads the first round.
const THREE_OF_SPADES := 41
const MIN_RUN := 5
const RUN_TOP := 11  ## Ace: the highest power allowed in a run
const TWO := 12
const JOKER_BOMB_POWER := 100
const NAMES := ["3", "4", "5", "6", "7", "8", "9", "10", "Jack", "Queen", "King", "Ace", "2", "black Joker", "red Joker"]
const PLURALS := ["3s", "4s", "5s", "6s", "7s", "8s", "9s", "10s", "Jacks", "Queens", "Kings", "Aces", "2s"]
const SHORT := ["3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A", "2"]


static func power(card: int) -> int:
	if card == BLACK_JOKER:
		return 13
	if card == RED_JOKER:
		return 14
	return posmod(card % 13 - 2, 13)


static func is_joker(card: int) -> bool:
	return card == BLACK_JOKER or card == RED_JOKER


## Hand order: by power, then suit. The Jokers end up on the right.
static func sorted(cards: Array) -> Array[int]:
	var out: Array[int] = []
	out.assign(cards)
	out.sort_custom(func(a: int, b: int) -> bool:
		return power(a) * 64 + a < power(b) * 64 + b)
	return out


static func combo(kind: String, count: int, value: int) -> Dictionary:
	return {"kind": kind, "size": count, "power": value}


## {kind, size, power} for a valid combination, or {} when the cards make no combination.
static func classify(cards: Array) -> Dictionary:
	var count := cards.size()
	if count == 0 or not _distinct_cards(cards):
		return {}
	var powers: Array[int] = []
	for card: int in cards:
		powers.append(power(card))
	powers.sort()
	if count == 1:
		return combo("single", 1, powers[0])
	if count == 2 and powers[0] == 13 and powers[1] == 14:
		return combo("bomb", 2, JOKER_BOMB_POWER) if bombs != "none" else {}
	if powers[0] == powers[-1] and powers[0] <= TWO:
		match count:
			2: return combo("pair", 2, powers[0])
			3: return combo("triple", 3, powers[0])
			4: return combo("bomb", 4, powers[0]) if bombs == "all" else {}
	if count >= MIN_RUN and powers[-1] <= RUN_TOP:
		for index in range(1, count):
			if powers[index] != powers[index - 1] + 1:
				return {}
		return combo("run", count, powers[-1])
	return {}


## True when play may go on top of table. An empty table takes any valid combination.
static func beats(play: Dictionary, table: Dictionary) -> bool:
	if play.is_empty():
		return false
	if table.is_empty():
		return true
	if play.kind == "bomb":
		return table.kind != "bomb" or int(play.power) > int(table.power)
	if table.kind == "bomb":
		return false
	return play.kind == table.kind and play.size == table.size and int(play.power) > int(table.power)


## Every distinct play from hand that may go on table: [{cards, combo}], low to high within
## each kind. Pairs and triples use the lowest suits; runs take one card per power.
static func legal_plays(hand: Array, table: Dictionary) -> Array[Dictionary]:
	var groups := by_power(hand)
	var plays: Array[Dictionary] = []
	for value in range(15):
		var cards: Array = groups[value]
		for take in range(1, mini(cards.size(), 4) + 1):
			if take > 1 and value > TWO:
				break
			_offer(plays, cards.slice(0, take), table)
	if not groups[13].is_empty() and not groups[14].is_empty():
		_offer(plays, [BLACK_JOKER, RED_JOKER], table)
	for low in range(0, RUN_TOP - MIN_RUN + 2):
		var run: Array = []
		for value in range(low, RUN_TOP + 1):
			if groups[value].is_empty():
				break
			run.append(groups[value][0])
			if run.size() >= MIN_RUN:
				_offer(plays, run.duplicate(), table)
	return plays


## Cards grouped by power: 15 arrays, each sorted by id.
static func by_power(hand: Array) -> Array:
	var groups: Array = []
	for value in range(15):
		groups.append([])
	for card: int in sorted(hand):
		groups[power(card)].append(card)
	return groups


## The single highest card: what the Murlan must hand to the winner.
static func highest(hand: Array) -> int:
	var cards := sorted(hand)
	return cards[-1] if not cards.is_empty() else -1


## A short name for a combination: "Pair of 9s", "Run 3 to 7", "Joker bomb".
static func describe(value: Dictionary) -> String:
	if value.is_empty():
		return ""
	var top: int = value.power
	match String(value.kind):
		"single":
			return ("The " if top >= 13 else "Single ") + NAMES[top]
		"pair":
			return "Pair of " + PLURALS[top]
		"triple":
			return "Three " + PLURALS[top]
		"run":
			return "Run %s to %s" % [SHORT[top - int(value.size) + 1], SHORT[top]]
		"bomb":
			return "Joker bomb!" if top == JOKER_BOMB_POWER else "Bomb! Four " + PLURALS[top]
	return ""


## What a play must be to go on table, for the hint line.
static func needed(table: Dictionary) -> String:
	if table.is_empty():
		return "any combination"
	match String(table.kind):
		"single": return "a higher single"
		"pair": return "a higher pair"
		"triple": return "a higher triple"
		"run": return "a higher run of %d" % int(table.size)
		"bomb": return "a higher bomb"
	return "a higher play"


## Encode cards as one int (bit n = card n) so a play travels as one RPC argument.
static func to_mask(cards: Array) -> int:
	var mask := 0
	for card: int in cards:
		if card >= 0 and card < DECK_SIZE:
			mask |= 1 << card
	return mask


static func from_mask(mask: int) -> Array[int]:
	var cards: Array[int] = []
	if mask <= 0 or mask >= (1 << DECK_SIZE):
		return cards
	for card in range(DECK_SIZE):
		if mask & (1 << card):
			cards.append(card)
	return cards


static func _offer(plays: Array[Dictionary], cards: Array, table: Dictionary) -> void:
	var value := classify(cards)
	if beats(value, table):
		var typed: Array[int] = []
		typed.assign(cards)
		plays.append({"cards": typed, "combo": value})


static func _distinct_cards(cards: Array) -> bool:
	var seen := {}
	for card in cards:
		if not (card is int) or card < 0 or card >= DECK_SIZE or seen.has(card):
			return false
		seen[card] = true
	return true
