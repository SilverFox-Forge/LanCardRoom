extends Control
## The collections album: one page each for card backs, tables, avatar frames, bots met and
## friends. Locked items are greyed silhouettes that say how to get them.

const Style = preload("res://ui/style.gd")
const Frame = preload("res://ui/page_frame.gd")
const Coins = preload("res://ui/coins.gd")
const Album = preload("res://ui/album.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const Frames = preload("res://ui/frames.gd")
const Friends = preload("res://ui/friends.gd")
const Profile = preload("res://ui/profile.gd")
const Bots = preload("res://games/old_maid/bots.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const BACK := "res://ui/profile_screen.tscn"
const TILE := Vector2(104, 150)
const SILHOUETTE := Color(0.08, 0.1, 0.16, 0.9)

var _body: VBoxContainer
var _coins: Label
var _page := 0


func _ready() -> void:
	var frame := Frame.build(self, "Album", func() -> void: get_tree().change_scene_to_file(BACK))
	_body = frame.body
	_coins = frame.coins
	Album.check_rewards()
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	_body.add_child(tabs)
	var group := ButtonGroup.new()
	for index in range(Album.PAGES.size()):
		var entry: Array = Album.PAGES[index]
		var tab := Style.button("%s %s" % [entry[2], entry[1]], Callable())
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = index == _page
		tab.custom_minimum_size = Vector2(0, 44)
		tab.pressed.connect(func() -> void:
			_page = index
			_build())
		var on_style := Style.trim(Color("#286981"), Style.GOLD, 10)
		tab.add_theme_stylebox_override("pressed", on_style)
		tab.add_theme_stylebox_override("hover_pressed", on_style)
		tabs.add_child(tab)
	var page: String = Album.PAGES[_page][0]
	var have := Album.progress(page)
	var reward := Album.reward_for(page)
	var note := "Finish this page for %s." % Coins.text(reward)
	if Album.rewarded(page):
		note = "Page complete. Reward collected."
	var box := Frame.section(_body, "%s  %d / %d" % [Album.PAGES[_page][1], have.x, have.y], note)
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for entry: Dictionary in Album.entries(page):
		grid.add_child(_tile(page, entry))


func _tile(page: String, entry: Dictionary) -> VBoxContainer:
	var owned: bool = entry.owned
	var item := VBoxContainer.new()
	item.custom_minimum_size = Vector2(TILE.x, 0)
	item.add_theme_constant_override("separation", 3)
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(TILE.x, 104)
	item.add_child(holder)
	var art := _art(page, entry)
	if not owned:
		art.modulate = SILHOUETTE
	holder.add_child(art)
	var title := String(entry.name) if owned or page == "backs" or page == "tables" or page == "frames" else "???"
	var caption := Style.label(title, 14, Style.CREAM if owned else Style.SOFT_GOLD)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	item.add_child(caption)
	var sub := ""
	if page == "friends" and not owned:
		sub = "🤝 %d / %d wins" % [entry.wins, Friends.WINS_NEEDED]
	elif not owned:
		sub = "🔒 " + String(entry.hint)
	elif page == "friends":
		sub = "🤝 Friend"
	else:
		sub = "✓"
	var hint := Style.label(sub, 12, Style.SAFE if owned else Style.SOFT_GOLD)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_child(hint)
	return item


func _art(page: String, entry: Dictionary) -> Control:
	match page:
		"backs":
			var art := CardArt.back(Vector2(64, 96), entry.index)
			art.custom_minimum_size = Vector2(64, 96)
			return art
		"tables":
			var thumb := TextureRect.new()
			thumb.texture = Themes.texture(entry.index)
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			thumb.custom_minimum_size = Vector2(100, 56)
			return thumb
		"frames":
			var portrait := Scoreboard.round_portrait(Profile.face(), 56.0)
			Frames.decorate(portrait, 56.0, entry.index)
			return portrait
	return Scoreboard.round_portrait(Bots.face(entry.bot), 56.0)
