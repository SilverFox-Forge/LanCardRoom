extends Control
## The Go Fish table: seats with face-down fans and book counts around the sky board, the
## pond in the middle with the latest ask under it, and your hand along the bottom grouped
## by rank. On your turn tap a rank in your hand, then tap the player to ask (either order
## works; with one opponent the rank alone is enough). It works from the session's views
## only and calls session.request_ask(), so the solo session (fish_session.gd) and the LAN
## room (LanLobby) drive it the same way. A LAN watcher (your_seat -1) sees no cards.

signal leave_pressed

const Rules = preload("res://games/go_fish/fish_round.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Fan = preload("res://games/old_maid/card_fan.gd")
const Style = preload("res://ui/style.gd")
const Themes = preload("res://ui/themes.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const Fx = preload("res://network/table_fx.gd")
const Hud = preload("res://network/table_hud.gd")
const Extras = preload("res://network/table_extras.gd")
const ScoreOverlay = preload("res://network/score_overlay.gd")
const Motion = preload("res://games/go_fish/fish_motion.gd")
const Overlays = preload("res://games/go_fish/fish_overlays.gd")
const RESULT_PAUSE := 2.2
const OWN_SEAT := Vector2(0.075, 0.82)
const POND := Vector2(0.5, 0.43)
const LOG_LINE := Vector2(0.5, 0.605)
## Opponent seat positions (left to right, clockwise from you) by opponent count.
const OPPONENTS := {
	1: [Vector2(0.5, 0.22)],
	2: [Vector2(0.2, 0.26), Vector2(0.8, 0.26)],
	3: [Vector2(0.1, 0.36), Vector2(0.5, 0.21), Vector2(0.9, 0.36)],
	4: [Vector2(0.075, 0.47), Vector2(0.3, 0.225), Vector2(0.7, 0.225), Vector2(0.925, 0.47)],
	5: [Vector2(0.075, 0.5), Vector2(0.21, 0.235), Vector2(0.5, 0.215), Vector2(0.79, 0.235), Vector2(0.925, 0.5)],
}

var session: Node
var leave_button_text := "Leave"
## The secondary button on the result panel. Solo says "Menu" and sets result_menu.
var lobby_button_text := "Lobby"
## Called by the secondary result button. Without it the session returns to its lobby.
var result_menu := Callable()
## True in a journey level: the screen shows its own result panel with stars.
var level_mode := false

var _view: Dictionary = {}
var _pieces := Control.new()
var _motion := Motion.new()
var _fx := Fx.new()
var _overlays := Overlays.new()
var _score_overlay := ScoreOverlay.new()
var _clock := Label.new()
var _scores_button: Button
var _points := {}
var _seat_spots := {}
var _card := Vector2(60, 86)
var _hand_scroll: ScrollContainer
var _scroll_value := 0
var _seen_round := -1
var _seen_moves := -1
var _seen_asking := {}
var _result_round := -1
var _reacting := false
var _rank := -1  ## your chosen rank, or -1
var _target := -1  ## your chosen opponent, or -1


func _ready() -> void:
	var board := TextureRect.new()
	board.texture = Themes.texture()
	board.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	board.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_motion.fx = _fx
	_motion.bubble_at = _bubble_point
	add_child(_pieces)
	_pieces.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for layer: Control in [_motion, _fx]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.add_theme_font_size_override("font_size", 15)
	_clock.add_theme_stylebox_override("normal", Style.trim(Style.INK, Style.GOLD, 14, 6))
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clock)
	_place(_clock, Vector2(0.14, 0.055), Vector2(160, 38))
	_scores_button = Style.button("Scores", func() -> void: _score_overlay.open(session, _view))
	add_child(_scores_button)
	_place(_scores_button, Vector2(0.8, 0.055), Vector2(92, 44))
	var leave := Style.button(leave_button_text, func() -> void: leave_pressed.emit())
	add_child(leave)
	_place(leave, Vector2(0.93, 0.055), Vector2(84, 44))
	for layer: Control in [_overlays, _score_overlay]:
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_score_overlay.return_focus = _scores_button
	resized.connect(_render)


func show_match(view: Dictionary) -> void:
	if session != null and session.has_signal("reaction") and not session.reaction.is_connected(_show_reaction):
		session.reaction.connect(_show_reaction)
	if session != null and session.has_signal("watcher_reaction") and not session.watcher_reaction.is_connected(_show_watcher_reaction):
		session.watcher_reaction.connect(_show_watcher_reaction)
	var prev := _view
	_view = view
	visible = not view.is_empty()
	if not visible:
		_seen_round = -1
		_overlays.hide_all()
		_score_overlay.hide()
		return
	var new_round: bool = view.round_id != _seen_round
	var moved: bool = not new_round and view.moves != _seen_moves
	_seen_round = view.round_id
	_seen_moves = view.moves
	if new_round or moved or not _your_turn():
		_rank = -1
		_target = -1
	if new_round:
		_overlays.hide_all()
	_render()
	if new_round:
		_motion.deal(view, _points, _card)
	elif moved:
		_motion.animate_move(prev, view, _points, _card)
	var asking: Dictionary = view.get("asking", {})
	if not asking.is_empty() and asking != _seen_asking:
		_motion.show_question(view)
	_seen_asking = asking
	if _score_overlay.visible:
		_score_overlay.refresh(session, _view)
	preload("res://ui/table_celebrate.gd").check(self, view, "fish")
	if view.finished and _result_round != view.round_id:
		_result_round = view.round_id
		get_tree().create_timer(RESULT_PAUSE).timeout.connect(_show_result.bind(view.round_id))


func _process(_delta: float) -> void:
	if visible and not _view.is_empty():
		var times: Vector2i = session.match_clock()
		var seconds := floori(times.x / 1000.0)
		var text := "Round %d  ·  %d:%02d" % [_view.round_number, floori(seconds / 60.0), seconds % 60]
		if _clock.text != text:
			_clock.text = text


func _watching() -> bool:
	return int(_view.get("your_seat", -1)) < 0


func _your_turn() -> bool:
	return not _watching() and not _view.get("finished", false) and _view.active_seat == _view.your_seat


func _render() -> void:
	if _view.is_empty():
		return
	if _hand_scroll != null and is_instance_valid(_hand_scroll):
		_scroll_value = _hand_scroll.scroll_horizontal
	for child in _pieces.get_children():
		_pieces.remove_child(child)
		child.queue_free()
	_hand_scroll = null
	var small := size.y < 500.0
	var height := clampf(size.y * 0.21, 80.0, 124.0)
	_card = Vector2(height * 0.7, height)
	_points.clear()
	_seat_spots.clear()
	var count: int = _view.seat_names.size()
	var spots: Array = OPPONENTS[count - 1]
	var near := maxi(0, _view.your_seat)
	_add_pond()
	_add_seat(near, OWN_SEAT, small)
	for index in range(spots.size()):
		var seat := (near + 1 + index) % count
		_add_fan(seat, spots[index], small)
		_add_seat(seat, spots[index], small)
	if _watching():
		_add_watched_hand(near, small)
		if not _view.finished:
			Extras.watch_chip(_pieces, Vector2(0.5, 0.75))
	else:
		_add_hand()
	_add_log_line()
	_add_turn_chip()
	for seat: int in _view.get("leader_seats", []):
		if _points.has(seat):
			Extras.crown(_pieces, _points[seat] - Vector2(0, 14), 32.0)
	Extras.reaction_bar(_pieces, session, OWN_SEAT, _reacting, _toggle_reactions, Vector2(54, -64))
	_points[near] = _point(OWN_SEAT)


func _add_seat(seat: int, pos: Vector2, small: bool) -> void:
	var playing: bool = not _view.finished
	var active: bool = playing and seat == _view.active_seat
	var won: bool = Array(_view.winner_seats).has(seat)
	var away: bool = Array(_view.get("away_seats", [])).has(seat)
	var you: bool = seat == _view.your_seat
	var askable: bool = _your_turn() and not you and Array(_view.get("targets", [])).has(seat)
	var chosen: bool = askable and seat == _target
	var asked: bool = Dictionary(_view.get("asking", {})).get("target", -1) == seat
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	if away:
		column.modulate = Color(1, 1, 1, 0.45)
	var diameter := 54.0 if small else 64.0
	var extent := Vector2(140, diameter + 34.0)
	var rim := Scoreboard.round_portrait(_view.seat_faces[seat], diameter)
	rim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var offered: bool = askable and _rank >= 0
	if active or won or chosen or asked or offered:
		var color := Color(0.45, 0.85, 1.0, 0.95) if chosen or asked or offered else Color(1.0, 0.8, 0.25, 0.95)
		var glow := Style.glow(Style.INK, Color("#fff2b0"), 40, color, 16 if chosen else 12)
		glow.set_content_margin_all(4)
		rim.add_theme_stylebox_override("panel", glow)
	if active or (askable and _rank >= 0 and not chosen):
		var pulse := rim.create_tween().set_loops()
		pulse.tween_property(rim, "modulate", Color(1.15, 1.1, 0.9), 0.45)
		pulse.tween_property(rim, "modulate", Color.WHITE, 0.45)
	column.add_child(rim)
	preload("res://ui/seat_dress.gd").seat(rim, diameter, you)
	var cards: int = _view.hand_sizes[seat]
	var who: String = "You" if you else _view.seat_names[seat]
	var tag := Label.new()
	tag.text = who if _view.finished else "%s · %s" % [who, "out" if cards == 0 else str(cards)]
	if away:
		tag.text = "%s · away…" % who
	tag.tooltip_text = who
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag.add_theme_font_size_override("font_size", 14)
	if cards == 0:
		tag.add_theme_color_override("font_color", Color("#9fb8c2"))
	tag.add_theme_stylebox_override("normal", Style.trim(Style.INK, Style.GOLD if active or chosen else Style.TEAL_EDGE, 10, 3))
	column.add_child(tag)
	if askable:
		# The whole seat is one big tap target on your turn.
		var tap := Button.new()
		tap.flat = true
		tap.focus_mode = Control.FOCUS_NONE
		tap.tooltip_text = "Ask %s" % who
		tap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			tap.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		tap.pressed.connect(_tapped_seat.bind(seat))
		_pieces.add_child(tap)
		_place(tap, pos, extent + Vector2(0, 8))
		tap.add_child(column)
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		_pieces.add_child(column)
		_place(column, pos, extent)
	_points[seat] = _point(pos)
	_seat_spots[seat] = pos
	_add_book_badge(seat, _point(pos) + Vector2(diameter * 0.5 - 2.0, -diameter * 0.5 + 6.0))


## A gold pill on the portrait's upper right: how many books this seat has laid down.
func _add_book_badge(seat: int, at: Vector2) -> void:
	var books: Array = _view.books[seat]
	var pill := Style.label("%d 📚" % books.size(), 13, Style.INK if not books.is_empty() else Style.CREAM)
	pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ranks: Array = books.duplicate()
	ranks.sort()
	pill.tooltip_text = "Books: " + (", ".join(ranks.map(func(rank: int) -> String: return CardArt.RANK_NAMES[rank])) if not ranks.is_empty() else "none yet")
	var fill := Style.GOLD if not books.is_empty() else Color(0.07, 0.16, 0.29, 0.85)
	pill.add_theme_stylebox_override("normal", Style.trim(fill, Color("#fff2b0") if not books.is_empty() else Style.TEAL_EDGE, 10, 2))
	_pieces.add_child(pill)
	pill.reset_size()
	pill.size.x = maxf(pill.size.x, 40.0)
	pill.position = at - Vector2(0, pill.size.y * 0.5)
	_points["books_%d" % seat] = at + Vector2(pill.size.x * 0.5, 0)


## An opponent's hand as a small face-down fan beside their portrait, toward the table centre.
func _add_fan(seat: int, pos: Vector2, small: bool) -> void:
	var count: int = _view.hand_sizes[seat]
	if count == 0:
		return
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(28, 41) if small else Vector2(34, 49)
	fan.spacing = 8 if small else 10
	fan.sweep = 10
	fan.arc_height = 3
	var inward := 1.0 if pos.x <= 0.5 else -1.0
	var width := minf(fan.card_size.x + (count - 1) * fan.spacing + 12.0, 110.0 if small else 140.0)
	fan.tilt = 6.0 * inward
	_pieces.add_child(fan)
	var reach := (27.0 if small else 32.0) + 12.0 + width * 0.5
	var center := _point(pos) + Vector2(reach * inward, 10.0)
	fan.position = center - Vector2(width, fan.card_size.y + 12.0) * 0.5
	fan.size = Vector2(width, fan.card_size.y + 12.0)
	for index in range(count):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		CardArt.add_back_art(back)


## The pond: a pool of face-down cards in the middle, with how many are left.
func _add_pond() -> void:
	var left: int = _view.pond_count
	var extent := Vector2(_card.x * 2.3, _card.y * 1.15)
	var pool := Panel.new()
	pool.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var water := Style.trim(Color(0.16, 0.45, 0.62, 0.42), Color(0.7, 0.9, 1.0, 0.55), int(extent.y * 0.5), 0)
	water.shadow_size = 0
	pool.add_theme_stylebox_override("panel", water)
	_pieces.add_child(pool)
	_place(pool, POND, extent)
	var shown := mini(left, 7)
	var mini_card := _card * 0.62
	for index in range(shown):
		var back := CardArt.back(mini_card)
		var angle := index * 2.4
		back.position = extent * 0.5 - mini_card * 0.5 + Vector2(cos(angle), sin(angle) * 0.55) * (8.0 + index * 5.0)
		back.pivot_offset = mini_card * 0.5
		back.rotation_degrees = float((index * 37) % 50 - 25)
		pool.add_child(back)
	var caption := Style.label("Pond · %d" % left if left > 0 else "The pond is empty", 14, Style.CREAM)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_stylebox_override("normal", Style.trim(Style.INK, Style.TEAL_EDGE, 10, 3))
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pieces.add_child(caption)
	_place(caption, POND + Vector2(0, (extent.y * 0.5 + 4.0) / size.y), Vector2(150, 24))
	_points.pond = _point(POND)


## The latest ask in one line, so nobody misses who asked for what.
func _add_log_line() -> void:
	var text := Motion.describe(_view, _view.get("last_action", {}))
	if text.is_empty():
		return
	var line := Style.label(text, 14, Color("#d9eef3"))
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_stylebox_override("normal", Style.trim(Color(0.04, 0.1, 0.2, 0.7), Color(0, 0, 0, 0), 10, 3))
	_pieces.add_child(line)
	_place(line, LOG_LINE, Vector2(minf(size.x * 0.5, 440.0), 26))


## Your hand, grouped by rank. A group is one button; the chosen rank rises and glows.
func _add_hand() -> void:
	var groups := _groups(_view.hand)
	var asked_rank: int = -1
	var asking: Dictionary = _view.get("asking", {})
	if not asking.is_empty() and asking.target == _view.your_seat:
		asked_rank = asking.rank
	var lift := _card.y * 0.2
	var avail := size.x * 0.80
	var step := 30.0
	var widths: Array[float] = []
	var total := 0.0
	for group: Array in groups:
		widths.append(_card.x + (group.size() - 1) * step)
		total += widths[-1]
	var gap := 12.0
	if groups.size() > 1:
		gap = clampf((avail - 30.0 - total) / (groups.size() - 1), -_card.x + 36.0, 12.0)
	var content := total + gap * maxf(0.0, groups.size() - 1.0)
	var width := minf(avail, content + 30.0)
	_hand_scroll = ScrollContainer.new()
	_hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if content + 30.0 > avail else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pieces.add_child(_hand_scroll)
	var extent := Vector2(width, _card.y + lift + 16.0)
	_hand_scroll.anchor_left = 0.0
	_hand_scroll.anchor_right = 0.0
	_hand_scroll.anchor_top = 1.0
	_hand_scroll.anchor_bottom = 1.0
	var left := size.x * 0.16 + (avail - width) * 0.5
	_hand_scroll.offset_left = left
	_hand_scroll.offset_right = left + extent.x
	_hand_scroll.offset_bottom = -4.0
	_hand_scroll.offset_top = -4.0 - extent.y
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(gap))
	_hand_scroll.add_child(row)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(15.0 - gap, 0)
	row.add_child(pad)
	var yours := _your_turn()
	for index in range(groups.size()):
		var group: Array = groups[index]
		var rank := Rules.rank_of(group[0])
		var chosen := yours and rank == _rank
		var wanted := rank == asked_rank
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.flat = true
		button.tooltip_text = "Ask for %s" % CardArt.RANK_NAMES[rank]
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if yours else Control.CURSOR_ARROW
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button.custom_minimum_size = Vector2(widths[index], _card.y + lift + 8.0)
		button.pressed.connect(_tapped_rank.bind(rank))
		row.add_child(button)
		var top_y := 4.0 if chosen or wanted else lift + 4.0
		for slot in range(group.size()):
			var at := Vector2(slot * step, top_y)
			if chosen or wanted:
				var glow := Panel.new()
				var color := Color(0.45, 0.85, 1.0, 0.95) if chosen else Color(1.0, 0.45, 0.4, 0.9)
				glow.add_theme_stylebox_override("panel", Style.glow(Style.CREAM, Style.GOLD, 9, color, 12))
				glow.size = _card
				glow.position = at
				glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
				button.add_child(glow)
			var face := CardArt.face(group[slot], _card)
			face.position = at
			button.add_child(face)
			if yours and group[slot] == _view.get("drawn_card", -1):
				preload("res://ui/card_flip.gd").reveal(face, "%d/%d" % [_view.round_id, group[slot]])
		if group.size() > 1:
			var badge := Style.label("×%d" % group.size(), 13, Style.INK)
			badge.add_theme_stylebox_override("normal", Style.trim(Style.GOLD, Color("#fff2b0"), 8, 1))
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.add_child(badge)
			badge.reset_size()
			# Bottom left of the top card stays visible even when the next rank overlaps it.
			badge.position = Vector2((group.size() - 1) * step + 3.0, top_y + _card.y - badge.size.y - 3.0)
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(15.0 - gap, 0)
	row.add_child(tail)
	_points.hand = Vector2(left + extent.x * 0.5, size.y - extent.y * 0.5)
	_points.hand_top = size.y - 4.0 - extent.y
	var saved := _scroll_value
	_hand_scroll.set_deferred("scroll_horizontal", saved)


static func _groups(hand: Array) -> Array:
	var groups: Array = []
	for card: int in CardArt.sorted(hand):
		if groups.is_empty() or Rules.rank_of(groups[-1][0]) != Rules.rank_of(card):
			groups.append([card])
		else:
			groups[-1].append(card)
	return groups


## A watcher sees the near seat's cards face down where a player's own hand would be.
func _add_watched_hand(seat: int, small: bool) -> void:
	var count: int = _view.hand_sizes[seat]
	var fan := Fan.new()
	fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fan.card_size = Vector2(40, 58) if small else Vector2(56, 80)
	fan.spacing = 22
	fan.sweep = 8
	fan.arc_height = 4
	_pieces.add_child(fan)
	var extent := Vector2(size.x * 0.5, fan.card_size.y + 16.0)
	_place(fan, Vector2(0.53, 1.0 - (extent.y * 0.5 + 6.0) / size.y), extent)
	for index in range(count):
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fan.add_child(back)
		CardArt.add_back_art(back)
	_points.hand = _point(Vector2(0.53, 0.9))
	_points.hand_top = size.y - extent.y - 6.0


func _tapped_rank(rank: int) -> void:
	if not _your_turn():
		_sfx("tap", 0.7)
		_fx.bubble("hint", "Wait for your turn", _bubble_point(_view.your_seat), false)
		return
	_sfx("tap")
	_rank = -1 if rank == _rank else rank
	var targets: Array = _view.get("targets", [])
	if _rank >= 0 and targets.size() == 1:
		_target = targets[0]
	if _rank >= 0 and _target >= 0:
		_ask()
	else:
		_render()


func _tapped_seat(seat: int) -> void:
	if not _your_turn() or not Array(_view.get("targets", [])).has(seat):
		return
	_sfx("tap")
	_target = -1 if seat == _target and _rank < 0 else seat
	if _rank >= 0 and _target >= 0:
		_ask()
	else:
		_render()


func _ask() -> void:
	var rank := _rank
	var target := _target
	_rank = -1
	_target = -1
	_render()
	session.request_ask(_view.round_id, _view.turn, target, rank)


func _show_result(round_id: int) -> void:
	if level_mode:
		return
	if _view.get("round_id", -1) != round_id or not _view.finished:
		return
	var actions := []
	if session.is_hosting():
		var menu := result_menu if result_menu.is_valid() else func() -> void: session.return_to_lobby()
		actions.append([lobby_button_text, menu, false])
	actions.append(["Scores", func() -> void: _score_overlay.open(session, _view), false])
	if session.is_hosting():
		var again := func() -> void:
			_overlays.hide_all()
			session.start_match()
		actions.append(["Play Again", again, true, session.players().size() < Rules.MIN_PLAYERS])
	_overlays.show_result(_view, actions)


func _add_turn_chip() -> void:
	if _view.finished:
		return
	var yours := _your_turn()
	var text := ""
	if yours:
		var single: bool = Array(_view.targets).size() == 1
		if _rank >= 0:
			text = "Ask who for %s? Tap a player" % CardArt.RANK_NAMES[_rank]
		elif _target >= 0:
			text = "Ask %s for…? Tap a card" % _view.seat_names[_target]
		else:
			text = "Your turn · tap a card to ask for" if single else "Your turn · tap a card, then a player"
	else:
		text = "%s's turn" % _view.seat_names[_view.active_seat]
	var chip := Style.label(text, 16, Style.INK if yours else Style.CREAM)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("normal", Style.trim(Style.GOLD if yours else Color(0.07, 0.16, 0.29, 0.92), Color("#fff2b0") if yours else Style.TEAL_EDGE, 14, 6))
	_pieces.add_child(chip)
	var width := clampf(size.x * 0.4, 220.0, 380.0)
	_place(chip, Vector2(0.47, 0.055), Vector2(width, 40))
	if yours:
		chip.pivot_offset = Vector2(width * 0.5, 20)
		var pulse := chip.create_tween().set_loops()
		pulse.tween_property(chip, "scale", Vector2(1.04, 1.04), 0.55)
		pulse.tween_property(chip, "scale", Vector2.ONE, 0.55)


## Where a seat's speech bubble sits: above your hand, below seats in the top row (so it never
## covers the top bar), and above everyone else's portrait.
func _bubble_point(seat: int) -> Vector2:
	if seat == _view.get("your_seat", -1) or not _points.has(seat):
		var hand: Vector2 = _points.get("hand", _point(Vector2(0.5, 0.85)))
		return Vector2(hand.x, float(_points.get("hand_top", hand.y - 60.0)) - 4.0)
	var at: Vector2 = _points[seat]
	var spot: Vector2 = _seat_spots.get(seat, Vector2(0.5, 0.5))
	if spot.y < 0.3:
		return at + Vector2(0, 92)
	return at + Hud.BUBBLE_LIFT - Vector2(0, 8)


func _toggle_reactions() -> void:
	_reacting = not _reacting
	_render()


func _show_reaction(seat: int, emoji: String) -> void:
	if _view.is_empty() or not visible:
		return
	_fx.pop_emoji(emoji, _bubble_point(seat) + Vector2(0, -20))


func _show_watcher_reaction(player_name: String, emoji: String) -> void:
	if not _view.is_empty() and visible:
		Extras.watcher_reaction(_fx, size, player_name, emoji)


func _sfx(sound: String, pitch := 1.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(sound, pitch)


func _point(anchor: Vector2) -> Vector2:
	return anchor * size


func _place(control: Control, center: Vector2, extent: Vector2) -> void:
	Extras.place(control, center, extent)
