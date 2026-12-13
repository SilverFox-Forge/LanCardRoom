extends RefCounted
## A full-screen page in the style of Settings: a dim layer, a top bar with
## Back, a title and the coin balance, and a scrolling centred column.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")


## Build the frame inside page. Returns {"body": VBoxContainer, "coins": Label}.
static func build(page: Control, title: String, on_back: Callable, width := 680.0) -> Dictionary:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.07, 0.13, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 8)
	page.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 14
	frame.offset_right = -14
	frame.offset_top = 10
	frame.offset_bottom = -10
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	frame.add_child(top)
	var back := Style.button("‹ Back", on_back)
	back.custom_minimum_size = Vector2(110, 46)
	top.add_child(back)
	var heading := Style.label(title, 28)
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	var coins := Style.label(Coins.text(Coins.balance()), 22, Style.GOLD)
	coins.add_theme_stylebox_override("normal", Style.trim(Style.MENU_PANEL, Style.SOFT_GOLD, 20, 8))
	coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(coins)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	preload("res://ui/touch_scroll.gd").attach(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = clampf(page.size.x - 28.0, 280.0, width)
	body.add_theme_constant_override("separation", 12)
	center.add_child(body)
	return {"body": body, "coins": coins}


## A titled panel inside the body. Returns its content column.
static func section(body: VBoxContainer, title: String, note := "") -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.MENU_PANEL, Style.SOFT_GOLD, 16, 14))
	body.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(Style.label(title, 21, Style.GOLD))
	if not note.is_empty():
		var hint := Style.label(note, 13, Style.SOFT_GOLD)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
	return box


