extends CanvasLayer
## Autoload "Toast": small gold-trimmed banners that slide in at the top of any
## screen, one after another. Toast.achievement(title, badge) or Toast.say(text).

const Style = preload("res://ui/style.gd")
const HOLD := 2.6
const SLIDE := 0.28

var _queue: Array[String] = []
var _busy := false
var _holder := Control.new()


func _init() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func achievement(title: String, badge := "🏆") -> void:
	say("%s Achievement unlocked: %s" % [badge, title])


## Queue a banner; it plays Sfx "unlock" when it appears.
func say(text: String) -> void:
	_queue.append(text)
	if not _busy:
		_run()


func _run() -> void:
	_busy = true
	while not _queue.is_empty():
		await _show_one(_queue.pop_front())
	_busy = false


func _show_one(text: String) -> void:
	var banner := PanelContainer.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_theme_stylebox_override("panel", Style.glow(Style.INK, Style.GOLD, 14, Color(0.97, 0.78, 0.48, 0.4), 8))
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	banner.add_child(margin)
	var label := Style.label(text, 18)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = minf(480.0, maxf(200.0, _holder.size.x - 60.0))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	margin.add_child(label)
	_holder.add_child(banner)
	banner.size = banner.get_combined_minimum_size()
	var x := (_holder.size.x - banner.size.x) / 2.0
	banner.position = Vector2(x, -banner.size.y - 20.0)
	Sfx.play("unlock")
	var tween := create_tween()
	tween.tween_property(banner, "position:y", 10.0, SLIDE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(HOLD)
	tween.tween_property(banner, "position:y", -banner.size.y - 20.0, SLIDE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	banner.queue_free()
