extends RefCounted
## Go Fish bot brain with a simple memory of the public ask log. A bot only sees its own
## hand and what everyone at the table hears: who asked whom for what, how many cards
## changed hands, who fished, and the books laid down.
##
## Memory, per opponent seat: ranks it is known to hold (it asked for them or was just
## handed them) and ranks it is known to lack (it was asked and said "Go fish", or gave
## them all away). Lacks are forgotten when that seat draws from the pond.

const Rules = preload("res://games/go_fish/fish_round.gd")

var _holds: Dictionary = {}  ## seat -> {rank: true}
var _lacks: Dictionary = {}  ## seat -> {rank: true}


func reset() -> void:
	_holds.clear()
	_lacks.clear()


## Feed one public log entry (fish_round's last_action) into the memory.
func observe(entry: Dictionary) -> void:
	for pair: Array in entry.get("books", []):
		_forget_rank(int(pair[1]))
	if entry.get("kind", "") != "ask":
		return
	var seat: int = entry.seat
	var target: int = entry.target
	var rank: int = entry.rank
	_mark(_lacks, target, rank, true)
	_mark(_holds, target, rank, false)
	if entry.fished:
		_lacks.erase(seat)
	var booked: bool = entry.books.any(func(pair: Array) -> bool: return int(pair[1]) == rank)
	if not booked:
		_mark(_holds, seat, rank, true)
		_mark(_lacks, seat, rank, false)
	for refilled: int in entry.get("refills", []):
		_lacks.erase(refilled)


## {target, rank} for the seat to ask. recall is the chance it remembers each clue.
static func decide(memory: RefCounted, _seat: int, hand: Array, targets: Array, recall := 0.85) -> Dictionary:
	var counts := {}
	for card: int in hand:
		var rank := Rules.rank_of(card)
		counts[rank] = int(counts.get(rank, 0)) + 1
	var ranks: Array = counts.keys()
	ranks.shuffle()
	# 1. Someone is known to hold a rank we have: ask them, preferring the rank we hold most of.
	var best := {}
	var best_count := 0
	for rank: int in ranks:
		for target: int in targets:
			if memory != null and memory.knows_holds(target, rank) and randf() < recall:
				if counts[rank] > best_count:
					best = {"target": target, "rank": rank}
					best_count = counts[rank]
	if not best.is_empty():
		return best
	# 2. Otherwise our most common rank, asking someone not known to lack it.
	ranks.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b])
	for rank: int in ranks:
		var open: Array = targets.filter(func(target: int) -> bool:
			return memory == null or not memory.knows_lacks(target, rank) or randf() > recall)
		if not open.is_empty():
			return {"target": open[randi_range(0, open.size() - 1)], "rank": rank}
	# 3. Every clue says no: any rank, any player.
	return {"target": targets[randi_range(0, targets.size() - 1)], "rank": ranks[0]}


func knows_holds(seat: int, rank: int) -> bool:
	return _holds.has(seat) and _holds[seat].has(rank)


func knows_lacks(seat: int, rank: int) -> bool:
	return _lacks.has(seat) and _lacks[seat].has(rank)


func _forget_rank(rank: int) -> void:
	for table: Dictionary in [_holds, _lacks]:
		for seat: int in table:
			table[seat].erase(rank)


static func _mark(table: Dictionary, seat: int, rank: int, on: bool) -> void:
	if on:
		if not table.has(seat):
			table[seat] = {}
		table[seat][rank] = true
	elif table.has(seat):
		table[seat].erase(rank)
