extends PanelContainer

signal close_requested

const PORTRAITS = preload("res://games/old_maid/art/player_portraits.png")
const GOLD := Color("#f7c67b")
const SAFE := Color("#b1f3c3")
const JOKER := Color("#ffbcc5")
const CREAM := Color("#fff3d3")

var closable := false
var _rows := VBoxContainer.new()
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

	var columns := _row(content, Color("#18344f"), Color("#315674"))
	columns.add_child(_player_column("Player", -1, "", 15))
	columns.add_child(_score("Safe", SAFE, Color("#234a46"), 15))
	columns.add_child(_score("Joker", JOKER, Color("#53354e"), 15))
	_rows.add_theme_constant_override("separation", 5)
	content.add_child(_rows)


func show_players(players: Array, local_id: int, host_id := -1, seats: Array = []) -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()

	for index in range(players.size()):
		var player: Dictionary = players[index]
		var is_you: bool = player.id == local_id
		var player_name: String = player.name
		var seat := seats.find(player_name) if not seats.is_empty() else index
		var marker := "You" if is_you else ("Host" if player.id == host_id else "")
		var row := _row(_rows, Color("#22465d") if is_you else Color("#1a334d"), GOLD if is_you else Color("#315674"))
		row.add_child(_player_column(player_name, seat, marker, 17))
		row.add_child(_score(str(player.safe_rounds), SAFE, Color("#234a46"), 20))
		row.add_child(_score(str(player.joker_rounds), JOKER, Color("#53354e"), 20))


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


static func portrait_texture(seat: int) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = PORTRAITS
	atlas.filter_clip = true
	var tile := Vector2(PORTRAITS.get_width() / 3.0, PORTRAITS.get_height() / 2.0)
	atlas.region = Rect2(Vector2(seat % 3, floori(seat / 3.0)) * tile, tile)
	return atlas


## A circular portrait in a gold rim, for places outside the table seats.
static func round_portrait(seat: int, diameter: float) -> PanelContainer:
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
	var face := TextureRect.new()
	face.texture = portrait_texture(seat)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(diameter, diameter)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crop.add_child(face)
	return rim


func _player_column(player_name: String, seat: int, marker: String, font_size: int) -> HBoxContainer:
	var column := HBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 7)
	if seat >= 0:
		var face := TextureRect.new()
		face.texture = portrait_texture(seat)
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
