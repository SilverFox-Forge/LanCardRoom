extends Control
## The round result panel over the Go Fish table: places by books, with each player's
## book ranks. Used the same way by the solo screen and the LAN room.

const Style = preload("res://ui/style.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")

var _result := ColorRect.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result.color = Style.SHADE
	add_child(_result)
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.hide()


func hide_all() -> void:
	_result.hide()


func result_open() -> bool:
	return _result.visible


static func title(view: Dictionary) -> String:
	var winners: Array = view.winner_seats
	var books: int = view.book_counts[winners[0]]
	var unit := "book" if books == 1 else "books"
	if winners.size() > 1:
		var names: Array = winners.map(func(seat: int) -> String: return "You" if seat == view.your_seat else view.seat_names[seat])
		return "%s share the win · %d %s each" % [" & ".join(names), books, unit]
	if winners[0] == view.your_seat:
		return "You win with %d %s!" % [books, unit]
	return "%s wins with %d %s" % [view.seat_names[winners[0]], books, unit]


## actions is [[text, callable, primary, disabled?], …]. Without a primary action the panel
## says it is waiting for the host.
func show_result(view: Dictionary, actions: Array) -> void:
	for child in _result.get_children():
		_result.remove_child(child)
		child.queue_free()
	var center := CenterContainer.new()
	_result.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Style.PANEL, Style.GOLD, 18, 14))
	panel.custom_minimum_size.x = clampf(size.x - 24.0, 300.0, 560.0)
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	_centered(body, Style.label(title(view), 26, Style.CREAM))
	_centered(body, Style.label("All 13 books are down. Most books wins; ties share the win.", 13, Color("#bfe3ea")))
	var places: Array = view.finish_order
	for index in range(places.size()):
		var seat: int = places[index]
		var place := 1 if Array(view.winner_seats).has(seat) else index + 1
		_add_row(body, view, seat, place)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var focus: Button
	for entry: Array in actions:
		var button := Style.button(entry[0], entry[1], entry[2])
		button.custom_minimum_size = Vector2(130 if entry[2] else 100, 48)
		button.disabled = entry.size() > 3 and entry[3]
		row.add_child(button)
		if entry[2]:
			focus = button
	if actions.size() <= 1:
		var waiting := Style.label("Waiting for the host…", 16, Style.GOLD)
		waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(waiting)
	_result.show()
	panel.scale = Vector2(0.85, 0.85)
	if focus != null:
		focus.grab_focus()
	await get_tree().process_frame
	if not is_instance_valid(panel):
		return
	panel.pivot_offset = panel.size * 0.5
	panel.create_tween().tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _add_row(body: VBoxContainer, view: Dictionary, seat: int, place: int) -> void:
	var you: bool = seat == view.your_seat
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Color("#22465d") if you else Color("#1a334d"), Style.GOLD if you else Color("#315674"), 10, 3))
	body.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var number := Style.label(str(place), 16, Style.GOLD)
	number.custom_minimum_size.x = 18
	row.add_child(number)
	row.add_child(Scoreboard.round_portrait(view.seat_faces[seat], 24.0))
	var name_label := Style.label("You" if you else view.seat_names[seat], 16)
	name_label.custom_minimum_size.x = 64
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)
	var ranks: Array = Array(view.books[seat]).duplicate()
	ranks.sort()
	var text := "  ".join(ranks.map(func(rank: int) -> String: return CardArt.RANKS[rank])) if not ranks.is_empty() else "no books"
	var cards := Style.label(text, 14, Color("#bfe3ea"))
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(cards)
	var count: int = view.book_counts[seat]
	var score := Style.label("%d 📚" % count, 18, Style.SAFE if place == 1 else Style.CREAM)
	score.custom_minimum_size.x = 56
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(score)


func _centered(body: VBoxContainer, label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)
