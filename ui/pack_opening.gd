extends RefCounted
## The pack opening: a dimmed popup where the pack shakes, flashes and reveals the item.

const Style = preload("res://ui/style.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const Frames = preload("res://ui/frames.gd")
const CardFaces = preload("res://ui/card_faces.gd")
const Packs = preload("res://ui/packs.gd")
const Profile = preload("res://ui/profile.gd")


## Open a pack (a free one first when use_free) and show it. on_closed runs after Done.
static func popup(parent: Control, use_free: bool, on_closed := Callable()) -> void:
	var item := Packs.open(use_free)
	if item.is_empty():
		return
	var shade := ColorRect.new()
	shade.name = "PackOpening"
	shade.color = Style.SHADE
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.glow(Style.PANEL, Style.GOLD, 18, Color(0.97, 0.78, 0.48, 0.45), 12))
	panel.custom_minimum_size = Vector2(340, 330)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	margin.add_child(body)
	var title := Style.label("Mystery pack", 24, Style.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(title)
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(0, 190)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(stage)
	var pack := _pack_art()
	stage.add_child(pack)
	pack.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	var caption := Style.label("", 18, Style.SAFE)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(caption)
	var close := func() -> void:
		shade.queue_free()
		if on_closed.is_valid():
			on_closed.call()
	var done := Style.button("Done", close, true)
	done.custom_minimum_size = Vector2(0, 46)
	done.disabled = true
	body.add_child(done)
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await shade.get_tree().process_frame
	pack.pivot_offset = pack.size * 0.5
	var tween := shade.create_tween()
	for step in range(8):
		tween.tween_property(pack, "rotation_degrees", 10.0 if step % 2 == 0 else -10.0, 0.07 + step * 0.008)
	tween.tween_property(pack, "rotation_degrees", 0.0, 0.06)
	tween.tween_property(pack, "scale", Vector2(1.25, 1.25), 0.18)
	tween.tween_property(flash, "color:a", 1.0, 0.12)
	tween.tween_callback(func() -> void:
		pack.queue_free()
		var reveal := _item_art(item)
		stage.add_child(reveal)
		reveal.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
		reveal.pivot_offset = reveal.size * 0.5
		reveal.scale = Vector2(0.4, 0.4)
		var pop := shade.create_tween()
		pop.tween_property(reveal, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		caption.text = String(item.name) if item.kind != "coins" else "You own everything! %s back" % item.name
		Sfx.play("unlock"))
	tween.tween_property(flash, "color:a", 0.0, 0.4)
	tween.tween_callback(func() -> void: done.disabled = false)


static func _pack_art() -> Control:
	if ResourceLoader.exists(Packs.ART):
		var picture := TextureRect.new()
		picture.texture = load(Packs.ART)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = Vector2(120, 168)
		return picture
	var card := Label.new()
	card.text = "?"
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.custom_minimum_size = Vector2(120, 168)
	card.add_theme_font_size_override("font_size", 64)
	card.add_theme_color_override("font_color", Style.INK)
	card.add_theme_stylebox_override("normal", Style.trim(Color("#9a6ad8"), Style.GOLD, 14, 4))
	return card


## A picture of a pack item: the back, table, frame, card faces or a title card.
static func _item_art(item: Dictionary) -> Control:
	match String(item.kind):
		"back":
			var art := CardArt.back(Vector2(100, 150), int(item.index))
			art.custom_minimum_size = Vector2(100, 150)
			return art
		"table":
			var thumb := TextureRect.new()
			thumb.texture = Themes.texture(int(item.index))
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			thumb.custom_minimum_size = Vector2(210, 118)
			return thumb
		"frame":
			var portrait: Control = load("res://network/scoreboard.gd").round_portrait(Profile.face(), 90.0)
			Frames.decorate(portrait, 90.0, int(item.index))
			var holder := CenterContainer.new()
			holder.custom_minimum_size = Vector2(150, 150)
			holder.add_child(portrait)
			return holder
		"face":
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			for card in [39, 25, 13]:
				row.add_child(CardArt.face_styled(card, Vector2(62, 92), int(item.index)))
			return row
	var label := Style.label("★ %s ★" % String(item.name).replace("Title: ", "") if item.kind == "title" else "💰 %d" % int(item.get("coins", 0)), 30, Style.GOLD)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(240, 80)
	return label
