extends RefCounted
## The browser build (iPhone and others). Browsers cannot host or use UDP, and a secure https page
## may not open ws:// to a LAN host. So the GitHub Pages app moves to the host's own http page
## (web_host.gd) to join, carrying the player's name and face in the URL fragment, and that page
## joins its host automatically.

const WebHost = preload("res://network/web_host.gd")


static func is_web() -> bool:
	return OS.has_feature("web")


static func _eval(code: String) -> Variant:
	return JavaScriptBridge.eval(code, true) if is_web() else null


## The host address when this page was served by a LAN host, otherwise "".
static func page_host() -> String:
	if not is_web():
		return ""
	var port := str(_eval("location.port"))
	var host := str(_eval("location.hostname"))
	if port != str(WebHost.HTTP_PORT) or not host.is_valid_ip_address() or host.contains(":"):
		return ""
	return host


## Values passed in the URL fragment by open_room(): {name, face}.
static func launch_params() -> Dictionary:
	var params := {}
	var fragment := str(_eval("location.hash")).trim_prefix("#")
	for pair in fragment.split("&", false):
		var key := pair.get_slice("=", 0)
		var value := pair.get_slice("=", 1).uri_decode()
		if key == "name":
			params.name = value.left(24)
		elif key == "face" and value.is_valid_int():
			params.face = int(value)
	return params


## From the https app: go to the host's own page, which joins the room there.
static func open_room(address: String, player_name: String, face: int) -> void:
	var url := "%s/#name=%s&face=%d" % [WebHost.url_for(address), player_name.uri_encode(), face]
	_eval("window.location.href = %s" % JSON.stringify(url))


## Browsers don't know the local network, so room codes assume the usual home 192.168.x.x range.
static func guess_local_addresses() -> PackedStringArray:
	return PackedStringArray(["192.168.0.2"])


## Browsers give Godot no system fonts, so card suits and emoji would show as boxes. Add bundled
## Noto subsets (assets/fonts, SIL Open Font License) behind the default font. Windows and Android
## keep their system fallbacks.
static func install_fonts() -> void:
	if not is_web():
		return
	var base := ThemeDB.fallback_font
	if base == null:
		return
	var fallbacks := base.fallbacks.duplicate()
	for path in ["res://assets/fonts/lcr_symbols.ttf", "res://assets/fonts/lcr_emoji.ttf"]:
		var font := load(path) as Font
		if font != null and not fallbacks.has(font):
			fallbacks.append(font)
	base.fallbacks = fallbacks
