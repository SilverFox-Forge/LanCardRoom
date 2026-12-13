extends CenterContainer
## First-launch greeting: pick a name and a face, then the menu is revealed.

signal finished

const Profile = preload("res://ui/profile.gd")
const Style = preload("res://ui/style.gd")
const AvatarPicker = preload("res://ui/avatar_picker.gd")

var _name: LineEdit
var _picker: AvatarPicker
var _start: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 20, 18))
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(520.0, get_viewport_rect().size.x - 32.0), minf(470.0, get_viewport_rect().size.y - 32.0))
	panel.add_child(scroll)
	preload("res://ui/touch_scroll.gd").attach(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	var title := Style.label("Welcome to LAN Card Room", 28, Style.CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(title)
	var hint := Style.label("Tell us who is playing.", 16, Style.GOLD)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(hint)
	_name = Style.field("Your name", 18)
	_name.text_changed.connect(func(_text: String) -> void: _update_start())
	_name.text_submitted.connect(func(_text: String) -> void: _submit())
	body.add_child(_name)
	_name.text = Profile.display_name()
	body.add_child(Style.label("Pick your face", 15, Style.SOFT_GOLD))
	_picker = AvatarPicker.new()
	_picker.setup(Profile.DEFAULT_FACE, 56.0)
	body.add_child(_picker)
	_start = Style.button("Let's play", _submit, true)
	_start.custom_minimum_size = Vector2(0, 52)
	body.add_child(_start)
	_update_start()
	_name.grab_focus.call_deferred()


func _update_start() -> void:
	_start.disabled = _name.text.strip_edges().is_empty()


func _submit() -> void:
	var chosen := _name.text.strip_edges()
	if chosen.is_empty():
		_name.grab_focus()
		return
	Profile.set_display_name(chosen)
	Profile.set_face(_picker.face)
	finished.emit()
	queue_free()
