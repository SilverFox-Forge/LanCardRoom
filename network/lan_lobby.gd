extends Node
## One LAN room per app. The server owns the roster and assigns seats in join order.

signal match_changed
signal room_notice(message: String)
signal roster_changed
signal joined_room
signal connection_error(message: String)
signal host_disconnected

const OldMaidRound = preload("res://games/old_maid/old_maid_round.gd")

const PORT := 37045
const MAX_PLAYERS := 6
const MAX_NAME_LENGTH := 24
const SERVER_ID := 1
const JOIN_TIMEOUT := 5.0

enum Status { IDLE, HOSTING, JOINING, JOINED }

var _status := Status.IDLE
var _roster: Array[Dictionary] = []
var _pending_name := ""
var _join_attempt := 0
var _round: OldMaidRound
var _round_id := 0
var _seat_ids: Array[int] = []
var _seat_names: Array[String] = []
var _match_view: Dictionary = {}
var _room_round_number := 0
var _round_started_ms := 0
var _turn_started_ms := 0
var _view_received_ms := 0


func _ready() -> void:
	multiplayer.connected_to_server.connect(_request_seat)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_disconnected.connect(_remove_player)


## Return an immediate validation or socket error, or an empty string on success.
func host_room(display_name: String) -> String:
	if _status != Status.IDLE:
		return "Leave the current room first."

	var player_name := display_name.strip_edges()
	if not _valid_name(player_name):
		return "Enter a display name of 1–24 characters."

	var peer := ENetMultiplayerPeer.new()
	# Leave space for a join request to receive a helpful room-full response.
	var error := peer.create_server(PORT, MAX_PLAYERS * 2)
	if error != OK:
		return "Could not host on UDP port %d. Check whether the game is already hosting." % PORT

	var api := multiplayer as SceneMultiplayer
	api.server_relay = false
	multiplayer.multiplayer_peer = peer
	_status = Status.HOSTING
	_roster.append(_new_player(SERVER_ID, player_name))
	roster_changed.emit()
	return ""


## Use one of the IPv4 addresses displayed by the host.
func join_room(address: String, display_name: String) -> String:
	if _status != Status.IDLE:
		return "Leave the current room first."

	var player_name := display_name.strip_edges()
	if not _valid_name(player_name):
		return "Enter a display name of 1–24 characters."

	var host_address := address.strip_edges()
	if not host_address.is_valid_ip_address() or host_address.contains(":"):
		return "Enter the host’s IPv4 address."

	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(host_address, PORT)
	if error != OK:
		return "Could not open a connection to that address."

	multiplayer.multiplayer_peer = peer
	_pending_name = player_name
	_status = Status.JOINING
	_join_attempt += 1
	var attempt := _join_attempt
	get_tree().create_timer(JOIN_TIMEOUT).timeout.connect(_on_join_timeout.bind(attempt))
	return ""


func leave_room() -> void:
	if _status == Status.IDLE:
		return

	_status = Status.IDLE
	_join_attempt += 1
	_pending_name = ""
	_roster.clear()
	_room_round_number = 0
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
	if _status == Status.HOSTING or _status == Status.JOINED:
		return multiplayer.get_unique_id()
	return 0


func host_addresses() -> PackedStringArray:
	var addresses := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.is_valid_ip_address() and not address.contains(":") and not address.begins_with("127.") and address != "0.0.0.0":
			addresses.append(address)
	addresses.sort()
	return addresses


func _request_seat() -> void:
	if _status == Status.JOINING:
		_register_player.rpc_id(SERVER_ID, _pending_name)


@rpc("any_peer", "call_remote", "reliable")
func _register_player(player_name: String) -> void:
	if _status != Status.HOSTING:
		return

	var sender := multiplayer.get_remote_sender_id()
	if _find_player(sender) >= 0:
		return
	if not _valid_name(player_name):
		_reject_join.rpc_id(sender, "The host rejected that display name.")
		return
	if _round != null:
		_reject_join.rpc_id(sender, "A match is already in progress. Join when the host returns to the lobby.")
		return
	if _roster.size() >= MAX_PLAYERS:
		_reject_join.rpc_id(sender, "The room is full.")
		return

	for player in _roster:
		if String(player.name).nocasecmp_to(player_name) == 0:
			_reject_join.rpc_id(sender, "That display name is already in use. Choose a different name.")
			return

	_roster.append(_new_player(sender, player_name))
	_publish_roster()


@rpc("authority", "call_remote", "reliable")
func _receive_roster(snapshot: Array[Dictionary]) -> void:
	if _status != Status.JOINING and _status != Status.JOINED:
		return
	_roster = snapshot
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


func _publish_roster() -> void:
	for player in _roster:
		var peer_id: int = player.id
		if peer_id != SERVER_ID:
			_receive_roster.rpc_id(peer_id, _roster)
	roster_changed.emit()


func _remove_player(peer_id: int) -> void:
	if _status != Status.HOSTING:
		return
	var index := _find_player(peer_id)
	if index >= 0:
		_roster.remove_at(index)
		_publish_roster()
		if _round != null and _round.public_state().loser_seat == OldMaidRound.NO_SEAT:
			_close_match("A player disconnected. The round ended without a winner.")


func _find_player(peer_id: int) -> int:
	for index in range(_roster.size()):
		if _roster[index].id == peer_id:
			return index
	return -1


func _new_player(peer_id: int, player_name: String) -> Dictionary:
	return {"id": peer_id, "name": player_name, "safe_rounds": 0, "joker_rounds": 0}


func _valid_name(player_name: String) -> bool:
	if player_name.is_empty() or player_name.length() > MAX_NAME_LENGTH or player_name != player_name.strip_edges():
		return false
	for index in range(player_name.length()):
		var character := player_name.unicode_at(index)
		if character < 32 or character == 127:
			return false
	return true


func _on_join_timeout(attempt: int) -> void:
	if _status == Status.JOINING and attempt == _join_attempt:
		_fail_join("Could not reach the host. Check the address and that both devices are on the same network.")


func _on_connection_failed() -> void:
	if _status == Status.JOINING:
		_fail_join("Could not connect to the host.")


func _on_server_disconnected() -> void:
	if _status == Status.JOINING:
		_fail_join("The host closed the room before you joined.")
	elif _status == Status.JOINED:
		leave_room()
		host_disconnected.emit()


func _fail_join(message: String) -> void:
	leave_room()
	connection_error.emit(message)

## Host starts a new round or rematches after a completed round.
func start_match() -> bool:
	if not is_hosting() or _roster.size() < OldMaidRound.MIN_PLAYERS:
		return false
	if _round != null and _round.public_state().loser_seat == OldMaidRound.NO_SEAT:
		return false

	_round_id += 1
	_room_round_number += 1
	_seat_ids.clear()
	_seat_names.clear()
	for player in _roster:
		_seat_ids.append(player.id)
		_seat_names.append(player.name)
	_round = OldMaidRound.new()
	_round.start(_seat_ids.size())
	_round_started_ms = Time.get_ticks_msec()
	_turn_started_ms = _round_started_ms
	_record_result()
	_publish_match()
	return true


func return_to_lobby() -> bool:
	if not is_hosting() or _round == null:
		return false
	_close_match("")
	return true


func match_view() -> Dictionary:
	return _match_view.duplicate(true)


## The host supplies elapsed time. Clients count up locally between reliable updates.
func match_clock() -> Vector2i:
	if _match_view.is_empty():
		return Vector2i.ZERO

	var delta := 0
	if _match_view.loser_seat == OldMaidRound.NO_SEAT:
		delta = Time.get_ticks_msec() - _view_received_ms
	return Vector2i(_match_view.round_elapsed_ms + delta, _match_view.turn_elapsed_ms + delta)


func request_draw(round_id: int, turn: int, slot: int) -> void:
	if _status == Status.HOSTING:
		_apply_draw(SERVER_ID, round_id, turn, slot)
	elif _status == Status.JOINED:
		_submit_draw.rpc_id(SERVER_ID, round_id, turn, slot)


@rpc("any_peer", "call_remote", "reliable")
func _submit_draw(round_id: int, turn: int, slot: int) -> void:
	if is_hosting():
		_apply_draw(multiplayer.get_remote_sender_id(), round_id, turn, slot)


func _apply_draw(peer_id: int, round_id: int, turn: int, slot: int) -> void:
	if _round == null or round_id != _round_id:
		return
	var seat := _seat_ids.find(peer_id)
	if seat < 0:
		return
	var card := _round.draw(seat, turn, slot)
	if card != OldMaidRound.INVALID_CARD:
		if _round.public_state().loser_seat == OldMaidRound.NO_SEAT:
			_turn_started_ms = Time.get_ticks_msec()
		_record_result()
		_publish_match(seat, card)


func _record_result() -> void:
	var loser: int = _round.public_state().loser_seat
	if loser == OldMaidRound.NO_SEAT:
		return
	for index in range(_seat_ids.size()):
		var roster_index := _find_player(_seat_ids[index])
		if index == loser:
			_roster[roster_index].joker_rounds += 1
		else:
			_roster[roster_index].safe_rounds += 1
	_publish_roster()


func _publish_match(drawer := OldMaidRound.NO_SEAT, drawn_card := OldMaidRound.INVALID_CARD) -> void:
	var public_state := _round.public_state()
	public_state.round_id = _round_id
	public_state.round_number = _room_round_number
	var now := Time.get_ticks_msec()
	public_state.round_elapsed_ms = now - _round_started_ms
	public_state.turn_elapsed_ms = now - _turn_started_ms
	public_state.seat_names = _seat_names
	for seat in range(_seat_ids.size()):
		var peer_id := _seat_ids[seat]
		if _find_player(peer_id) < 0:
			continue
		var view := public_state.duplicate()
		view.your_seat = seat
		view.hand = _round.hand_for(seat)
		view.drawn_card = drawn_card if seat == drawer else OldMaidRound.INVALID_CARD
		if peer_id == SERVER_ID:
			_match_view = view
			_view_received_ms = now
		else:
			_receive_match.rpc_id(peer_id, view)
	match_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_match(view: Dictionary) -> void:
	if _status == Status.JOINED:
		_match_view = view
		_view_received_ms = Time.get_ticks_msec()
		match_changed.emit()


func _close_match(message: String) -> void:
	_reset_match()
	for player in _roster:
		if player.id != SERVER_ID:
			_receive_match_closed.rpc_id(player.id, message)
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
	_round = null
	_seat_ids.clear()
	_seat_names.clear()
	_match_view = {}
