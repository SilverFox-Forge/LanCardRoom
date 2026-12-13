extends RefCounted
## Settings sections for achievements and table themes (split from settings_screen.gd).

const Style = preload("res://ui/style.gd")
const Achievements = preload("res://ui/achievements.gd")
const Themes = preload("res://ui/themes.gd")
const THUMB := Vector2(112, 72)


## A grid of badges: unlocked in colour with their date, locked greyed with the hint.
static func fill_achievements(box: VBoxContainer, width: float) -> void:
	for child in box.get_children():
		child.free()
	var head := Style.label("%d / %d unlocked" % [Achievements.unlocked_count(), Achievements.count()], 16, Style.SAFE)
	box.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2 if width < 480.0 else 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for entry: Array in Achievements.LIST:
		grid.add_child(_badge(entry))


static func _badge(entry: Array) -> Control:
	var open := Achievements.is_unlocked(entry[0])
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size.y = 118
	panel.add_theme_stylebox_override("panel", Style.trim(Color("#1b3a5c") if open else Color("#0d1c30"), Style.GOLD if open else Color("#3a4f66"), 12, 8))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	panel.add_child(col)
	var badge := Style.label(entry[3] if open else "🔒", 30)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not open:
		badge.modulate = Color(1, 1, 1, 0.5)
	col.add_child(badge)
	var title := Style.label(entry[1], 15, Style.GOLD if open else Color("#8d9bb0"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var note := Style.label(Achievements.unlocked_on(entry[0]) if open else entry[2], 12, Style.CREAM if open else Color("#8d9bb0"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(note)
	return panel


## Thumbnails of every table theme in a row; on_pick(index) is called for unlocked ones.
static func fill_themes(row: HBoxContainer, on_pick: Callable) -> void:
	for child in row.get_children():
		child.queue_free()
	var chosen := Themes.chosen()
	var unlocked := Themes.unlocked()
	for index in range(Themes.count()):
		var open := index < unlocked
		var item := VBoxContainer.new()
		item.add_theme_constant_override("separation", 3)
		row.add_child(item)
		var slot := Control.new()
		slot.custom_minimum_size = THUMB + Vector2(16, 16)
		item.add_child(slot)
		if index == chosen:
			var ring := Panel.new()
			ring.add_theme_stylebox_override("panel", Style.glow(Color(0, 0, 0, 0), Style.GOLD, 8, Style.GOLD, 8))
			ring.position = Vector2(5, 5)
			ring.size = THUMB + Vector2(6, 6)
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(ring)
		var thumb := TextureRect.new()
		thumb.texture = Themes.texture(index)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.position = Vector2(8, 8)
		thumb.size = THUMB
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.modulate = Color.WHITE if open else Color(0.4, 0.4, 0.45)
		slot.add_child(thumb)
		if not open:
			var need := Style.label("🔒\n★ %d" % Themes.stars_needed(index), 14)
			need.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			need.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			need.position = Vector2(8, 8)
			need.size = THUMB
			need.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(need)
		var tap := Button.new()
		tap.flat = true
		tap.disabled = not open
		tap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tap.add_theme_stylebox_override("focus", Style.focus_ring(10))
		tap.pressed.connect(on_pick.bind(index))
		slot.add_child(tap)
		var caption := Style.label(Themes.theme_name(index), 13, Style.CREAM if open else Style.SOFT_GOLD)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.add_child(caption)
