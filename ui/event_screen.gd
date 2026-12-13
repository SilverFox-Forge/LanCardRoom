extends Control
## The Winter Festival page: your candy canes and a track of five rewards to buy with them
## (Christmas table, Gingerbread back, Snowman back, Santa hat, 300 coins). Bought items
## stay yours after the event; this page only sells while the event is on.

const Style = preload("res://ui/style.gd")
const Frame = preload("res://ui/page_frame.gd")
const Coins = preload("res://ui/coins.gd")
const Event = preload("res://ui/event.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const SaveData = preload("res://ui/save_data.gd")
const MENU := "res://main_menu.tscn"
const ICON_SIZE := 22

var _body: VBoxContainer
var _coins: Label


func _ready() -> void:
	var frame := Frame.build(self, "Winter Festival", func() -> void: get_tree().change_scene_to_file(MENU))
	_body = frame.body
	_coins = frame.coins
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	_build_banner()
	_build_track()


func _icon(size: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = Event.texture(Event.ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(size, size)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _build_banner() -> void:
	var on := Event.active()
	var box := Frame.section(_body, "🎄 Candy canes",
		("Ends %s · %d day%s left" % [Event.end_text(), Event.days_left(), "" if Event.days_left() == 1 else "s"]) if on
		else "The festival is over. Everything you bought stays yours. See you next December!")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	row.add_child(_icon(36))
	var count := Style.label(str(Event.candy()), 30, Style.GOLD)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	var how := Style.label("+%d per game, +%d for a win, +%d from the daily gift" % [Event.CANDY_PLAY, Event.CANDY_WIN, Event.CANDY_CHEST], 14, Style.SOFT_GOLD)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	how.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	how.visible = on
	row.add_child(how)
	var next := Event.next_reward()
	if next >= 0 and on:
		var cost := int(Event.REWARDS[next].cost)
		var bar := ProgressBar.new()
		bar.max_value = cost
		bar.value = mini(Event.candy(), cost)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		box.add_child(bar)
		box.add_child(Style.label("Next: %s  (%d / %d)" % [Event.REWARDS[next].name, mini(Event.candy(), cost), cost], 14, Style.CREAM))


func _build_track() -> void:
	var box := Frame.section(_body, "Rewards", "Buy them in any order with candy canes.")
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 12)
	box.add_child(row)
	for index in range(Event.REWARDS.size()):
		row.add_child(_tile(index))


func _art(reward: Dictionary) -> Control:
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(110, 90)
	match String(reward.kind):
		"theme":
			picture.texture = Themes.texture(int(reward.index))
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		"back":
			return CardArt.back(Vector2(60, 90), int(reward.index))
		"hat":
			picture.texture = Event.texture(Event.HAT)
		_:
			picture.texture = Event.texture(Event.GIFT)
	return picture


func _tile(index: int) -> VBoxContainer:
	var reward: Dictionary = Event.REWARDS[index]
	var have := Event.owned(reward)
	var item := VBoxContainer.new()
	item.add_theme_constant_override("separation", 4)
	item.custom_minimum_size.x = 120
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(120, 96)
	holder.add_child(_art(reward))
	item.add_child(holder)
	var caption := Style.label(reward.name, 14, Style.CREAM)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_child(caption)
	var button: Button
	if have:
		button = _owned_button(reward)
	else:
		var cost := int(reward.cost)
		button = Style.button(str(cost), _buy.bind(index), true)
		button.icon = Event.texture(Event.ICON)
		button.add_theme_constant_override("icon_max_width", ICON_SIZE)
		button.disabled = not Event.active() or Event.candy() < cost
		if not Event.active():
			button.text = "Ended"
			button.icon = null
	button.custom_minimum_size = Vector2(0, 42)
	item.add_child(button)
	return item


## What an owned reward offers: wear or hide the hat, use a back or table, or just "Claimed".
func _owned_button(reward: Dictionary) -> Button:
	match String(reward.kind):
		"hat":
			return Style.button("Hat: on ✓" if Event.hat_on() else "Hat: off", _toggle_hat)
		"theme":
			if Themes.chosen() == int(reward.index):
				return _done("✓ In use")
			return Style.button("Use", _use.bind("table_theme", int(reward.index)))
		"back":
			if CardArt.chosen_back() == int(reward.index):
				return _done("✓ In use")
			return Style.button("Use", _use.bind("card_back", int(reward.index)))
	return _done("✓ Claimed")


func _done(text: String) -> Button:
	var button := Style.button(text, func() -> void: pass)
	button.disabled = true
	return button


func _buy(index: int) -> void:
	if Event.buy(index):
		Sfx.play("unlock")
		load("res://ui/album.gd").check_rewards()
		load("res://ui/achievements.gd").check_all()
		_build()


func _toggle_hat() -> void:
	Event.set_hat(not Event.hat_on())
	Sfx.play("tap")
	_build()


func _use(pref: String, index: int) -> void:
	if pref == "table_theme":
		Themes.choose(index)
	else:
		SaveData.store("prefs", pref, index)
	Sfx.play("tap")
	_build()
