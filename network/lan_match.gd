extends RefCounted
## Pure helpers for the LAN session (lan_lobby.gd), split out to keep that file small.

const Scoreboard = preload("res://network/scoreboard.gd")
const Discovery = preload("res://network/lan_discovery.gd")


static func valid_name(player_name: String, max_length: int) -> bool:
	if player_name.is_empty() or player_name.length() > max_length or player_name != player_name.strip_edges():
		return false
	for index in range(player_name.length()):
		var character := player_name.unicode_at(index)
		if character < 32 or character == 127:
			return false
	return true


static func host_addresses() -> PackedStringArray:
	var addresses := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.is_valid_ip_address() and not address.contains(":") and not address.begins_with("127.") and address != "0.0.0.0":
			addresses.append(address)
	addresses.sort()
	return addresses


static func new_player(peer_id: int, player_name: String, face := 0) -> Dictionary:
	var valid_face := face if face >= 0 and face < Scoreboard.face_count() else 0
	return {"id": peer_id, "name": player_name, "face": valid_face, "points": 0, "wins": 0, "rounds": 0, "watching": false}


## Peer ids holding the most night points. Ties share the crown; nobody leads at zero.
static func leaders(roster: Array) -> Array[int]:
	var best := 0
	for player: Dictionary in roster:
		best = maxi(best, int(player.get("points", 0)))
	var ids: Array[int] = []
	if best > 0:
		for player: Dictionary in roster:
			if int(player.get("points", 0)) == best:
				ids.append(int(player.id))
	return ids


## Seats of the night leaders who sit at the current table.
static func leader_seats(roster: Array, seat_ids: Array[int]) -> Array[int]:
	var seats: Array[int] = []
	for id in leaders(roster):
		if seat_ids.has(id):
			seats.append(seat_ids.find(id))
	return seats


## Add one finished round to the night tally: rounds, points, and a win for first place
## (or for every seat in winners when the game shares wins).
static func tally(roster: Array[Dictionary], seat_ids: Array[int], points: Array[int], order: Array[int], winners: Array[int] = []) -> void:
	for seat in range(seat_ids.size()):
		for player in roster:
			if player.id != seat_ids[seat]:
				continue
			player.rounds += 1
			player.points += points[seat] if seat < points.size() else 0
			if winners.has(seat) if not winners.is_empty() else (not order.is_empty() and order[0] == seat):
				player.wins += 1


## The top three of the night for the podium: [{name, face, points, wins}], best first.
static func podium(roster: Array) -> Array[Dictionary]:
	var ranked: Array[Dictionary] = []
	for player: Dictionary in roster:
		if int(player.get("rounds", 0)) > 0:
			ranked.append({"name": player.name, "face": player.face, "points": player.points, "wins": player.wins})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.points != b.points:
			return a.points > b.points
		if a.wins != b.wins:
			return a.wins > b.wins
		return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	return ranked.slice(0, 3)


## What a room-discovery query learns about this room. No card information.
static func room_info(host_name: String, people: int, in_game: bool, game: String, max_players: int, open: bool, port: int) -> Dictionary:
	return {
		"protocol": Discovery.PROTOCOL,
		"name": host_name,
		"players": people,
		"max": max_players,
		"game": game,
		"in_game": in_game,
		"open": open,
		"port": port,
	}


## Clients count up locally between reliable updates; the host supplies the base times.
static func clock(view: Dictionary, received_ms: int) -> Vector2i:
	if view.is_empty():
		return Vector2i.ZERO
	var delta := 0
	if view.get("running", false):
		delta = Time.get_ticks_msec() - received_ms
	return Vector2i(view.round_elapsed_ms + delta, view.turn_elapsed_ms + delta)


## Rooms run over WebSockets (TCP) so browsers, including the iPhone web build, can join.
const BUFFER_BYTES := 1 << 20


static func server_peer(port: int) -> WebSocketMultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	_size_buffers(peer)
	return peer if peer.create_server(port) == OK else null


static func client_peer(address: String, port: int) -> WebSocketMultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	_size_buffers(peer)
	return peer if peer.create_client("ws://%s:%d" % [address, port]) == OK else null


static func _size_buffers(peer: WebSocketMultiplayerPeer) -> void:
	peer.inbound_buffer_size = BUFFER_BYTES
	peer.outbound_buffer_size = BUFFER_BYTES
	peer.handshake_timeout = 5.0


static func remote_address(peer: MultiplayerPeer, peer_id: int) -> String:
	var ws := peer as WebSocketMultiplayerPeer
	return ws.get_peer_address(peer_id) if ws != null else ""


static func kick(peer: MultiplayerPeer, peer_id: int) -> void:
	var ws := peer as WebSocketMultiplayerPeer
	if ws != null:
		ws.disconnect_peer(peer_id)


static func all_ints(values: Array) -> bool:
	for value in values:
		if not (value is int):
			return false
	return true
