extends PanelContainer

signal close_requested

## Portrait sheets, 3 x 2 faces each. Face n is tile n % 6 of sheet n / 6.
const SHEETS := [
	"res://games/old_maid/art/player_portraits.png",
	"res://games/old_maid/art/portraits_b.png",
	"res://games/old_maid/art/portraits_c.png",
	"res://games/old_maid/art/portraits_d.png",
]
const GOLD := Color("#f7c67b")
const SAFE := Color("#b1f3c3")
const JOKER := Color("#ffbcc5")
const CREAM := Color("#fff3d3")

var closable := false
## Optional face index per seat; seats without one use the seat number.
var faces: Array = []
static var _sheets: Array[Texture2D] = []
## [title, roster key, ink, fill] per score column.
const OLD_MAID_COLUMNS := [["Safe", "safe_rounds", SAFE, Color("#234a46")], ["Joker", "joker_rounds", JOKER, Color("#53354e")]]
const NIGHT_COLUMNS := [["Points", "points", GOLD, Color("#4a3a22")], ["Wins", "wins", SAFE, Color("#234a46")], ["Rounds", "rounds", CREAM, Color("#2a3f5a")]]
const WIN_COLUMNS := [["Wins", "wins", SAFE, Color("#234a46")], ["Rounds", "rounds", CREAM, Color("#2a3f5a")]]
var _rows := VBoxContainer.new()
var _header := VBoxContainer.new()
var _close: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", _style(Color("#11253f"), GOLD, 18, 15))
	custom_minimum_size.x = 420

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	add_child(content)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	content.add_child(header)
	var title := _label("Scoreboard", 30, CREAM)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	if closable:
		_close = Button.new()
		_close.text = "Done"
		_close.custom_minimum_size = Vector2(76, 42)
		_close.add_theme_stylebox_override("normal", _style(Color("#234566"), GOLD, 10, 6))
		_close.add_theme_stylebox_override("hover", _style(Color("#346384"), GOLD, 10, 6))
		_close.add_theme_stylebox_override("pressed", _style(Color("#193650"), GOLD, 10, 6))
		_close.pressed.connect(func() -> void: close_requested.emit())
		header.add_child(_close)

	content.add_child(_header)
	_build_header(OLD_MAID_COLUMNS)
	_rows.add_theme_constant_override("separation", 5)
	content.add_child(_rows)


## Columns follow the roster: LAN night points, Old Maid safe/joker rounds, or wins and rounds.
## The night leader gets a crown, and people waiting for the next round are marked.
func show_players(players: Array, local_id: int, host_id := -1, seats: Array = []) -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var columns := _columns_for(players)
	_build_header(columns)
	var best := 0
	for player: Dictionary in players:
		best = maxi(best, int(player.get("points", 0)))

	for index in range(players.size()):
		var player: Dictionary = players[index]
		var is_you: bool = player.id == local_id
		var player_name: String = player.name
		var seat := seats.find(player_name) if not seats.is_empty() else index
		var marks: Array[String] = []
		if is_you:
			marks.append("You")
		elif player.id == host_id:
			marks.append("Host")
		if player.get("watching", false):
			marks.append("Watching")
		var crowned := best > 0 and int(player.get("points", 0)) == best
		var row := _row(_rows, Color("#22465d") if is_you else Color("#1a334d"), GOLD if is_you else Color("#315674"))
		row.add_child(_player_column(("👑 " if crowned else "") + player_name, seat, " · ".join(marks), 17))
		for column: Array in columns:
			row.add_child(_score(str(player.get(column[1], 0)), column[2], column[3], 20))


func _columns_for(players: Array) -> Array:
	var sample: Dictionary = players[0] if not players.is_empty() else {}
	if sample.has("points"):
		return NIGHT_COLUMNS
	if sample.has("wins") and not sample.has("safe_rounds"):
		return WIN_COLUMNS
	return OLD_MAID_COLUMNS


func _build_header(columns: Array) -> void:
	for child in _header.get_children():
		_header.remove_child(child)
		child.queue_free()
	var row := _row(_header, Color("#18344f"), Color("#315674"))
	row.add_child(_player_column("Player", -1, "", 15))
	for column: Array in columns:
		row.add_child(_score(column[0], column[2], column[3], 15))


func focus_close() -> void:
	if _close != null:
		_close.grab_focus()


func _row(owner: BoxContainer, fill: Color, border: Color) -> HBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(fill, border, 10, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	owner.add_child(panel)
	panel.add_child(row)
	return row


static func face_count() -> int:
	return _loaded_sheets().size() * 6


## The portrait for a face index (see SHEETS).
static func portrait_texture(face: int) -> AtlasTexture:
	var sheets := _loaded_sheets()
	face = posmod(face, sheets.size() * 6)
	var sheet: Texture2D = sheets[floori(face / 6.0)]
	var tile_index := face % 6
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.filter_clip = true
	var tile := Vector2(sheet.get_width() / 3.0, sheet.get_height() / 2.0)
	atlas.region = Rect2(Vector2(tile_index % 3, floori(tile_index / 3.0)) * tile, tile)
	return atlas


static func _loaded_sheets() -> Array[Texture2D]:
	if _sheets.is_empty():
		for path: String in SHEETS:
			if ResourceLoader.exists(path):
				_sheets.append(load(path))
	return _sheets


func _face(seat: int) -> int:
	return int(faces[seat]) if seat < faces.size() else seat


## A circular portrait in a gold rim, for places outside the table seats.
static func round_portrait(face: int, diameter: float) -> PanelContainer:
	var rim := PanelContainer.new()
	var rim_style := StyleBoxFlat.new()
	rim_style.bg_color = Color("#122848")  # Style.INK
	rim_style.border_color = GOLD
	rim_style.set_border_width_all(2)
	rim_style.set_corner_radius_all(int(diameter))
	rim_style.set_content_margin_all(3)
	rim.add_theme_stylebox_override("panel", rim_style)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var crop := PanelContainer.new()
	crop.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	var mask := StyleBoxFlat.new()
	mask.bg_color = Color.WHITE
	mask.set_corner_radius_all(int(diameter))
	crop.add_theme_stylebox_override("panel", mask)
	crop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.add_child(crop)
	var picture := TextureRect.new()
	picture.texture = portrait_texture(face)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(diameter, diameter)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crop.add_child(picture)
	return rim


func _player_column(player_name: String, seat: int, marker: String, font_size: int) -> HBoxContainer:
	var column := HBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 7)
	if seat >= 0:
		var face := TextureRect.new()
		face.texture = portrait_texture(_face(seat))
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.custom_minimum_size = Vector2(32, 32)
		column.add_child(face)
	var name_label := _label(player_name, font_size, CREAM)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.tooltip_text = player_name
	column.add_child(name_label)
	if not marker.is_empty():
		column.add_child(_label(marker, 13, GOLD))
	return column


func _score(value: String, ink: Color, fill: Color, font_size: int) -> Label:
	var label := _label(value, font_size, ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(68, 24)
	label.add_theme_stylebox_override("normal", _style(fill, fill, 7, 3))
	return label


func _label(value: String, font_size: int, ink: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	return label


func _style(fill: Color, border: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1 if padding < 10 else 2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style
