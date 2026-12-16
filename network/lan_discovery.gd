extends Node
## Finds rooms on the local network without typing an address.
## A host answers queries on UDP 37046 with unicast replies. A browser broadcasts a query about once a
## second and keeps every host that answered recently. Nothing about cards is ever sent.

signal rooms_changed

const DISCOVERY_PORT := 37046
## 2: rooms run over WebSockets (0.1.8+), so older ENet builds no longer list them.
const PROTOCOL := 2
const QUERY := "LCR?%d" % PROTOCOL
const REPLY_PREFIX := "LCR!"
const QUERY_INTERVAL := 1.0
const ROOM_TTL := 3.5
const MAX_PACKETS_PER_FRAME := 16

## Called by the host to describe the room: {name, players, max, game, in_game, open, port}.
var room_info := Callable()

var _listener: PacketPeerUDP
var _browser: PacketPeerUDP
var _rooms: Dictionary = {}  # room id -> {info: Dictionary, address: String, seen_ms: int}
var _id := str(randi())
var _next_query_ms := 0
var _targets := PackedStringArray()


func _ready() -> void:
	set_process(false)


func is_listening() -> bool:
	return _listener != null


func is_browsing() -> bool:
	return _browser != null


## Answer queries until stop_listening(). Returns false if the port could not be bound.
func start_listening(info: Callable) -> bool:
	stop_listening()
	room_info = info
	var socket := PacketPeerUDP.new()
	if socket.bind(DISCOVERY_PORT) != OK:
		return false
	_listener = socket
	set_process(true)
	return true


func stop_listening() -> void:
	if _listener != null:
		_listener.close()
		_listener = null
	room_info = Callable()
	_update_processing()


func start_browsing() -> bool:
	if OS.has_feature("web"):
		return false  # Browsers have no UDP; the web build joins by code, address or the page it came from.
	if _browser != null:
		return true
	var socket := PacketPeerUDP.new()
	socket.set_broadcast_enabled(true)
	if socket.bind(0) != OK:
		return false
	_browser = socket
	_next_query_ms = 0
	set_process(true)
	return true


func stop_browsing() -> void:
	if _browser != null:
		_browser.close()
		_browser = null
	if not _rooms.is_empty():
		_rooms.clear()
		rooms_changed.emit()
	_update_processing()


## Rooms sorted by name: [{address, name, players, max, game, in_game, open, port}].
func rooms() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for id in _rooms:
		var info: Dictionary = (_rooms[id] as Dictionary).info.duplicate()
		info.address = (_rooms[id] as Dictionary).address
		list.append(info)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	return list


func _process(_delta: float) -> void:
	if _listener != null:
		_answer_queries()
	if _browser != null:
		_collect_replies()
		var now := Time.get_ticks_msec()
		if now >= _next_query_ms:
			_next_query_ms = now + int(QUERY_INTERVAL * 1000.0)
			_send_queries()
		_expire_rooms(now)


func _exit_tree() -> void:
	stop_listening()
	if _browser != null:
		_browser.close()
		_browser = null


func _update_processing() -> void:
	set_process(_listener != null or _browser != null)


func _answer_queries() -> void:
	for _i in MAX_PACKETS_PER_FRAME:
		if _listener.get_available_packet_count() <= 0:
			return
		var data := _listener.get_packet()
		var address := _listener.get_packet_ip()
		var port := _listener.get_packet_port()
		if _listener.get_packet_error() != OK or data.get_string_from_utf8() != QUERY:
			continue
		if not room_info.is_valid():
			continue
		var info: Dictionary = room_info.call()
		if info.is_empty():
			continue
		info.id = _id
		_listener.set_dest_address(address, port)
		_listener.put_packet((REPLY_PREFIX + JSON.stringify(info)).to_utf8_buffer())


func _send_queries() -> void:
	_targets = broadcast_targets(IP.get_local_addresses())
	var packet := QUERY.to_utf8_buffer()
	for target in _targets:
		_browser.set_dest_address(target, DISCOVERY_PORT)
		_browser.put_packet(packet)


func _collect_replies() -> void:
	var changed := false
	for _i in MAX_PACKETS_PER_FRAME:
		if _browser.get_available_packet_count() <= 0:
			break
		var text := _browser.get_packet().get_string_from_utf8()
		var address := _browser.get_packet_ip()
		if not text.begins_with(REPLY_PREFIX):
			continue
		var info := _parse_reply(text.trim_prefix(REPLY_PREFIX))
		if info.is_empty():
			continue
		# A host with several network adapters answers once per route. Key on its id, not its address.
		var id := String(info.id)
		var known := _rooms.get(id, {}) as Dictionary
		if known.is_empty() or known.info != info or known.address != address:
			changed = true
		_rooms[id] = {"info": info, "address": address, "seen_ms": Time.get_ticks_msec()}
	if changed:
		rooms_changed.emit()


func _expire_rooms(now: int) -> void:
	var stale: Array = []
	for id in _rooms:
		if now - int((_rooms[id] as Dictionary).seen_ms) > int(ROOM_TTL * 1000.0):
			stale.append(id)
	for id in stale:
		_rooms.erase(id)
	if not stale.is_empty():
		rooms_changed.emit()


## Validate untrusted JSON from the network and keep only the fields the UI uses.
static func _parse_reply(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var source: Dictionary = data
	if int(source.get("protocol", 0)) != PROTOCOL:
		return {}
	var port := int(source.get("port", 0))
	if port <= 0 or port > 65535:
		return {}
	return {
		"id": String(source.get("id", "")).substr(0, 32),
		"name": String(source.get("name", "")).substr(0, 24),
		"players": clampi(int(source.get("players", 0)), 0, 99),
		"max": clampi(int(source.get("max", 0)), 1, 99),
		"game": String(source.get("game", "")).substr(0, 24),
		"in_game": bool(source.get("in_game", false)),
		"open": bool(source.get("open", true)),
		"port": port,
	}


## 255.255.255.255 plus the /24 broadcast of every private-looking local IPv4 address.
static func broadcast_targets(local_addresses: PackedStringArray) -> PackedStringArray:
	var targets := PackedStringArray(["255.255.255.255"])
	for address in local_addresses:
		if address.contains(":") or not address.is_valid_ip_address():
			continue
		if address.begins_with("127.") or address.begins_with("169.254.") or address == "0.0.0.0":
			continue
		var octets := address.split(".")
		if octets.size() != 4:
			continue
		var target := "%s.%s.%s.255" % [octets[0], octets[1], octets[2]]
		if not targets.has(target):
			targets.append(target)
	return targets
