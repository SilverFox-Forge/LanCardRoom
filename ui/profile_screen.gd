extends Control
## The profile page: portrait with frame, coins and stars, per-game stats, journeys,
## achievements and the collections album.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")
const Frame = preload("res://ui/page_frame.gd")
const Profile = preload("res://ui/profile.gd")
const SaveData = preload("res://ui/save_data.gd")
const Frames = preload("res://ui/frames.gd")
const Friends = preload("res://ui/friends.gd")
const Achievements = preload("res://ui/achievements.gd")
const Xp = preload("res://ui/xp.gd")
const Titles = preload("res://ui/titles.gd")
const Daily = preload("res://games/old_maid/daily.gd")
const OldMaidLevels = preload("res://games/old_maid/levels.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const MENU := "res://main_menu.tscn"
const SETTINGS := "res://ui/settings_screen.tscn"
const ALBUM := "res://ui/album_screen.tscn"
## [tab, modes]
const TABS := [["All", []], ["Old Maid", ["solo", "daily", "lan"]], ["Eights", ["eights"]], ["Go Fish", ["fish"]], ["Murlan", ["murlan"]]]
## [title, game id, levels script (null for Old Maid)]
const JOURNEYS := [
	["Garden Journey", "", ""],
	["Eights Road", "eights", "res://games/crazy_eights/eights_levels.gd"],
	["Go Fish Cove", "fish", "res://games/go_fish/fish_levels.gd"],
	["Murlan Mountains", "murlan", "res://games/murlan/murlan_levels.gd"],
]

var _body: VBoxContainer
var _stats: GridContainer
var _tab := 0
var _tab_buttons: Array[Button] = []


func _ready() -> void:
	var frame := Frame.build(self, "Profile", func() -> void: get_tree().change_scene_to_file(MENU))
	_body = frame.body
	_build_header()
	_build_titles()
	_build_stats()
	_build_streak_and_journeys()
	_build_achievements()


func _build_header() -> void:
	var box := Frame.section(_body, "You")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(150, 150)
	holder.add_child(Frames.my_portrait(100.0))
	row.add_child(holder)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 6)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	var name := Style.label(Profile.display_name(), 28)
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(name)
	info.add_child(Style.label(Titles.current_text(), 17, Style.SOFT_GOLD))
	info.add_child(_level_bar())
	info.add_child(Style.label("%s    ★ %d stars    🤝 %d friends" % [Coins.text(Coins.balance()), SaveData.total_stars(), Friends.friend_count()], 18, Style.GOLD))
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 8)
	info.add_child(buttons)
	var edit := Style.button("✎ Edit name & face", func() -> void: get_tree().change_scene_to_file(SETTINGS))
	edit.custom_minimum_size = Vector2(0, 44)
	buttons.add_child(edit)
	var album := Style.button("📖 Album", func() -> void: get_tree().change_scene_to_file(ALBUM), true)
	album.custom_minimum_size = Vector2(0, 44)
	buttons.add_child(album)


## Level badge, the XP bar and the numbers next to it.
func _level_bar() -> Control:
	var data := Xp.progress()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var badge := Xp.badge(int(data.level), 40.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", 2)
	row.add_child(column)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.value = data.fraction
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.add_theme_stylebox_override("background", Style.trim(Color("#0b1626"), Style.TEAL_EDGE, 7, 0))
	bar.add_theme_stylebox_override("fill", Style.trim(Style.GOLD, Style.GOLD, 7, 0))
	column.add_child(bar)
	column.add_child(Style.label("Level %d  ·  %d / %d XP" % [data.level, data.into, data.need], 13, Style.SOFT_GOLD))
	return row


func _build_titles() -> void:
	var box := Frame.section(_body, "Title", "Shown under your name. Earn more from levels, achievements and the album.")
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	box.add_child(flow)
	var group := ButtonGroup.new()
	var on_style := Style.trim(Color("#286981"), Style.GOLD, 10)
	for entry: Array in Titles.LIST:
		var id: String = entry[0]
		var owned := Titles.owns(id)
		var button := Style.button(entry[1] if owned else "🔒 " + entry[1], Callable())
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = owned and Titles.chosen() == id
		button.custom_minimum_size = Vector2(0, 40)
		button.add_theme_stylebox_override("pressed", on_style)
		button.add_theme_stylebox_override("hover_pressed", on_style)
		if owned:
			button.pressed.connect(_pick_title.bind(id))
		else:
			button.modulate = Color(1, 1, 1, 0.55)
			button.tooltip_text = Titles.hint(id)
			button.pressed.connect(_title_hint.bind(id))
		flow.add_child(button)


func _pick_title(id: String) -> void:
	Titles.choose(id)
	get_tree().reload_current_scene()


func _title_hint(id: String) -> void:
	Toast.say("%s: %s" % [Titles.title_name(id), Titles.hint(id)])
	get_tree().reload_current_scene()


func _build_stats() -> void:
	var box := Frame.section(_body, "Stats")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	var group := ButtonGroup.new()
	for index in range(TABS.size()):
		var tab := Style.button(TABS[index][0], Callable())
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = index == _tab
		tab.custom_minimum_size = Vector2(0, 44)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(func() -> void:
			_tab = index
			_fill_stats())
		var on_style := Style.trim(Color("#286981"), Style.GOLD, 10)
		tab.add_theme_stylebox_override("pressed", on_style)
		tab.add_theme_stylebox_override("hover_pressed", on_style)
		tabs.add_child(tab)
		_tab_buttons.append(tab)
	_stats = GridContainer.new()
	_stats.columns = 2
	_stats.add_theme_constant_override("h_separation", 16)
	box.add_child(_stats)
	_fill_stats()


func _fill_stats() -> void:
	for child in _stats.get_children():
		child.free()
	var modes: Array = TABS[_tab][1]
	var data := Profile.stats() if modes.is_empty() else Profile.stats_of(modes)
	var games: int = data.games
	var rows := [["Games played", str(games), Style.GOLD], ["Wins / safe", str(data.safe), Style.GOLD],
		["Lost / kept the Joker", str(data.joker), Style.GOLD], ["First places", str(data.first), Style.GOLD],
		["Win rate", "%d%%" % roundi(100.0 * int(data.safe) / games) if games > 0 else "–", Style.SAFE]]
	for row: Array in rows:
		var name := Style.label(row[0], 17)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stats.add_child(name)
		var value := Style.label(row[1], 17, row[2])
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_stats.add_child(value)


func _build_streak_and_journeys() -> void:
	var box := Frame.section(_body, "Journeys")
	box.add_child(_line("📅 Best daily streak", "%d day%s" % [Daily.best_streak(), "" if Daily.best_streak() == 1 else "s"]))
	for entry: Array in JOURNEYS:
		box.add_child(_line("★ " + entry[0], _journey_text(entry)))


func _journey_text(entry: Array) -> String:
	var game: String = entry[1]
	var count: int = OldMaidLevels.count()
	var next: int
	var stars := 0
	if game.is_empty():
		next = SaveData.next_level(count)
		for level in range(1, count + 1):
			stars += SaveData.stars(level)
	else:
		count = load(entry[2]).def().count()
		next = SaveData.next_game_level(game, count)
		for level in range(1, count + 1):
			stars += SaveData.game_stars(game, level)
	var done := stars > 0 and SaveData.stars(count) > 0 if game.is_empty() else SaveData.game_stars(game, count) > 0
	return "%d / %d stars  ·  %s" % [stars, count * 3, "complete!" if done else "next: level %d" % next]


func _build_achievements() -> void:
	var box := Frame.section(_body, "Achievements")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var text := Style.label("🏆 %d of %d unlocked" % [Achievements.unlocked_count(), Achievements.count()], 18)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var all := Style.button("See all", func() -> void: get_tree().change_scene_to_file(SETTINGS))
	all.custom_minimum_size = Vector2(130, 44)
	row.add_child(all)


func _line(left: String, right: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name := Style.label(left, 17)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	row.add_child(Style.label(right, 17, Style.GOLD))
	return row
