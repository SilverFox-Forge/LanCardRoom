extends RefCounted
## The common interface between the LAN room (network/lan_lobby.gd) and one card game.
## The room owns peers, seats, clocks and the night scoreboard. A game owns its rules and
## decides what each seat may see. public_view() must never hold a hidden card: it is also
## what spectators get, with spectator_view() merged in.

const NO_SEAT := -1
const INVALID_CARD := -1


func min_players() -> int:
	return 2


## The most seats a round may have; anyone beyond them watches.
func max_players() -> int:
	return 6


## Deal a fresh round for seat_count seats. first_seat is a hint for games that rotate the opener.
func start(_seat_count: int, _first_seat: int) -> bool:
	return false


## True until the round has a result.
func is_running() -> bool:
	return false


## The public turn counter, so the room can restart the turn clock.
func turn() -> int:
	return 0


## Validate and apply one action from seat. Every argument came from the network.
func apply(_seat: int, _kind: String, _turn: int, _args: Array) -> bool:
	return false


## Seats, counts, turn and result. Safe for every device, including spectators.
func public_view() -> Dictionary:
	return {}


## What only this seat may see: its own hand and private results of its own actions.
func seat_view(_seat: int) -> Dictionary:
	return {}


## The same keys as seat_view(), holding nothing.
func spectator_view() -> Dictionary:
	return {}


## Called once every device has its view, to forget one-shot private details.
func after_publish() -> void:
	pass


## Seats in finishing order once the round has a result.
func finish_order() -> Array[int]:
	return []


## Seats credited with a win in the night tally. Games with shared wins override this.
func winners() -> Array[int]:
	return finish_order().slice(0, 1)


## Night scoreboard points per seat for a finished round.
func night_points() -> Array[int]:
	return []
