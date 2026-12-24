extends Node
## While a room is open on Windows or Android, serve a tiny page on HTTP_PORT so an iPhone (or any
## browser) on the same Wi-Fi can open http://<host>:37047 and join. The page loads the game itself
## from GitHub Pages (CORS allows it) and connects back to this host over ws://, which a plain http
## page may do. A secure https page may not, which is why the page has to come from the host.
## Only "/" is served; nothing about cards or players is ever in the page.

const HTTP_PORT := 37047
const GAME_URL := "https://silverfox-forge.github.io/LanCardRoom/"
const MAX_CLIENTS := 16
const REQUEST_LIMIT := 8192
const CLIENT_TIMEOUT_MS := 5000

var _server: TCPServer
var _clients: Array[Dictionary] = []  # {stream, data, since}


func _ready() -> void:
	set_process(false)


func start() -> bool:
	stop()
	if OS.has_feature("web"):
		return false
	var server := TCPServer.new()
	if server.listen(HTTP_PORT) != OK:
		return false
	_server = server
	set_process(true)
	return true


func stop() -> void:
	for client in _clients:
		(client.stream as StreamPeerTCP).disconnect_from_host()
	_clients.clear()
	if _server != null:
		_server.stop()
		_server = null
	set_process(false)


func is_serving() -> bool:
	return _server != null


static func url_for(address: String) -> String:
	return "" if address.is_empty() else "http://%s:%d" % [address, HTTP_PORT]


func _process(_delta: float) -> void:
	while _server.is_connection_available() and _clients.size() < MAX_CLIENTS:
		_clients.append({"stream": _server.take_connection(), "data": PackedByteArray(), "since": Time.get_ticks_msec()})
	for index in range(_clients.size() - 1, -1, -1):
		if _serve(_clients[index]):
			_clients.remove_at(index)


## Returns true once the client is finished with.
func _serve(client: Dictionary) -> bool:
	var stream: StreamPeerTCP = client.stream
	stream.poll()
	if stream.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return true
	if Time.get_ticks_msec() - int(client.since) > CLIENT_TIMEOUT_MS:
		stream.disconnect_from_host()
		return true
	var available := stream.get_available_bytes()
	if available > 0:
		var chunk := stream.get_partial_data(mini(available, REQUEST_LIMIT))
		if chunk[0] == OK:
			client.data.append_array(chunk[1])
	var text := (client.data as PackedByteArray).get_string_from_ascii()
	if not text.contains("\r\n\r\n"):
		if client.data.size() >= REQUEST_LIMIT:
			_respond(stream, "413 Content Too Large", "text/plain", "Too large")
			return true
		return false
	var parts := text.get_slice("\r\n", 0).split(" ")
	var method := parts[0] if parts.size() > 0 else ""
	var path := (parts[1] if parts.size() > 1 else "").get_slice("?", 0).get_slice("#", 0)
	if method != "GET" and method != "HEAD":
		_respond(stream, "405 Method Not Allowed", "text/plain", "GET only")
	elif path == "/" or path == "/index.html":
		_respond(stream, "200 OK", "text/html; charset=utf-8", page(), method == "HEAD")
	else:
		_respond(stream, "404 Not Found", "text/plain", "Not found")
	return true


func _respond(stream: StreamPeerTCP, status: String, type: String, body: String, head_only := false) -> void:
	var bytes := body.to_utf8_buffer()
	var header := "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [status, type, bytes.size()]
	stream.put_data(header.to_utf8_buffer())
	if not head_only:
		stream.put_data(bytes)
	stream.disconnect_from_host()


## The join page. The game reads location to find this host, so nothing per-room is baked in.
## LCR_WEB_GAME_URL points the page at a local web export when testing.
static func page() -> String:
	var base := OS.get_environment("LCR_WEB_GAME_URL")
	return PAGE.replace("$GAME", base if not base.is_empty() else GAME_URL)


const PAGE := """<!DOCTYPE html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, user-scalable=no, initial-scale=1.0, viewport-fit=cover">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="theme-color" content="#0e2119">
<link rel="apple-touch-icon" href="$GAMEindex.apple-touch-icon.png">
<title>LAN Card Room</title>
<style>
html, body, #canvas { margin: 0; padding: 0; border: 0; }
body { background: #0e2119; color: #f6e7c1; overflow: hidden; touch-action: none; font-family: -apple-system, 'Segoe UI', sans-serif; }
#canvas { display: block; }
#canvas:focus { outline: none; }
#status { position: absolute; inset: 0; display: flex; flex-direction: column; gap: 14px; align-items: center; justify-content: center; text-align: center; padding: 24px; }
#status progress { width: 60%; max-width: 320px; }
</style></head>
<body>
<canvas id="canvas"></canvas>
<div id="status"><div id="message">Loading LAN Card Room…</div><progress id="progress"></progress></div>
<script src="$GAMEindex.js"></script>
<script>
(function () {
	const status = document.getElementById('status');
	const message = document.getElementById('message');
	const progress = document.getElementById('progress');
	function fail(err) {
		console.error(err);
		progress.remove();
		message.textContent = 'Could not load the game. The first load needs internet; check the Wi-Fi and reload. (' + err + ')';
	}
	// Plain http has no AudioWorklet. Godot still asks for one at start-up, so hand it a stub;
	// the game runs its audio through the ScriptProcessor driver and Stream playback instead.
	if (!window.isSecureContext && window.BaseAudioContext && !('audioWorklet' in BaseAudioContext.prototype)) {
		Object.defineProperty(BaseAudioContext.prototype, 'audioWorklet', {
			get: function () { return { addModule: function () { return Promise.resolve(); } }; },
		});
	}
	if (typeof Engine === 'undefined') {
		fail('game files unreachable');
		return;
	}
	const engine = new Engine({
		executable: '$GAMEindex',
		mainPack: '$GAMEindex.pck',
		canvasResizePolicy: 2,
		focusCanvas: true,
		experimentalVK: true,
		// AudioWorklet only exists on secure (https) pages; this page is plain http on the LAN.
		args: window.isSecureContext ? [] : ['--audio-driver', 'ScriptProcessor'],
		ensureCrossOriginIsolationHeaders: false,
		serviceWorker: '',
	});
	engine.startGame({
		onProgress: function (current, total) {
			if (current > 0 && total > 0) { progress.value = current; progress.max = total; }
		},
	}).then(function () { status.remove(); }, fail);
}());
</script>
</body></html>
"""
