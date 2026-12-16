extends RefCounted
## Pieces of the LAN lobby panel: how to join (address and room code), the game choice,
## and the night leader line.

const Style = preload("res://ui/style.gd")
const RoomCode = preload("res://network/room_code.gd")
const GAMES := [["old_maid", "Old Maid", "Pass cards, dodge the Joker"], ["eights", "Crazy Eights", "Match suit or rank, 8s are wild"], ["fish", "Go Fish", "Ask for ranks, collect books of four"], ["murlan", "Murlan", "Beat the table with combos, 2-4 players"], ["blackjack", "Blackjack", "Beat the dealer to 21, up to 5 players"]]


## The host's best address in large type with the room code beside it.
static func join_card(address: String, code: String, all_addresses: PackedStringArray, web_url := "") -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Style.trim(Color("#0b1a2c"), Style.SOFT_GOLD, 12, 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lines)
	lines.add_child(Style.label("Friends join with this address", 15, Color("#bfe3ea")))
	var main := Style.label(address if not address.is_empty() else "This PC's local IPv4 address", 30 if not address.is_empty() else 18, Style.GOLD)
	main.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(main)
	var others := Array(RoomCode.ranked(all_addresses)).filter(func(item: String) -> bool: return item != address)
	if not others.is_empty():
		var other := Style.label("Other networks: " + ", ".join(others), 14, Color("#9fb8c2"))
		other.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(other)
	if not web_url.is_empty():
		var web := Style.label("iPhone or browser: open %s in Safari" % web_url, 14, Color("#bfe3ea"))
		web.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(web)
	if code.is_empty():
		return card
	var code_box := PanelContainer.new()
	code_box.add_theme_stylebox_override("panel", Style.trim(Style.CREAM, Style.GOLD, 12, 8))
	code_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	code_box.tooltip_text = "Friends can type this code instead of the address"
	row.add_child(code_box)
	var code_lines := VBoxContainer.new()
	code_lines.add_theme_constant_override("separation", -2)
	code_box.add_child(code_lines)
	var caption := Style.label("ROOM CODE", 12, Style.INK)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_lines.add_child(caption)
	# Spaced letters read well from across the room.
	var spaced := PackedStringArray()
	for character in code:
		spaced.append(character)
	var big := Style.label(" ".join(spaced), 34, Style.INK)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_lines.add_child(big)
	return card


## Two big choices for the host; a plain line for guests.
static func game_choice(current: String, is_host: bool, on_choose: Callable) -> Control:
	if not is_host:
		var title := current
		for game: Array in GAMES:
			if game[0] == current:
				title = game[1]
		var line := Style.label("Game: %s" % title, 20, Style.GOLD)
		return line
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(Style.label("Choose the game", 16, Color("#bfe3ea")))
	var row := GridContainer.new()
	row.columns = 2 if GAMES.size() > 3 else GAMES.size()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	box.add_child(row)
	for game: Array in GAMES:
		var chosen: bool = game[0] == current
		var button := Style.button(("✓ " if chosen else "") + String(game[1]), on_choose.bind(game[0]), chosen)
		button.custom_minimum_size.y = 50
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 18)
		button.tooltip_text = game[2]
		row.add_child(button)
	return box


## "Night leader 👑 Name · 5 pts", or null before anyone has scored.
static func leader_line(roster: Array) -> Label:
	var best := 0
	var names: Array[String] = []
	for player: Dictionary in roster:
		var points := int(player.get("points", 0))
		if points > best:
			best = points
			names.clear()
		if points == best and points > 0:
			names.append(String(player.name))
	if best <= 0:
		return null
	var line := Style.label("Night leader 👑 %s · %d pt%s" % [" & ".join(names), best, "" if best == 1 else "s"], 18, Style.GOLD)
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return line
