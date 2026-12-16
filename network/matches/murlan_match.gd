extends "res://network/matches/lan_game.gd"
## Murlan over LAN, 2-4 seats (a fifth or sixth person watches).
## Actions: "play" [mask, mode] where mask holds the cards (Rules.to_mask); mode 0 plays
## them, mode 1 gives the one card back in the exchange. "pass" [].
## Views carry counts, the face-up trick, passes, places and the play log. A seat's own
## view adds its hand and, for the two players in the exchange only, the exchanged cards
## (my_exchange). Everyone else sees "X gave a card to Y". Spectators get no cards.
##
## Card exchange: when the previous round in this room was Murlan and its winner and Murlan
## are both seated again, the Murlan's best card goes to the winner, who gives one back
## and leads. The previous result is kept in a static var with the room's round id, and
## seats are matched by peer id, read from the LanLobby autoload at start().
## Night points: +3 for the first out, +1 for second with 3 or more players.
## Teams (network/team_room.gd, 4 seats): partners 0 + 2 vs 1 + 3 with the rules in
## games/murlan/murlan_teams.gd; +2 night points and a win for each winning partner, and the
## exchange goes between the winning team's first out and the losing team's last player.

const Rules = preload("res://games/murlan/murlan_rules.gd")
const Round = preload("res://games/murlan/murlan_round.gd")
const Profile = preload("res://ui/profile.gd")
const Teams = preload("res://games/murlan/murlan_teams.gd")
const TeamRoom = preload("res://network/team_room.gd")
const Bot = preload("res://games/murlan/murlan_bot.gd")
const Session = preload("res://games/murlan/murlan_session.gd")
const ID := "murlan"
const TITLE := "Murlan"

## {winner_id, loser_id, round_id} of the room's last finished Murlan round.
static var _previous: Dictionary = {}

var _round := Round.new()
var _ids: Array[int] = []
var _round_id := -1
var _saved := false


func min_players() -> int:
	return Round.MIN_PLAYERS


func max_players() -> int:
	return Round.MAX_PLAYERS


func start(seat_count: int, first_seat: int) -> bool:
	var options := {"first": first_seat}
	var lobby := _lobby()
	options.teams = seat_count == Teams.SEATS and TeamRoom.enabled(lobby)
	_ids.clear()
	if lobby != null:
		var roster: Array = lobby.players()
		for index in range(mini(seat_count, roster.size())):
			_ids.append(int(roster[index].id))
		_round_id = int(lobby.get("_round_id"))
		var host_rounds := int(roster[0].get("rounds", 0)) if not roster.is_empty() else 0
		if not _previous.is_empty() and _previous.round_id == _round_id and host_rounds > 0:
			var winner := _ids.find(int(_previous.winner_id))
			var loser := _ids.find(int(_previous.loser_id))
			if winner >= 0 and loser >= 0:
				options.exchange = [winner, loser]
	return _round.start(seat_count, options)


func is_running() -> bool:
	return _round.is_running()


func turn() -> int:
	return _round.turn()


func apply(seat: int, kind: String, turn_id: int, args: Array) -> bool:
	var done := false
	if kind == "pass" and args.is_empty():
		done = _round.pass_turn(seat, turn_id)
	elif kind == "play" and args.size() == 2:
		var cards := Rules.from_mask(int(args[0]))
		if int(args[1]) == 1:
			done = cards.size() == 1 and _round.give(seat, turn_id, cards[0])
		elif int(args[1]) == 0:
			done = not cards.is_empty() and _round.play(seat, turn_id, cards)
	if done and not _round.is_running() and not _saved:
		_saved = true
		var pair: Array = _round.public_state().next_exchange
		if pair.size() == 2 and pair[0] >= 0 and pair[1] >= 0 and pair[0] < _ids.size() and pair[1] < _ids.size():
			# The room's round id is still this round's until the next start_match().
			_previous = {"winner_id": _ids[pair[0]], "loser_id": _ids[pair[1]], "round_id": _round_id + 1}
	return done


func public_view() -> Dictionary:
	return _round.public_state()


func seat_view(seat: int) -> Dictionary:
	return {"hand": _round.hand_for(seat), "my_exchange": _round.exchange_for(seat), "quip": {}}


func spectator_view() -> Dictionary:
	return {"hand": [], "my_exchange": {}, "quip": {}}


func finish_order() -> Array[int]:
	return _round.places()


func winners() -> Array[int]:
	if _round.public_state().teams:
		return Teams.winners(_round.places())
	return finish_order().slice(0, 1)


func night_points() -> Array[int]:
	var order := _round.places()
	if _round.public_state().teams:
		return Teams.night_points(order)
	var points: Array[int] = []
	for seat in range(_round.public_state().hand_sizes.size()):
		var place := order.find(seat)
		points.append(3 if place == 0 else (1 if place == 1 and order.size() >= 3 else 0))
	return points


## Like solo: think, a little longer after a play so it can be read and after a cleared trick.
func bot_delay(_seat: int, speed: int, _skill: int, pace: float) -> float:
	var last: Dictionary = _round.public_state().last_action
	var wait: float = Session.THINK_DELAYS[speed] * pace
	if last.get("kind", "") == "play":
		wait += Session.PLAY_HOLD[speed]
	if last.get("cleared", false):
		wait += Session.CLEAR_PAUSE
	return wait


## murlan_bot.gd with this seat's hand, the trick and public counts. In teams a bot leaves
## its partner's play standing, like in solo. Fallback: pass, else lead the lowest card.
func bot_moves(seat: int, skill: int) -> Array:
	var hand := _round.hand_for(seat)
	if hand.is_empty():
		return []
	if _round.phase() == "exchange":
		return [["play", [Rules.to_mask([Bot.give_back(hand)]), 1]]]
	var state := _round.public_state()
	var counts: Array = []
	for other in range(state.hand_sizes.size()):
		if other != seat and state.hand_sizes[other] > 0:
			counts.append(state.hand_sizes[other])
	var cards := Bot.decide(hand, _round.trick_combo(), skill, counts)
	if state.teams and not cards.is_empty() and cards.size() < hand.size() and int(Dictionary(state.trick).get("seat", -1)) == Teams.partner(seat):
		cards = []
	var moves := []
	if not cards.is_empty():
		moves.append(["play", [Rules.to_mask(cards), 0]])
	moves.append(["pass", []])
	moves.append(["play", [Rules.to_mask([Rules.sorted(hand)[0]]), 0]])
	return moves


## Record the local player's finished round in the profile stats (mode "murlan").
static func record_stats(view: Dictionary) -> void:
	var seat: int = view.your_seat
	var place: int = (view.get("finish_order", []) as Array).find(seat) + 1
	var won := place == 1
	if view.get("teams", false):
		won = seat >= 0 and Teams.team_of(seat) == int(view.get("winning_team", -1))
	Profile.record_game("murlan", won, place)
	preload("res://ui/friends.gd").record_view(view, won)


static func _lobby() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("LanLobby") if tree != null else null
