extends Control
## The lobby: a cozy garden scene where each game is a card fan resting on a mat.
## Daily challenge, LAN, shop and league sit in a dock below; profile, coins and
## settings in the top corners; updates, version and notices at the bottom.

const Updater = preload("res://updates/release_updater.gd")
const SaveData = preload("res://ui/save_data.gd")
const Style = preload("res://ui/style.gd")
const Profile = preload("res://ui/profile.gd")
const Daily = preload("res://games/old_maid/daily.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const WelcomePanel = preload("res://ui/welcome_panel.gd")
const Coins = preload("res://ui/coins.gd")
const DailyChest = preload("res://ui/daily_chest.gd")
const League = preload("res://games/league/league.gd")
const Themes = preload("res://ui/themes.gd")
const Parts = preload("res://ui/menu_parts.gd")
const MenuSpot = preload("res://ui/menu_spot.gd")
const Ambience = preload("res://ui/menu_ambience.gd")
const Event = preload("res://ui/event.gd")
const Xp = preload("res://ui/xp.gd")
const Titles = preload("res://ui/titles.gd")
const RewardsScreen = preload("res://ui/rewards_screen.gd")
const SETTINGS := "res://ui/settings_screen.tscn"
const OLD_MAID := "res://games/old_maid/solo_screen.tscn"
const CRAZY_EIGHTS := "res://games/crazy_eights/eights_screen.tscn"
const GO_FISH := "res://games/go_fish/fish_screen.tscn"
const MURLAN := "res://games/murlan/murlan_screen.tscn"
const BLACKJACK := "res://games/blackjack/blackjack_screen.tscn"
const SHOP := "res://ui/shop_screen.tscn"
const EVENT := "res://ui/event_screen.tscn"
const PROFILE := "res://ui/profile_screen.tscn"
const REWARDS := "res://ui/rewards_screen.tscn"
const SOLO_SCRIPT := "res://games/old_maid/solo_screen.gd"
const JOKER := 52
const BACK := MenuSpot.BACK
const MARGIN := 18.0

var _lobby := Control.new()
var _header: BoxContainer
var _spots: Array[MenuSpot] = []
var _daily: Button
var _host: Button
var _join: Button
var _shop: Button
var _rewards: Button
var _puzzle: Button
var _chip: Button
var _coins: Button
var _gear: Button
var _status: Label
var _version: Label
var _updates: Button
static var _page_joined := false
var _festival: Button
var _leaving := false


func _ready() -> void:
	if Updater.WindowsUpdate.run_if_requested(get_tree()):
		return
	League.roll_over()
	if _join_page_host():
		return
	_build_backdrop()
	_lobby.name = "Lobby"
	_lobby.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lobby)
	_lobby.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header = Parts.header()
	_lobby.add_child(_header)
	_build_spots()
	_build_dock()
	_build_corners()
	_build_footer()
	resized.connect(_layout)
	_layout()
	if not Profile.exists():
		_lobby.hide()
		var welcome := WelcomePanel.new()
		welcome.finished.connect(_welcomed)
		add_child(welcome)
	elif DailyChest.available():
		_open_chest.call_deferred()
	elif Xp.has_pending():
		_open_level_up.call_deferred()
	else:
		_focus_primary.call_deferred()

	if OS.get_name() in ["Windows", "Android"]:
		var updater := Updater.new()
		_updates.show()
		_updates.pressed.connect(updater.press)
		updater.changed.connect(func(text: String, enabled: bool) -> void:
			_updates.text = text
			_updates.tooltip_text = text
			_updates.disabled = not enabled
			_layout()
		)
		add_child(updater)
	var root := get_tree().root
	if FileAccess.file_exists(Updater.WindowsUpdate.ERROR_FILE):
		_say(FileAccess.get_file_as_string(Updater.WindowsUpdate.ERROR_FILE))
		DirAccess.remove_absolute(Updater.WindowsUpdate.ERROR_FILE)
	if not root.has_meta("lan_room_notice"):
		return
	var notice: String = root.get_meta("lan_room_notice")
	root.remove_meta("lan_room_notice")
	_say(notice)


func _welcomed() -> void:
	_lobby.show()
	_refresh_chip()
	_layout()
	if DailyChest.available():
		_open_chest()
	else:
		_focus_primary()


func _open_chest() -> void:
	if not has_node("DailyChest"):
		DailyChest.popup(self, func() -> void:
			_refresh_coins()
			_open_level_up())


## Level-ups earned since the menu was last seen; the daily gift popup comes first.
func _open_level_up() -> void:
	var after := func() -> void:
		_refresh_coins()
		_focus_primary()
	if not Xp.popup_if_pending(self, after):
		_focus_primary()


func _focus_primary() -> void:
	if not _spots.is_empty() and is_inside_tree():
		_spots[0].grab_focus()


func _refresh_coins() -> void:
	if _coins != null:
		_coins.text = Coins.text(Coins.balance())
		_layout()


## The chosen table art fills the screen, softened top and bottom, with drifting cards.
func _build_backdrop() -> void:
	var art := TextureRect.new()
	art.name = "Garden"
	art.texture = Themes.texture()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0.03, 0.08, 0.15, 0.72), Color(0.03, 0.08, 0.15, 0.18), Color(0.03, 0.08, 0.15, 0.1), Color(0.03, 0.08, 0.15, 0.78)])
	var fade := GradientTexture2D.new()
	fade.gradient = gradient
	fade.fill_from = Vector2(0, 0)
	fade.fill_to = Vector2(0, 1)
	fade.width = 4
	fade.height = 128
	var shade := TextureRect.new()
	shade.name = "Shade"
	shade.texture = fade
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ambience := Ambience.new()
	ambience.name = "Ambience"
	add_child(ambience)
	if Event.active():
		var snow := preload("res://ui/menu_snow.gd").new()
		snow.name = "Snow"
		add_child(snow)


func _build_spots() -> void:
	var murlan_ready := ResourceLoader.exists(MURLAN)
	var games := [
		["Old Maid", "Dodge the Joker", Parts.old_maid_info(), Color("#9a6ad8"), [BACK, BACK, JOKER], "", OLD_MAID, true],
		["Crazy Eights", "Match the suit or rank", Parts.game_info("eights", "eights"), Color("#ef6f5a"), [20, 46, 33], "", CRAZY_EIGHTS, true],
		["Go Fish", "Ask, fish, make sets", Parts.game_info("fish", "fish"), Color("#41aee0"), [6, 19, BACK], "🐟", GO_FISH, true],
		["Murlan", "Climb past the table", Parts.game_info("murlan", "murlan") if murlan_ready else "Coming soon", Color("#7ccc62"), [35, 36, 37], "", MURLAN, murlan_ready],
		["Blackjack", "Beat the dealer to 21", Parts.game_info("blackjack", "blackjack"), Color("#e8b04a"), [0, 49, BACK], "", BLACKJACK, true],
	]
	for index in range(games.size()):
		var entry: Array = games[index]
		var spot := MenuSpot.new()
		spot.name = String(entry[0]).replace(" ", "")
		spot.setup(entry[0], entry[1], entry[2], entry[3], entry[4], entry[5], entry[7])
		var path: String = entry[6]
		spot.chosen.connect(_open_game.bind(path, String(entry[0])))
		_lobby.add_child(spot)
		_spots.append(spot)
		spot.start_bob(index * 0.45)


func _open_game(path: String, title: String) -> void:
	if not ResourceLoader.exists(path):
		Toast.say("%s is coming soon" % title)
		return
	_go(path)


func _build_dock() -> void:
	var streak := Daily.streak()
	var daily_sub := "Done today · streak %d 🔥" % streak if Daily.played_today() else ("Ready · streak %d 🔥" % streak if streak > 0 else "A new deal every day")
	_daily = Parts.tile("☀", "Daily challenge", daily_sub, _open_daily, true)
	_host = Parts.tile("📡", "Host LAN", "Start a room", _open_lan.bind(false))
	_join = Parts.tile("🤝", "Join LAN", "Sit at a friend's table", _open_lan.bind(true))
	var deals_new: bool = load("res://ui/daily_deals.gd").unseen()
	_shop = Parts.tile("🛒", "Shop", "New daily deals!" if deals_new else "Backs & tables", _go.bind(SHOP))
	Parts.set_dot(_shop, deals_new)
	var waiting := RewardsScreen.anything_waiting()
	_rewards = Parts.tile("🎁", "Rewards", "Something waiting!" if waiting else "Missions, wheel, league", _go.bind(REWARDS))
	Parts.set_dot(_rewards, waiting)
	_puzzle = Parts.tile("🧩", "Daily puzzle", "No luck, just logic", _go.bind("res://games/puzzle/puzzle_screen.tscn"))
	for entry: Array in [[_daily, "Daily"], [_host, "Host"], [_join, "Join"], [_shop, "Shop"], [_rewards, "Rewards"], [_puzzle, "Puzzle"]]:
		var tile: Button = entry[0]
		tile.name = entry[1]
		_lobby.add_child(tile)


## Profile chip (top left), coins and settings gear (top right).
func _build_corners() -> void:
	_chip = Parts.chip("", _go.bind(PROFILE))
	_chip.name = "Chip"
	_chip.tooltip_text = "Profile and settings"
	_lobby.add_child(_chip)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_chip.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 4
	row.offset_top = 3
	row.offset_right = -12
	row.offset_bottom = -3
	_gear = Parts.chip("⚙", _open_settings)
	_gear.name = "Gear"
	_gear.add_theme_font_size_override("font_size", 24)
	_gear.tooltip_text = "Settings"
	_lobby.add_child(_gear)
	_coins = Parts.chip(Coins.text(Coins.balance()), _go.bind(SHOP))
	_coins.name = "Coins"
	_coins.tooltip_text = "Coins · open the shop"
	_coins.add_theme_font_size_override("font_size", 18)
	_lobby.add_child(_coins)
	_refresh_chip()


func _refresh_chip() -> void:
	var row: HBoxContainer = _chip.get_node("Row")
	for child in row.get_children():
		child.free()
	row.add_child(preload("res://ui/frames.gd").my_portrait(32.0))
	var level := Xp.level()
	var badge := Xp.badge(level, 26.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	_chip.tooltip_text = "Level %d · %s · Profile" % [level, Titles.current_text()]
	var label := Style.label(Profile.display_name(), 16)
	label.custom_minimum_size.x = 0
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	_chip.custom_minimum_size.x = 106.0 + minf(140.0, label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	_chip.size = _chip.custom_minimum_size


## Update button, version and the notice ribbon.
func _build_footer() -> void:
	_status = Parts.status_label()
	_lobby.add_child(_status)
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	_version = Parts.shadowed(Style.label("v" + version, 13, Color(0.8, 0.88, 0.9)))
	_version.name = "Version"
	_version.visible = not version.is_empty()
	_version.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lobby.add_child(_version)
	_updates = Parts.chip("Check for updates", Callable())
	_updates.name = "Updates"
	_updates.add_theme_font_size_override("font_size", 14)
	_updates.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_updates.custom_minimum_size = Vector2(0, 44)
	_updates.hide()
	_lobby.add_child(_updates)
	if Event.active():
		_festival = Parts.chip("🎄 Winter Festival", _go.bind(EVENT))
		_festival.name = "Festival"
		_festival.tooltip_text = "Candy canes and festive rewards until %s" % Event.end_text()
		_festival.add_theme_font_size_override("font_size", 16)
		_lobby.add_child(_festival)


func _say(text: String) -> void:
	_status.text = text.strip_edges()
	_status.visible = not _status.text.is_empty()
	_layout()


func _layout() -> void:
	if _spots.is_empty():
		return
	var area := size
	var stacked := area.y > area.x
	# Top corners.
	_chip.position = Vector2(12, 10)
	_gear.size = Vector2(48, 48)
	_gear.position = Vector2(area.x - 60.0, 10)
	_coins.size = Vector2(maxf(96.0, _coins.get_combined_minimum_size().x + 8.0), 48)
	_coins.position = Vector2(_gear.position.x - 8.0 - _coins.size.x, 10)
	# Header.
	Parts.shape_header(_header, stacked)
	var head_size := _header.get_combined_minimum_size()
	_header.size = head_size
	_header.position = Vector2((area.x - head_size.x) * 0.5, 66.0 if stacked else 6.0)
	var top := _header.position.y + head_size.y + (16.0 if stacked else 4.0)
	# Footer.
	var foot := area.y - 10.0
	var right := area.x - 12.0
	if _updates.visible:
		var width := minf(260.0, _updates.get_theme_font("font").get_string_size(_updates.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 34.0)
		_updates.size = Vector2(width, 44)
		_updates.position = Vector2(right - width, foot - 44.0)
		right -= width + 10.0
	if _festival != null:
		_festival.size = Vector2(_festival.get_combined_minimum_size().x + 16.0, 44)
		_festival.position = Vector2(12, foot - 44.0)
	_version.size = Vector2(_version.get_combined_minimum_size().x, 44)
	_version.position = Vector2(right - _version.size.x, foot - 44.0)
	var bottom := foot - 50.0
	if _status.visible:
		var status_width := minf(area.x - 2.0 * MARGIN, 560.0)
		_status.custom_minimum_size.x = status_width
		_status.size = Vector2(status_width, 0)
		_status.reset_size()
		_status.position = Vector2((area.x - status_width) * 0.5, bottom - _status.size.y)
		bottom = _status.position.y - 8.0
	if stacked:
		_layout_stacked(area, top, bottom)
	else:
		_layout_wide(area, top, bottom)


## Landscape: the game spots in a row, the dock in one or two rows beneath.
func _layout_wide(area: Vector2, top: float, bottom: float) -> void:
	var gap := clampf(area.x * 0.02, 12.0, 26.0)
	var count := float(_spots.size())
	var spot_w := clampf((area.x - 2.0 * MARGIN - (count - 1.0) * gap) / count, 120.0, 232.0)
	var tiles: Array = [_shop, _daily, _host, _join, _rewards, _puzzle]
	var natural := 0.0
	for tile: Button in tiles:
		natural += Parts.tile_width(tile)
	var dock_w := minf(area.x - 2.0 * MARGIN, spot_w * count + gap * (count - 1.0) + 40.0)
	var rows: Array = [tiles] if natural + 4.0 * 10.0 <= dock_w * 1.05 else [[_daily, _host, _join], [_shop, _rewards, _puzzle]]
	var dock_h := rows.size() * 58.0 + (rows.size() - 1) * 10.0
	var spot_h := clampf(bottom - top - dock_h - 22.0, 170.0, 252.0)
	spot_h = minf(spot_h, spot_w * 1.3)
	var block := spot_h + 22.0 + dock_h
	var y := top + maxf(0.0, (bottom - top - block) * 0.55)
	var row_w := spot_w * count + gap * (count - 1.0)
	for index in range(_spots.size()):
		var spot := _spots[index]
		spot.size = Vector2(spot_w, spot_h)
		spot.position = Vector2((area.x - row_w) * 0.5 + index * (spot_w + gap), y)
	Parts.flow(tiles, (area.x - dock_w) * 0.5, y + spot_h + 22.0, dock_w, 10.0, rows)


## Portrait or narrow: spots in a grid of two columns (an odd last one centred), the dock as a column of pairs.
func _layout_stacked(area: Vector2, top: float, bottom: float) -> void:
	var gap := 14.0
	var spot_w := minf((area.x - 2.0 * MARGIN - gap) / 2.0, 280.0)
	var dock_rows: Array = [[_daily, _puzzle], [_host, _join], [_shop, _rewards]]
	var dock_h := 3.0 * 58.0 + 2.0 * 10.0
	var rows := ceili(_spots.size() / 2.0)
	var spot_h := clampf((bottom - top - dock_h - 24.0 - gap * (rows - 1)) / rows, 120.0, 270.0)
	spot_h = minf(spot_h, spot_w * 1.05)
	var block := spot_h * rows + gap * (rows - 1) + 24.0 + dock_h
	var y := top + maxf(0.0, (bottom - top - block) * 0.4)
	var grid_w := spot_w * 2.0 + gap
	for index in range(_spots.size()):
		var spot := _spots[index]
		spot.size = Vector2(spot_w, spot_h)
		var lone := index == _spots.size() - 1 and index % 2 == 0
		var column_x := (spot_w + gap) * 0.5 if lone else (index % 2) * (spot_w + gap)
		spot.position = Vector2((area.x - grid_w) * 0.5 + column_x, y + floori(index / 2.0) * (spot_h + gap))
	Parts.flow(dock_rows[0] + dock_rows[1] + dock_rows[2], (area.x - grid_w) * 0.5, y + spot_h * rows + gap * (rows - 1) + 24.0, grid_w, 10.0, dock_rows, 10.0)


func _open_settings() -> void:
	_go(SETTINGS)


func _open_daily() -> void:
	var screen: GDScript = load(SOLO_SCRIPT)
	screen.start_daily = true
	_go(OLD_MAID)


func _go(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().change_scene_to_file(path)


## On the page a LAN host serves to browsers, go straight into that host's room.
func _join_page_host() -> bool:
	const WebBridge = preload("res://network/web_bridge.gd")
	var host := WebBridge.page_host()
	if host.is_empty() or _page_joined:
		return false
	_page_joined = true
	var params := WebBridge.launch_params()
	if params.has("name") and not String(params.name).strip_edges().is_empty():
		Profile.set_display_name(params.name)
	if params.has("face") and SaveData.value("prefs", "face", null) == null:
		Profile.set_face(params.face)
	if not Profile.display_name().is_empty():
		var screen = preload("res://network/lan_screen.gd")
		screen.auto_join_address = host
	_open_lan.call_deferred(true)
	return true


func _open_lan(joining: bool) -> void:
	var screen = preload("res://network/lan_screen.gd")
	screen.open_for_join = joining
	_go("res://network/lan_screen.tscn")
