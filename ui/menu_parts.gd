extends RefCounted
## Builders for the lobby main menu: the LCR header, dock tiles, chips and the
## little progress lines shown on each game spot.

const Style = preload("res://ui/style.gd")
const SaveData = preload("res://ui/save_data.gd")
const Levels = preload("res://games/old_maid/levels.gd")
const Profile = preload("res://ui/profile.gd")
const LOGO := "res://assets/lcr_logo.png"


## The LCR logo with the room name beside it (or under it when stacked).
static func header() -> BoxContainer:
	var box := BoxContainer.new()
	box.name = "Header"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	var logo := TextureRect.new()
	logo.name = "Logo"
	logo.texture = load(LOGO) if ResourceLoader.exists(LOGO) else null
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(logo)
	var words := VBoxContainer.new()
	words.name = "Words"
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", -4)
	box.add_child(words)
	var title := shadowed(Style.label("LAN Card Room", 30, Style.CREAM), 3)
	title.name = "Title"
	words.add_child(title)
	var line := shadowed(Style.label("pull up a chair in the garden", 14, Style.GOLD), 2)
	line.name = "Line"
	words.add_child(line)
	return box


## Arrange the header for a wide top bar or a stacked phone screen.
static func shape_header(box: BoxContainer, stacked: bool) -> void:
	box.vertical = stacked
	var logo: TextureRect = box.get_node("Logo")
	logo.custom_minimum_size = Vector2(96, 96) if stacked else Vector2(70, 70)
	for item: Label in [box.get_node("Words/Title"), box.get_node("Words/Line")]:
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if stacked else HORIZONTAL_ALIGNMENT_LEFT
	box.reset_size()


## A dock tile: an emoji, a title and a small second line. primary is gold.
static func tile(icon: String, title: String, sub: String, action: Callable, primary := false) -> Button:
	var button := Style.button("", action, primary)
	var radius := 18
	if primary:
		button.add_theme_stylebox_override("normal", Style.glow(Color("#f9c97c"), Color("#fff0c4"), radius, Color(1.0, 0.8, 0.45, 0.45), 12))
		button.add_theme_stylebox_override("hover", Style.glow(Color("#ffdc9c"), Color("#fff7de"), radius, Color(1.0, 0.85, 0.5, 0.7), 16))
		button.add_theme_stylebox_override("pressed", Style.trim(Color("#e3a95a"), Color("#ffd98c"), radius, 0))
	else:
		button.add_theme_stylebox_override("normal", Style.trim(Color(0.07, 0.15, 0.26, 0.94), Color(Style.GOLD, 0.8), radius, 0))
		button.add_theme_stylebox_override("hover", Style.trim(Color("#21556d"), Style.GOLD, radius, 0))
		button.add_theme_stylebox_override("pressed", Style.trim(Color("#17365a"), Color.WHITE, radius, 0))
	button.add_theme_stylebox_override("focus", Style.focus_ring(radius))
	button.custom_minimum_size = Vector2(0, 58)
	var ink := Color("#1a2630") if primary else Style.CREAM
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 9)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	var badge := Style.label(icon, 24, ink)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", -3)
	row.add_child(words)
	var head := Style.label(title, 17, ink)
	head.name = "Title"
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(head)
	var tail := Style.label(sub, 12, Color("#6b4a17") if primary else Style.GOLD)
	tail.name = "Sub"
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tail.visible = not sub.is_empty()
	words.add_child(tail)
	return button


## Natural width of a dock tile, so rows can be fitted to the screen.
static func tile_width(button: Button) -> float:
	var row: HBoxContainer = button.get_node("Row")
	return row.get_combined_minimum_size().x + 34.0


static func set_tile_sub(button: Button, sub: String) -> void:
	var tail: Label = button.get_node("Row").get_child(1).get_node("Sub")
	tail.text = sub
	tail.visible = not sub.is_empty()


## A round-cornered chip button for the top bar.
static func chip(text: String, action: Callable) -> Button:
	var button := Style.button(text, action)
	button.add_theme_stylebox_override("normal", Style.trim(Color(0.059, 0.126, 0.224, 0.92), Style.SOFT_GOLD, 22, 4))
	button.add_theme_stylebox_override("hover", Style.trim(Color("#286981"), Style.GOLD, 22, 4))
	button.add_theme_stylebox_override("pressed", Style.trim(Color("#286981"), Style.GOLD, 22, 4))
	button.add_theme_stylebox_override("focus", Style.focus_ring(22))
	button.custom_minimum_size = Vector2(48, 48)
	return button


## A soft ribbon for update and LAN messages.
static func status_label() -> Label:
	var status := Style.label("", 15, Color(1.0, 0.86, 0.58))
	status.name = "Status"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pill := Style.trim(Color(0.04, 0.1, 0.18, 0.88), Color(Style.GOLD, 0.6), 14, 0)
	pill.content_margin_left = 14
	pill.content_margin_right = 14
	pill.content_margin_top = 5
	pill.content_margin_bottom = 6
	status.add_theme_stylebox_override("normal", pill)
	status.visible = false
	return status


## Old Maid's journey line: stars and the next level.
static func old_maid_info() -> String:
	var stars := 0
	for level in range(1, Levels.count() + 1):
		stars += SaveData.stars(level)
	if stars == 0:
		return "%d levels to explore" % Levels.count()
	return "★ %d · Level %d" % [stars, SaveData.next_level(Levels.count())]


## Another game's line: journey stars when it has some, else games played.
static func game_info(game: String, mode: String) -> String:
	var stars := 0
	for level in range(1, 61):
		stars += int(SaveData.value("levels", "%s_%d" % [game, level], 0))
	if stars > 0:
		return "★ %d" % stars
	var played := int(Profile.stats(mode).get("games", 0)) if mode in Profile.MODES else 0
	return "%d played" % played if played > 0 else "New table"


static func shadowed(item: Label, offset := 2) -> Label:
	item.add_theme_color_override("font_shadow_color", Color(0.0, 0.03, 0.08, 0.75))
	item.add_theme_constant_override("shadow_offset_x", 0)
	item.add_theme_constant_override("shadow_offset_y", offset)
	item.add_theme_constant_override("shadow_outline_size", 4)
	return item


## Lay tiles out in centred rows no wider than width, from top. Returns the bottom.
static func flow(tiles: Array, left: float, top: float, width: float, gap: float, rows_hint: Array = [], max_stretch := 1.25) -> float:
	var rows: Array = rows_hint.duplicate() if not rows_hint.is_empty() else [tiles.duplicate()]
	var y := top
	for row: Array in rows:
		var natural := 0.0
		for button: Button in row:
			natural += tile_width(button)
		var spare := width - gap * (row.size() - 1)
		var stretch := maxf(1.0, spare / natural) if natural > 0.0 else 1.0
		stretch = minf(stretch, max_stretch)
		var used := 0.0
		for button: Button in row:
			used += tile_width(button) * stretch
		used += gap * (row.size() - 1)
		var squeeze := minf(1.0, width / used)
		var x := left if max_stretch >= 10.0 else left + (width - used * squeeze) * 0.5
		for button: Button in row:
			var w := tile_width(button) * stretch * squeeze
			if max_stretch >= 10.0:
				w = (width - gap * (row.size() - 1)) / row.size()
			button.position = Vector2(x, y)
			button.size = Vector2(w, 58)
			x += w + gap * squeeze
		y += 58 + gap
	return y - gap


## Show or hide a small red notification dot on the top right corner of a button.
static func set_dot(button: Control, on: bool) -> void:
	var dot: Panel = button.get_node_or_null("Dot")
	if dot == null:
		dot = Panel.new()
		dot.name = "Dot"
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#e8412f")
		style.border_color = Color.WHITE
		style.set_border_width_all(2)
		style.set_corner_radius_all(10)
		dot.add_theme_stylebox_override("panel", style)
		button.add_child(dot)
		dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		dot.offset_left = -14
		dot.offset_right = 4
		dot.offset_top = -4
		dot.offset_bottom = 14
	dot.visible = on
