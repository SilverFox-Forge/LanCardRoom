extends Control
## Gentle life behind the lobby: a few card backs drifting up like leaves on a
## breeze, and gold sparkles that twinkle and fade. Cheap tweens only.

const CardArt = preload("res://games/old_maid/card_art.gd")
const Style = preload("res://ui/style.gd")
const CARDS := 7
const MAX_SPARKLES := 7

var _sparkles := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start.call_deferred()


func _start() -> void:
	var backs := maxi(1, CardArt.back_count())
	for index in range(CARDS):
		var near := index % 3 != 0
		var card := TextureRect.new()
		card.texture = CardArt.back_texture(index % backs)
		card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.size = Vector2(34, 48) if near else Vector2(24, 34)
		card.pivot_offset = card.size * 0.5
		card.modulate = Color(1, 1, 1, 0.5 if near else 0.3)
		add_child(card)
		_drift(card, true)
	var timer := Timer.new()
	timer.wait_time = 0.55
	timer.autostart = true
	timer.timeout.connect(_twinkle)
	add_child(timer)


## Float one card from below the screen to above it, then send it round again.
func _drift(card: TextureRect, first: bool) -> void:
	var area := size if size.x > 0.0 else get_viewport_rect().size
	var start := Vector2(randf_range(-20.0, area.x), area.y + 60.0)
	var trip := randf_range(20.0, 32.0)
	if first:
		var done := randf()
		start.y = lerpf(area.y + 60.0, -80.0, done)
		trip *= 1.0 - done
	card.position = start
	card.rotation_degrees = randf_range(-30.0, 30.0)
	var tween := card.create_tween().set_parallel()
	tween.tween_property(card, "position:y", -80.0, trip)
	tween.tween_property(card, "position:x", start.x + randf_range(-90.0, 90.0), trip).set_trans(Tween.TRANS_SINE)
	tween.tween_property(card, "rotation_degrees", card.rotation_degrees + randf_range(-140.0, 140.0), trip)
	tween.chain().tween_callback(_drift.bind(card, false))


func _twinkle() -> void:
	if _sparkles >= MAX_SPARKLES or size.x <= 0.0:
		return
	_sparkles += 1
	var star := Label.new()
	star.text = "✦"
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	star.add_theme_font_size_override("font_size", randi_range(10, 20))
	star.add_theme_color_override("font_color", [Style.GOLD, Style.CREAM, Color("#ffe6a6")].pick_random())
	star.position = Vector2(randf_range(10.0, size.x - 20.0), randf_range(10.0, size.y - 30.0))
	star.modulate.a = 0.0
	add_child(star)
	star.pivot_offset = star.get_minimum_size() * 0.5
	var tween := star.create_tween()
	tween.tween_property(star, "modulate:a", randf_range(0.6, 0.95), 0.7).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(star, "rotation_degrees", 45.0, 1.6)
	tween.tween_property(star, "modulate:a", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		_sparkles -= 1
		star.queue_free())
