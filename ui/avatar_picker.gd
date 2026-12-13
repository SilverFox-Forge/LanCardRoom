extends HFlowContainer
## A wrapping grid of every portrait. Tap one to choose it; the choice glows gold.

signal picked(face: int)

const Scoreboard = preload("res://network/scoreboard.gd")
const Style = preload("res://ui/style.gd")

var face := 0
var _rings: Array[Panel] = []


func setup(selected: int, diameter := 52.0) -> void:
	face = selected
	add_theme_constant_override("h_separation", 8)
	add_theme_constant_override("v_separation", 8)
	alignment = FlowContainer.ALIGNMENT_CENTER
	for index in range(Scoreboard.face_count()):
		var cell := Control.new()
		var cell_size := diameter + 12.0
		cell.custom_minimum_size = Vector2(cell_size, cell_size)
		add_child(cell)
		var ring := Panel.new()
		ring.add_theme_stylebox_override("panel", Style.glow(Color(0, 0, 0, 0), Style.GOLD, int(cell_size), Style.GOLD, 8))
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cell.add_child(ring)
		_rings.append(ring)
		var portrait := Scoreboard.round_portrait(index, diameter - 6.0)
		cell.add_child(portrait)
		portrait.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		var tap := Button.new()
		tap.flat = true
		tap.focus_mode = Control.FOCUS_ALL
		tap.add_theme_stylebox_override("focus", Style.focus_ring(int(cell_size)))
		tap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tap.pressed.connect(_choose.bind(index))
		cell.add_child(tap)
	_refresh()


func _choose(index: int) -> void:
	face = index
	_refresh()
	picked.emit(index)


func _refresh() -> void:
	for index in range(_rings.size()):
		_rings[index].visible = index == face
