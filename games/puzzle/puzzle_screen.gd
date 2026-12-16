extends Control
## The daily puzzle screen: one fully visible, luck-free puzzle per day. Rules live in the
## puzzle_*.gd modules; this script only draws the state and turns taps into moves.

const Style = preload("res://ui/style.gd")
const Frame = preload("res://ui/page_frame.gd")
const Coins = preload("res://ui/coins.gd")
const Daily = preload("res://games/puzzle/puzzle_daily.gd")
const Search = preload("res://games/puzzle/puzzle_search.gd")
const Board = preload("res://games/puzzle/puzzle_board.gd")
const MENU := "res://main_menu.tscn"

var puzzle: Dictionary = {}
var mod: Variant
var state: Dictionary = {}
var status := "playing"
var history: Array = []
var selected: Array = []
var hinted: Array = []
var pending_eight := -1
var last_log := ""
var message := ""
var message_color := Style.CREAM
var solved_info: Dictionary = {}

var _coins: Label
var _goal: Label
var _rule: Label
var _stats: Label
var _board: VBoxContainer
var _msg: Label
var _play: Button
var _undo: Button
var _hint: Button
var _overlay: Control


func _ready() -> void:
	var frame := Frame.build(self, "Daily puzzle", func() -> void: get_tree().change_scene_to_file(MENU), 932.0)
	_coins = frame.coins
	var body: VBoxContainer = frame.body
	body.add_theme_constant_override("separation", 6)
	var head := Board.panel()
	body.add_child(head)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	head.add_child(column)
	_goal = Board.wrapped("", 19, Style.GOLD)
	_rule = Board.wrapped("", 12, Style.CREAM)
	_stats = Board.wrapped("", 14, Style.SAFE)
	for item in [_goal, _rule, _stats]:
		column.add_child(item)
	_board = VBoxContainer.new()
	_board.add_theme_constant_override("separation", 6)
	body.add_child(_board)
	_msg = Board.wrapped("", 15, Style.CREAM)
	_msg.custom_minimum_size.y = 22
	body.add_child(_msg)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 10)
	body.add_child(buttons)
	_play = Board.tool_button("Play", play_selected, 140, true)
	_undo = Board.tool_button("↩ Undo", undo)
	var reset := Board.tool_button("🔄 Reset", reset_puzzle)
	_hint = Board.tool_button("💡 Hint -%d" % Daily.HINT_COST, use_hint, 160)
	for button in [_play, _undo, reset, _hint]:
		buttons.add_child(button)
	load_puzzle(Daily.puzzle_for(Daily.today()))


func load_puzzle(p: Dictionary) -> void:
	puzzle = p
	mod = Daily.module_for(String(p.type))
	reset_puzzle()


func reset_puzzle() -> void:
	state = mod.start_state(puzzle)
	status = "playing"
	history.clear()
	last_log = ""
	message = ""
	_clear_marks()
	_close_overlay()
	refresh()


func undo() -> void:
	if history.is_empty():
		return
	var entry: Dictionary = history.pop_back()
	state = entry.state
	last_log = entry.log
	status = mod.status(puzzle, state)
	message = ""
	_clear_marks()
	_close_overlay()
	refresh()


## Apply one move (the only way the state changes), then check for a win or a loss.
func do_move(move: Dictionary) -> void:
	if status != "playing":
		return
	history.append({"state": state, "log": last_log})
	var result: Dictionary = mod.apply(puzzle, state, move)
	state = result.state
	last_log = result.log
	_clear_marks()
	status = mod.status(puzzle, state)
	message = ""
	message_color = Style.CREAM
	if status == "won":
		solved_info = Daily.record_solved()
		_sound("unlock")
		_show_win()
	elif status == "lost":
		message = "%s Undo a move or press Reset." % mod.lost_reason(puzzle, state)
		message_color = Style.DANGER
	refresh()


func play_selected() -> void:
	if status != "playing":
		return
	if puzzle.type == "eights":
		do_move({"pass": true})
		return
	var move: Dictionary = mod.match_selection(state, selected)
	if move.is_empty():
		_say("Those cards do not make a legal lead.", Style.DANGER)
	else:
		do_move(move)


func use_hint() -> bool:
	if status != "playing":
		return false
	var path: Variant = Search.solve(mod, puzzle, state)
	if path == null or path.is_empty():
		_say("No winning line from here. Undo or Reset.", Style.DANGER)
		return false
	if not Daily.buy_hint():
		_say("A hint costs %s. You have %s." % [Coins.text(Daily.HINT_COST), Coins.text(Coins.balance())], Style.DANGER)
		return false
	var move: Dictionary = path[0]
	_clear_marks()
	match String(puzzle.type):
		"murlan":
			selected = move.cards.duplicate()
			_say("Hint: play %s." % mod.describe(move), Style.GOLD)
		"eights":
			hinted = [] if move.has("pass") else [move.card]
			_say("Hint: %s." % mod.describe(move), Style.GOLD)
		"maid":
			hinted = [state.bot[int(move.index)]]
			_say("Hint: %s." % mod.describe(move, state), Style.GOLD)
	refresh()
	return true


func refresh() -> void:
	_coins.text = Coins.text(Coins.balance())
	_goal.text = "%s · %s" % [mod.TITLE, puzzle.goal]
	_rule.text = "Rule: " + String(puzzle.rule)
	_stats.text = "%s   ·   🔥 Streak %d%s" % [_progress(), Daily.streak(), "   ·   ✓ Solved today" if Daily.solved_today() else ""]
	_msg.text = message if not message.is_empty() else last_log
	_msg.add_theme_color_override("font_color", message_color if not message.is_empty() else Style.CREAM)
	for child in _board.get_children():
		_board.remove_child(child)
		child.queue_free()
	match String(puzzle.type):
		"murlan": _build_murlan()
		"eights": _build_eights()
		"maid": _build_maid()
	var forced: bool = puzzle.type == "eights" and mod.moves(puzzle, state)[0].has("pass")
	_play.visible = puzzle.type == "murlan" or (puzzle.type == "eights" and forced)
	_play.text = "Pass" if puzzle.type == "eights" else "Play"
	_play.disabled = status != "playing" or (puzzle.type == "murlan" and selected.is_empty())
	_undo.disabled = history.is_empty()
	_hint.disabled = status != "playing"


func _progress() -> String:
	match String(puzzle.type):
		"murlan": return "Plays left: %d of %d" % [int(puzzle.limit) - int(state.plays), int(puzzle.limit)]
		"eights": return "Your cards: %d   ·   Bot cards: %d" % [state.hand.size(), state.bot.size()]
	return "Draws left: %d of %d" % [int(puzzle.limit) - int(state.draws), int(puzzle.limit)]


func _build_murlan() -> void:
	var top := _side_panel("Rival's hand (%d cards)" % state.opp.size(), state.opp, "murlan", Board.SMALL, Callable())
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 330
	right.add_child(Style.label("Table", 15, Style.GOLD))
	right.add_child(Board.wrapped("You lead. " + (last_log if not last_log.is_empty() else "Pick cards, then Play."), 14, Style.CREAM))
	top.get_child(0).add_child(right)
	_board.add_child(top)
	_board.add_child(_hand_panel("Your hand: tap cards to select a play", "murlan", Callable(self, "_tap_murlan")))


func _build_eights() -> void:
	var top := _side_panel("Bot's hand, in its playing order (%d cards)" % state.bot.size(), state.bot, "eights", Board.SMALL, Callable())
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 150
	right.add_child(Style.label("Top card · suit %s" % mod.SUIT_ICONS[int(state.suit)], 15, Style.GOLD))
	var holder := CenterContainer.new()
	holder.add_child(Board.face("eights", int(state.top), Board.SMALL))
	right.add_child(holder)
	top.get_child(0).add_child(right)
	_board.add_child(top)
	var hand := _hand_panel("Your hand: tap a card to play it", "eights", Callable(self, "_tap_eights"))
	if pending_eight >= 0:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 8)
		line.add_child(Style.label("Call a suit:", 16, Style.GOLD))
		for suit in range(4):
			line.add_child(Board.tool_button(mod.SUIT_ICONS[suit], _pick_suit.bind(suit), 64))
		hand.get_child(0).add_child(line)
	_board.add_child(hand)


func _build_maid() -> void:
	var top := _side_panel("Bot's hand: tap the card you want to take", state.bot, "maid", Board.HAND, Callable(self, "_tap_maid"))
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 200
	right.add_child(Style.label("Last turn", 15, Style.GOLD))
	right.add_child(Board.wrapped(last_log if not last_log.is_empty() else "You draw first.", 13, Style.CREAM))
	top.get_child(0).add_child(right)
	_board.add_child(top)
	_board.add_child(_hand_panel("Your hand (the bot takes your LEFTMOST card)", "maid", Callable(), 0))


## A panel with a caption and a row of cards on the left. Its first child is an HBox the caller extends.
func _side_panel(caption: String, cards: Array, type: String, size: Vector2, on_tap: Callable) -> PanelContainer:
	var box := Board.panel()
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	box.add_child(line)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(Style.label(caption, 14, Style.SOFT_GOLD))
	left.add_child(Board.row(type, cards, size, hinted, on_tap))
	line.add_child(left)
	return box


func _hand_panel(caption: String, type: String, on_tap: Callable, _unused := 0) -> PanelContainer:
	var box := Board.panel(Color(0.05, 0.16, 0.2, 0.96), Style.SAFE)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	box.add_child(column)
	column.add_child(Style.label(caption, 14, Style.SAFE))
	var lifted: Array = selected + hinted
	column.add_child(Board.row(type, state.hand if type != "maid" else state.me, Board.HAND, lifted, on_tap))
	return box


func _tap_murlan(index: int) -> void:
	if status != "playing":
		return
	var card: int = state.hand[index]
	if selected.has(card):
		selected.erase(card)
	else:
		selected.append(card)
	hinted.clear()
	refresh()


func _tap_eights(index: int) -> void:
	if status != "playing":
		return
	var card: int = state.hand[index]
	var options: Array = mod.moves(puzzle, state).filter(func(m: Dictionary) -> bool: return m.get("card", -1) == card)
	if options.is_empty():
		_say("That card matches neither the suit nor the rank of the top card.", Style.DANGER)
		return
	if options.size() > 1:
		pending_eight = card
		hinted.clear()
		refresh()
	else:
		do_move(options[0])


func _pick_suit(suit: int) -> void:
	if pending_eight >= 0:
		do_move({"card": pending_eight, "suit": suit})


func _tap_maid(index: int) -> void:
	do_move({"index": index})


func _say(text: String, color: Color) -> void:
	message = text
	message_color = color
	refresh()


func _clear_marks() -> void:
	selected.clear()
	hinted.clear()
	pending_eight = -1


func _sound(name: String) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(name)


func _show_win() -> void:
	_close_overlay()
	_overlay = Control.new()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0.03, 0.08, 0.7)
	_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := Board.panel(Style.MENU_PANEL, Style.GOLD)
	box.custom_minimum_size.x = 420
	center.add_child(box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	box.add_child(column)
	var title := Style.label("Solved! 🎉", 34, Style.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var reward := "+%s earned" % Coins.text(int(solved_info.reward)) if int(solved_info.reward) > 0 else "Today's reward was already collected"
	for line: String in [reward, "🔥 Puzzle streak: %d day%s" % [solved_info.streak, "" if int(solved_info.streak) == 1 else "s"]]:
		var item := Style.label(line, 20, Style.SAFE)
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(item)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	row.add_child(Board.tool_button("Menu", func() -> void: get_tree().change_scene_to_file(MENU), 140, true))
	row.add_child(Board.tool_button("Close", _close_overlay, 140))


func _close_overlay() -> void:
	if _overlay != null:
		_overlay.queue_free()
		_overlay = null
