extends ColorRect
## The end-of-night podium: first in the middle on the tallest step, second on the left,
## third on the right, each with their portrait, name and night points.

const Style = preload("res://ui/style.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const STEP_HEIGHTS := [96.0, 66.0, 44.0]
const MEDALS := ["🥇", "🥈", "🥉"]

signal closed


func _ready() -> void:
	color = Style.SHADE
	hide()


## podium is [{name, face, points, wins}] best first, at most three entries.
func present(podium: Array, local_name: String) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 18, 14))
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	var title := Style.label("👑  That's the night!", 26, Style.CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(title)
	var short := size.y < 500.0
	var steps := HBoxContainer.new()
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	steps.add_theme_constant_override("separation", 10)
	body.add_child(steps)
	# Left to right: second, first, third.
	for place: int in [1, 0, 2]:
		if place < podium.size():
			steps.add_child(_step(podium[place], place, short, String(podium[place].name) == local_name))
	var note := Style.label("The tally starts again from zero.", 14, Color("#bfe3ea"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(note)
	var done := Style.button("Done", func() -> void:
		hide()
		closed.emit(), true)
	done.custom_minimum_size = Vector2(140, 48)
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(done)
	show()
	done.grab_focus()
	panel.scale = Vector2(0.8, 0.8)
	await get_tree().process_frame
	if is_instance_valid(panel):
		panel.pivot_offset = panel.size * 0.5
		panel.create_tween().tween_property(panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play("win")


func _step(entry: Dictionary, place: int, short: bool, mine: bool) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 3)
	column.custom_minimum_size.x = 132
	var medal := Style.label(MEDALS[place], 28 if place == 0 else 22)
	medal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(medal)
	var diameter := (60.0 if place == 0 else 46.0) * (0.85 if short else 1.0)
	var portrait := Scoreboard.round_portrait(int(entry.get("face", 0)), diameter)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if place == 0:
		var glow := Style.glow(Style.INK, Color("#fff2b0"), int(diameter), Color(1.0, 0.8, 0.25, 0.9), 12)
		glow.set_content_margin_all(4)
		portrait.add_theme_stylebox_override("panel", glow)
	column.add_child(portrait)
	var name_label := Style.label(String(entry.get("name", "")) + (" (you)" if mine else ""), 16, Style.GOLD if mine else Style.CREAM)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size.x = 132
	column.add_child(name_label)
	var block := Label.new()
	var points := int(entry.get("points", 0))
	block.text = "%d\n%s" % [place + 1, "%d pt%s" % [points, "" if points == 1 else "s"]]
	block.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	block.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	block.custom_minimum_size = Vector2(120, STEP_HEIGHTS[place] * (0.75 if short else 1.0))
	block.add_theme_font_size_override("font_size", 16)
	block.add_theme_color_override("font_color", Style.INK)
	var fill := [Style.GOLD, Color("#d9e2ea"), Color("#e0a874")][place] as Color
	block.add_theme_stylebox_override("normal", Style.trim(fill, Color("#fff2b0"), 8, 4))
	column.add_child(block)
	return column
