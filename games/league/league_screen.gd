extends Control
## The weekly league table: your place among this week's rivals, and last week's reward.

const Style = preload("res://ui/style.gd")
const Frame = preload("res://ui/page_frame.gd")
const League = preload("res://games/league/league.gd")
const Coins = preload("res://ui/coins.gd")
const Scoreboard = preload("res://network/scoreboard.gd")
const MENU := "res://main_menu.tscn"

var _body: VBoxContainer
var _coins: Label


func _ready() -> void:
	League.roll_over()
	var frame := Frame.build(self, "Weekly League", func() -> void: get_tree().change_scene_to_file(MENU), 560.0)
	_body = frame.body
	_coins = frame.coins
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	var result := League.pending()
	if not result.is_empty():
		_add_reward(result)
	var left := League.days_left()
	var box := Frame.section(_body, "This week",
		"%d day%s left · Finish any game: win +3, otherwise +1.\nTop 5 win coins: %s." % [left, "" if left == 1 else "s",
		" / ".join(League.REWARDS.map(func(coins: int) -> String: return str(coins)))])
	var rows := League.standings()
	for index in range(rows.size()):
		box.add_child(_row(index + 1, rows[index]))


func _row(rank: int, entry: Dictionary) -> PanelContainer:
	var you: bool = entry.you
	var panel := PanelContainer.new()
	var fill := Color("#1b3a5c") if you else Color(0.05, 0.11, 0.2, 0.9)
	panel.add_theme_stylebox_override("panel", Style.trim(fill, Style.GOLD if you else Color("#3a4f66"), 12, 6))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	panel.add_child(line)
	var medal := ["🥇", "🥈", "🥉"]
	var place := Style.label(medal[rank - 1] if rank <= 3 else "%d." % rank, 20, Style.GOLD)
	place.custom_minimum_size.x = 40
	place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(place)
	var face := Scoreboard.round_portrait(int(entry.face), 40.0)
	if you:
		preload("res://ui/frames.gd").decorate(face, 40.0)
	line.add_child(face)
	var name := Style.label(("%s (you)" % entry.name) if you else String(entry.name), 18, Style.CREAM)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(name)
	var reward: int = League.REWARDS[rank - 1] if rank <= League.REWARDS.size() else 0
	if reward > 0:
		var prize := Style.label(Coins.text(reward), 14, Style.SOFT_GOLD)
		prize.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(prize)
	var points := Style.label("%d pts" % int(entry.points), 18, Style.SAFE if you else Style.CREAM)
	points.custom_minimum_size.x = 76
	points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	points.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(points)
	return panel


func _add_reward(result: Dictionary) -> void:
	var box := Frame.section(_body, "Last week")
	var text := "You finished #%d." % result.rank
	text += " Your prize: %s!" % Coins.text(result.coins) if result.coins > 0 else " Reach the top 5 for a prize."
	box.add_child(Style.label(text, 18, Style.SAFE if result.coins > 0 else Style.CREAM))
	var collect := Style.button("Collect" if result.coins > 0 else "OK", func() -> void:
		League.claim()
		Sfx.play("unlock")
		_build(), true)
	collect.custom_minimum_size = Vector2(140, 46)
	box.add_child(collect)
