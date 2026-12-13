extends Control

const Updater = preload("res://updates/release_updater.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const SaveData = preload("res://ui/save_data.gd")
const Style = preload("res://ui/style.gd")
const Profile = preload("res://ui/profile.gd")
const Daily = preload("res://games/old_maid/daily.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const WelcomePanel = preload("res://ui/welcome_panel.gd")
const SETTINGS := "res://ui/settings_screen.tscn"
const OLD_MAID := "res://games/old_maid/solo_screen.tscn"
const CRAZY_EIGHTS := "res://games/crazy_eights/eights_screen.tscn"
const GO_FISH := "res://games/go_fish/fish_screen.tscn"
const SHOP := "res://ui/shop_screen.tscn"
const LEAGUE := "res://games/league/league_screen.tscn"
const Coins = preload("res://ui/coins.gd")
const DailyChest = preload("res://ui/daily_chest.gd")
const League = preload("res://games/league/league.gd")


func _ready() -> void:
	if Updater.WindowsUpdate.run_if_requested(get_tree()):
		return
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	%Version.text = "v" + version
	%Version.visible = not version.is_empty()
	var stars := SaveData.total_stars()
	var level := SaveData.next_level(Levels.count())
	%Progress.text = "Garden Journey · Level %d · ★ %d" % [level, stars] if stars > 0 else "%d levels to explore" % Levels.count()
	_add_daily_line()
	_add_extra_buttons()
	_add_corner_buttons()
	resized.connect(_layout_menu)
	_layout_menu()
	if not Profile.exists():
		$Center.hide()
		$Corner.hide()
		var welcome := WelcomePanel.new()
		welcome.finished.connect(_welcomed)
		add_child(welcome)
	elif DailyChest.available():
		_open_chest.call_deferred()

	if OS.get_name() in ["Windows", "Android"]:
		var updater := Updater.new()
		var update_button: Button = %Updates
		update_button.show()
		update_button.pressed.connect(updater.press)
		updater.changed.connect(func(text: String, enabled: bool) -> void:
			update_button.text = text
			update_button.tooltip_text = text
			update_button.disabled = not enabled
		)
		add_child(updater)
	var root := get_tree().root
	if FileAccess.file_exists(Updater.WindowsUpdate.ERROR_FILE):
		var update_status: Label = %Status
		update_status.text = FileAccess.get_file_as_string(Updater.WindowsUpdate.ERROR_FILE)
		update_status.visible = true
		DirAccess.remove_absolute(Updater.WindowsUpdate.ERROR_FILE)
	if not root.has_meta("lan_room_notice"):
		return
	var notice: String = root.get_meta("lan_room_notice")
	root.remove_meta("lan_room_notice")
	var status: Label = %Status
	status.text = notice
	status.visible = not notice.is_empty()


func _welcomed() -> void:
	$Center.show()
	$Corner.show()
	_refresh_chip()
	if DailyChest.available():
		_open_chest()


func _open_chest() -> void:
	if not has_node("DailyChest"):
		DailyChest.popup(self, _refresh_coins)


## Shop and weekly league, side by side under the LAN buttons.
func _add_extra_buttons() -> void:
	League.roll_over()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var shop := Style.button("🛒 Shop", func() -> void: get_tree().change_scene_to_file(SHOP))
	var rank := League.your_rank(League.standings())
	var league_text := "🏆 League · #%d" % rank
	if int(League.pending().get("coins", 0)) > 0:
		league_text = "🏆 League · prize!"
	var league := Style.button(league_text, func() -> void: get_tree().change_scene_to_file(LEAGUE))
	for button: Button in [shop, league]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 46
		row.add_child(button)
	var menu: VBoxContainer = %Join.get_parent()
	menu.add_child(row)
	menu.move_child(row, %Join.get_index() + 1)


func _refresh_coins() -> void:
	var coins := get_node_or_null("Corner/Coins") as Button
	if coins != null:
		coins.text = Coins.text(Coins.balance())


func _add_daily_line() -> void:
	var line := Style.label("", 14, Style.SOFT_GOLD)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var streak := Daily.streak()
	if Daily.played_today():
		line.text = "Daily done · streak %d 🔥" % streak
	else:
		line.text = "Daily challenge ready"
	var menu: VBoxContainer = %Progress.get_parent()
	menu.add_child(line)
	menu.move_child(line, %Progress.get_index() + 1)


## A profile chip (top left) and a gear (top right); both open settings.
func _add_corner_buttons() -> void:
	var corner := Control.new()
	corner.name = "Corner"
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(corner)
	corner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var chip := Button.new()
	chip.name = "Chip"
	chip.add_theme_stylebox_override("normal", Style.trim(Style.MENU_PANEL, Style.SOFT_GOLD, 22, 4))
	chip.add_theme_stylebox_override("hover", Style.trim(Color("#286981"), Style.GOLD, 22, 4))
	chip.add_theme_stylebox_override("pressed", Style.trim(Color("#286981"), Style.GOLD, 22, 4))
	chip.add_theme_stylebox_override("focus", Style.focus_ring(22))
	chip.custom_minimum_size = Vector2(0, 48)
	chip.pressed.connect(_open_settings)
	chip.tooltip_text = "Profile and settings"
	corner.add_child(chip)
	chip.position = Vector2(12, 10)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	chip.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 4
	row.offset_top = 3
	row.offset_right = -12
	row.offset_bottom = -3
	var gear := Style.button("⚙", _open_settings)
	gear.name = "Gear"
	gear.custom_minimum_size = Vector2(48, 48)
	gear.add_theme_font_size_override("font_size", 24)
	gear.tooltip_text = "Settings"
	corner.add_child(gear)
	gear.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	gear.offset_left = -60
	gear.offset_right = -12
	gear.offset_top = 10
	gear.offset_bottom = 58
	var coins := Style.button(Coins.text(Coins.balance()), func() -> void: get_tree().change_scene_to_file(SHOP))
	coins.name = "Coins"
	coins.tooltip_text = "Coins · open the shop"
	coins.add_theme_font_size_override("font_size", 18)
	corner.add_child(coins)
	coins.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	coins.offset_left = -190
	coins.offset_right = -68
	coins.offset_top = 10
	coins.offset_bottom = 58
	_refresh_chip()


func _refresh_chip() -> void:
	var row: HBoxContainer = $Corner/Chip/Row
	for child in row.get_children():
		child.free()
	row.add_child(Scoreboard.round_portrait(Profile.face(), 32.0))
	var label := Style.label(Profile.display_name(), 16)
	label.custom_minimum_size.x = 0
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var chip: Button = $Corner/Chip
	chip.custom_minimum_size.x = 76.0 + minf(140.0, label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	chip.size = chip.custom_minimum_size


func _open_settings() -> void:
	get_tree().change_scene_to_file(SETTINGS)


func _layout_menu() -> void:
	var stacked := size.x < 680 or size.y > size.x
	var layout: BoxContainer = %Layout
	var icon: TextureRect = %Icon
	layout.vertical = stacked
	icon.custom_minimum_size = Vector2(92, 92) if stacked else Vector2(126, 126)


## "Play vs Bots" asks which game to play against the bots.
func _open_solo_table() -> void:
	if has_node("GamePicker"):
		return
	var shade := ColorRect.new()
	shade.name = "GamePicker"
	shade.color = Style.SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 18, 18))
	panel.custom_minimum_size.x = 340
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	var title := Style.label("Play vs Bots", 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(title)
	for entry: Array in [["Old Maid · Garden Journey", OLD_MAID], ["Crazy Eights", CRAZY_EIGHTS], ["Go Fish", GO_FISH]]:
		var button := Style.button(entry[0], func() -> void: get_tree().change_scene_to_file(entry[1]), entry[1] == OLD_MAID)
		button.custom_minimum_size = Vector2(0, 56)
		button.add_theme_font_size_override("font_size", 19)
		body.add_child(button)
		if entry[1] == OLD_MAID:
			button.grab_focus()
	var back := Style.button("Back", shade.queue_free)
	back.custom_minimum_size = Vector2(0, 48)
	body.add_child(back)


func _open_lan(joining: bool) -> void:
	var screen = preload("res://network/lan_screen.gd")
	screen.open_for_join = joining
	get_tree().change_scene_to_file("res://network/lan_screen.tscn")
