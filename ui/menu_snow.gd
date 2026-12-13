extends Control
## Gentle falling snow for the main menu during the Winter Festival: one CPUParticles2D
## with a small particle count (cheap on phones) that ignores the mouse.

const Event = preload("res://ui/event.gd")
const FLAKES := 26

var _snow := CPUParticles2D.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_snow.texture = Event.texture(Event.SNOWFLAKE)
	_snow.amount = FLAKES
	_snow.lifetime = 14.0
	_snow.preprocess = 14.0
	_snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_snow.direction = Vector2(0.15, 1.0)
	_snow.spread = 14.0
	_snow.gravity = Vector2.ZERO
	_snow.initial_velocity_min = 30.0
	_snow.initial_velocity_max = 60.0
	_snow.angular_velocity_min = -40.0
	_snow.angular_velocity_max = 40.0
	_snow.scale_amount_min = 0.2
	_snow.scale_amount_max = 0.5
	_snow.color = Color(1, 1, 1, 0.85)
	add_child(_snow)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	_snow.position = Vector2(size.x * 0.5, -12.0)
	_snow.emission_rect_extents = Vector2(size.x * 0.55, 4.0)
