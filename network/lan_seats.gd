extends RefCounted
## Away seats and rejoin for LanLobby (network/lan_lobby.gd), split out to keep that file small.
## The host holds a dropped guest's seat for AWAY_SECONDS and lists it in away_seats. The guest
## retries for REJOIN_SECONDS and reclaims the seat with its name, its address and a random
## token kept in memory. Watchers have no seat and never rejoin. Reactions are relayed here too.

const Match = preload("res://network/lan_match.gd")


## Host: a seated guest dropped mid-match. Keep playing around the seat until it returns or expires.
static func mark_away(lobby: Node, seat: int) -> void:
	lobby._away[seat] = true
	lobby.room_notice.emit("%s lost connection. Holding their seat for %d seconds." % [lobby._seat_names[seat], int(lobby.AWAY_SECONDS)])
	lobby._publish_match()
	lobby.get_tree().create_timer(lobby.AWAY_SECONDS).timeout.connect(lobby._away_expired.bind(seat, lobby._round_id))


static func away_expired(lobby: Node, seat: int, round_id: int) -> void:
	if not lobby.is_hosting() or lobby._game == null or round_id != lobby._round_id or not lobby._away.has(seat):
		return
	var who: String = lobby._seat_names[seat]
	var index: int = lobby._find_player(lobby._seat_ids[seat])
	lobby._away.erase(seat)
	if index >= 0:
		lobby._drop_player(index)
	if lobby._game.is_running():
		lobby._close_match("%s left the match. The round ended without a winner." % who)


## The seat a returning guest may reclaim, or -1.
static func rejoin_seat(lobby: Node, peer_id: int, player_name: String, token: String) -> int:
	if token.is_empty() or not lobby._game.is_running():
		return -1
	var address := Match.remote_address(lobby.multiplayer.multiplayer_peer, peer_id)
	var seat_ids: Array[int] = lobby._seat_ids
	for seat in range(1, seat_ids.size()):
		var old_id := seat_ids[seat]
		var index: int = lobby._find_player(old_id)
		if index >= 0 and String(lobby._roster[index].name).nocasecmp_to(player_name) == 0 \
				and lobby._tokens.get(old_id, "") == token and lobby._addresses.get(old_id, "") == address:
			return seat
	return -1


static func restore_seat(lobby: Node, seat: int, peer_id: int) -> void:
	var old_id: int = lobby._seat_ids[seat]
	if old_id != peer_id:
		if lobby._connected(old_id):
			(lobby.multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(old_id)
		for table: Dictionary in [lobby._tokens, lobby._addresses]:
			table[peer_id] = table.get(old_id, "")
			table.erase(old_id)
		lobby._seat_ids[seat] = peer_id
		lobby._roster[lobby._find_player(old_id)].id = peer_id
	lobby._away.erase(seat)
	lobby._publish_roster()
	lobby._publish_match()


## Guest: the host dropped us mid-match. Keep the table on screen and retry for REJOIN_SECONDS.
static func begin_rejoin(lobby: Node) -> void:
	var view: Dictionary = lobby._match_view
	lobby._pending_name = String(view.seat_names[view.your_seat])
	for player: Dictionary in lobby._roster:
		if player.name == lobby._pending_name:
			lobby._stale_id = player.id
	lobby._rejoining = true
	lobby._join_attempt += 1
	rejoin_loop(lobby, lobby._join_attempt)


static func rejoin_loop(lobby: Node, attempt: int) -> void:
	var deadline := Time.get_ticks_msec() + int(lobby.REJOIN_SECONDS * 1000.0)
	while lobby._rejoining and attempt == lobby._join_attempt and Time.get_ticks_msec() < deadline:
		lobby.room_notice.emit("Reconnecting…")
		var old: MultiplayerPeer = lobby.multiplayer.multiplayer_peer
		var peer := ENetMultiplayerPeer.new()
		if peer.create_client(lobby._host_address, lobby.PORT) == OK:
			lobby.multiplayer.multiplayer_peer = peer
			lobby._status = lobby.Status.JOINING
		if old != null:
			old.close()
		await lobby.get_tree().create_timer(lobby.REJOIN_TRY_SECONDS).timeout
		if not lobby._rejoining or attempt != lobby._join_attempt:
			return
	if lobby._rejoining and attempt == lobby._join_attempt:
		lobby.leave_room()
		lobby.connection_error.emit("Lost connection to the host.")


## Host: pass a reaction on to everyone, one per REACTION_GAP_MS per person. Watchers have seat -1.
static func relay_reaction(lobby: Node, peer_id: int, emoji: String) -> void:
	var index: int = lobby._find_player(peer_id)
	var now := Time.get_ticks_msec()
	if lobby._game == null or index < 0 or not lobby.REACTIONS.has(emoji):
		return
	if now - int(lobby._last_reaction_ms.get(peer_id, -lobby.REACTION_GAP_MS)) < lobby.REACTION_GAP_MS:
		return
	lobby._last_reaction_ms[peer_id] = now
	var seat: int = lobby._seat_ids.find(peer_id)
	var player_name := String(lobby._roster[index].name)
	for player: Dictionary in lobby._roster:
		if player.id != lobby.SERVER_ID and lobby._connected(player.id):
			lobby._receive_reaction.rpc_id(player.id, seat, player_name, emoji)
	lobby._emit_reaction(seat, player_name, emoji)
