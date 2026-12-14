extends Control
## The boss's speech bubble: portrait plus line, near the top centre of the table. Watches
## session.boss (games/journey/boss.gd) and pops up whenever its note_id changes, so the
## intro and every trick are announced the moment they happen.

const Style = preload("res://ui/style.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const BossCast = preload("res://games/journey/boss_cast.gd")
const SHOW_TIME := 3.4

var session: Node
## The table, when it can find room beside the boss's seat (bubble_spot(seat, size) -> Rect2).
var table: Control

var _shown := -1
var _boss: RefCounted
var _panel := PanelContainer.new()
var _row := HBoxContainer.new()
var _label := Label.new()
var _fade: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", Style.trim(Color(0.24, 0.07, 0.12, 0.95), Style.GOLD, 16, 8))
	add_child(_panel)
	_row.add_theme_constant_override("separation", 10)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_row)
	_label.add_theme_font_size_override("font_size", 17)
	_label.add_theme_color_override("font_color", Style.CREAM)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size.x = 300
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_label)
	_panel.hide()


func _process(_delta: float) -> void:
	if session == null:
		return
	var boss: RefCounted = session.get("boss")
	if boss != _boss:
		# A fresh boss: everything it has said so far is new (its intro comes at the deal).
		_boss = boss
		_shown = 0
	if boss == null or boss.note_id == _shown:
		return
	_shown = boss.note_id
	show_line(boss.face, boss.note)


func show_line(face: int, text: String) -> void:
	for child in _row.get_children():
		if child != _label:
			child.queue_free()
	var portrait := Scoreboard.round_portrait(face, 46)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(portrait)
	_row.move_child(portrait, 0)
	_label.text = text
	_panel.show()
	_panel.reset_size()
	_panel.position = Vector2((size.x - _panel.size.x) * 0.5, size.y * 0.2)
	if table != null and table.has_method("bubble_spot") and _boss != null:
		var spot: Rect2 = table.bubble_spot(int(_boss.get("seat")), _panel.size)
		if spot.has_area():
			_panel.position = spot.position
	_panel.pivot_offset = _panel.size * 0.5
	_panel.modulate = Color.WHITE
	_panel.scale = Vector2(0.7, 0.7)
	if _fade != null:
		_fade.kill()
	_fade = _panel.create_tween()
	_fade.tween_property(_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fade.tween_interval(SHOW_TIME)
	_fade.tween_property(_panel, "modulate:a", 0.0, 0.4)
	_fade.tween_callback(_panel.hide)


## The boss block on a level card: "♛ Boss: name" plus one line per trick. Nothing for other levels.
static func add_card_lines(body: VBoxContainer, game: String, level: int) -> void:
	var info: Dictionary = BossCast.boss(game, level)
	if info.is_empty():
		return
	var lines: Array[String] = BossCast.card_lines(game, level)
	var text := "♛ Boss %s's trick%s\n%s" % [info.name, "s" if lines.size() > 1 else "", "\n".join(lines)]
	var label := Style.label(text, 15, Color("#ffd7a8"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_stylebox_override("normal", Style.trim(Color(0.24, 0.07, 0.12, 0.9), Style.GOLD, 10, 6))
	body.add_child(label)
