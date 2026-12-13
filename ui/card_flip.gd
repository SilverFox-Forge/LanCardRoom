extends RefCounted
## A quick flip for a card that just became visible to you: it shows its back, squeezes
## to nothing and opens up face first. Tween only; frees itself with the card.

const CardArt = preload("res://games/old_maid/card_art.gd")
const TIME := 0.26
static var _last := ""


## face is a card node already in the tree. key identifies the card (for example round id
## and card), so a table rebuild does not flip the same card twice. delay lets a flying
## card land first.
static func reveal(face: Control, key: String, delay := 0.3) -> void:
	if key == _last or not face.is_inside_tree():
		return
	_last = key
	face.visible = false
	var tween := face.create_tween()
	tween.tween_interval(delay)
	tween.tween_callback(func() -> void:
		face.visible = true
		face.pivot_offset = face.size * 0.5
		var back := CardArt.back(face.size)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(back)
		back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.scale.x = 1.0
		var step := func(amount: float) -> void:
			back.visible = amount < 0.5
			face.scale.x = absf(1.0 - 2.0 * amount)
		var spin := face.create_tween()
		spin.tween_method(step, 0.0, 1.0, TIME)
		spin.tween_callback(func() -> void:
			face.scale.x = 1.0
			back.queue_free()))
