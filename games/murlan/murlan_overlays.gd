extends Control
## Panels over the Murlan table: the round result (places and the Murlan) and the card
## exchange notice that sits in the middle of the table while last round's winner picks a
## card to give back. Used the same way by the solo screen and the LAN room.

const Style = preload("res://ui/style.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const Cards = preload("res://games/murlan/murlan_cards.gd")
const PLACES := ["1st", "2nd", "3rd", "4th"]
const TeamUi = preload("res://games/murlan/murlan_team_ui.gd")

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


static func who(view: Dictionary, seat: int, you := "You") -> String:
	return you if seat == view.get("your_seat", -1) else String(view.seat_names[seat])


static func title(view: Dictionary) -> String:
	var order: Array = view.finish_order
	var you: int = view.your_seat
	if view.get("teams", false):
		return TeamUi.title(view)
	if order.is_empty():
		return "Round over"
	if order[0] == you:
		return "You won! 🏆"
	if order[-1] == you:
		return "You're the Murlan 🐢"
	if you >= 0 and order.has(you):
		return "%s wins · you're %s" % [view.seat_names[order[0]], PLACES[order.find(you)]]
	return "%s wins" % view.seat_names[order[0]]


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
	panel.custom_minimum_size.x = clampf(size.x - 24.0, 300.0, 540.0)
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	_centered(body, Style.label(title(view), 26, Style.CREAM))
	var order: Array = view.finish_order
	var pair: Array = view.get("next_exchange", [])
	var winner: int = pair[0] if pair.size() == 2 else order[0]
	var loser: int = pair[1] if pair.size() == 2 else order[-1]
	if view.get("teams", false):
		_centered(body, Style.label(TeamUi.reason(view), 15, Style.GOLD))
	var next := "%s %s the Murlan. Next round %s best card goes to %s, who gives one back." % [
		who(view, loser), "are" if loser == view.your_seat else "is",
		"your" if loser == view.your_seat else "their", who(view, winner, "you")]
	_centered(body, Style.label(next, 13, Color("#bfe3ea")))
	for index in range(order.size()):
		_add_row(body, view, order[index], index, index == order.size() - 1)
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


func _add_row(body: VBoxContainer, view: Dictionary, seat: int, place: int, murlan: bool) -> void:
	var you: bool = seat == view.your_seat
	var panel := PanelContainer.new()
	var fill := Color("#4a1f2e") if murlan else (Color("#22465d") if you else Color("#1a334d"))
	panel.add_theme_stylebox_override("panel", Style.trim(fill, Style.GOLD if you else Color("#315674"), 10, 3))
	body.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var number := Style.label(str(place + 1), 16, Style.GOLD)
	number.custom_minimum_size.x = 18
	row.add_child(number)
	row.add_child(Scoreboard.round_portrait(view.seat_faces[seat], 24.0))
	var name_label := Style.label(who(view, seat), 16)
	if view.get("teams", false):
		name_label.add_theme_color_override("font_color", TeamUi.color(seat))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)
	var left: int = view.hand_sizes[seat]
	var text := "Murlan 🐢 · %d card%s left" % [left, "" if left == 1 else "s"] if murlan else ("First out 🏆" if place == 0 else "%s out" % PLACES[place])
	if not murlan and left > 0:
		text = "%d card%s left" % [left, "" if left == 1 else "s"]
	var tag := Style.label(text, 16, Style.DANGER if murlan else (Style.SAFE if place == 0 else Style.CREAM))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(tag)


## The exchange notice for the middle of the table. Each player sees only what they may:
## the winner and the Murlan see the cards, everyone else just who gives to whom.
static func exchange_panel(view: Dictionary, card_size: Vector2) -> Control:
	var swap: Dictionary = view.get("exchange", {})
	var mine: Dictionary = view.get("my_exchange", {})
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", Style.trim(Color(0.07, 0.16, 0.29, 0.94), Style.GOLD, 14, 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	lines.custom_minimum_size.x = 300
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lines)
	var heading := Style.label("Card exchange 🔄", 18, Style.GOLD)
	lines.add_child(heading)
	var text := ""
	var shown := -1
	if mine.get("role", "") == "winner":
		shown = int(mine.taken)
		text = "You won last round, so %s (the Murlan) gave you their best card: %s.\nNow tap one card in your hand and press Give to send it back." % [
			view.seat_names[swap.loser], Cards.name_of(shown)]
	elif mine.get("role", "") == "loser":
		shown = int(mine.taken)
		text = "You were the Murlan, so your best card, %s, went to %s.\nWaiting for %s to give you a card back…" % [
			Cards.name_of(shown), view.seat_names[swap.winner], view.seat_names[swap.winner]]
	else:
		text = "%s (the Murlan) gives their best card to %s.\n%s gives one card back, then leads." % [
			view.seat_names[swap.loser], view.seat_names[swap.winner], view.seat_names[swap.winner]]
	var body := Style.label(text, 14, Style.CREAM)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 340
	lines.add_child(body)
	if shown >= 0:
		var face := Cards.face(shown, card_size * 0.8)
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(face)
	return panel


func _centered(body: VBoxContainer, label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)
