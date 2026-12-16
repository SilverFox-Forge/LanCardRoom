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


## Host only, for bot seats (network/lan_bots.gd). Seconds the bot at seat waits before its
## next move: the solo session's delays at bot speed index speed, times the bot's pace.
func bot_delay(_seat: int, _speed: int, _skill: int, _pace: float) -> float:
	return 1.0


## Host only: the bot's next move as [[kind, args], ...], best first; the room tries them in
## order until one is accepted. Built from this seat's own hand and public state only.
func bot_moves(_seat: int, _skill: int) -> Array:
	return []


## Host only: something a bot seat does on someone else's turn (for example rearranging its
## hand before a person draws from it). Returns [seat, order] for the "arrange" action or [].
## The room only runs it when that seat is a bot and a person is the active player.
func bot_side_move(_skill: int) -> Array:
	return []
