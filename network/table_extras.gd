extends RefCounted
## Pieces both tables share: the reaction bar, the night leader's crown, the watcher chip,
## and how a watcher's reaction is shown.

const Style = preload("res://ui/style.gd")
const Profile = preload("res://ui/profile.gd")
const Fan = preload("res://games/old_maid/card_fan.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const REACTIONS: Array[String] = ["😂", "😱", "👏", "🃏", "😎", "🙏"]
const WATCH_TEXT := "Watching — you'll join the next round"
const CROWN := "👑"


## The reaction toggle near your portrait and, when open, the emoji row beside it.
## toggle flips the table's open state and redraws; picking an emoji sends it and closes the row.
static func reaction_bar(layer: Control, session: Node, anchor: Vector2, open: bool, toggle: Callable, offset := Vector2(66, -30)) -> void:
	if session == null or not session.has_method("send_reaction"):
		return
	var button := Style.button("✕" if open else "😀", toggle)
	button.custom_minimum_size = Vector2(44, 44)
	button.tooltip_text = "Send a reaction"
	layer.add_child(button)
	place(button, anchor, Vector2(44, 44))
	button.position += offset
	if not open:
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for emoji: String in REACTIONS:
		var pick := Style.button(emoji, func() -> void:
			session.send_reaction(emoji)
			Profile.count_reaction()
			toggle.call())
		pick.custom_minimum_size = Vector2(46, 46)
		pick.add_theme_font_size_override("font_size", 22)
		row.add_child(pick)
	layer.add_child(row)
	place(row, anchor, Vector2(REACTIONS.size() * 50, 46), Vector2(0, 0.5))
	row.position += offset + Vector2(52, 0)


## A tilted crown over the top-left of a seat portrait for the night leader.
static func crown(layer: Control, at: Vector2, portrait_radius: float) -> void:
	var label := Label.new()
	label.text = CROWN
	label.tooltip_text = "Night leader"
	label.add_theme_font_size_override("font_size", 26)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(label)
	label.reset_size()
	label.position = at + Vector2(-portrait_radius - 8.0, -portrait_radius - 22.0)
	label.pivot_offset = label.size * 0.5
	label.rotation_degrees = -18.0


## The chip a watcher sees while a round they are not seated in is running.
static func watch_chip(layer: Control, anchor: Vector2) -> Label:
	var chip := Style.label("👀  " + WATCH_TEXT, 16, Style.INK)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("normal", Style.trim(Style.GOLD, Color("#fff2b0"), 14, 6))
	layer.add_child(chip)
	var width := minf(layer.size.x - 24.0, 420.0)
	place(chip, anchor, Vector2(width, 40))
	return chip


## A watcher has no seat: their emoji pops near the top with their name under it.
static func watcher_reaction(fx: Control, table_size: Vector2, player_name: String, emoji: String) -> void:
	var at := Vector2(table_size.x * randf_range(0.42, 0.58), table_size.y * 0.24)
	fx.pop_emoji(emoji, at)
	fx.bubble("watcher", "%s (watching)" % player_name, at + Vector2(0, 58), false)


## An opponent's face-down fan where the layout (ui/table_layout.gd) puts it: beside the
## portrait, toward the middle, cards facing it. backs adds that many card backs; pass 0 to
## add your own cards. The fan's base rotation is kept in meta "turn" for shakes.
static func seat_fan(layer: Control, lay: RefCounted, offset: int, count: int, backs: int, spacing := 11.0) -> Container:
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = lay.fan_card
	fan.spacing = spacing * lay.fan_scale
	fan.sweep = 10
	fan.arc_height = 3
	var spot: Dictionary = lay.fan_for(offset, count, fan.spacing)
	layer.add_child(fan)
	var extent := Vector2(spot.length, fan.card_size.y + 12.0)
	fan.size = extent
	fan.position = Vector2(spot.centre) - extent * 0.5
	fan.pivot_offset = extent * 0.5
	fan.rotation_degrees = spot.rotation
	fan.set_meta("turn", spot.rotation)
	for index in range(backs):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		CardArt.add_back_art(back)
	return fan


static func place(control: Control, center: Vector2, extent: Vector2, pivot := Vector2(0.5, 0.5)) -> void:
	control.anchor_left = center.x
	control.anchor_right = center.x
	control.anchor_top = center.y
	control.anchor_bottom = center.y
	control.offset_left = -extent.x * pivot.x
	control.offset_top = -extent.y * pivot.y
	control.offset_right = extent.x * (1.0 - pivot.x)
	control.offset_bottom = extent.y * (1.0 - pivot.y)
