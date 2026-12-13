extends Node
## Finger dragging for a ScrollContainer. On a phone, Godot gives a drag to the
## button, slider or nested list under the finger, so a page full of controls
## never scrolls. This helper watches input before the GUI does: once a press has
## moved far enough along the container's axis, it takes the gesture, cancels the
## pending button press and scrolls, with a short glide after a flick.
## A short tap is left alone, so buttons still work.
##
## TouchScroll.attach(scroll)            # vertical
## TouchScroll.attach(row_scroll, false) # horizontal row inside a vertical page

## Distance in pixels before a press becomes a drag.
const START := 12.0
## How quickly a flick slows down (fraction of speed kept per second).
const FRICTION := 0.04

## The helper that owns the current gesture, so nested lists never both scroll.
static var _owner: Node = null

var _scroll: ScrollContainer
var _vertical := true
var _down := false
var _dragging := false
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _last_time := 0
var _velocity := 0.0
var _faking := false


static func attach(scroll: ScrollContainer, vertical := true) -> void:
	var helper: Node = load("res://ui/touch_scroll.gd").new()
	helper.name = "TouchScroll"
	helper._scroll = scroll
	helper._vertical = vertical
	scroll.add_child(helper, false, Node.INTERNAL_MODE_BACK)


func _exit_tree() -> void:
	if _owner == self:
		_owner = null


func _input(event: InputEvent) -> void:
	if _faking or _scroll == null or not _scroll.is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var pos: Vector2 = _canvas_position(event)
			_down = _scroll.get_global_rect().has_point(pos)
			_dragging = false
			_start = pos
			_last = pos
			_last_time = Time.get_ticks_msec()
			_velocity = 0.0
		else:
			if _dragging:
				get_viewport().set_input_as_handled()
			if _owner == self:
				_owner = null
			_down = false
			_dragging = false
	elif event is InputEventMouseMotion and _down:
		var pos: Vector2 = _canvas_position(event)
		if not _dragging:
			var moved := pos - _start
			var along := absf(moved.y) if _vertical else absf(moved.x)
			var across := absf(moved.x) if _vertical else absf(moved.y)
			if along > START and along > across and _owner == null and _can_scroll():
				_dragging = true
				_owner = self
				_last = pos
				_cancel_press()
		if _dragging:
			var step := pos - _last
			var amount := -(step.y if _vertical else step.x)
			_move(amount)
			var now := Time.get_ticks_msec()
			var seconds := maxf(0.001, (now - _last_time) / 1000.0)
			_velocity = lerpf(_velocity, amount / seconds, 0.5)
			_last = pos
			_last_time = now
			get_viewport().set_input_as_handled()


## The event's position in the same space as Control global rects.
func _canvas_position(event: InputEventMouse) -> Vector2:
	return _scroll.get_viewport().get_canvas_transform().affine_inverse() * event.position


func _process(delta: float) -> void:
	if _down or absf(_velocity) < 30.0 or _scroll == null:
		return
	_move(_velocity * delta)
	_velocity *= pow(FRICTION, delta)


func _move(amount: float) -> void:
	if _vertical:
		_scroll.scroll_vertical = int(_scroll.scroll_vertical + amount)
	else:
		_scroll.scroll_horizontal = int(_scroll.scroll_horizontal + amount)


func _can_scroll() -> bool:
	var bar: ScrollBar = _scroll.get_v_scroll_bar() if _vertical else _scroll.get_h_scroll_bar()
	var length := _scroll.size.y if _vertical else _scroll.size.x
	return bar.max_value > length + 1.0


## Release the press somewhere far away, so the button under the finger lets go
## without firing.
func _cancel_press() -> void:
	_faking = true
	# Move off the button first: a button fires on release while it thinks the
	# finger is still over it.
	var away := InputEventMouseMotion.new()
	away.position = Vector2(-10000, -10000)
	away.global_position = away.position
	away.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(away)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(-10000, -10000)
	up.global_position = up.position
	get_viewport().push_input(up)
	_faking = false
