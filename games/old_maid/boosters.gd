extends Control
## Booster counts, rewards, and the small buttons shown over the table during
## your turn in levels. Peek: look at one card of the player you draw from for
## 3 seconds. Swap: after you draw, put the card back and draw again.

const SaveData = preload("res://ui/save_data.gd")
const Style = preload("res://ui/style.gd")
const Round = preload("res://games/old_maid/old_maid_round.gd")
const START := 2
const KINDS := ["peek", "swap"]
const NAMES := {"peek": "Peek", "swap": "Swap"}
const ICONS := {"peek": "👁", "swap": "🔄"}
const TIPS := {
	"peek": "Peek: tap this, then tap a face-down card. You see it for 3 seconds. Only you can see it.",
	"swap": "Swap: tap this before you draw. After your draw you may put the card back and draw again.",
}

var session: Node
var _row := HBoxContainer.new()


static func count(kind: String) -> int:
	return maxi(0, int(SaveData.value("boosters", kind, START)))


static func add(kind: String, amount := 1) -> void:
	SaveData.store("boosters", kind, count(kind) + amount)


## Use one booster. Returns false when none are left.
static func spend(kind: String) -> bool:
	var left := count(kind)
	if left < 1:
		return false
	SaveData.store("boosters", kind, left - 1)
	return true


static func gift_text(kind: String, amount := 1) -> String:
	return "+%d %s" % [amount, NAMES[kind]]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 6)
	add_child(_row)
	_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_row.offset_left = 10
	_row.offset_bottom = -8
	_row.offset_top = -52
	_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	session.match_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for child in _row.get_children():
		child.queue_free()
	var view: Dictionary = session.match_view()
	var live: bool = not view.is_empty() and view.loser_seat == Round.NO_SEAT and session.boosters_enabled()
	visible = live
	if not live:
		return
	if view.get("swap_offer", false):
		_add_offer()
		return
	if view.active_seat != view.your_seat:
		return
	for kind: String in KINDS:
		var armed: bool = session.peek_armed() if kind == "peek" else session.swap_armed()
		var left := count(kind)
		var button := Style.button("%s %s ×%d" % [ICONS[kind], NAMES[kind], left], _toggle.bind(kind), armed)
		button.custom_minimum_size = Vector2(104, 44)
		button.tooltip_text = TIPS[kind]
		button.disabled = left < 1
		button.add_theme_font_size_override("font_size", 15)
		_row.add_child(button)
	if session.peek_armed():
		_row.add_child(_hint("Tap a face-down card to peek"))
	elif session.swap_armed():
		_row.add_child(_hint("Swap ready: draw, then decide"))


func _add_offer() -> void:
	var back := Style.button("🔄 Put it back", func() -> void: session.resolve_swap(false), true)
	var keep := Style.button("Keep it", func() -> void: session.resolve_swap(true))
	for button: Button in [back, keep]:
		button.custom_minimum_size = Vector2(120, 44)
		_row.add_child(button)
	_row.add_child(_hint("Swap: put the card back and draw again?"))


func _hint(text: String) -> Label:
	var label := Style.label(text, 14, Style.GOLD)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color("#0b1a2c"))
	label.add_theme_constant_override("outline_size", 4)
	return label


func _toggle(kind: String) -> void:
	if kind == "peek":
		session.toggle_peek()
	else:
		session.toggle_swap()
