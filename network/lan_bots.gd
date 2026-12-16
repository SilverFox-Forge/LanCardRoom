extends Node
## Bots in the LAN room, all on the host. The host adds a friend bot (ui/friends.gd) or one of
## the classic cast (Bots.CLASSIC) to an empty seat. A bot is a roster entry like a player:
## a negative id (never a peer), its name, Bots.face() and "bot": "friend" or "bot". The roster
## reaches every guest as usual, so the lobby list and the table show it like anyone else.
##
## Seating: people always come before bots in the roster, so a person who joins a full
## room takes a bot's seat at the next round and that bot waits (it shows as watching).
## Bots never get a view: _publish_match() only sends to connected peers.
##
## Turns: this node lives under LanLobby once a bot is added. After every published view it
## checks whether the active seat is a bot, waits the game's bot_delay() (solo delays at
## the host's bot speed x Bots.pace) and submits the game's bot_moves() through
## _apply_action(), the same checks a guest's action gets. A bot only ever uses its own
## hand and public state. Stats, coins and friendships are never recorded for bots;
## night points, wins and the podium count them like anyone (lan_match.gd tally).

const Bots = preload("res://games/old_maid/bots.gd")
const Friends = preload("res://ui/friends.gd")
const Difficulty = preload("res://games/bot_difficulty.gd")
const Solo = preload("res://games/old_maid/solo_round.gd")
const Match = preload("res://network/lan_match.gd")
const NODE_NAME := "LanBots"
const FIRST_ID := -1001

## Tests shorten every bot wait with this.
var time_scale := 1.0
var _lobby: Node
var _pending := ""
var _next_id := FIRST_ID
var _side_key := ""


static func is_bot(player: Dictionary) -> bool:
	return player.has("bot")


static func is_friend_bot(player: Dictionary) -> bool:
	return String(player.get("bot", "")) == "friend"


## The room's driver, created on first use.
static func driver(lobby: Node) -> Node:
	var node := lobby.get_node_or_null(NODE_NAME)
	if node == null:
		node = load("res://network/lan_bots.gd").new()
		node.name = NODE_NAME
		node._lobby = lobby
		lobby.add_child(node)
		lobby.match_changed.connect(node._on_match_changed)
		lobby.roster_changed.connect(node._people_first)
	return node


## Seats the current game still has free in the lobby.
static func free_seats(lobby: Node) -> int:
	var game: RefCounted = lobby.GAMES[lobby.game_id()].new()
	return mini(lobby.MAX_PLAYERS, game.max_players()) - lobby.players().size()


## Host, in the lobby: may a bot be added now?
static func can_add(lobby: Node) -> bool:
	return lobby.is_hosting() and lobby.get("_game") == null and free_seats(lobby) > 0


## Bots the host may add: [{name, friend}], friends first, then the classic cast.
## Names already in the room are left out.
static func choices(lobby: Node) -> Array[Dictionary]:
	var taken := {}
	for player: Dictionary in lobby.players():
		taken[String(player.name).to_lower()] = true
	var picks: Array[Dictionary] = []
	for bot: String in Bots.available():
		if Friends.is_friend(bot) and not taken.has(bot.to_lower()):
			picks.append({"name": bot, "friend": true})
	for bot: String in Bots.CLASSIC:
		if not Friends.is_friend(bot) and not taken.has(bot.to_lower()):
			picks.append({"name": bot, "friend": false})
	return picks


static func has_friends() -> bool:
	return Bots.available().any(func(bot: String) -> bool: return Friends.is_friend(bot))


## Host, in the lobby: seat bot_name. False when it is not allowed or the name is in use.
static func add(lobby: Node, bot_name: String) -> bool:
	if not can_add(lobby) or not Bots.CAST.has(bot_name):
		return false
	for player: Dictionary in lobby.players():
		if String(player.name).nocasecmp_to(bot_name) == 0:
			return false
	var node := driver(lobby)
	var entry := Match.new_player(node._next_id, bot_name, Bots.face(bot_name))
	node._next_id -= 1
	entry.bot = "friend" if Friends.is_friend(bot_name) else "bot"
	var roster: Array[Dictionary] = lobby.get("_roster")
	roster.append(entry)
	lobby.call("_publish_roster")
	return true


## Host, outside a running round: take the bot with this id out of the room.
static func remove(lobby: Node, id: int) -> bool:
	if not lobby.is_hosting() or lobby.call("_running"):
		return false
	var index: int = lobby.call("_find_player", id)
	var roster: Array[Dictionary] = lobby.get("_roster")
	if index < 0 or not is_bot(roster[index]):
		return false
	lobby.call("_drop_player", index)
	return true


## Keep people ahead of bots, so a person who joins never waits behind a bot.
func _people_first() -> void:
	if not _lobby.is_hosting():
		return
	var roster: Array[Dictionary] = _lobby.get("_roster")
	var people: Array[Dictionary] = []
	var bots: Array[Dictionary] = []
	for player in roster:
		(bots if is_bot(player) else people).append(player)
	var ordered: Array[Dictionary] = people.duplicate()
	ordered.append_array(bots)
	if ordered == roster:
		return
	roster.clear()
	roster.append_array(ordered)
	_lobby.call("_publish_roster")


func _on_match_changed() -> void:
	_maybe_side_move()
	var key := _turn_key()
	if key.is_empty() or key == _pending:
		return
	_pending = key
	var game: RefCounted = _lobby.get("_game")
	var seat := _active_seat()
	var bot_name: String = _lobby.get("_seat_names")[seat]
	var wait: float = game.bot_delay(seat, Solo.speed(), Difficulty.current(), Bots.pace(bot_name))
	get_tree().create_timer(maxf(0.01, wait * time_scale)).timeout.connect(_act.bind(key))


## "" unless a bot is to move in a running round, else what identifies this exact moment.
func _turn_key() -> String:
	if _lobby == null or not _lobby.is_hosting() or not _lobby.call("_running"):
		return ""
	var seat := _active_seat()
	var ids: Array[int] = _lobby.get("_seat_ids")
	if seat < 0 or seat >= ids.size() or ids[seat] >= 0:
		return ""
	var view: Dictionary = _lobby.get("_game").public_view()
	return "%d/%d/%d/%d/%d" % [_lobby.get("_round_id"), seat, int(view.get("turn", 0)), int(view.get("moves", -1)), int(view.get("aim_slot", -1))]


func _active_seat() -> int:
	return int(_lobby.get("_game").public_view().get("active_seat", -1))


func _act(key: String) -> void:
	if key != _pending or _turn_key() != key:
		return
	_pending = ""
	var seat := _active_seat()
	var id: int = _lobby.get("_seat_ids")[seat]
	var game: RefCounted = _lobby.get("_game")
	for move: Array in game.bot_moves(seat, Difficulty.current()):
		var turn: int = int(game.turn())
		_lobby.call("_apply_action", id, String(move[0]), int(_lobby.get("_round_id")), turn, Array(move[1]).duplicate())
		if _turn_key() != key:
			return  # accepted: the published view already scheduled whatever comes next
	# Nothing was accepted. Try again shortly rather than leave the round stuck.
	get_tree().create_timer(1.0).timeout.connect(_on_match_changed)


## A bot that a person is about to draw from may rearrange its hand first, like in solo.
## Once per turn, shortly after the turn starts, and never while a bot is reaching.
func _maybe_side_move() -> void:
	if _lobby == null or not _lobby.is_hosting() or not _lobby.call("_running"):
		return
	var game: RefCounted = _lobby.get("_game")
	var seat := _active_seat()
	var ids: Array[int] = _lobby.get("_seat_ids")
	if seat < 0 or seat >= ids.size() or ids[seat] < 0:
		return
	var view: Dictionary = game.public_view()
	var key := "%d/%d" % [_lobby.get("_round_id"), int(view.get("turn", 0))]
	if key == _side_key:
		return
	_side_key = key
	var round_id: int = _lobby.get("_round_id")
	get_tree().create_timer(maxf(0.01, 0.5 * time_scale)).timeout.connect(func() -> void:
		if _lobby == null or not _lobby.call("_running") or int(_lobby.get("_round_id")) != round_id:
			return
		var now: Dictionary = game.public_view()
		if "%d/%d" % [round_id, int(now.get("turn", 0))] != key:
			return
		var move: Array = game.bot_side_move(Difficulty.current())
		if move.size() != 2:
			return
		var target := int(move[0])
		var current_ids: Array[int] = _lobby.get("_seat_ids")
		if target < 0 or target >= current_ids.size() or current_ids[target] >= 0:
			return
		_lobby.call("_apply_action", current_ids[target], "arrange", round_id, int(game.turn()), Array(move[1]).duplicate()))
