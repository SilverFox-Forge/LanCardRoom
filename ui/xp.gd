extends RefCounted
## Player level and XP. Total XP is saved as xp/total. Level n needs 100 + 40n XP to reach
## level n+1. Every level pays coins; every 5th level also gives a booster (5, 15, 25...) or a
## free mystery pack (10, 20, 30...); levels 10, 20 and 30 unlock a title (ui/titles.gd).
## Level-ups are paid at once and kept in xp/pending so the menu can show a popup.

const SaveData = preload("res://ui/save_data.gd")
const Coins = preload("res://ui/coins.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
const BADGE := "res://assets/shop2/level_badge.png"
const XP_PLAY := 20
const XP_WIN := 30
const XP_PUZZLE := 40
static var _badge: Texture2D


static func total() -> int:
	return int(SaveData.value("xp", "total", 0))


## XP needed to climb from level n to n+1.
static func need(level: int) -> int:
	return 100 + 40 * level


## Total XP at which a level starts.
static func level_start(level: int) -> int:
	var sum := 0
	for step in range(1, level):
		sum += need(step)
	return sum


static func level_of(xp: int) -> int:
	var level := 1
	var left := xp
	while left >= need(level):
		left -= need(level)
		level += 1
	return level


static func level() -> int:
	return level_of(total())


## {level, into, need, fraction} for the XP bar.
static func progress() -> Dictionary:
	var xp := total()
	var at := level_of(xp)
	var into := xp - level_start(at)
	return {"level": at, "into": into, "need": need(at), "fraction": float(into) / need(at)}


## What reaching a level gives: {coins, booster (kind or ""), packs, title (id or "")}.
static func reward_for(at: int) -> Dictionary:
	var reward := {"coins": 25 + 5 * at, "booster": "", "packs": 0, "title": ""}
	if at % 5 == 0:
		var step := floori(at / 5.0)
		if step % 2 == 1:
			reward.booster = Boosters.KINDS[floori(step / 2.0) % Boosters.KINDS.size()]
		else:
			reward.packs = 1
	var title: String = load("res://ui/titles.gd").level_title(at)
	if not title.is_empty():
		reward.title = title
	return reward


## XP for a finished round (before the daily puzzle and missions add their own).
static func round_xp(won: bool) -> int:
	return XP_PLAY + (XP_WIN if won else 0)


## Add XP, pay every level reached. Returns the levels gained (in order).
static func add(amount: int) -> Array[int]:
	var gained: Array[int] = []
	if amount <= 0:
		return gained
	var before := level()
	SaveData.store("xp", "total", total() + amount)
	load("res://ui/garden_pass.gd").add_xp(amount)
	var after := level()
	for at in range(before + 1, after + 1):
		_pay(at)
		gained.append(at)
	if not gained.is_empty():
		var pending: Array = pending_levels()
		pending.append_array(gained)
		SaveData.store("xp", "pending", pending)
		_toast("Level %d reached!" % after)
	return gained


static func _pay(at: int) -> void:
	var reward := reward_for(at)
	Coins.add(int(reward.coins))
	if reward.booster != "":
		Boosters.add(reward.booster)
	if int(reward.packs) > 0:
		load("res://ui/packs.gd").add_free(int(reward.packs))


static func pending_levels() -> Array:
	return (SaveData.value("xp", "pending", []) as Array).duplicate()


static func has_pending() -> bool:
	return not pending_levels().is_empty()


static func clear_pending() -> void:
	SaveData.store("xp", "pending", [])


static func reward_text(reward: Dictionary) -> Array[String]:
	var lines: Array[String] = ["+%d coins" % int(reward.coins)]
	if reward.booster != "":
		lines.append("%s booster" % Boosters.gift_text(reward.booster))
	if int(reward.packs) > 0:
		lines.append("+%d mystery pack" % int(reward.packs))
	if reward.title != "":
		lines.append("New title: %s" % load("res://ui/titles.gd").title_name(reward.title))
	return lines


## A round badge with the level number: the badge art when it exists, else a drawn circle.
static func badge(level_number: int, diameter := 30.0) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(diameter, diameter)
	holder.size = holder.custom_minimum_size
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _badge == null and ResourceLoader.exists(BADGE):
		_badge = load(BADGE)
	if _badge != null:
		var art := TextureRect.new()
		art.texture = _badge
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		var disc := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#2b5f86")
		style.border_color = Color("#f7c67b")
		style.set_border_width_all(maxi(2, roundi(diameter / 14.0)))
		style.set_corner_radius_all(int(diameter))
		disc.add_theme_stylebox_override("panel", style)
		disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(disc)
		disc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var number := Label.new()
	number.text = str(level_number)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.add_theme_font_size_override("font_size", roundi(diameter * (0.42 if level_number < 100 else 0.32)))
	number.add_theme_color_override("font_color", Color("#fff3d3"))
	number.add_theme_color_override("font_outline_color", Color("#122848"))
	number.add_theme_constant_override("outline_size", maxi(2, roundi(diameter / 10.0)))
	holder.add_child(number)
	number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return holder


## If level-ups are waiting, show the popup on parent. Returns true when one was shown.
static func popup_if_pending(parent: Control, on_closed := Callable()) -> bool:
	if not has_pending() or parent.has_node("LevelUp"):
		return false
	load("res://ui/level_up.gd").popup(parent, on_closed)
	return true


static func _toast(message: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var toast := tree.root.get_node_or_null("Toast") if tree != null else null
	if toast != null:
		toast.say(message)
