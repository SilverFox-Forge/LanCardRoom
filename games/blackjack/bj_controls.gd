extends RefCounted
## The blackjack table's bottom bar, rebuilt with the table: chip buttons and Deal while you
## bet, the insurance question, Hit/Stand/Double/Split on your turn, and Next hand for the LAN
## host. Also the round chip graphics for bets. Pure builders: the table passes callbacks in
## `on` (add_chip(amount), clear, deal, rebuy, insure(take), act(code), next_hand, lobby).

const Style = preload("res://ui/style.gd")
const Round = preload("res://games/blackjack/bj_round.gd")
const CHIPS := [10, 25, 100, 500]
const CHIP_COLORS := {10: Color("#3a7bd5"), 25: Color("#3fa45b"), 100: Color("#2b2b33"), 500: Color("#8e4fc4")}


## The bar for this moment, or null when nothing is yours to decide.
## mine: your seat's view entry ({} for a watcher). bet: the bet you are building.
static func bar(view: Dictionary, mine: Dictionary, bet: int, busy: bool, host: bool, on: Dictionary) -> Control:
	var phase: String = view.get("phase", "")
	var you: int = view.get("your_seat", -1)
	if you < 0 or busy:
		return null
	var solo: bool = view.has("can_rebuy")
	if phase == "betting" or (phase == "done" and solo and not view.get("round_over", false)):
		if phase == "betting" and int(mine.get("bet", 0)) > 0:
			return _note("Bet placed · waiting for the others…")
		return _betting(view, mine, bet, on)
	if phase == "insurance" and Array(view.get("seats", [])).size() > you and not mine.get("decided", true):
		return _insurance(mine, on)
	if phase == "playing" and int(view.get("active_seat", -1)) == you:
		return _actions(view, mine, on)
	if phase == "done" and not solo:
		if host:
			var row := _row()
			row.add_child(_button("Lobby", on.lobby, false, 100))
			row.add_child(_button("Next hand", on.next_hand, true, 150))
			return _panel(row)
		return _note("Waiting for the host to deal the next hand…")
	return null


static func _betting(view: Dictionary, mine: Dictionary, bet: int, on: Dictionary) -> Control:
	var chips: int = mine.get("chips", 0)
	var least: int = view.get("min_bet", Round.MIN_BET)
	var row := _row()
	if chips < least:
		if view.get("can_rebuy", false):
			row.add_child(Style.label("Out of chips!", 17, Style.DANGER))
			row.add_child(_button("Rebuy 1000 chips", on.rebuy, true, 190))
			return _panel(row)
		return _note("Not enough chips for the minimum bet of %d." % least)
	for amount: int in CHIPS:
		var chip := chip_button(amount, on.add_chip.bind(amount))
		chip.disabled = bet + amount > mini(chips, Round.MAX_BET)
		row.add_child(chip)
	row.add_child(_button("Clear", on.clear, false, 84))
	var deal := _button("Deal · %d" % bet if bet > 0 else "Deal", on.deal, true, 140)
	deal.disabled = bet < least or bet > chips
	deal.tooltip_text = "Minimum bet %d" % least
	row.add_child(deal)
	return _panel(row)


static func _insurance(mine: Dictionary, on: Dictionary) -> Control:
	var cost := maxi(1, floori(int(mine.get("bet", 0)) / 2.0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var question := Style.label("The dealer shows an Ace. Insurance costs %d and pays 2:1 if the dealer has blackjack." % cost, 15, Style.CREAM)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question.custom_minimum_size.x = 420
	box.add_child(question)
	var row := _row()
	row.add_child(_button("No thanks", on.insure.bind(false), true, 130))
	row.add_child(_button("Insure · %d" % cost, on.insure.bind(true), false, 130))
	box.add_child(row)
	return _panel(box)


static func _actions(view: Dictionary, mine: Dictionary, on: Dictionary) -> Control:
	var legal: Array = view.get("legal", [])
	var hands: Array = mine.get("hands", [])
	var row := _row()
	if hands.size() > 1:
		row.add_child(Style.label("Hand %d of %d" % [int(view.active_hand) + 1, hands.size()], 15, Style.GOLD))
	for entry: Array in [["Hit", Round.HIT, "hit"], ["Stand", Round.STAND, "stand"], ["Double", Round.DOUBLE, "double"], ["Split", Round.SPLIT, "split"]]:
		var button := _button(entry[0], on.act.bind(entry[1]), entry[2] in ["hit", "stand"], 104)
		button.disabled = not legal.has(entry[2])
		row.add_child(button)
	return _panel(row)


## A round casino chip for a bet stack or a chip button.
static func chip(amount: int, diameter: float) -> Label:
	var item := Label.new()
	item.text = _short(amount)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.custom_minimum_size = Vector2(diameter, diameter)
	item.size = Vector2(diameter, diameter)
	item.add_theme_font_size_override("font_size", int(diameter * 0.34))
	item.add_theme_color_override("font_color", Color.WHITE)
	var box := Style.trim(_color(amount), Color("#fff2d2"), int(diameter * 0.5), 0)
	box.set_border_width_all(maxi(2, int(diameter * 0.09)))
	item.add_theme_stylebox_override("normal", box)
	return item


static func chip_button(amount: int, action: Callable) -> Button:
	var button := Button.new()
	button.text = str(amount)
	button.custom_minimum_size = Vector2(54, 54)
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = "Add %d to your bet" % amount
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.4))
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := Style.trim(_color(amount).lightened(0.12 if state == "hover" else 0.0), Color("#fff2d2"), 27, 0)
		box.set_border_width_all(4)
		if state == "disabled":
			box.bg_color = box.bg_color.darkened(0.5)
		button.add_theme_stylebox_override(state, box)
	button.pressed.connect(func() -> void:
		var sfx := button.get_node_or_null("/root/Sfx")
		if sfx != null:
			sfx.play("tap", 1.3)
		action.call())
	return button


static func _color(amount: int) -> Color:
	var color: Color = CHIP_COLORS[10]
	for step: int in CHIPS:
		if amount >= step:
			color = CHIP_COLORS[step]
	return color


static func _short(amount: int) -> String:
	if amount >= 10000:
		return "%dk" % int(amount / 1000.0)
	return str(amount)


static func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	return row


static func _button(text: String, action: Callable, primary: bool, width: float) -> Button:
	var button := Style.button(text, action, primary)
	button.custom_minimum_size = Vector2(width, 50)
	return button


static func _panel(content: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.trim(Color(0.07, 0.15, 0.27, 0.95), Style.SOFT_GOLD, 14, 8))
	panel.add_child(content)
	return panel


static func _note(text: String) -> Control:
	var label := Style.label(text, 16, Style.CREAM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_stylebox_override("normal", Style.trim(Color(0.07, 0.15, 0.27, 0.92), Style.TEAL_EDGE, 12, 8))
	return label
