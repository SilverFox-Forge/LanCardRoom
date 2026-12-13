extends RefCounted
## Words on the table: the guided narration panel (level 1), the compact turn
## chip used everywhere else, and speech bubbles for moves, lines and reactions.
## Each function builds into the table's piece layer and returns the prompt label
## the table updates with the countdown.

const Round = preload("res://games/old_maid/old_maid_round.gd")
const Style = preload("res://ui/style.gd")
const HINT := Color("#bfe3ea")
const BUBBLE_LIFT := Vector2(0, -44)
const HAND_LIFT := Vector2(0, -95)


## What just happened, and whose move it is now. Returns [prompt label, prompt text].
static func narration(table: Control, view: Dictionary, last_event: String, crowded: bool, portrait: bool) -> Array:
	var yours := _your_turn(view)
	var target_name: String = view.seat_names[view.target_seat]
	var active_name: String = view.seat_names[view.active_seat]
	var text := ""
	if yours:
		text = "Your turn — tap one of %s's cards" % target_name
	elif view.target_seat == view.your_seat:
		text = "%s is picking one of your cards…" % active_name
	else:
		text = "%s is picking a card from %s…" % [active_name, target_name]

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", Style.trim(Color(0.07, 0.16, 0.29, 0.92), Style.GOLD, 12, 6))
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	panel.add_child(lines)
	if not crowded and not last_event.is_empty():
		lines.add_child(_wrapped(last_event, 15, HINT))
	var prompt := _wrapped(text, 18, Style.GOLD if yours else Style.CREAM)
	lines.add_child(prompt)
	var tip := ""
	if yours and int(view.turn) < 4:
		tip = "Matching ranks make a pair and leave your hand. Don't get stuck with the Joker!"
	elif Array(view.hand).has(Round.JOKER) and not crowded:
		tip = "You have the Joker! Tap it, then tap another card to move it, or press Shuffle."
	if not tip.is_empty():
		lines.add_child(_wrapped(tip, 14, HINT))
	table._pieces.add_child(panel)
	var width := minf(table.size.x * 0.5, 470.0)
	# Grow upward from just above the hand so the card corners stay visible.
	var anchor := Vector2(0.5, 0.48 if portrait else 0.47) if crowded else Vector2(0.5, 0.685)
	table._place(panel, anchor, Vector2(width, 0), Vector2(0.5, 0.5 if crowded else 1.0))
	if not crowded:
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if yours:
		_pulse(panel, Vector2(width * 0.5, 20), 1.04)
	return [prompt, text]


## A compact turn chip in the top bar, so nothing covers the cards.
static func turn_chip(table: Control, view: Dictionary) -> Array:
	var yours := _your_turn(view)
	var active_name: String = view.seat_names[view.active_seat]
	var text := ""
	if yours:
		text = "Your turn · pick from %s" % view.seat_names[view.target_seat]
	elif view.target_seat == view.your_seat:
		text = "%s picks from you" % active_name
	else:
		text = "%s's turn" % active_name
	var chip := Style.label(text, 16, Style.INK if yours else Style.CREAM)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var fill := Style.GOLD if yours else Color(0.07, 0.16, 0.29, 0.92)
	chip.add_theme_stylebox_override("normal", Style.trim(fill, Color("#fff2b0") if yours else Style.TEAL_EDGE, 14, 6))
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	table._pieces.add_child(chip)
	var width := clampf(table.size.x * 0.34, 200.0, 330.0)
	table._place(chip, Vector2(0.445, 0.055), Vector2(width, 40))
	if yours:
		_pulse(chip, Vector2(width * 0.5, 20), 1.05)
	return [chip, text]


## Where a bubble for a seat goes: above its portrait, or above your hand.
static func bubble_point(view: Dictionary, seat: int, points: Dictionary, hand: Vector2) -> Vector2:
	if seat == view.your_seat:
		return hand + HAND_LIFT
	return points.get(seat, hand) + BUBBLE_LIFT


## Short bubbles for a move: the drawer's result and anyone who just went out.
static func shout(fx: Control, view: Dictionary, move: Dictionary, points: Dictionary, hand: Vector2) -> void:
	if move.is_empty():
		return
	fx.bubble(move.seat, move.text, bubble_point(view, move.seat, points, hand), move.good)
	if move.victim_safe:
		fx.bubble(move.victim, "Safe!", bubble_point(view, move.victim, points, hand), true)


static func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var label := Style.label(text, font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func _pulse(control: Control, pivot: Vector2, grow: float) -> void:
	control.pivot_offset = pivot
	var pulse := control.create_tween().set_loops()
	pulse.tween_property(control, "scale", Vector2(grow, grow), 0.55)
	pulse.tween_property(control, "scale", Vector2.ONE, 0.55)


static func _your_turn(view: Dictionary) -> bool:
	return view.active_seat == view.your_seat and view.loser_seat == Round.NO_SEAT
