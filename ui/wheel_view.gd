extends Control
## The wheel drawn in code (the wheel.png art is used when it exists, with the labels drawn
## over it) and its pointer. Segment i is centred i x 45 degrees clockwise from the top
## when the wheel is not turned; the pointer sits at the top.

const LuckyWheel = preload("res://ui/lucky_wheel.gd")
const Style = preload("res://ui/style.gd")
const WHEEL := "res://assets/shop2/wheel.png"
const POINTER := "res://assets/shop2/wheel_pointer.png"

var turn := 0.0:  ## degrees, clockwise
	set(value):
		turn = value
		queue_redraw()
var _wheel: Texture2D
var _pointer: Texture2D


func _ready() -> void:
	custom_minimum_size = Vector2(250, 250)
	if ResourceLoader.exists(WHEEL):
		_wheel = load(WHEEL)
	if ResourceLoader.exists(POINTER):
		_pointer = load(POINTER)


func _draw() -> void:
	var middle := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 14.0
	var font := ThemeDB.fallback_font
	draw_set_transform(middle, deg_to_rad(turn), Vector2.ONE)
	if _wheel != null:
		# The art's segment 0 starts at the top; turn it back half a segment so it is centred there.
		draw_set_transform(middle, deg_to_rad(turn - 22.5), Vector2.ONE)
		draw_texture_rect(_wheel, Rect2(-radius, -radius, radius * 2.0, radius * 2.0), false)
		draw_set_transform(middle, deg_to_rad(turn), Vector2.ONE)
	else:
		draw_circle(Vector2.ZERO, radius + 6.0, Color("#f7c67b"))
		for index in range(LuckyWheel.COUNT):
			var data := LuckyWheel.segment(index)
			var from := deg_to_rad(index * 45.0 - 22.5 - 90.0)
			var points := PackedVector2Array([Vector2.ZERO])
			for step in range(13):
				var angle := from + deg_to_rad(45.0) * step / 12.0
				points.append(Vector2(cos(angle), sin(angle)) * radius)
			draw_colored_polygon(points, data.color)
			draw_polyline(points, Color(1, 1, 1, 0.5), 2.0)
		draw_circle(Vector2.ZERO, radius * 0.14, Color("#fff3d3"))
	for index in range(LuckyWheel.COUNT):
		var label := String(LuckyWheel.segment(index).label)
		var angle := deg_to_rad(index * 45.0)
		draw_set_transform(middle, deg_to_rad(turn) + angle, Vector2.ONE)
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var at := Vector2(-width * 0.5, -radius * 0.68)
		draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color("#122848"))
		draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#fff3d3"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _pointer != null:
		var height := radius * 0.34
		draw_texture_rect(_pointer, Rect2(middle.x - height * 0.4, middle.y - radius - height * 0.55, height * 0.8, height), false)
	else:
		var tip := Vector2(middle.x, middle.y - radius + 18.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-14, -34), tip + Vector2(14, -34)]), Color("#ffffff"))
		draw_polyline(PackedVector2Array([tip, tip + Vector2(-14, -34), tip + Vector2(14, -34), tip]), Color("#122848"), 3.0)


## Turn so that segment index ends under the pointer after the given extra full turns.
func target_for(index: int, jitter: float, spins := 5) -> float:
	var base := -index * 45.0 + jitter
	var now := fposmod(turn, 360.0)
	var delta := fposmod(base - now, 360.0)
	return turn + delta + 360.0 * spins
