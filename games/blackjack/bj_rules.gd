extends RefCounted
## Blackjack card arithmetic, pure and static. Cards are 0-51 like every other game here
## (rank = card % 13 with 0 = Ace, suit = card / 13), so CardArt.face draws them. A shoe holds
## several copies of each. -1 is a face-down card: it counts for nothing.
## Values: Ace 1 or 11, 2-10 face value, J/Q/K 10. A hand is "soft" while an Ace counts as 11.

const HIDDEN := -1


static func rank(card: int) -> int:
	return card % 13


## 1 for an Ace, 10 for 10/J/Q/K, otherwise the pip value.
static func points(card: int) -> int:
	if card < 0:
		return 0
	return mini(rank(card) + 1, 10)


## {value, soft}: the best total not over 21 when possible.
static func total(cards: Array) -> Dictionary:
	var sum := 0
	var aces := 0
	for card: int in cards:
		if card < 0:
			continue
		sum += points(card)
		if rank(card) == 0:
			aces += 1
	var soft := aces > 0 and sum + 10 <= 21
	return {"value": sum + 10 if soft else sum, "soft": soft}


static func value(cards: Array) -> int:
	return int(total(cards).value)


static func is_soft(cards: Array) -> bool:
	return bool(total(cards).soft)


static func busted(cards: Array) -> bool:
	return value(cards) > 21


## A natural: two cards worth 21 on a hand that was not split.
static func is_blackjack(cards: Array, from_split := false) -> bool:
	return not from_split and cards.size() == 2 and value(cards) == 21


## Split needs a pair of equal ranks (a King and a Queen are not a pair).
static func is_pair(cards: Array) -> bool:
	return cards.size() == 2 and cards[0] >= 0 and cards[1] >= 0 and rank(cards[0]) == rank(cards[1])


## The dealer draws below 17, and on soft 17 only when hit_soft17 is set.
static func dealer_hits(cards: Array, hit_soft17: bool) -> bool:
	var info := total(cards)
	if info.value < 17:
		return true
	return hit_soft17 and info.value == 17 and info.soft


## Chips returned for a winning natural of stake: the stake plus 3:2 (rounded down), or 2:1.
static func blackjack_return(stake: int, bonus: bool) -> int:
	return stake + (stake * 2 if bonus else floori(stake * 3 / 2.0))


## What insurance costs on a bet: half of it, rounded down.
static func insurance_cost(bet: int) -> int:
	return maxi(1, floori(bet / 2.0))


## "17", "soft 17", "Blackjack!" or "Bust 24" for a badge.
static func describe(cards: Array, from_split := false) -> String:
	var info := total(cards)
	if is_blackjack(cards, from_split):
		return "Blackjack!"
	if info.value > 21:
		return "Bust %d" % info.value
	return ("soft %d" if info.soft and info.value < 21 else "%d") % info.value
