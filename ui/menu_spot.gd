extends Button
## A game spot in the lobby: a little card fan resting on a gold-trimmed mat.
## It bobs gently while idle, leans in on hover or focus, squashes when pressed,
## and emits chosen once the press animation has played.

signal chosen

const Style = preload("res://ui/style.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const CARD := Vector2(54, 76)
const BACK := -1

var accent := Style.GOLD
var open := true
var _body := Control.new()
var _glow := Panel.new()
var _fan := Control.new()
var _mat := Panel.new()
var _text := VBoxContainer.new()
var _title: Label
var _tagline: Label
var _info: Label
var _badge: Label
var _bob: Tween
var _pose: Tween
var _mat_calm: StyleBoxFlat
var _mat_hot: StyleBoxFlat
var _hot := false
var _mouse := false
var _down := false
var _launching := false


## cards: card numbers for the fan (see CardArt), or BACK for a card back.
func setup(title: String, tagline: String, info: String, tint: Color, cards: Array, badge := "", is_open := true) -> void:
	accent = tint
	open = is_open
	tooltip_text = "" if is_open else "Coming soon"
	focus_mode = Control.FOCUS_ALL
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	var halo := StyleBoxFlat.new()
	halo.bg_color = Color(tint, 0.26)
	halo.set_corner_radius_all(200)
	halo.shadow_color = Color(tint, 0.32)
	halo.shadow_size = 34
	_glow.add_theme_stylebox_override("panel", halo)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.modulate.a = 0.75
	_body.add_child(_glow)
	var mat_style := Style.trim(Color(0.045, 0.105, 0.19, 0.93), Color(Style.GOLD, 0.9), 20, 0)
	mat_style.border_width_top = 4
	mat_style.border_color = Style.GOLD
	mat_style.shadow_size = 10
	mat_style.shadow_offset = Vector2(0, 6)
	mat_style.shadow_color = Color(0.0, 0.04, 0.09, 0.5)
	_mat_calm = mat_style
	# Hover and keyboard focus: a cream rim and a glow in the game's colour.
	_mat_hot = mat_style.duplicate()
	_mat_hot.bg_color = Color(0.07, 0.15, 0.26, 0.96)
	_mat_hot.border_color = Color("#fff0c4")
	_mat_hot.set_border_width_all(3)
	_mat_hot.border_width_top = 4
	_mat_hot.shadow_color = Color(tint.lightened(0.2), 0.75)
	_mat_hot.shadow_size = 16
	_mat_hot.shadow_offset = Vector2.ZERO
	_mat.add_theme_stylebox_override("panel", mat_style)
	_mat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_mat)
	_fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_fan)
	_add_cards(cards)
	if not badge.is_empty():
		_badge = Style.label(badge, 30)
		_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge.position = Vector2(30, -66)
		_fan.add_child(_badge)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.alignment = BoxContainer.ALIGNMENT_CENTER
	_text.add_theme_constant_override("separation", 2)
	_mat.add_child(_text)
	_title = _shadowed(Style.label(title, 23, Style.CREAM))
	_tagline = _shadowed(Style.label(tagline, 13, Color(Style.CREAM, 0.78)))
	_info = Style.label(info, 14, Style.GOLD if is_open else Color("#c9d3d8"))
	var pill := Style.trim(Color(Style.GOLD, 0.14), Color(Style.GOLD, 0.45), 11, 0)
	pill.content_margin_left = 12
	pill.content_margin_right = 12
	pill.content_margin_top = 2
	pill.content_margin_bottom = 3
	pill.shadow_size = 0
	_info.add_theme_stylebox_override("normal", pill)
	_info.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for item: Label in [_title, _tagline, _info]:
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if item != _info:
			item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_text.add_child(item)
	_info.visible = not info.is_empty()
	if not is_open:
		_fan.modulate = Color(0.78, 0.8, 0.86, 0.85)
	resized.connect(_arrange)
	mouse_entered.connect(_set_mouse.bind(true))
	mouse_exited.connect(_set_mouse.bind(false))
	focus_entered.connect(_update_hot)
	focus_exited.connect(_update_hot)
	button_down.connect(_press_in)
	button_up.connect(_press_out)
	pressed.connect(_activate)


## Start the idle bob; delay staggers the spots so they never move in step.
func start_bob(delay: float) -> void:
	if _bob != null:
		_bob.kill()
	_bob = create_tween()
	_bob.tween_interval(delay)
	_bob.tween_callback(func() -> void:
		_bob = create_tween().set_loops()
		_bob.tween_property(_body, "position:y", -5.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_bob.tween_property(_body, "position:y", 0.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT))


func set_info(text: String) -> void:
	_info.text = text
	_info.visible = not text.is_empty()


func _add_cards(cards: Array) -> void:
	var count := cards.size()
	for index in range(count):
		var card: int = cards[index]
		var item: Control = CardArt.back(CARD) if card == BACK else CardArt.face(card, CARD)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var spread := index - (count - 1) / 2.0
		item.position = Vector2(-CARD.x / 2.0 + spread * 18.0, -CARD.y)
		item.pivot_offset = Vector2(CARD.x / 2.0, CARD.y + 40.0)
		item.rotation_degrees = spread * 13.0
		_fan.add_child(item)


func _arrange() -> void:
	var k := clampf(minf(size.x / 200.0, size.y / 236.0), 0.7, 1.35)
	_body.size = size
	_body.pivot_offset = size * 0.5
	pivot_offset = size * 0.5
	var mat_top := size.y * 0.40
	_mat.position = Vector2(0, mat_top)
	_mat.size = Vector2(size.x, size.y - mat_top)
	var base := Vector2(size.x * 0.5, mat_top + 30.0 * k)
	_fan.position = base
	_fan.scale = Vector2(k, k)
	var glow_size := Vector2(118, 118) * k
	_glow.size = glow_size
	_glow.position = base + Vector2(-glow_size.x * 0.5, -CARD.y * k * 0.62 - glow_size.y * 0.5)
	_text.position = Vector2(8, 34.0 * k + 6.0)
	_text.size = Vector2(size.x - 16, _mat.size.y - 34.0 * k - 12.0)
	_title.add_theme_font_size_override("font_size", roundi(clampf(21.0 * k, 18.0, 26.0)))


func _set_mouse(inside: bool) -> void:
	_mouse = inside
	_update_hot()


func _update_hot() -> void:
	var hot := _mouse or has_focus()
	if hot == _hot:
		return
	_hot = hot
	_mat.add_theme_stylebox_override("panel", _mat_hot if hot else _mat_calm)
	if not _down:
		_pose_to(1.045 if hot else 1.0, 0.18)
	var glow := create_tween()
	glow.tween_property(_glow, "modulate:a", 1.0 if hot else 0.75, 0.2)


func _press_in() -> void:
	_down = true
	_pose_to(0.93, 0.07)


func _press_out() -> void:
	_down = false
	if _launching:
		return
	_pose_to(1.045 if _hot else 1.0, 0.22, Tween.TRANS_BACK)


func _activate() -> void:
	if _launching:
		return
	_launching = true
	Sfx.play("tap" if open else "card")
	if _pose != null:
		_pose.kill()
	_pose = create_tween()
	_pose.tween_property(self, "scale", Vector2(0.95, 0.95), 0.06)
	_pose.tween_property(self, "scale", Vector2(1.06, 1.06), 0.12).set_trans(Tween.TRANS_BACK)
	_pose.tween_callback(func() -> void:
		_launching = false
		_pose_to(1.045 if _hot else 1.0, 0.15)
		chosen.emit())


func _pose_to(value: float, time: float, trans := Tween.TRANS_SINE) -> void:
	if _pose != null:
		_pose.kill()
	_pose = create_tween()
	_pose.tween_property(self, "scale", Vector2(value, value), time).set_trans(trans).set_ease(Tween.EASE_OUT)


func _shadowed(item: Label) -> Label:
	item.add_theme_color_override("font_shadow_color", Color(0, 0.03, 0.08, 0.7))
	item.add_theme_constant_override("shadow_offset_x", 0)
	item.add_theme_constant_override("shadow_offset_y", 2)
	return item
