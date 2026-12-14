extends Control
## The lucky wheel page: one free spin a day, extra spins for 50 coins.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")
const Frame = preload("res://ui/page_frame.gd")
const LuckyWheel = preload("res://ui/lucky_wheel.gd")
const WheelView = preload("res://ui/wheel_view.gd")
const Xp = preload("res://ui/xp.gd")
const BACK := "res://ui/rewards_screen.tscn"

var _body: VBoxContainer
var _coins: Label
var _wheel: Control
var _button: Button
var _result: Label
var _spinning := false


func _ready() -> void:
	var frame := Frame.build(self, "Lucky wheel", _back, 560.0)
	_body = frame.body
	_coins = frame.coins
	var box := Frame.section(_body, "Spin to win", "One free spin every day. More spins cost %d coins." % LuckyWheel.SPIN_COST)
	var holder := CenterContainer.new()
	box.add_child(holder)
	_wheel = WheelView.new()
	_wheel.custom_minimum_size = Vector2(250, 250)
	holder.add_child(_wheel)
	_result = Style.label("", 20, Style.SAFE)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.custom_minimum_size.y = 30
	box.add_child(_result)
	_button = Style.button("", _spin, true)
	_button.custom_minimum_size = Vector2(0, 54)
	box.add_child(_button)
	_refresh()


func _back() -> void:
	if not _spinning:
		get_tree().change_scene_to_file(BACK)


func _refresh() -> void:
	_coins.text = Coins.text(Coins.balance())
	if LuckyWheel.free_available():
		_button.text = "Free spin!"
		_button.disabled = false
	else:
		_button.text = "Spin again  " + Coins.text(LuckyWheel.SPIN_COST)
		_button.disabled = Coins.balance() < LuckyWheel.SPIN_COST


func _spin() -> void:
	if _spinning:
		return
	var outcome := LuckyWheel.spin()
	if outcome.is_empty():
		return
	_spinning = true
	_button.disabled = true
	_result.text = ""
	_coins.text = Coins.text(Coins.balance())
	var jitter := randf_range(-16.0, 16.0)
	var target: float = _wheel.target_for(int(outcome.index), jitter)
	var tween := create_tween()
	tween.tween_property(_wheel, "turn", target, 4.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tween.finished
	_spinning = false
	_result.text = String(outcome.text)
	Sfx.play("unlock")
	_refresh()
	Xp.popup_if_pending(self)
