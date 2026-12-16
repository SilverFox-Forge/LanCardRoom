extends RefCounted
## Blackjack is played with the player's real coins (ui/coins.gd). This settles the LOCAL
## wallet from public table views, so every device debits and credits only its own coins and
## never trusts another device: the host's round (bj_round.gd) only keeps virtual table stacks.
##
## sync(view) is called with every view of the table. It is idempotent: it works from the
## absolute stake of your seat in this hand (hand bets + insurance), so repeated views never
## charge twice. While the hand runs, every new stake (bet, double, split, insurance) leaves the
## wallet at once. When the hand is "done" the wallet gets back stake + net, exactly once.
## Leaving a hand halfway forfeits the stake; a table that is closed while still betting refunds
## it (cancel()). The wallet never goes below 0 (Coins.add clamps); the table limits the bet
## to the wallet so it never needs to.

const Coins = preload("res://ui/coins.gd")

var _key := ""
var _charged := 0
var _credited := false
var _phase := ""


## Your stake this hand from a seat entry of the public view.
static func stake_of(entry: Dictionary) -> int:
	var hands: Array = entry.get("hands", [])
	var total := int(entry.get("insurance", 0))
	if hands.is_empty():
		return total + int(entry.get("bet", 0))
	for hand: Dictionary in hands:
		total += int(hand.bet)
	return total


## Apply one view. Returns {debit, credit, net}: what this call took from and gave to the wallet.
func sync(view: Dictionary) -> Dictionary:
	var out := {"debit": 0, "credit": 0, "net": 0}
	var you: int = view.get("your_seat", -1)
	var seats: Array = view.get("seats", [])
	if you < 0 or you >= seats.size():
		return out
	var key := "%d/%d" % [int(view.get("round_id", 0)), int(view.get("hand_no", 0))]
	if key != _key:
		_key = key
		_charged = 0
		_credited = false
	_phase = String(view.get("phase", ""))
	var entry: Dictionary = seats[you]
	var stake := stake_of(entry)
	if stake > _charged:
		out.debit = stake - _charged
		Coins.add(-out.debit)
		_charged = stake
	if _phase == "done" and not _credited and _charged > 0:
		_credited = true
		out.net = int(entry.get("net", 0))
		out.credit = maxi(0, _charged + out.net)
		if out.credit > 0:
			Coins.add(out.credit)
	return out


## The table closed (host left, room ended). A stake that never reached the deal comes back.
func cancel() -> int:
	var back := 0
	if _charged > 0 and not _credited and _phase == "betting":
		back = _charged
		Coins.add(back)
	_key = ""
	_charged = 0
	_credited = false
	_phase = ""
	return back
