extends Control
## The shop, in tabs: card backs, tables, frames, card faces, titles, boosters and mystery packs.
## Items you own can be put in use here too.

const Style = preload("res://ui/style.gd")
const Coins = preload("res://ui/coins.gd")
const Frame = preload("res://ui/page_frame.gd")
const SaveData = preload("res://ui/save_data.gd")
const CardArt = preload("res://games/old_maid/card_art.gd")
const Themes = preload("res://ui/themes.gd")
const Profile = preload("res://ui/profile.gd")
const Frames = preload("res://ui/frames.gd")
const CardFaces = preload("res://ui/card_faces.gd")
const Titles = preload("res://ui/titles.gd")
const Packs = preload("res://ui/packs.gd")
const PackOpening = preload("res://ui/pack_opening.gd")
const Prices = preload("res://ui/shop_prices.gd")
const Boosters = preload("res://games/old_maid/boosters.gd")
const Deals = preload("res://ui/daily_deals.gd")
const Shield = preload("res://ui/streak_shield.gd")
const MENU := "res://main_menu.tscn"
const THUMB := Vector2(120, 68)
const TABS := ["Deals", "Backs", "Tables", "Frames", "Faces", "Titles", "Boosters", "Packs"]

static var tab := 0
var _body: VBoxContainer
var _coins: Label


func _ready() -> void:
	var frame := Frame.build(self, "Shop", func() -> void: get_tree().change_scene_to_file(MENU))
	_body = frame.body
	_coins = frame.coins
	_build()


func _build() -> void:
	for child in _body.get_children():
		child.queue_free()
	_coins.text = Coins.text(Coins.balance())
	_build_tabs()
	match tab:
		0: _build_deals()
		1: _build_backs()
		2: _build_themes()
		3: _build_frames()
		4: _build_faces()
		5: _build_titles()
		6: _build_boosters()
		7: _build_packs()
	_body.add_child(Style.label("Earn coins by finishing games, missions and the lucky wheel.", 14, Style.SOFT_GOLD))


func _build_tabs() -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	_body.add_child(row)
	var group := ButtonGroup.new()
	var on_style := Style.trim(Color("#286981"), Style.GOLD, 10)
	for index in range(TABS.size()):
		var button := Style.button(TABS[index], Callable())
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = index == tab
		button.custom_minimum_size = Vector2(0, 44)
		button.add_theme_stylebox_override("pressed", on_style)
		button.add_theme_stylebox_override("hover_pressed", on_style)
		button.pressed.connect(func() -> void:
			tab = index
			_build())
		row.add_child(button)


func _grid(title: String, note: String) -> HFlowContainer:
	var box := Frame.section(_body, title, note)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 10)
	box.add_child(row)
	return row


func _build_deals() -> void:
	Deals.mark_seen()
	var deals := Deals.today()
	var box := Frame.section(_body, "Today's deals", "Limited time: these change at midnight (%s left)." % Deals.time_left())
	if deals.is_empty():
		box.add_child(Style.label("You own everything the deals could offer. Come back after new items arrive.", 15, Style.CREAM))
		return
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 10)
	box.add_child(row)
	for deal in deals:
		var item := VBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		item.custom_minimum_size.x = 150
		var holder := CenterContainer.new()
		holder.custom_minimum_size = Vector2(150, 110)
		holder.add_child(_deal_art(deal))
		item.add_child(holder)
		var caption := Style.label("%s\n-%d%%" % [deal.name, int(deal.off)], 14, Style.CREAM)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.add_child(caption)
		var button: Button
		if deal.bought:
			button = Style.button("✓ Bought", func() -> void: pass)
			button.disabled = true
		else:
			button = Style.button("%s  (was %d)" % [Coins.text(int(deal.sale)), int(deal.price)], _buy_deal.bind(int(deal.slot)), true)
			button.disabled = Coins.balance() < int(deal.sale)
		button.custom_minimum_size = Vector2(0, 42)
		item.add_child(button)
		row.add_child(item)


## A picture for a deal: the item's own art where the shop has one.
func _deal_art(deal: Dictionary) -> Control:
	match String(deal.kind):
		"back":
			var art := CardArt.back(Vector2(64, 96), int(deal.index))
			art.custom_minimum_size = Vector2(64, 96)
			return art
		"table":
			var thumb := TextureRect.new()
			thumb.texture = Themes.texture(int(deal.index))
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			thumb.custom_minimum_size = THUMB
			return thumb
		"frame":
			var portrait: Control = preload("res://network/scoreboard.gd").round_portrait(Profile.face(), 56.0)
			Frames.decorate(portrait, 56.0, int(deal.index))
			return portrait
		"face":
			var pair := HBoxContainer.new()
			for card in [39, 13]:
				pair.add_child(CardArt.face_styled(card, Vector2(44, 66), int(deal.index)))
			return pair
	return Style.label(String(deal.name), 17, Style.GOLD)


func _buy_deal(slot: int) -> void:
	if Deals.buy(slot):
		Sfx.play("unlock")
		load("res://ui/album.gd").check_rewards()
	_build()


func _build_backs() -> void:
	var row := _grid("Card backs", "Stars still unlock the first backs for free. Buy one to get it sooner.")
	for index in CardArt.shop_indices():
		var art := CardArt.back(Vector2(64, 96), index)
		art.custom_minimum_size = Vector2(64, 96)
		var owned := CardArt.owns_back(index)
		var used := owned and CardArt.chosen_back() == index
		row.add_child(_item(art, CardArt.BACK_NAMES[index], owned, used, Prices.back(index),
			_buy.bind("back_%d" % index, Prices.back(index)), _use.bind("card_back", index)))


func _build_themes() -> void:
	var row := _grid("Table themes", "Changes the table in every game.")
	for index in Themes.shop_indices():
		var thumb := TextureRect.new()
		thumb.texture = Themes.texture(index)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.custom_minimum_size = THUMB
		var owned := Themes.owns(index)
		var used := owned and Themes.chosen() == index
		row.add_child(_item(thumb, Themes.theme_name(index), owned, used, Prices.theme(index),
			_buy.bind("theme_%d" % index, Prices.theme(index)), _use.bind("table_theme", index)))


func _build_frames() -> void:
	var row := _grid("Avatar frames", "Shown around your portrait on the menu, profile and league.")
	var plain: Control = preload("res://network/scoreboard.gd").round_portrait(Profile.face(), 56.0)
	row.add_child(_item(plain, "None", true, Frames.chosen() == -1, 0, Callable(), _use_frame.bind(-1)))
	for index in range(Frames.count()):
		var portrait: Control = preload("res://network/scoreboard.gd").round_portrait(Profile.face(), 56.0)
		Frames.decorate(portrait, 56.0, index)
		var owned := Frames.owns(index)
		var used := owned and Frames.chosen() == index
		row.add_child(_item(portrait, Frames.frame_name(index), owned, used, Frames.price(index),
			_buy.bind("frame_%d" % index, Frames.price(index)), _use_frame.bind(index)))


func _use_frame(index: int) -> void:
	Frames.choose(index)
	Sfx.play("tap")
	_build()


func _build_faces() -> void:
	var row := _grid("Card faces", "How the front of the cards looks at every table. Bold has strong colours that are easy to tell apart.")
	for index in range(CardFaces.count()):
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 4)
		for card in [39, 13]:
			pair.add_child(CardArt.face_styled(card, Vector2(44, 66), index))
		var owned := CardFaces.owns(index)
		var used := owned and CardFaces.chosen() == index
		row.add_child(_item(pair, CardFaces.style_name(index), owned, used, CardFaces.price(index),
			_buy.bind("face_%d" % index, CardFaces.price(index)), _use_face.bind(index)))


func _use_face(index: int) -> void:
	CardFaces.choose(index)
	Sfx.play("tap")
	_build()


func _build_titles() -> void:
	var row := _grid("Titles", "Shown under your name on the profile. Others are earned from levels, achievements and the album.")
	for entry: Array in Titles.LIST:
		if entry[2] != "shop":
			continue
		var id: String = entry[0]
		var tag := Style.label(entry[1], 17, Style.GOLD)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tag.custom_minimum_size = Vector2(120, 0)
		var owned := Titles.owns(id)
		var used := owned and Titles.chosen() == id
		row.add_child(_item(tag, "", owned, used, Titles.price(id),
			_buy.bind("title_" + id, Titles.price(id)), _use_title.bind(id)))


func _use_title(id: String) -> void:
	Titles.choose(id)
	Sfx.play("tap")
	_build()


func _build_boosters() -> void:
	var box := Frame.section(_body, "Boosters", "Use them on your turn in Garden Journey levels.")
	for kind: String in Boosters.KINDS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		box.add_child(line)
		var name := Style.label("%s %s  ×%d" % [Boosters.ICONS[kind], Boosters.NAMES[kind], Boosters.count(kind)], 18)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(name)
		var buy := Style.button("Buy  " + Coins.text(Prices.BOOSTER), _buy_booster.bind(kind), true)
		buy.custom_minimum_size = Vector2(130, 44)
		buy.disabled = Coins.balance() < Prices.BOOSTER
		line.add_child(buy)
	_build_shield_row(box)


func _build_shield_row(box: VBoxContainer) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	box.add_child(line)
	var name := Style.label("🔥 Streak shield  ×%d" % Shield.count(), 18)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name.tooltip_text = "Saves your login calendar or daily gift streak when you miss one day. Used automatically. You can keep up to %d." % Shield.MAX
	line.add_child(name)
	var buy := Style.button("Buy  " + Coins.text(Shield.PRICE), _buy_shield, true)
	buy.custom_minimum_size = Vector2(130, 44)
	buy.disabled = Coins.balance() < Shield.PRICE or Shield.count() >= Shield.MAX
	line.add_child(buy)


func _buy_shield() -> void:
	if Shield.buy():
		Sfx.play("unlock")
	_build()


func _build_packs() -> void:
	var left := Packs.pool().size()
	var box := Frame.section(_body, "Mystery packs", "A random back, table, frame, card face or title you do not own yet. Cheaper items are more likely. %s" % (
		"%d items left to find." % left if left > 0 else "You own everything: a pack pays %d coins back." % Packs.REFUND))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	box.add_child(line)
	var art: Control
	if ResourceLoader.exists(Packs.ART):
		var picture := TextureRect.new()
		picture.texture = load(Packs.ART)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = Vector2(84, 118)
		art = picture
	else:
		art = Style.label("🎴 ?", 44, Style.GOLD)
	line.add_child(art)
	var buttons := VBoxContainer.new()
	buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 8)
	line.add_child(buttons)
	var buy := Style.button("Open a pack  " + Coins.text(Packs.PRICE), _open_pack.bind(false), true)
	buy.custom_minimum_size = Vector2(0, 50)
	buy.disabled = Coins.balance() < Packs.PRICE
	buttons.add_child(buy)
	var free := Style.button("Open a free pack  ×%d" % Packs.free_count(), _open_pack.bind(true))
	free.custom_minimum_size = Vector2(0, 46)
	free.disabled = Packs.free_count() < 1
	buttons.add_child(free)


func _open_pack(use_free: bool) -> void:
	if get_node_or_null("PackOpening") != null:
		return
	PackOpening.popup(self, use_free, _build)


## One shop tile: the picture, its name, and Buy, Use or In use.
func _item(art: Control, title: String, owned: bool, used: bool, price: int, buy: Callable, use: Callable) -> VBoxContainer:
	var item := VBoxContainer.new()
	item.add_theme_constant_override("separation", 4)
	item.custom_minimum_size.x = 132
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(132, 100)
	holder.add_child(art)
	item.add_child(holder)
	if not title.is_empty():
		var caption := Style.label(title, 14, Style.CREAM)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.add_child(caption)
	var button: Button
	if used:
		button = Style.button("✓ In use", func() -> void: pass)
		button.disabled = true
	elif owned:
		button = Style.button("Use", use)
	else:
		button = Style.button(Coins.text(price), buy, true)
		button.disabled = Coins.balance() < price
	button.custom_minimum_size = Vector2(0, 42)
	item.add_child(button)
	return item


func _buy(key: String, price: int) -> void:
	if not Coins.spend(price):
		return
	SaveData.store("shop", key, true)
	Sfx.play("unlock")
	load("res://ui/album.gd").check_rewards()
	load("res://ui/achievements.gd").check_all()
	_build()


func _use(pref: String, index: int) -> void:
	if pref == "table_theme":
		Themes.choose(index)
	else:
		SaveData.store("prefs", pref, index)
	Sfx.play("tap")
	_build()


func _buy_booster(kind: String) -> void:
	if not Coins.spend(Prices.BOOSTER):
		return
	Boosters.add(kind)
	Sfx.play("unlock")
	_build()
