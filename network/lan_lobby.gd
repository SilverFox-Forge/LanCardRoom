extends Node
## One LAN room per app: roster, chosen game, seats in join order, watchers, rejoin (lan_seats.gd),
## reactions and the night scoreboard. Game rules live in network/matches/ behind lan_game.gd.

signal match_changed
signal room_notice(message: String)
signal roster_changed
signal joined_room
signal connection_error(message: String)
signal host_disconnected
signal reaction(seat: int, emoji: String)
## A watcher reacted. They have no seat, so the table shows their name.
signal watcher_reaction(player_name: String, emoji: String)
## The host ended the night. podium is the top three: [{name, face, points, wins}].
signal night_ended(podium: Array)

const OldMaidMatch = preload("res://network/matches/old_maid_match.gd")
const EightsMatch = preload("res://network/matches/crazy_eights_match.gd")
const FishMatch = preload("res://network/matches/go_fish_match.gd")
const LanGame = preload("res://network/matches/lan_game.gd")
const Discovery = preload("res://network/lan_discovery.gd")
const Match = preload("res://network/lan_match.gd")
const Seats = preload("res://network/lan_seats.gd")
const RoomCode = preload("res://network/room_code.gd")
const Profile = preload("res://ui/profile.gd")
const WebHost = preload("res://network/web_host.gd")

const GAMES := {"old_maid": OldMaidMatch, "eights": EightsMatch, "fish": FishMatch, "murlan": preload("res://network/matches/murlan_match.gd"), "blackjack": preload("res://network/matches/blackjack_match.gd")}
const GAME_ORDER: Array[String] = ["old_maid", "eights", "fish", "murlan", "blackjack"]
const PORT := 37045
const MAX_PLAYERS := 6
## People beyond the seats who may watch and wait for the next round.
const MAX_WATCHERS := 4
const MAX_NAME_LENGTH := 24
const SERVER_ID := 1
const JOIN_TIMEOUT := 5.0
const REACTIONS: Array[String] = ["😂", "😱", "👏", "🃏", "😎", "🙏"]
const REACTION_GAP_MS := 1500
const AWAY_SECONDS := 30.0
const REJOIN_SECONDS := 25.0
const REJOIN_TRY_SECONDS := 4.0
const MAX_ACTION_ARGS := 64

enum Status { IDLE, HOSTING, JOINING, JOINED }

var _status := Status.IDLE
var _roster: Array[Dictionary] = []
var _game_id := "old_maid"
var _pending_name := ""
var _join_attempt := 0
var _game: LanGame
var _round_id := 0
var _seat_ids: Array[int] = []
var _seat_names: Array[String] = []
var _seat_faces: Array[int] = []
var _match_view: Dictionary = {}
var _room_round_number := 0
var _round_started_ms := 0
var _turn_started_ms := 0
var _view_received_ms := 0
var _discovery := Discovery.new()
var _web := WebHost.new()
var _away: Dictionary = {}  # seat -> true while a guest has dropped but may return
var _tokens: Dictionary = {}  # peer id -> rejoin token (host only, never published)
var _addresses: Dictionary = {}  # peer id -> remote address (host only)
var _last_reaction_ms: Dictionary = {}
var _host_address := ""
var _token := ""
var _rejoining := false
var _stale_id := 0
var _recorded_round := 0
var _scored_round := 0


func _ready() -> void:
	preload("res://network/web_bridge.gd").install_fonts()
	add_child(_discovery)
	add_child(_web)
	multiplayer.connected_to_server.connect(_request_seat)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_disconnected.connect(_remove_player)


## Return an immediate validation or socket error, or an empty string on success.
func host_room(display_name: String) -> String:
	if _status != Status.IDLE:
		return "Leave the current room first."
	var player_name := display_name.strip_edges()
	if not Match.valid_name(player_name, MAX_NAME_LENGTH):
		return "Enter a display name of 1–24 characters."
	if OS.has_feature("web"):
		return "Browsers can't host rooms. Host from the Windows or Android app and join from here."
	var peer := Match.server_peer(PORT)
	if peer == null:
		return "Could not host on port %d. Check whether the game is already hosting." % PORT

	var api := multiplayer as SceneMultiplayer
	api.server_relay = false
	multiplayer.multiplayer_peer = peer
	_status = Status.HOSTING
	_roster.append(Match.new_player(SERVER_ID, player_name, Profile.face()))
	_discovery.start_listening(_room_info)
	_web.start()
	roster_changed.emit()
	return ""


## Use one of the IPv4 addresses displayed by the host.
func join_room(address: String, display_name: String) -> String:
	if _status != Status.IDLE:
		return "Leave the current room first."
	var player_name := display_name.strip_edges()
	if not Match.valid_name(player_name, MAX_NAME_LENGTH):
		return "Enter a display name of 1–24 characters."
	var host_address := address.strip_edges()
	if not host_address.is_valid_ip_address() or host_address.contains(":"):
		return "Enter the host’s IPv4 address or room code."

	var peer := Match.client_peer(host_address, PORT)
	if peer == null:
		return "Could not open a connection to that address."

	multiplayer.multiplayer_peer = peer
	_pending_name = player_name
	_host_address = host_address
	_token = Crypto.new().generate_random_bytes(8).hex_encode()
	_rejoining = false
	_status = Status.JOINING
	_join_attempt += 1
	var attempt := _join_attempt
	get_tree().create_timer(JOIN_TIMEOUT).timeout.connect(_on_join_timeout.bind(attempt))
	return ""


func leave_room() -> void:
	if _status == Status.IDLE:
		return

	_status = Status.IDLE
	_discovery.stop_listening()
	_web.stop()
	_join_attempt += 1
	_pending_name = ""
	_rejoining = false
	_tokens.clear()
	_addresses.clear()
	_last_reaction_ms.clear()
	_roster.clear()
	_room_round_number = 0
	_game_id = "old_maid"
	_reset_match()
	var peer := multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = null
	if peer != null:
		peer.close()
	roster_changed.emit()
	match_changed.emit()


func players() -> Array[Dictionary]:
	return _roster.duplicate(true)


func is_hosting() -> bool:
	return _status == Status.HOSTING


func is_joining() -> bool:
	return _status == Status.JOINING


func local_player_id() -> int:
	if _rejoining:
		return _stale_id
	if _status == Status.HOSTING or _status == Status.JOINED:
		return multiplayer.get_unique_id()
	return 0


func host_addresses() -> PackedStringArray:
	return Match.host_addresses()


## The address most likely to reach this host from home Wi-Fi, or "".
func best_address() -> String:
	var ranked := RoomCode.ranked(host_addresses())
	return ranked[0] if not ranked.is_empty() else ""


## The page iPhones and other browsers open to join, or "" when it could not be served.
func web_url() -> String:
	return WebHost.url_for(best_address()) if _web.is_serving() else ""


## The four-character code for best_address(), or "".
func room_code() -> String:
	return RoomCode.encode(best_address())


func game_id() -> String:
	return _game_id


static func game_title(id: String) -> String:
	return GAMES[id].TITLE if GAMES.has(id) else "Card game"


## The host picks the game for the next round while the room is in the lobby.
func set_game(id: String) -> bool:
	if not is_hosting() or not GAMES.has(id) or _game != null:
		return false
	_game_id = id
	_publish_roster()
	return true


## What a room-discovery query learns about this room. No card information.
func _room_info() -> Dictionary:
	if _status != Status.HOSTING or _roster.is_empty():
		return {}
	var open := _roster.size() < MAX_PLAYERS + MAX_WATCHERS
	return Match.room_info(String(_roster[0].name), _roster.size(), _game != null, game_title(_game_id), MAX_PLAYERS, open, PORT)


func _request_seat() -> void:
	if _status == Status.JOINING:
		_register_player.rpc_id(SERVER_ID, _pending_name, Profile.face(), _token)


@rpc("any_peer", "call_remote", "reliable")
func _register_player(player_name: String, face: int, token: String) -> void:
	if _status != Status.HOSTING:
		return
	var sender := multiplayer.get_remote_sender_id()
	if _find_player(sender) >= 0:
		return
	if not Match.valid_name(player_name, MAX_NAME_LENGTH):
		_reject_join.rpc_id(sender, "The host rejected that display name.")
		return
	if _game != null:
		var seat := Seats.rejoin_seat(self, sender, player_name, token)
		if seat >= 0:
			Seats.restore_seat(self, seat, sender)
			return
	if _roster.size() >= MAX_PLAYERS + MAX_WATCHERS:
		_reject_join.rpc_id(sender, "The room is full.")
		return
	for player in _roster:
		if String(player.name).nocasecmp_to(player_name) == 0:
			_reject_join.rpc_id(sender, "That display name is already in use. Choose a different name.")
			return
	_roster.append(Match.new_player(sender, player_name, face))
	_tokens[sender] = token.left(64)
	_addresses[sender] = Match.remote_address(multiplayer.multiplayer_peer, sender)
	_publish_roster()
	if _game != null:
		# A late joiner watches the running round and gets a seat in the next one.
		_publish_match(sender)
	else:
		_receive_match_closed.rpc_id(sender, "")  # clears a stale view after a rejoin that came too late


@rpc("authority", "call_remote", "reliable")
func _receive_roster(snapshot: Array[Dictionary], game: String) -> void:
	if _status != Status.JOINING and _status != Status.JOINED:
		return
	_roster = snapshot
	if GAMES.has(game):
		_game_id = game
	_rejoining = false
	var just_joined := _status == Status.JOINING
	_status = Status.JOINED
	_pending_name = ""
	roster_changed.emit()
	if just_joined and _status == Status.JOINED:
		joined_room.emit()


@rpc("authority", "call_remote", "reliable")
func _reject_join(message: String) -> void:
	if _status == Status.JOINING:
		_fail_join(message)


## Watchers are everyone without a seat in the current round, or beyond the sixth in the lobby.
func _publish_roster() -> void:
	for index in range(_roster.size()):
		var seated := _seat_ids.has(_roster[index].id) if _game != null else index < MAX_PLAYERS
		_roster[index].watching = not seated
	for player in _roster:
		var peer_id: int = player.id
		if peer_id != SERVER_ID and _connected(peer_id):
			_receive_roster.rpc_id(peer_id, _roster, _game_id)
	roster_changed.emit()


func _remove_player(peer_id: int) -> void:
	if _status != Status.HOSTING:
		return
	var index := _find_player(peer_id)
	if index < 0:
		return
	var seat := _seat_ids.find(peer_id)
	if _running() and seat >= 0:
		Seats.mark_away(self, seat)
		return
	_drop_player(index)


func _drop_player(index: int) -> void:
	var peer_id: int = _roster[index].id
	_tokens.erase(peer_id)
	_addresses.erase(peer_id)
	_last_reaction_ms.erase(peer_id)
	_roster.remove_at(index)
	_publish_roster()


func _away_expired(seat: int, round_id: int) -> void:
	Seats.away_expired(self, seat, round_id)


func _connected(peer_id: int) -> bool:
	return peer_id == SERVER_ID or multiplayer.get_peers().has(peer_id)


func _find_player(peer_id: int) -> int:
	for index in range(_roster.size()):
		if _roster[index].id == peer_id:
			return index
	return -1


func _running() -> bool:
	return _game != null and _game.is_running()


func _on_join_timeout(attempt: int) -> void:
	if _status == Status.JOINING and attempt == _join_attempt:
		_fail_join("Could not reach the host. Check the address and that both devices are on the same network.")


func _on_connection_failed() -> void:
	if _status == Status.JOINING and not _rejoining:
		_fail_join("Could not connect to the host.")


func _on_server_disconnected() -> void:
	if _status == Status.JOINING:
		_fail_join("The host closed the room before you joined.")
	elif _status == Status.JOINED:
		if _match_view.get("running", false) and int(_match_view.get("your_seat", -1)) >= 0:
			Seats.begin_rejoin(self)
			return
		leave_room()
		host_disconnected.emit()


func _fail_join(message: String) -> void:
	leave_room()
	connection_error.emit(message)


## Host starts a new round of the chosen game, or a rematch after a finished round.
## The first MAX_PLAYERS people in join order are seated; everyone else watches.
func start_match() -> bool:
	if not is_hosting() or _running():
		return false
	var game: LanGame = GAMES[_game_id].new()
	var seated := _roster.size() - _away.size()
	if mini(seated, MAX_PLAYERS) < game.min_players():
		return false

	for seat in _away.keys():
		var stale := _find_player(_seat_ids[seat])
		if stale >= 0:
			_drop_player(stale)
	_away.clear()
	var players_now := _roster.slice(0, mini(MAX_PLAYERS, game.max_players()))
	if players_now.size() < game.min_players() or not game.start(players_now.size(), _room_round_number % players_now.size()):
		return false
	_game = game
	_round_id += 1
	_room_round_number += 1
	_seat_ids.clear()
	_seat_names.clear()
	_seat_faces.clear()
	for player: Dictionary in players_now:
		_seat_ids.append(player.id)
		_seat_names.append(player.name)
		_seat_faces.append(int(player.get("face", 0)))
	_round_started_ms = Time.get_ticks_msec()
	_turn_started_ms = _round_started_ms
	_publish_roster()
	_score_round()
	_publish_match()
	return true


func return_to_lobby() -> bool:
	if not is_hosting() or _game == null:
		return false
	_close_match("")
	return true


## Host only, in the lobby: show the night's podium everywhere and reset the tally.
func end_night() -> bool:
	if not is_hosting() or _game != null:
		return false
	var podium := Match.podium(_roster)
	if podium.is_empty():
		return false
	for player in _roster:
		player.points = 0
		player.wins = 0
		player.rounds = 0
	for player in _roster:
		if player.id != SERVER_ID and _connected(player.id):
			_receive_night_end.rpc_id(player.id, podium)
	_publish_roster()
	night_ended.emit(podium)
	return true


@rpc("authority", "call_remote", "reliable")
func _receive_night_end(podium: Array) -> void:
	if _status == Status.JOINED:
		night_ended.emit(podium)


func match_view() -> Dictionary:
	return _match_view.duplicate(true)


## The host supplies elapsed time. Clients count up locally between reliable updates.
func match_clock() -> Vector2i:
	return Match.clock(_match_view, _view_received_ms)


## Old Maid draws hidden slot n from the target. Crazy Eights draws from the pile (slot unused).
func request_draw(round_id: int, turn: int, slot := -1) -> void:
	_request("draw", round_id, turn, [slot])


func request_play(round_id: int, turn: int, card: int, suit: int) -> void:
	_request("play", round_id, turn, [card, suit])


func request_pass(round_id: int, turn: int) -> void:
	_request("pass", round_id, turn, [])


## Go Fish: ask the seat target for every card of rank.
func request_ask(round_id: int, turn: int, target: int, rank: int) -> void:
	_request("ask", round_id, turn, [target, rank])


## Put your own hand in a new order. Draw slot n is then your card n for whoever draws from you.
func request_arrange(round_id: int, order: Array) -> void:
	_request("arrange", round_id, -1, order)


func _request(kind: String, round_id: int, turn: int, args: Array) -> void:
	if _status == Status.HOSTING:
		_apply_action(SERVER_ID, kind, round_id, turn, args)
	elif _status == Status.JOINED:
		_submit_action.rpc_id(SERVER_ID, kind, round_id, turn, args)


@rpc("any_peer", "call_remote", "reliable")
func _submit_action(kind: String, round_id: int, turn: int, args: Array) -> void:
	if is_hosting():
		_apply_action(multiplayer.get_remote_sender_id(), kind, round_id, turn, args)


## The host checks the round, the sender's seat and the argument types; the game checks the turn and legality.
func _apply_action(peer_id: int, kind: String, round_id: int, turn: int, args: Array) -> void:
	if _game == null or round_id != _round_id or args.size() > MAX_ACTION_ARGS or not Match.all_ints(args):
		return
	var seat := _seat_ids.find(peer_id)
	if seat < 0:
		return
	var before := _game.turn()
	if not _game.apply(seat, kind, turn, args):
		return
	if _game.is_running() and _game.turn() != before:
		_turn_started_ms = Time.get_ticks_msec()
	_score_round()
	_publish_match()


## Show a quick emoji for everyone. Host-relayed, one per 1.5 s per person. Watchers may react too.
func send_reaction(emoji: String) -> void:
	if _status == Status.HOSTING:
		Seats.relay_reaction(self, SERVER_ID, emoji)
	elif _status == Status.JOINED:
		_submit_reaction.rpc_id(SERVER_ID, emoji)


@rpc("any_peer", "call_remote", "reliable")
func _submit_reaction(emoji: String) -> void:
	if is_hosting():
		Seats.relay_reaction(self, multiplayer.get_remote_sender_id(), emoji)


@rpc("authority", "call_remote", "reliable")
func _receive_reaction(seat: int, player_name: String, emoji: String) -> void:
	if _status == Status.JOINED and REACTIONS.has(emoji):
		_emit_reaction(seat, player_name.left(MAX_NAME_LENGTH), emoji)


func _emit_reaction(seat: int, player_name: String, emoji: String) -> void:
	if seat >= 0:
		reaction.emit(seat, emoji)
	else:
		watcher_reaction.emit(player_name, emoji)


func _record_stats(view: Dictionary) -> void:
	var round_id: int = view.get("round_id", 0)
	if view.get("running", true) or int(view.get("your_seat", -1)) < 0 or round_id == _recorded_round:
		return
	_recorded_round = round_id
	GAMES.get(view.get("game", ""), OldMaidMatch).record_stats(view)


## Once per finished round: night points, wins and rounds for every seat.
func _score_round() -> void:
	if _game.is_running() or _scored_round == _round_id:
		return
	_scored_round = _round_id
	Match.tally(_roster, _seat_ids, _game.night_points(), _game.finish_order(), _game.winners())
	_publish_roster()


## Send every seat its own view and every watcher the public one. only_peer limits it to one device.
func _publish_match(only_peer := 0) -> void:
	var base := _game.public_view()
	var now := Time.get_ticks_msec()
	base.game = _game_id
	base.running = _game.is_running()
	base.round_id = _round_id
	base.round_number = _room_round_number
	base.round_elapsed_ms = now - _round_started_ms
	base.turn_elapsed_ms = now - _turn_started_ms
	base.seat_names = _seat_names.duplicate()
	base.seat_faces = _seat_faces.duplicate()
	base.away_seats = Array(_away.keys(), TYPE_INT, "", null)
	base.leader_seats = Match.leader_seats(_roster, _seat_ids)
	for player in _roster:
		var peer_id: int = player.id
		if not _connected(peer_id) or (only_peer != 0 and peer_id != only_peer):
			continue
		var seat := _seat_ids.find(peer_id)
		var view := base.duplicate(true)
		view.merge(_game.seat_view(seat) if seat >= 0 else _game.spectator_view(), true)
		view.your_seat = seat
		view.spectator = seat < 0
		if peer_id == SERVER_ID:
			_match_view = view
			_view_received_ms = now
			_record_stats(view)
		else:
			_receive_match.rpc_id(peer_id, view)
	if only_peer == 0:
		_game.after_publish()
		match_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_match(view: Dictionary) -> void:
	if _status == Status.JOINED:
		_match_view = view
		_view_received_ms = Time.get_ticks_msec()
		_record_stats(view)
		match_changed.emit()


func _close_match(message: String) -> void:
	_reset_match()
	for player in _roster:
		if player.id != SERVER_ID and _connected(player.id):
			_receive_match_closed.rpc_id(player.id, message)
	_publish_roster()
	match_changed.emit()
	if not message.is_empty():
		room_notice.emit(message)


@rpc("authority", "call_remote", "reliable")
func _receive_match_closed(message: String) -> void:
	if _status != Status.JOINED:
		return
	_reset_match()
	match_changed.emit()
	if not message.is_empty():
		room_notice.emit(message)


func _reset_match() -> void:
	_game = null
	_seat_ids.clear()
	_seat_names.clear()
	_seat_faces.clear()
	_away.clear()
	_match_view = {}
